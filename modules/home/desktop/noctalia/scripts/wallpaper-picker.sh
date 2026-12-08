#!/usr/bin/env bash
# 【已停用】壁纸入口已改回 Noctalia 官方面板（niri Mod+W 直接调
# `noctalia msg panel-toggle wallpaper`），本脚本不再部署。
#
# 壁纸选择器入口（niri 的 Mod+W 调它）
#
# waypaper 是唯一的挑图入口。它 backend = none，选完图后由 post_command 调
# matugen 模块的 wallpaper-apply.sh 完成 awww/mpvpaper 渲染 + matugen 取色。
#
# 为什么要在这里兜底 config.ini：
# waypaper 在模块顶层就读配置，backend 的默认值是「最后检测到的后端」。
# 只要 ~/.config/waypaper/config.ini 不存在，它就会选到一个真实后端
# （本机装了 awww，会被选中）并在任何 CLI 调用时去启 daemon ——
# backend = none 的语义就失效了，还可能和 awww-daemon 重复起进程。
# home-manager 的 activation 只在文件不存在时复制一次，这里再兜一层，
# 防的是「用户删了配置」或「switch 之前就按了 Mod+W」。
#
# 回退：Noctalia 的壁纸面板已经移除（wallpaper.enabled = false），
# 所以不再回退到它。waypaper 缺失时只报错，并提示怎么修。

set -uo pipefail

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waypaper"
CONFIG="$CONFIG_DIR/config.ini"
TEMPLATE="$CONFIG_DIR/config.ini.template"

if [[ ! -e "$CONFIG" && -r "$TEMPLATE" ]]; then
  mkdir -p "$CONFIG_DIR"
  cp "$TEMPLATE" "$CONFIG"
  chmod u+w "$CONFIG"
fi

if command -v waypaper >/dev/null 2>&1; then
  exec waypaper "$@"
fi

msg="找不到 waypaper 命令。请先执行 home-manager switch --flake .#kid@nixos"
echo "$msg" >&2
if command -v notify-send >/dev/null 2>&1; then
  notify-send "壁纸选择器不可用" "$msg" >/dev/null 2>&1 || true
fi
exit 1
