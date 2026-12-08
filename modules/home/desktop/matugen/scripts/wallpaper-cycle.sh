#!/usr/bin/env bash
# =============================================================================
# 按目录顺序切换 / 随机切换壁纸
# =============================================================================
#
# 用法：
#   wallpaper-cycle.sh next      # 下一张（按自然序，到末尾回到开头）
#   wallpaper-cycle.sh prev      # 上一张
#   wallpaper-cycle.sh random    # 随机一张（不与当前重复）
#
# 取代 Noctalia 的 `wallpaper-next` / `wallpaper-random`：
# 那两个命令依赖 Noctalia 自己的壁纸管理（目录扫描 + 当前壁纸状态），
# 移除后改由这里直接扫 ~/Wallpapers，再交给 wallpaper-apply.sh 应用并取色。

set -uo pipefail

ACTION="${1:-next}"
ROOT="${WALLPAPER_DIR:-$HOME/Wallpapers}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/wallpaper"
CURRENT_FILE="$STATE_DIR/current"
APPLY="${WALLPAPER_APPLY:-$HOME/.config/matugen/scripts/wallpaper-apply.sh}"

[[ -d "$ROOT" ]] || { echo "壁纸目录不存在: $ROOT" >&2; exit 1; }

# 静态图 + 视频一起参与（视频交给 wallpaper-apply.sh 走 mpvpaper）
mapfile -t FILES < <(
  find "$ROOT" -type f \
    \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \
       -o -iname '*.avif' -o -iname '*.jxl' -o -iname '*.bmp' \
       -o -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' -o -iname '*.mov' \) \
    -printf '%f\t%p\n' 2>/dev/null | sort -f | cut -f2-
)

[[ ${#FILES[@]} -gt 0 ]] || { echo "没有可用壁纸: $ROOT" >&2; exit 1; }

CUR=""
[[ -r "$CURRENT_FILE" ]] && CUR="$(head -n1 "$CURRENT_FILE")"

pick=""
case "$ACTION" in
  random)
    # 多于一张时避开当前那张，避免「随机后看起来没反应」
    if [[ ${#FILES[@]} -gt 1 && -n "$CUR" ]]; then
      for _ in 1 2 3 4 5; do
        cand="${FILES[$((RANDOM % ${#FILES[@]}))]}"
        [[ "$cand" != "$CUR" ]] && { pick="$cand"; break; }
      done
    fi
    [[ -n "$pick" ]] || pick="${FILES[$((RANDOM % ${#FILES[@]}))]}"
    ;;
  next|prev)
    idx=-1
    for i in "${!FILES[@]}"; do
      [[ "${FILES[$i]}" == "$CUR" ]] && { idx=$i; break; }
    done
    if [[ $idx -lt 0 ]]; then
      # 当前壁纸不在列表里（被删了 / 首次运行）：从第一张开始
      pick="${FILES[0]}"
    elif [[ "$ACTION" == next ]]; then
      pick="${FILES[$(((idx + 1) % ${#FILES[@]}))]}"
    else
      pick="${FILES[$(((idx - 1 + ${#FILES[@]}) % ${#FILES[@]}))]}"
    fi
    ;;
  *)
    echo "用法: wallpaper-cycle.sh next|prev|random" >&2
    exit 1
    ;;
esac

exec "$APPLY" "$pick"
