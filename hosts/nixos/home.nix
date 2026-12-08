# This is your home-manager configuration file
# Use this to configure your home environment (it replaces ~/.config/nixpkgs/home.nix)
{
  inputs,
  pkgs,
  ...
}:
{
  # You can import other home-manager modules here
  imports = [
    # ---- desktop：合成器 + 桌面 Shell + 终端 ----
    ../../modules/home/desktop/niri # niri 窗口管理器 + 快捷键 (binds.kdl)
    ../../modules/home/desktop/noctalia # 桌面 Shell（状态栏/锁屏/通知/启动器/壁纸管理）
    ../../modules/home/desktop/kitty # Kitty 终端 + Noctalia 主题
    ../../modules/home/desktop/umbriel.nix # Umbriel 合成器（可选会话）用户侧配置
    ../../modules/home/desktop/luciole.nix # Luciole 文件管理器（noctalia 生态）

    # ---- shell：输入法、提示符、系统信息 ----
    ../../modules/home/shell/fcitx5 # 输入法（fcitx5 + 候选窗主题/缩放）
    ../../modules/home/shell/starship.nix
    ../../modules/home/shell/fastfetch # Fastfetch 系统信息面板

    # ---- apps：编辑器和开发工具 ----
    ../../modules/home/apps/neovim
    ../../modules/home/apps/vscode.nix
    ../../modules/home/apps/godot.nix # Godot 4 C#（.NET）编辑器 + dotnet SDK
    ../../modules/home/apps/ai/codewhale.nix

    # ---- tools：CLI 工具链 ----
    ../../modules/home/tools/programs.nix
    ../../modules/home/tools/devbox.nix

    # 已被 Noctalia 接管，保留文件但不启用：
    #   waybar / eww / swayidle —— 状态栏、小组件、空闲管理现在都由
    #   modules/home/desktop/noctalia 提供，同时启用会出现双状态栏/双锁屏。
    #   matugen / waypaper —— 壁纸管理与取色已切回 Noctalia 官方，
    #   启用会导致两套系统同时写 kitty/niri 配色、抢壁纸入口。
  ];

  #锁屏设置
  #   xdg.configFile."kscreenlockerrc".text = ''
  #     [Daemon]
  #     Autolock=true
  #     LockOnResume=true
  #     LockGrace=5
  #   '';

  nixpkgs = {
    # You can add overlays here
    overlays = [
      # If you want to use overlays exported from other flakes:
      # neovim-nightly-overlay.overlays.default

      # Or define it inline, for example:
      # (final: prev: {
      #   hi = final.hello.overrideAttrs (oldAttrs: {
      #     patches = [ ./change-hello-to-hi.patch ];
      #   });
      # })

    ];
  };

  # TODO: Set your username
  home = {
    username = "kid";
    homeDirectory = "/home/kid";

    # 光标主题：Bibata-Modern-Ice（nixpkgs 的 bibata-cursors 包，自动链接到
    # ~/.icons 与 ~/.local/share/icons，并生成 default/index.theme）
    # 与 niri config.kdl、greeter.toml、dconf.settings 保持一致
    # pointerCursor 会自动设置 XCURSOR_THEME/XCURSOR_SIZE 环境变量
    pointerCursor = {
      enable = true;
      name = "Bibata-Modern-Ice";
      package = pkgs.bibata-cursors;
      size = 24;
    };
  };

  # GTK 应用光标统一：写入 dconf 数据库（GTK 应用通过 GSettings 读取 cursor-theme）
  # 与 niri config.kdl、pointerCursor、greeter.toml 保持一致 —— Bibata-Modern-Ice 24
  dconf = {
    enable = true;
    settings."org/gnome/desktop/interface" = {
      cursor-theme = "Bibata-Modern-Ice";
      cursor-size = 24;
    };
  };

  # Enable home-manager and git
  programs.home-manager.enable = true;
  programs.git = {
    enable = true;
    settings = {
      user = {
        name = "Aiordin";
        email = "69877954+Aiordin@users.noreply.github.com";
      };
    };
  };

  # https://nixos.wiki/wiki/FAQ/When_do_I_update_stateVersion
  home.stateVersion = "26.05";
}
