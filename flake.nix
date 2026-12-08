{
  description = "My nix config";

  inputs = {
    # Nixpkgs
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    # Home manager
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    # nix-flatpak — declarative Flatpak management with overrides support
    nix-flatpak.url = "github:gmodena/nix-flatpak";

    # Stylix — system-wide theming with base16 color schemes
    stylix.url = "github:danth/stylix";
    stylix.inputs.nixpkgs.follows = "nixpkgs";
 
    
    noctalia-greeter = {
      url = "github:noctalia-dev/noctalia-greeter";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Umbriel — Noctalia 官方的 Wayland 合成器（wlroots + scenefx）
    # 作为 niri 之外的可选登录会话，并提供 noctalia 的 Umbriel 取色模板。
    # 用 git+https 而不是 github:：后者靠 api.github.com 解析 HEAD，
    # 无名额时会 403；git 协议直接拉，不受这个限流影响。
    # 版本仍由 flake.lock 固定，想跟上游走 `nix flake update umbriel`。
    umbriel = {
      url = "git+https://github.com/noctalia-dev/umbriel";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Luciole — Noctalia 官方的原生 Wayland 文件管理器
    # 配色由 noctalia 生成到 ~/.config/luciole/colors.toml
    luciole = {
      url = "git+https://github.com/noctalia-dev/luciole";
      inputs.nixpkgs.follows = "nixpkgs";
    };

  };

  outputs =
    {
      nixpkgs,
      home-manager,
      ...
    }@inputs:
    let
      system = "x86_64-linux";

      # 本仓自定义的包叠加。单独放 overlays/ 下，方便逐个增删。
      #   nordic-cursors: vendored 的 Nordic 光标主题
      #   fcitx5:         候选窗高亮不跟随鼠标悬停的小补丁
      overlays = [
        (import ./overlays/nordic-cursors.nix)
        (import ./overlays/fcitx5.nix)
      ];
    in
    {
      # =========================================================================
      # 系统配置
      # 入口：'sudo nixos-rebuild switch --flake .#nixos'
      # 本机具体配置在 hosts/nixos/，复用的模块在 modules/nixos/
      # =========================================================================
      nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = { inherit inputs; };
        modules = [
          ./hosts/nixos/configuration.nix
          { nixpkgs.overlays = overlays; }
        ];
      };

      # =========================================================================
      # 用户配置（独立于系统构建，可单独 switch）
      # 入口：'home-manager switch --flake .#kid@nixos'
      # 本机具体配置在 hosts/nixos/home.nix，复用的模块在 modules/home/
      # =========================================================================
      homeConfigurations."kid@nixos" = home-manager.lib.homeManagerConfiguration {
        # home-manager 需要自己的 pkgs 实例
        # 开 allowUnfree，否则独立跑 home-manager 时装不了 Steam 等
        pkgs = import nixpkgs {
          inherit system;
          config.allowUnfree = true;
          inherit overlays;
        };
        extraSpecialArgs = { inherit inputs; };
        modules = [ ./hosts/nixos/home.nix ];
      };
    };
}
