# ============================================================
# Waydroid — Android 容器
# ============================================================
# 内核侧已具备条件（无需额外内核模块）：
#   CONFIG_ANDROID_BINDER_IPC=y
#   CONFIG_ANDROID_BINDERFS=y
#   CONFIG_ANDROID_BINDER_DEVICES="binder,hwbinder,vndbinder"
#   CONFIG_PSI=y / CONFIG_MEMFD_CREATE=y
# 因此这里只负责：容器服务 + 网络放行 + 定位 + binderfs 挂载 + 辅助工具。
# ============================================================
{ pkgs, ... }:

let
  # Waydroid 要求 binderfs 挂载在 /dev/binderfs；当前内核 /dev 下没有该挂载点，
  # waydroid-container 启动前补上（已挂载时跳过，失败也不阻塞容器启动）。
  binderfsPrepare = pkgs.writeShellScript "waydroid-binderfs-prepare" ''
    set -eu
    if [ -e /dev/binderfs ]; then
      exit 0
    fi
    mkdir -p /dev/binderfs
    ${pkgs.util-linux}/bin/mount -t binder binder /dev/binderfs
  '';

  # 本机是双显卡（AMD iGPU + NVIDIA 独显）。waydroid 默认按 renderD* 编号顺序
  # 取第一个非 nvidia 驱动的节点，但编号并不稳定：hardware.nvidia.powerManagement
  # 会在空闲时卸载/重载 NVIDIA 驱动，renderD128 与 renderD129 的归属可能互换。
  #
  # 有三处会残留错值，必须同时修正（否则只改一处无效）：
  #   1. lxc/waydroid/config_nodes 的 lxc.mount.entry = /dev/dri/renderD*
  #      -> 真正决定容器里能看到哪个渲染节点。只在 `waydroid init` / upgrade
  #         时由 set_lxc_config() 生成一次，之后 *永不重建*：改 cfg 对它无效。
  #   2. waydroid_base.prop 的 gralloc.gbm.device
  #      -> 同样只在 init 时生成；每次 session 启动 make_prop() 直接复制它写
  #         waydroid.prop，不重新探测 GPU。
  #   3. waydroid.cfg 的 [waydroid] drm_device
  #      -> getDriNode() 读它；影响将来 init/upgrade 重新生成的结果。
  #
  # 错值时 vendor.hwcomposer 用 Mesa EGL 打开 NVIDIA 节点并段错误：
  #   Process composer@2.1-se ... SEGV in /lib64/hw/hwcomposer.waydroid.so + 0x3f164
  # 随后 surfaceflinger 崩溃，Android 卡在 boot loop。
  #
  # 容器启动前按驱动名重新解析（而不是沿用编号），三处一起修正。
  drmDevicePrepare = pkgs.writeShellScript "waydroid-drm-device-prepare" ''
    set -eu
    PATH=${pkgs.coreutils}/bin:${pkgs.gnused}/bin:${pkgs.gawk}/bin:${pkgs.findutils}/bin:${pkgs.gnugrep}/bin
    export PATH
    work=/var/lib/waydroid
    cfg=$work/waydroid.cfg
    base=$work/waydroid_base.prop
    nodes=$work/lxc/waydroid/config_nodes
    # 尚未 waydroid init 时没有配置可改，交给 waydroid 自己的探测
    [ -f "$cfg" ] || exit 0

    node=""
    for dev in /dev/dri/renderD*; do
      [ -e "$dev" ] || continue
      name=''${dev##*/}
      uevent="/sys/class/drm/$name/device/uevent"
      [ -r "$uevent" ] || continue
      drv=$(sed -n 's/^DRIVER=//p' "$uevent" | head -n1)
      [ -n "$drv" ] || continue
      # 与 waydroid 自身一致：NVIDIA 专有驱动的 DRM 节点不能用于 GBM/gralloc
      [ "$drv" = "nvidia" ] && continue
      node="$dev"
      break
    done

    # 改 KEY=VALUE 形式 props 文件里的一行；value 为空则删除该键。
    # 先读进内存再整份写回，避免原地截断。
    prop_set() {
      local file=$1 key=$2 value=$3 updated
      [ -f "$file" ] || return 0
      updated=$(awk -v k="$key" -v v="$value" '
        BEGIN { found = 0 }
        index($0, k "=") == 1 {
          if (v != "") print k "=" v
          found = 1
          next
        }
        { print }
        END { if (!found && v != "") print k "=" v }
      ' "$file")
      printf '%s\n' "$updated" > "$file"
    }

    # 改/删 cfg 里 [waydroid] 段的 drm_device；value 为空则删除该键。
    cfg_set_drm() {
      local value=$1 tmp
      tmp=$(mktemp -p "$(dirname "$cfg")" .waydroid.cfg.XXXXXX)
      awk -v node="$value" '
        /^\[/ {
          sec = $0
          print
          if (sec == "[waydroid]" && node != "" && !done) { print "drm_device = " node; done = 1 }
          next
        }
        sec == "[waydroid]" && /^drm_device[ \t]*=/ { next }
        { print }
        END {
          if (node != "" && !done) { print ""; print "[waydroid]"; print "drm_device = " node }
        }
      ' "$cfg" > "$tmp"
      mv "$tmp" "$cfg"
      chmod 644 "$cfg"
    }

    # 把 config_nodes 里所有 /dev/dri/renderD* 绑定行换成 node 一个；
    # node 为空则全部删除（不挂载任何渲染节点）。
    nodes_set_dri() {
      local value=$1 tmp inner
      [ -f "$nodes" ] || return 0
      inner=''${value#/}   # /dev/dri/renderD128 -> dev/dri/renderD128
      tmp=$(mktemp -p "$(dirname "$nodes")" .config_nodes.XXXXXX)
      awk -v node="$value" -v inner="$inner" '
        BEGIN { done = 0 }
        /^lxc\.mount\.entry[ \t]*=[ \t]*\/dev\/dri\/renderD/ {
          if (node != "" && !done) {
            print "lxc.mount.entry = " node " " inner " none bind,create=file,optional 0 0"
            done = 1
          }
          next
        }
        { print }
        END {
          if (node != "" && !done)
            print "lxc.mount.entry = " node " " inner " none bind,create=file,optional 0 0"
        }
      ' "$nodes" > "$tmp"
      mv "$tmp" "$nodes"
      chmod 644 "$nodes"
    }

    if [ -n "$node" ]; then
      # 正常情况：至少有一个非 NVIDIA 节点（本机 renderD128=amdgpu）
      cur=$(awk '
        /^\[waydroid\]/ { f = 1; next }
        /^\[/ { f = 0 }
        f && /^drm_device[ \t]*=/ { sub(/^[^=]*=[ \t]*/, ""); print; exit }
      ' "$cfg")
      [ "$cur" = "$node" ] || cfg_set_drm "$node"

      curp=$(sed -n 's/^gralloc\.gbm\.device=//p' "$base" 2>/dev/null | head -n1)
      [ "$curp" = "$node" ] || prop_set "$base" gralloc.gbm.device "$node"

      # config_nodes 里带 renderD 的行数应为 1 且值正确
      if [ -f "$nodes" ]; then
        curd=$(sed -n 's|^lxc\.mount\.entry[ \t]*=[ \t]*\(/dev/dri/renderD[0-9]*\) .*|\1|p' "$nodes")
        cntd=$(printf '%s\n' "$curd" | awk 'NF { n++ } END { print n + 0 }')
        [ "$curd" = "$node" ] && [ "$cntd" = "1" ] || nodes_set_dri "$node"
      fi
    else
      # 一个可用非 NVIDIA 节点都没有：留着旧编号会继续打开错节点崩在 hwcomposer。
      # 清掉 GBM 设备、不挂载渲染节点，并回退到 swiftshader 软件渲染。
      cfg_set_drm ""
      [ -f "$base" ] && prop_set "$base" gralloc.gbm.device ""
      [ -f "$base" ] && prop_set "$base" ro.hardware.gralloc default
      [ -f "$base" ] && prop_set "$base" ro.hardware.egl swiftshader
      [ -f "$nodes" ] && nodes_set_dri ""
    fi
  '';
in
{
  virtualisation.waydroid = {
    enable = true;
    # 必须显式选 nftables 变体。nixpkgs 默认按 networking.nftables.enable
    #（本机 false）选 iptables 变体，而运行内核已不带 ip_tables 支持
    # （/run/booted-system/kernel-modules 下无 ip_tables.ko），
    # waydroid-net.sh 会优先调用 iptables-legacy 并失败：
    #   iptables v1.8.13 (legacy): can't initialize iptables table `filter'
    # nftables 变体让脚本改用 nft 建表，与内核的 nf_tables 一致。
    package = pkgs.waydroid-nftables;
  };

  # Waydroid 打开的地理定位（部分 App 需要）
  services.geoclue2.enable = true;

  # 图形化配置助手 + adb
  environment.systemPackages = [
    pkgs.waydroid-helper
    pkgs.android-tools
  ];

  # ------------------------------------------------------------
  # Root 与 ARM 转译（当前状态，非 Nix 管理）
  # ------------------------------------------------------------
  # 两项都已装好并验证可用，但都是手工装进 waydroid 数据目录的，
  # 不在 Nix 声明范围内，所以在这里记清楚位置和恢复方式。
  #
  #   ARM 转译 = libndk_translation（Android 13 / SDK 33 版本）
  #     文件：/var/lib/waydroid/overlay/system/{bin,lib,lib64}/{arm,arm64}
  #           /var/lib/waydroid/overlay/system/lib/libndk_translation.so
  #           /var/lib/waydroid/overlay/system/etc/init/ndk_translation.rc
  #     属性：/var/lib/waydroid/waydroid.cfg 的 [properties] 段
  #           ro.dalvik.vm.native.bridge = libndk_translation.so
  #           ro.product.cpu.abilist     = x86_64,arm64-v8a,x86,armeabi-v7a,armeabi
  #           等 10 个键；waydroid 启动时由 make_prop 注入 waydroid.prop
  #     验证：容器内 /proc/sys/fs/binfmt_misc/arm64_dyn 为 enabled，
  #           直跑 ARM64 ELF（/system/bin/arm64/linker64）能执行
  #
  #   Root = Magisk Delta（io.github.huskydg.magisk）
  #     文件：/var/lib/waydroid/overlay/system/etc/init/magisk
  #           /var/lib/waydroid/overlay/system/etc/init/bootanim.rc（追加启动钩子）
  #     数据：~/.local/share/waydroid/data/adb（magisk.db、模块目录）
  #     验证：容器内 magiskd 常驻，/sbin/magisk /sbin/su 就位
  #
  #     adb 的 root：adb shell 是 uid 2000（shell），默认策略是拒绝，
  #     需要在 Magisk 界面「超级用户 → [SharedUID] Shell」把开关打开，
  #     写入 magisk.db 的 policies 表（uid=2000 policy=2 即允许）。
  #     已在 2026-11-25 打开并验证：
  #       adb -s <ip>:5555 shell 'su -c id'  ->  uid=0(root)
  #     策略存在 /data/adb/magisk.db，重启 session / 重启机器都不丢；
  #     只有 `waydroid init -f` 清数据区时才需要重新点一次。
  #     无 GUI 时可命令行核对：
  #       adb shell 'su -c magisk --sqlite "select uid,policy from policies"'
  #
  # 注意：waydroid-helper 二进制里并没有 Magisk / libndk 的实现
  #（strings 无相关符号），它的按钮装不了这两样。实际是用的
  # casualsnek/waydroid_script：main.py install libndk（选 13）与 install magisk。
  #
  # 什么时候会丢：nixos-rebuild、重启、waydroid session 起停都不影响。
  # `waydroid init -f` / `waydroid upgrade` 会重写 system.img 与 base.prop，
  # overlay 内容一般保留但 props 需重灌 —— 遇到就重跑 waydroid_script 两个 install。
  # ------------------------------------------------------------

  # waydroid-helper 自带 systemd 单元（system: waydroid-mount, user: waydroid-monitor）
  systemd.packages = [ pkgs.waydroid-helper ];

  # waydroid-helper 的挂载单元随多用户目标启动
  systemd.services.waydroid-mount.wantedBy = [ "multi-user.target" ];

  # 容器启动前：修正 GBM 设备（双显卡编号漂移）+ 准备 binderfs
  systemd.services.waydroid-container.serviceConfig.ExecStartPre = [
    "-${drmDevicePrepare}"
    "-${binderfsPrepare}"
  ];

  # 网络：容器网段走 waydroid0，防火墙信任该接口
  # （virtualisation.waydroid 模块本身也会设置，这里显式写便于阅读）
  networking.firewall.trustedInterfaces = [ "waydroid0" ];
}
