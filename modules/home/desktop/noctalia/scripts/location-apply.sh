#!/usr/bin/env bash
# location-apply —— 把定位结果应用给 Noctalia（天气 / 夜灯调度）
#
# 由 Noctalia 的 started hook 调用（每次 Shell 启动都跑一次），
# ip-locate.sh 定位成功后也会直接调用。
#
# 坐标来源（与 china-calendar.py 完全一致，保证日历和天气用同一个位置）：
#   1. ~/.config/noctalia/china-calendar.toml 里的 latitude / longitude（手动钉住）
#   2. ~/.local/state/noctalia/location-fixed.json（ip-locate.sh 在 Clash 启动前的定位）
# 两者都没有就不动，让 Noctalia 保持原状。
#
# 写的是 GUI 层 settings.toml 并关掉 auto_locate：
# Noctalia 自己的 IP 定位在 Clash 的 TUN 下会落到代理节点（实测仁川/东京），
# 必须关掉它，否则坐标会被反复改错。
set -uo pipefail

STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/noctalia/location-fixed.json"
MANUAL_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/noctalia/china-calendar.toml"

command -v noctalia >/dev/null 2>&1 || exit 0
noctalia msg config-get location.auto_locate >/dev/null 2>&1 || exit 0

lat=""
lon=""

# 1. 手动配置优先
if [ -f "$MANUAL_FILE" ]; then
    while IFS='=' read -r key value; do
        key=$(printf '%s' "$key" | tr -d ' \t' | tr '[:upper:]' '[:lower:]')
        value=$(printf '%s' "$value" | sed 's/#.*//; s/[ \t]//g')
        case "$key" in
            latitude) lat=$value ;;
            longitude) lon=$value ;;
        esac
    done <"$MANUAL_FILE"
fi

# 2. 开机 IP 定位
if { [ -z "$lat" ] || [ -z "$lon" ]; } && [ -f "$STATE_FILE" ]; then
    lat=$(jq -r '.latitude // empty' "$STATE_FILE" 2>/dev/null) || lat=""
    lon=$(jq -r '.longitude // empty' "$STATE_FILE" 2>/dev/null) || lon=""
fi

[ -n "$lat" ] && [ -n "$lon" ] || exit 0

# 先写坐标、最后关 auto_locate，避免中间态用错位置去抓天气
noctalia msg config-set location.latitude "$lat" >/dev/null 2>&1 || true
noctalia msg config-set location.longitude "$lon" >/dev/null 2>&1 || true
noctalia msg config-set location.address "" >/dev/null 2>&1 || true
noctalia msg config-set location.auto_locate false >/dev/null 2>&1 || true
