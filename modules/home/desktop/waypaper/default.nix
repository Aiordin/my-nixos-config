# waypaper — GUI 壁纸选择器（GTK4）
#
# 定位：取代 Noctalia 自带壁纸面板作为日常挑图入口。waypaper 只做浏览/挑选，
# 实际应用壁纸仍走 `noctalia msg wallpaper-set`，所以 Material You 取色、
# 壁纸 hook（kitty/niri/luciole/umbriel 配色）完全不受影响。
# 详见 ./config.ini 顶部注释。
#
# 为什么 config.ini 用「模板 + 首次复制」而不是 xdg.configFile 直接部署：
# waypaper 每次换图都会回写 config.ini（保存当前壁纸/显示器）。
# home-manager 部署的是指向 /nix/store 的只读链接，写入必然失败。
# 这里只在文件不存在时复制一份可写副本，之后尊重用户改动。
{ lib, pkgs, ... }:
let
  # 声明式初始配置，同时作为“期望值”的单一来源
  configTemplate = ./config.ini;
in
{
  home.packages = with pkgs; [
    # nixpkgs 里是 2.8；包内已 wrap 好 GTK4 / platformdirs 等运行时依赖
    waypaper
  ];

  # 模板本身也部署一份到 config 目录，方便对照和手动恢复：
  #   cp ~/.config/waypaper/config.ini.template ~/.config/waypaper/config.ini
  xdg.configFile."waypaper/config.ini.template".source = configTemplate;

  home.activation.waypaperConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -e "$HOME/.config/waypaper/config.ini" ]; then
      run mkdir -p "$HOME/.config/waypaper"
      run cp ${configTemplate} "$HOME/.config/waypaper/config.ini"
      run chmod u+w "$HOME/.config/waypaper/config.ini"
    fi
  '';

  # waypaper 的 state（当前壁纸、后端、显示器）落在 XDG state，可写。
  # 什么都不用声明，列出路径只是方便排查：
  #   ~/.local/state/waypaper/state.ini
}
