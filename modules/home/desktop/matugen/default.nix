# matugen — 从壁纸生成配色（取代 Noctalia 的取色系统）
#
# 背景：Noctalia 自带的壁纸管理（渲染 + Material You 取色 + 模板分发）已整体移除，
# 壁纸改由 waypaper 挑选、awww/mpvpaper 渲染，配色改由这里生成。
#
# 数据流：
#   wallpaper-apply.sh <图片>
#     ├─ awww img        静态壁纸渲染
#     ├─ mpvpaper        视频壁纸渲染
#     └─ matugen image   → 生成下列文件（全部沿用 Noctalia 原来的文件名，
#                          所以 kitty.conf / niri config.kdl / umbriel /
#                          luciole 的 include 都不用改）
#          ~/.config/kitty/themes/noctalia.conf
#          ~/.config/niri/noctalia.kdl
#          ~/.config/noctalia/palettes/matugen.json   ← Noctalia 自身 UI 配色
#          ~/.config/umbriel/noctalia.toml
#          ~/.config/luciole/colors.toml
{ lib, pkgs, ... }:
let
  # 模板：matugen 的 mustache 语法（{{colors.primary.default.hex}} /
  # {{base16.base00.default.hex}}）。终端 16 色走 base16，其余走 M3 角色。
  tpl = {
    kitty = ./templates/kitty.conf;
    niri = ./templates/niri.kdl;
    noctalia = ./templates/noctalia-palette.json;
    umbriel = ./templates/umbriel-colors.toml;
    luciole = ./templates/luciole-colors.toml;
  };

  # matugen 的 input_path 必须是 nix store 绝对路径，所以配置文件在构建期生成，
  # 不能放成静态文件。
  matugenConfig = pkgs.writeText "matugen-config.toml" ''
    [config]
    # 不设 custom_keywords；模板只用 colors.* / base16.* 内置变量

    [templates.kitty]
    input_path = "${tpl.kitty}"
    output_path = "~/.config/kitty/themes/noctalia.conf"

    [templates.niri]
    input_path = "${tpl.niri}"
    output_path = "~/.config/niri/noctalia.kdl"

    [templates.noctalia]
    input_path = "${tpl.noctalia}"
    output_path = "~/.config/noctalia/palettes/matugen.json"

    [templates.umbriel]
    input_path = "${tpl.umbriel}"
    output_path = "~/.config/umbriel/noctalia.toml"

    [templates.luciole]
    input_path = "${tpl.luciole}"
    output_path = "~/.config/luciole/colors.toml"
  '';
in
{
  home.packages = with pkgs; [
    matugen
    # 静态壁纸渲染（swww 的活跃 fork）
    awww
    # 视频壁纸渲染
    mpvpaper
    # 视频取首帧给 matugen 取色
    ffmpeg
    # realpath / seq 等
    coreutils
  ];

  # 脚本按 ~/.config/matugen/scripts/ 部署：waypaper 的 post_command 要调
  # wallpaper-apply.sh，路径需要在配置里写死，所以位置固定。
  xdg.configFile = {
    "matugen/config.toml".source = matugenConfig;

    "matugen/scripts/wallpaper-apply.sh" = {
      source = ./scripts/wallpaper-apply.sh;
      executable = true;
    };

    "matugen/scripts/wallpaper-cycle.sh" = {
      source = ./scripts/wallpaper-cycle.sh;
      executable = true;
    };
  };

  # matugen 的输出目录必须存在，否则写文件失败。
  home.activation.matugenDirs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p \
      "$HOME/.config/kitty/themes" \
      "$HOME/.config/niri" \
      "$HOME/.config/noctalia/palettes" \
      "$HOME/.config/umbriel" \
      "$HOME/.config/luciole"
  '';
}
