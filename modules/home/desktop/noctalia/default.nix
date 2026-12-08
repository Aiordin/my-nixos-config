# Noctalia — 桌面 Shell 配置
# 管理 noctalia-config.toml、壁纸/主题同步脚本
# Noctalia 内置替代了 waybar(状态栏)、swaylock(锁屏)、swayidle(空闲)、mako(通知)
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.noctaliaWallpaper;

  # 农历查询工具：ICU 的 chinese 历法，比手抄农历表可靠。
  # 脚本只用到它算出“正月初一 / 五月初五 / 八月十五”落在公历哪一天。
  lunarInfo = pkgs.runCommandCC "lunar-info" { buildInputs = [ pkgs.icu ]; } ''
    mkdir -p $out/bin
    c++ -O2 -std=c++17 ${./tools/lunar.cc} -o $out/bin/lunar-info \
      -licui18n -licuuc -licudata
  '';

  # 生成 Noctalia 日历读取的 ICS（节气 / 月相 / 日出日落 / 节日倒计时）
  chinaCalendar = pkgs.writeShellScriptBin "china-calendar" ''
    exec ${pkgs.python3}/bin/python3 ${./scripts/china-calendar.py} \
      --lunar-info ${lunarInfo}/bin/lunar-info "$@"
  '';
in
{
  # ============================================================
  # 可选：定时随机轮换壁纸
  # ============================================================
  # 默认关闭。想启用时在 hosts/nixos/home.nix 里加：
  #   noctaliaWallpaper.rotation.enable = true;
  # 定时器直接调用 Noctalia 的 `wallpaper-random`：目录、当前壁纸状态、
  # 取色与模板分发都由官方壁纸管理负责。
  options.noctaliaWallpaper.rotation = {
    enable = lib.mkEnableOption "定时随机切换壁纸";
    interval = lib.mkOption {
      type = lib.types.str;
      default = "30min";
      description = "轮换间隔，systemd 时间格式（如 30min / 2h / 1d）。";
    };
  };

  config = {
    # ============================================================
    # Noctalia 运行时依赖
    # ============================================================
    home.packages =
      with pkgs;
      [
        # Noctalia 桌面 Shell 本体（状态栏、锁屏、通知、启动器、空闲管理）
        noctalia
        # 视频壁纸：官方 noctalia/mpvpaper 插件用 mpvpaper 渲染、mpv 抽帧
        mpvpaper
        mpv
        ffmpeg
        # 插件的幻灯片状态跟踪走 mpv JSON IPC，需要 socat
        socat
        # IP 定位与日历脚本
        jq
        curl
        # md5sum / realpath 等
        coreutils
        # 护眼模式依赖
        wlsunset
        # 开机定位脚本用到 ip / pgrep / grep
        iproute2
        procps
        gnugrep
        # 中国历法日历生成器（节气/月相/日出日落/节日倒计时）
        chinaCalendar
      ];

    # ============================================================
    # Noctalia 配置文件
    # ============================================================
    xdg.configFile = {
      "noctalia/noctalia-config.toml" = {
        source = ./noctalia-config.toml;
        force = true;
      };

      # 主题模式切换脚本（明/暗模式同步 GTK/GSettings）
      "noctalia/theme-sync.sh" = {
        source = ./scripts/theme-sync.sh;
        force = true;
      };

      # 壁纸取色由 Noctalia 自己完成（theme.source = "wallpaper"），
      # 不再需要 wallpaper_changed hook 去外部取色。

      # 锁屏/解锁 Hook（暂停/恢复 mpvpaper 视频壁纸）
      "noctalia/session-hook.sh" = {
        source = ./scripts/session-hook.sh;
        force = true;
        executable = true;
      };

      # 开机定位（Clash 启动前做 IP 定位）与结果应用
      "noctalia/ip-locate.sh" = {
        source = ./scripts/ip-locate.sh;
        force = true;
        executable = true;
      };

      "noctalia/location-apply.sh" = {
        source = ./scripts/location-apply.sh;
        force = true;
        executable = true;
      };

      # 壁纸变更 Hook（wallpaper-hook.sh）不上：视频壁纸的取色由官方
      # noctalia/mpvpaper 插件抽帧完成，外部再 wallpaper-set 缩略图
      # 会把静态图盖在视频上。脚本文件保留在仓库里，不再部署。

      # 电源管理 Hook（性能/平衡/省电模式切换联动）
      "noctalia/power-hook.sh" = {
        source = ./scripts/power-hook.sh;
        force = true;
        executable = true;
      };

      # mpvpaper 取色同步脚本已移除：新版 noctalia/mpvpaper 插件自带
      # service 抽帧并调用 wallpaper-set，不再需要外部同步进程。

      # wallhaven / waypaper 的外部脚本入口与 matugen 取色模块已删除，
      # 壁纸与取色完全由 Noctalia 官方承担（wallhaven 插件 + 内置模板）。

      # 取色模板由 Noctalia 官方内置模板分发（niri/qt/luciole/btop），
      # kitty/starship/fastfetch/fcitx5 用 user 模板；
      # 文件路径与应用侧的 include 保持不变。
    };

    # ============================================================
    # 壁纸目录
    # ============================================================
    # 视频目录缺失时，视频壁纸命令会直接失败。用 activation 而不是 home.file：
    # ~/Wallpapers 是用户域内容，不该被 home-manager 当作只读 store 链接接管。
    home.activation.noctaliaWallpaperDirs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p "$HOME/Wallpapers/video"
    '';

    # ============================================================
    # 把 GUI 层（settings.toml）的取色设置对齐到仓库声明
    # ============================================================
    # theme.source / builtin_ids 在 GUI 里改过之后会持久化到
    # ~/.local/state/noctalia/settings.toml，优先级高于本仓库的
    # noctalia-config.toml。这里确保壁纸管理与取色都回到官方：
    #   * color-scheme-set 会同时写对 source 与取色方案；
    #   * templates-apply 立即把模板跑一遍，生成 niri/qt/luciole/btop 配色。
    #
    # kitty 不在 builtin_ids 里：它改用 user 模板（见
    # noctalia-config.toml 的 [theme.templates.user.kitty]），
    # 因为内置 kitty 模板的 post_hook 用 `pkill -USR1 kitty`，
    # 而 kitty 真实进程名是 `.kitty-wrapped`，匹配不到 → 切明暗后终端不重载。
    # 两边同时声明会抢同一个 output_path，所以这里必须同步排除。
    #
    # btop 的内置模板会在 post_hook 里写 btop.conf，所以这个文件不能由
    # home-manager 接管（否则是只读 store 链接）。下面的 seed 只在首次
    # 生成一个只有 color_theme 的配置，其余项交给 btop 自己补齐。
    home.activation.btopConfigSeed = lib.hm.dag.entryBefore [ "noctaliaTemplatesSync" ] ''
      run mkdir -p "$HOME/.config/btop/themes"
      if [ ! -f "$HOME/.config/btop/btop.conf" ]; then
        run bash -c 'echo color_theme = "noctalia" > "$HOME/.config/btop/btop.conf"'
      fi
    '';

    home.activation.noctaliaTemplatesSync = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if ${pkgs.noctalia}/bin/noctalia msg config-get theme.templates.builtin_ids >/dev/null 2>&1; then
        run ${pkgs.noctalia}/bin/noctalia msg config-set theme.templates.builtin_ids \
          '["niri", "qt", "luciole", "btop"]' >/dev/null 2>&1 || true
      fi
      run ${pkgs.noctalia}/bin/noctalia msg color-scheme-set wallpaper m3-tonal-spot >/dev/null 2>&1 || true
      run ${pkgs.noctalia}/bin/noctalia msg templates-apply >/dev/null 2>&1 || true
    '';

    # ============================================================
    # 把栏布局对齐到仓库声明
    # ============================================================
    # GUI 里调过栏组件后整表会写进 ~/.local/state/noctalia/settings.toml，
    # 那里的 bar.bar.end 优先级更高。壁纸与视频壁纸回到 Noctalia 官方，
    # 所以同步列表里包含 wallpaper / mpvpaper。
    home.activation.noctaliaBarLayoutSync = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if ${pkgs.noctalia}/bin/noctalia msg config-get bar.bar.end >/dev/null 2>&1; then
        run ${pkgs.noctalia}/bin/noctalia msg config-set bar.bar.end \
          '["media", "wallpaper", "mpvpaper", "tray", "battery", "volume", "temp", "notifications", "session"]' >/dev/null 2>&1 || true
      fi
    '';

    # ============================================================
    # 把插件启用列表对齐到仓库声明
    # ============================================================
    # plugins.enabled 同样存在 GUI 层。官方壁纸相关的三个插件固定启用：
    # mpvpaper（视频壁纸）、wallhaven（在线壁纸）、umbriel-companion（布局）。
    home.activation.noctaliaPluginsSync = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if ${pkgs.noctalia}/bin/noctalia msg config-get plugins.enabled >/dev/null 2>&1; then
        run ${pkgs.noctalia}/bin/noctalia msg config-set plugins.enabled \
          '["noctalia/mpvpaper", "noctalia/wallhaven", "noctalia/umbriel-companion"]' >/dev/null 2>&1 || true
      fi
    '';

    # ============================================================
    # 开机 IP 定位（必须在 Clash / TUN 之前）
    # ============================================================
    # Clash 的 TUN 一旦接管流量，出口就是代理节点，Noctalia 自己的
    # IP 定位会跑到节点所在地（实测是仁川），天气也跟着错。
    # 所以在登录后、网络就绪就定位一次，结果存到
    # ~/.local/state/noctalia/location-fixed.json；之后：
    #   * location-apply.sh（started hook）把固定坐标写给 Noctalia，
    #     并关掉 auto_locate，它就不会在代理下重新定位；
    #   * china-calendar.py 的日出日落读同一个文件。
    # 检测到代理已在运行时脚本只复用旧值（除非 --force）。
    systemd.user.services.noctalia-ip-locate = {
      Unit = {
        Description = "Noctalia IP 定位（Clash 启动前）";
        After = [ "network.target" ];
        # 关键：尽最大可能抢在图形会话之前跑。
        # Clash Verge 的 GUI 是随桌面会话拉起的，TUN 一旦就位，
        # 再去定位就只会拿到代理节点（实测仁川/东京）。
        Before = [ "graphical-session.target" ];
      };
      Service = {
        Type = "oneshot";
        ExecStart = "%h/.config/noctalia/ip-locate.sh";
        # 登录时 Wi-Fi 可能还没连上，失败就隔一会重试
        Restart = "on-failure";
        RestartSec = 20;
        StartLimitBurst = 6;
      };
      Install.WantedBy = [ "default.target" ];
    };

    # 换网络（换城市）后重新定位。脚本会先查代理：
    # Clash 开着就跳过，不会把节点位置写进去。
    systemd.user.timers.noctalia-ip-locate = {
      Unit = {
        Description = "每天尝试重新定位（代理开启时自动跳过）";
      };
      Timer = {
        OnCalendar = "*-*-* 12:00:00";
        RandomizedDelaySec = "15min";
        Persistent = false;
      };
      Install.WantedBy = [ "timers.target" ];
    };

    # ============================================================
    # 中国历法日历（供 Noctalia 日历面板读取）
    # ============================================================
    # Noctalia 的「日程」只认 ICS，所以这里每天生成一份本地 ICS：
    #   * 每天一条日出日落、一条月相 + 最近节日的倒计时
    #   * 节气当天、节日当天各一条单独事件
    # 日出日落与倒计时逐日变化，所以用 systemd 定时器每天重算。
    # 位置默认北京，想改就写 ~/.config/noctalia/china-calendar.toml：
    #   latitude = 31.2304
    #   longitude = 121.4737
    home.activation.noctaliaChinaCalendar = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${chinaCalendar}/bin/china-calendar >/dev/null 2>&1 || true
    '';

    systemd.user.services.china-calendar = {
      Unit = {
        Description = "生成 Noctalia 中国历法日历（节气/月相/日出日落/节日倒计时）";
      };
      Service = {
        Type = "oneshot";
        ExecStart = "${chinaCalendar}/bin/china-calendar";
      };
    };

    systemd.user.timers.china-calendar = {
      Unit = {
        Description = "每天重新生成中国历法 ICS";
      };
      Timer = {
        # 登录后先补一次，之后每天 00:10 重算（跨日后倒计时与日出日落都要更新）
        OnBootSec = "2min";
        OnCalendar = "*-*-* 00:10:00";
        Persistent = true;
      };
      Install.WantedBy = [ "timers.target" ];
    };

    # ============================================================
    # 可选：壁纸定时轮换
    # ============================================================
    systemd.user.services.noctalia-wallpaper-rotation = lib.mkIf cfg.rotation.enable {
      Unit = {
        Description = "壁纸定时轮换（Noctalia 官方随机壁纸）";
        After = [ "graphical-session.target" ];
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        Type = "oneshot";
        # 交给 Noctalia 自己的 `wallpaper-random`：目录与当前壁纸状态
        # 都由官方壁纸管理维护，取色与模板分发一并触发。
        ExecStart = [
          "${pkgs.noctalia}/bin/noctalia"
          "msg"
          "wallpaper-random"
        ];
      };
    };

    systemd.user.timers.noctalia-wallpaper-rotation = lib.mkIf cfg.rotation.enable {
      Unit = {
        Description = "Noctalia 壁纸定时轮换";
        PartOf = [ "graphical-session.target" ];
      };
      Timer = {
        OnBootSec = cfg.rotation.interval;
        OnUnitActiveSec = cfg.rotation.interval;
        RandomizedDelaySec = "2min";
        Persistent = false;
      };
      Install.WantedBy = [ "timers.target" ];
    };
  };
}
