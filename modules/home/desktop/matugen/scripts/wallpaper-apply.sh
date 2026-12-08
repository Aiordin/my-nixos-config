#!/usr/bin/env bash
# =============================================================================
# 统一壁纸应用 + 取色入口
# =============================================================================
#
# 用法：
#   wallpaper-apply.sh <壁纸文件> [显示器]
#
# 调用方：
#   * waypaper 的 post_command（GUI 挑图后）
#   * wallhaven-wallpaper（拉图后）
#   * wallpaper-next.sh / wallpaper-random.sh（键盘快捷键）
#
# 分工（取代原来的 Noctalia 壁纸管理）：
#   静态图 → awww 渲染
#   视频   → mpvpaper 渲染（视频取色用首帧）
#   配色   → matugen 从当前壁纸生成，输出到各应用的配置文件
#
# Noctalia 不再参与壁纸渲染或取色，只负责 shell 本身（状态栏/锁屏/通知），
# 它的主题色板是从 matugen 生成的 ~/.config/noctalia/palettes/matugen.json 读的。

set -uo pipefail

if [[ $# -lt 1 ]]; then
  echo "用法: wallpaper-apply.sh <壁纸文件> [显示器]" >&2
  exit 1
fi

WP="$(realpath -m -- "$1")"
MON="${2:-All}"

if [[ ! -f "$WP" ]]; then
  echo "wallpaper-apply: 文件不存在: $WP" >&2
  exit 1
fi

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/wallpaper"
LOG="$STATE_DIR/apply.log"
mkdir -p "$STATE_DIR"

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" >>"$LOG"; }

is_video() { [[ "${WP,,}" =~ \.(mp4|webm|mkv|mov|m4v)$ ]]; }

# 取色模式：跟随 Noctalia 当前的明暗模式；读不到就按 dark
theme_mode() {
  local m=""
  m="$(noctalia msg config-get theme.mode 2>/dev/null | tr -d "'\" " || true)"
  case "$m" in
    light) echo light ;;
    *) echo dark ;;
  esac
}

# ── 渲染 ────────────────────────────────────────────────────────────────────
if is_video; then
  log "视频壁纸: $WP (显示器 $MON)"
  # 静态层退场，避免和 mpvpaper 叠在一起
  awww clear -n wallpaper >/dev/null 2>&1 || true
  pkill -x mpvpaper >/dev/null 2>&1 || true
  sleep 0.2
  mpvpaper --auto-pause \
    -o "loop-file=inf panscan=1.0 no-audio hwdec=auto" \
    "$MON" "$WP" >/dev/null 2>&1 &
  # matugen 不能直接读视频，抽一帧取色
  FRAME="$STATE_DIR/frame.jpg"
  if ! ffmpeg -y -ss 1 -i "$WP" -vframes 1 "$FRAME" >/dev/null 2>&1; then
    ffmpeg -y -i "$WP" -vframes 1 "$FRAME" >/dev/null 2>&1 || FRAME=""
  fi
else
  log "静态壁纸: $WP (显示器 $MON)"
  # 视频层退场
  pkill -x mpvpaper >/dev/null 2>&1 || true

  if ! awww query >/dev/null 2>&1; then
    log "awww-daemon 未运行，启动"
    awww-daemon >/dev/null 2>&1 &
    for _ in $(seq 1 30); do
      awww query >/dev/null 2>&1 && break
      sleep 0.1
    done
  fi

  if ! awww img "$WP" --transition-type fade --transition-duration 0.8 >/dev/null 2>&1; then
    log "ERROR awww img 失败，尝试无过渡重试"
    awww img "$WP" >/dev/null 2>&1 || log "ERROR awww img 二次失败"
  fi
  FRAME="$WP"
fi

# ── 取色 ────────────────────────────────────────────────────────────────────
if [[ -n "${FRAME:-}" && -f "$FRAME" ]]; then
  MODE="$(theme_mode)"
  if matugen image "$FRAME" -m "$MODE" --prefer saturation -q >/dev/null 2>&1; then
    log "matugen 完成 ($MODE)"
  else
    log "ERROR matugen 失败"
  fi
else
  log "WARN 没有可用于取色的图像，跳过 matugen"
fi

# ── 记录 + 通知 ─────────────────────────────────────────────────────────────
printf '%s\n' "$WP" >"$STATE_DIR/current"

# 让 Noctalia 重读 matugen 生成的色板（它自己的 UI 配色）
noctalia msg config-reload >/dev/null 2>&1 || true

# niri 的 noctalia.kdl 是 include 的，需要重载配置才生效
if command -v niri >/dev/null 2>&1 && [[ -n "${NIRI_SOCKET:-}" ]]; then
  niri msg action reload-config >/dev/null 2>&1 || true
fi

exit 0
