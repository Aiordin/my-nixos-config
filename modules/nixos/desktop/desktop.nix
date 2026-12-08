{  pkgs,config,lib,inputs,... }:
{

  imports = [
    inputs.noctalia-greeter.nixosModules.default
    # Umbriel：noctalia 官方 Wayland 合成器，作为 niri 之外的可选登录会话
    inputs.umbriel.nixosModules.default
  ];
  # Enable the X11 windowing system.
  # You can disable this if you're only using the Wayland session.
#   services.xserver.enable = true;

  # Enable the KDE Plasma Desktop Environment.
#   services.displayManager.sddm.enable = true;
#   services.desktopManager.plasma6.enable = true;


  # Install Niri
  programs.niri.enable = true;

  # ---------------------------------------------------------------------------
  # Umbriel — noctalia 官方 Wayland 合成器（wlroots + scenefx）
  #
  # 只“添加一个可选会话”，不改默认：greeter 的会话列表里会同时有
  # niri 与 Umbriel，默认仍是 niri。两者共用同一套 home-manager 配置
  #（noctalia / kitty / fcitx5 / 光标），键位在
  # modules/home/desktop/umbriel.nix 里按 niri 的习惯对齐。
  #
  # portalPackage 置 null：默认会拉 xdg-desktop-portal-umbriel（C++，需本地编译），
  # 而 niri 会话走的是 gtk portal；先只留 gtk portal，需要截图/录屏时再打开。
  # ---------------------------------------------------------------------------
  programs.umbriel = {
    enable = true;
    package = inputs.umbriel.packages.${pkgs.stdenv.hostPlatform.system}.default;
    portalPackage = null;
  };

  # niri 与 Umbriel 的模块都用 mkDefault 设 xdg.portal.enable，
  # 两个同优先级定义（true / false）会报 conflicting definition。
  # 这里用普通优先级显式打开：文件选择、截图、Flatpak 都依赖 portal。
  # portalPackage = null 时实际生效的只有 gtk portal（见上）。
  xdg.portal.enable = true;
  systemd.user.services.niri.enableDefaultPath = false;
  security.pam.services = {
    login.enableGnomeKeyring = true;
    greetd.enableGnomeKeyring = true;
  };

#   services.greetd = {
#       enable = true;
#       settings = {
#         default_session = {
#           # 💡 使用 tuigreet 并让它在登录成功后，用 niri-session 拉起你的桌面
#           # 参数含义：--time 显示时间，--asterisks 输入密码时显示星号，--remember 记住上次登录的用户名
# #           command = "''${pkgs.greetd}/bin/agreety --cmd niri";
#           command = "${pkgs.tuigreet}/bin/tuigreet --time --asterisks --cmd ${config.programs.niri.package}/bin/niri-session";
#           user = "greeter";
#         };
#       };
#   };
  # Noctalia Shell 同步外观（壁纸/配色）到 greeter 时执行
  # `pkexec noctalia-greeter-apply-appearance`。
  #
  # 包里有**两个**相关的 polkit action，默认都是 auth_admin（每次弹授权框）：
  #   org.noctalia.greeter.apply-appearance   由 greeter 自身调用
  #   org.noctalia.greeter.sync-appearance    由桌面里的 noctalia shell 调用
  #
  # 之前只授权了前者，结果桌面切壁纸时 noctalia 调 sync-appearance 仍被
  # polkitd 拒绝（日志：FAILED to authenticate ... sync-appearance）。
  # 两个都要放行，shell.greeter_sync.auto_sync 才能静默生效。
  #
  # wheel 组本身即管理员（可 sudo），不构成额外提权。
  security.polkit.extraConfig = lib.mkAfter ''
    polkit.addRule(function(action, subject) {
      if ((action.id == "org.noctalia.greeter.apply-appearance" ||
           action.id == "org.noctalia.greeter.sync-appearance") &&
          subject.isInGroup("wheel")) {
        return polkit.Result.YES;
      }
    });
  '';

  # noctalia-greeter 的选项在新版已从 programs.* 迁移到
  # services.displayManager.*（旧路径仍能用，但会报 renamed 警告）。
  services.displayManager.noctalia-greeter = {
    enable = true;
    # Optional: extra flags after `--` on noctalia-greeter-session
    greeter-args = "";
    # Full declarative greeter.toml (overwritten each activation). See examples/greeter.toml.
    # 光标必须与桌面会话保持一致：niri config.kdl / hosts/nixos/home.nix pointerCursor /
    # dconf / GSettings 全部是 Bibata-Modern-Ice 24。
    settings = {
      cursor = {
        theme = "Bibata-Modern-Ice";
        size = 24;
        path = "${pkgs.bibata-cursors}/share/icons";
      };
    };
  };


  # Configure keymap in X11
  services.xserver.xkb = {
    layout = "cn";
    variant = "";
  };

  # Enable CUPS to print documents.
  services.printing.enable = true;

  # Enable sound with pipewire.
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # If you want to use JACK applications, uncomment this
    #jack.enable = true;

    # use the example session manager (no others are packaged yet so this is enabled by default,
    # no need to redefine it in your config for now)
    #media-session.enable = true;
  };

#   environment.pathsToLink = [
#     "/share/plasma/plasmoids"
#   ];

  # 文件管理器挂载支持（Luciole：U盘 / 移动硬盘 / 网络共享）
  services.gvfs.enable = true;    # GVFS 用户态虚拟文件系统，提供挂载 UI
  services.udisks2.enable = true; # udisks2 磁盘挂载服务（gvfs 的挂载后端）
}
