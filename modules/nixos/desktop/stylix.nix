{ inputs, ... }:
{
  imports = [ inputs.stylix.nixosModules.stylix ];

  # ============================================================
  # Stylix — Catppuccin Mocha 系统级统一主题
  # 字体由 modules/nixos/desktop/fonts.nix 统一管理
  # ============================================================
  #
  # 关于构建时的这条警告：
  #   "You are using different Stylix and NixOS versions"
  # stylix 在 stylix/release.nix 里把自身支持的 NixOS release 写死为
  # "26.11"，而本仓跟的 nixpkgs 是 nixos-unstable（当前 27.05）。
  # 这是 unstable 上使用 stylix 的常见情况，不是配置错误。
  #
  # 这里**不**设 stylix.enableReleaseChecks = false —— 保留警告作为
  # 真实的版本漂移提示。若哪天 stylix 真因版本差异出问题，看这条警告即可。
  #
  # 想要跟着 stable 走（警告自然消失）：把 flake.nix 的 nixpkgs 从
  # nixos-unstable 换成 nixos-26.11。
  stylix = {
    enable = true;
    autoEnable = true;

    targets = {
      gtk.enable = true;
      qt.enable = true;
    };

    # 壁纸由 linux-wallpaperengine 管理
    image = null;

    # Catppuccin Mocha 基础配色
    base16Scheme = {
      base00 = "1e1e2e"; base01 = "181825"; base02 = "313244";
      base03 = "45475a"; base04 = "585b70"; base05 = "cdd6f4";
      base06 = "f5e0dc"; base07 = "b4befe"; base08 = "f38ba8";
      base09 = "fab387"; base0A = "f9e2af"; base0B = "a6e3a1";
      base0C = "94e2d5"; base0D = "89b4fa"; base0E = "cba6f7";
      base0F = "f2cdcd";
    };

    polarity = "dark";
  };
}
