# Nordic-cursors 光标主题
#
# 光标的实际源文件在仓库 assets/nordic-cursors/ 内，随仓库一起分发 —— 
# 不依赖网络、不依赖 GitHub，构建可离线复现。
#
# 用法（flake.nix）：
#   overlays = [ (import ./overlays/nordic-cursors.nix) ];
#   # 之后 pkgs.nordic-cursors 可用，例如 home.pointerCursor.package
#
# home-manager 侧当前的指针主题是 Bibata-Modern-Ice（见 hosts/nixos/home.nix），
# 这个 overlay 保留是因为 assets/nordic-cursors/ 仍在仓库里；如果确认不再
# 需要 Nordic 光标，可以连同 assets/nordic-cursors/ 一起删掉。
final: _prev: {
  nordic-cursors = final.stdenvNoCC.mkDerivation {
    pname = "nordic-cursors";
    version = "0.1.0";
    src = ../assets/nordic-cursors;

    # assets 里是完整的图标主题树（cursors/ + index.theme），
    # 直接铺到 share/icons/<主题名>/ 即可被 XCURSOR_THEME 找到。
    installPhase = ''
      mkdir -p $out/share/icons/Nordic-cursors
      cp -r $src/. $out/share/icons/Nordic-cursors/
    '';

    meta.description = "Nordic cursor theme (vendored in assets/)";
  };
}
