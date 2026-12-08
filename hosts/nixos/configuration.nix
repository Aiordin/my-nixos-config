# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running 'nixos-help').

# config,
{ inputs, pkgs, ... }:
{
  imports = [
    # 本机硬件扫描结果（与本文件同目录）
    ./hardware-configuration.nix

    # ---- core：引导、网络、安全、系统级包 ----
    ../../modules/nixos/core/boot.nix
    ../../modules/nixos/core/network.nix
    ../../modules/nixos/core/firewall.nix
    ../../modules/nixos/core/ssh.nix # OpenSSH 服务端（端口 22，随 enable 自动放行）
    ../../modules/nixos/core/programs.nix
    ../../modules/nixos/core/apps.nix

    # ---- hardware：驱动、固件、虚拟化 ----
    ../../modules/nixos/hardware/hardware.nix
    ../../modules/nixos/hardware/kvm.nix

    # ---- desktop：合成器、greeter、主题、字体、输入法 ----
    ../../modules/nixos/desktop/desktop.nix
    ../../modules/nixos/desktop/stylix.nix
    ../../modules/nixos/desktop/fonts.nix
    ../../modules/nixos/desktop/fcitx5.nix # 仅 locale，输入法本身在 home-manager

    # ---- services：常驻服务 ----
    ../../modules/nixos/services/docker.nix
    ../../modules/nixos/services/flatpak.nix
    ../../modules/nixos/services/waydroid.nix
    ../../modules/nixos/services/samba.nix # SMB 文件共享：win10 虚拟机访问 \\192.168.122.1\Share
    ../../modules/nixos/services/clash-verge.nix # Clash Verge：服务模式 + TUN 能力

    # nix-flatpak module for declarative Flatpak override management
    inputs.nix-flatpak.nixosModules.nix-flatpak
  ];

  # Data partition for games, media, etc.
  fileSystems."/mnt/data" = {
    device = "/dev/disk/by-uuid/0ff62194-ce58-4600-b976-61764f41ffe0";
    fsType = "btrfs";
    options = [ "noatime" "compress=zstd:3" "ssd" "discard=async" ];
  };

  # 自动 GC 每周跑一次。options 会原样传给 nix-collect-garbage，
  # 而它只认 --delete-old / --delete-older-than <period> / --max-freed 等；
  # 原来的 `--delete-generations old` 是 nix-env 的参数，在这里会直接报
  # "unrecognised flag" 并让 nix-gc.service 失败（2026-12-04 那次 switch）。
  #
  # 这里保留 14 天回滚窗口：比 --delete-old（删掉除当前外的所有代，
  # 无法回滚）更安全。想更激进把 14d 改成 7d，想全删改成 --delete-old。
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # Set your time zone.
  time.timeZone = "Asia/Shanghai";

  # Enable touchpad support (enabled default in most desktopManager).
  # services.xserver.libinput.enable = true;

  # Define a user account. Don't forget to set a password with 'passwd'.
  users.users."kid" = {
    isNormalUser = true;
    description = "kid";
    shell = pkgs.zsh;
    extraGroups = [
      "networkmanager"
      "wheel"
      "video"
      "render"
      "docker"
    ];
    # 注意：输入法（fcitx5 + fcitx5-configtool）已迁移到 home-manager，
    # 见 modules/home/shell/fcitx5/
    packages = with pkgs; [
      kdePackages.kate
      #  thunderbird
    ];
  };

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    #  vim # Do not forget to add an editor to edit configuration.nix! The Nano editor is also installed by default.
    #  wget
    #     git
    vim
    exfat
    nvtop
    linux-wifi-hotspot
    llama-cpp-vulkan
  ];

  # List services that you want to enable:
  # OpenSSH daemon 见 ./modules/ssh.nix

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It's perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "26.05"; # Did you read the comment?

}
