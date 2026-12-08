{ config, ... }:
{
  # /mnt/data — btrfs 数据分区（Steam 库等）
  fileSystems."/mnt/data" = {
    device = "/dev/disk/by-uuid/0ff62194-ce58-4600-b976-61764f41ffe0";
    fsType = "btrfs";
    options = [
      "defaults"
      "noatime"
      "compress=zstd"
    ];
  };

  #   打不上驱动时用
  #   hardware.enableAllFirmware = true;
  #蓝牙
  hardware.bluetooth = {
    enable = true;
    settings = {
      General = {
        Experimental = true;
      };
    };
  };
  #AMD and NVADI driver
  services.asusd.enable = true;
  services.supergfxd.enable = true;
  services.xserver.videoDrivers = ["amdgpu" "nvidia"];
  hardware.nvidia = {
    modesetting.enable = true;
    nvidiaSettings = true;
    powerManagement.enable = true;
    open = true;
#     prime = {
#       offload = {
#         enable = true;
#         enableOffloadCmd = true;
#       };
#       amdgpuBusId = "PCI:1:0:0";
#       nvidiaBusId = "PCI:6:0:0";
#     };
  };
#   services.auto-cpufreq.enable = false;

  # power-profiles-daemon：提供 performance / balanced / power-saver 三档，
  # 通过 D-Bus 的 net.hadess.PowerProfiles 暴露。
  #
  # Noctalia 的电源面板就是读这个接口列档位的 —— 不启用时面板会是空的
  #（截图里的空白「电源」页）。bar 上的电源组件和 noctalia 的
  # power_profile_changed hook 也都依赖它。
  #
  # 注意：它不能与 tlp / auto-cpufreq / tuned 同时启用（会互相抢管），
  # 本仓这三个都没开。ASUS 的 supergfxd（GPU 模式切换）不冲突。
  services.power-profiles-daemon.enable = true;

  # UPower：提供 D-Bus 的 org.freedesktop.UPower 接口，是 Noctalia
  # 电池组件（bar 上的电量、低电量告警、电池 hook）唯一的数据来源。
  # 不启用时 noctalia 拿不到任何电池信息，栏上加再多 battery 组件
  # 也只会是空白 —— 这正是「缺少电池电量显示」的根因。
  # 同时它还给电源配置文件、休眠/挂起前处理提供支持。
  services.upower = {
    enable = true;
    # 笔记本电池（BAT1, A32-K55），与 noctalia-config.toml
    # 里 [battery] 的 15% 告警阈值配合。
    percentageLow = 15;
    percentageCritical = 5;
    percentageAction = 2;
  };

#   解决华硕工具的报错
#   systemd.tmpfiles.rules = [
#     "d /etc/asusd 0755 root root -"
#   ];

  programs.rog-control-center.autoStart = true;

  #  NPU driver
    hardware.graphics = {
      enable = true;
      enable32Bit = true;
  };

  # Power & Sleep Behavior
  services.logind.settings.Login = {
    lidSwitchExternalPower = "ignore";
    lidSwitch = "ignore";
    suspendKey = "ignore";
    powerKey = "ignore";
  };

}