#!/bin/bash
# Noctalia 会话 Hook —— 锁屏/解锁时暂停/恢复视频壁纸（mpvpaper）
#
# 锁屏后视频壁纸继续播放会白白消耗 GPU/解码资源，解锁前也会暴露壁纸内容。
#
# 视频壁纸由官方插件 noctalia/mpvpaper 的 service 管理（它用 systemd-run
# 的 transient scope 起 mpvpaper），所以优先走插件 IPC：
#   noctalia msg plugin noctalia/mpvpaper:service all pause|resume
# IPC 不可用时（插件被禁用 / 尚未装好）退回直接给 mpvpaper 进程发信号，
# 冻结解码而不销毁进程，解锁后能立刻接着播。
#
# 用法:
#   session-hook.sh lock    # session_locked 事件
#   session-hook.sh unlock  # session_unlocked 事件

set -uo pipefail

ACTION="${1:-}"
LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/noctalia"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/hook.log"

mpvpaper_ipc() {
  command -v noctalia >/dev/null 2>&1 || return 1
  noctalia msg plugin noctalia/mpvpaper:service all "$1" >/dev/null 2>&1
}

case "$ACTION" in
  lock)
    echo "$(date) session_locked: pausing mpvpaper video wallpapers" >> "$LOG_FILE"
    mpvpaper_ipc pause || pkill -STOP -x mpvpaper >/dev/null 2>&1 || true
    ;;
  unlock)
    echo "$(date) session_unlocked: resuming mpvpaper video wallpapers" >> "$LOG_FILE"
    mpvpaper_ipc resume || pkill -CONT -x mpvpaper >/dev/null 2>&1 || true
    ;;
  *)
    echo "usage: $0 lock|unlock" >&2
    exit 1
    ;;
esac
