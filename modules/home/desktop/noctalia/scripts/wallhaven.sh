#!/usr/bin/env bash
# 【已停用】在线壁纸已改用官方 noctalia/wallhaven 插件
# （`noctalia msg panel-toggle noctalia/wallhaven:browser`），
# 本脚本不再部署。保留原因：旧的自建拉图流程备查。
# =============================================================================
# wallhaven 壁纸拉取 —— 从 wallhaven.cc 下载壁纸并设为 Noctalia 当前壁纸
# =============================================================================
#
# 背景：Noctalia 只能从本地目录读壁纸（不支持远程源），
# 所以这里做一层桥接：调 wallhaven API 搜索 → 下载到本地 → 用
# `noctalia msg wallpaper-set` 应用 → 清理旧文件。
#
# 用法：
#   wallhaven-wallpaper                  # 拉 1 张随机壁纸并应用
#   wallhaven-wallpaper --count 5        # 一次拉 5 张，应用其中随机一张
#   wallhaven-wallpaper --no-apply       # 只下载不切换（适合预先囤图）
#   wallhaven-wallpaper --list           # 只打印搜索结果，不下载
#
# 可调参数（环境变量或命令行均可，命令行优先）：
#   --categories  100=general 010=anime 001=people 任意组合，默认 111
#   --purity      100=SFW 110=含sketchy 111=全部（后两者需 API key）
#   --ratios      16x9 / 16x10 / 21x9 等，默认 16x9
#   --atleast     最小分辨率，默认 2560x1440（本机内置屏 2560x1440）
#   --sorting     random / date_added / toplist / relevance，默认 random
#   --count       本次下载张数，默认 1
#   --keep        本地最多保留多少张，超出删最旧的，默认 20；0=不清理
#
# API key（可选）：purity 含 sketchy/nsfw，或想提高速率限制时使用。
# 放在 ~/.config/noctalia/wallhaven-api-key（一行，只有 key 本身）。
# 该文件不在仓库里，也不会被 home-manager 覆盖。
# =============================================================================

set -uo pipefail

# ---- 默认值 ----------------------------------------------------------------
CATEGORIES="${WALLHAVEN_CATEGORIES:-111}"
PURITY="${WALLHAVEN_PURITY:-100}"
RATIOS="${WALLHAVEN_RATIOS:-16x9}"
ATLEAST="${WALLHAVEN_ATLEAST:-2560x1440}"
SORTING="${WALLHAVEN_SORTING:-random}"
COUNT="${WALLHAVEN_COUNT:-1}"
KEEP="${WALLHAVEN_KEEP:-20}"

DEST="${WALLHAVEN_DIR:-$HOME/Wallpapers/wallhaven}"
API_KEY_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/noctalia/wallhaven-api-key"
LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/noctalia"
LOG_FILE="$LOG_DIR/wallhaven.log"

APPLY=1
LIST_ONLY=0

log() {
  mkdir -p "$LOG_DIR"
  printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG_FILE" >&2
}

die() {
  log "ERROR: $*"
  exit 1
}

# ---- 参数解析 --------------------------------------------------------------
while [[ $# -gt 0 ]]; do
  case "$1" in
    --categories) CATEGORIES="$2"; shift 2 ;;
    --purity)     PURITY="$2";     shift 2 ;;
    --ratios)     RATIOS="$2";     shift 2 ;;
    --atleast)    ATLEAST="$2";    shift 2 ;;
    --sorting)    SORTING="$2";    shift 2 ;;
    --count)      COUNT="$2";      shift 2 ;;
    --keep)       KEEP="$2";       shift 2 ;;
    --no-apply)   APPLY=0;         shift ;;
    --list)       LIST_ONLY=1; APPLY=0; shift ;;
    -h|--help)    sed -n '3,32p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "未知参数: $1（--help 查看用法）" ;;
  esac
done

# ---- 依赖检查 --------------------------------------------------------------
for cmd in curl jq; do
  command -v "$cmd" >/dev/null 2>&1 || die "缺少依赖: $cmd"
done

# ---- 读 API key（可选）-----------------------------------------------------
API_KEY="${WALLHAVEN_API_KEY:-}"
if [[ -z "$API_KEY" && -f "$API_KEY_FILE" ]]; then
  # 去掉空行与首尾空白，避免把换行带进 URL
  API_KEY="$(tr -d '\r\n[:space:]' < "$API_KEY_FILE")"
fi

# ---- 构造查询 --------------------------------------------------------------
# seed 让同一轮多张图来自同一个随机序列，便于复现
SEED="$(od -An -N4 -tu4 /dev/urandom | tr -d ' ')"
URL="https://wallhaven.cc/api/v1/search?sorting=${SORTING}&categories=${CATEGORIES}&purity=${PURITY}&ratios=${RATIOS}&atleast=${ATLEAST}&seed=${SEED}"
[[ -n "$API_KEY" ]] && URL="${URL}&apikey=${API_KEY}"

log "查询 wallhaven: sorting=$SORTING categories=$CATEGORIES purity=$PURITY ratios=$RATIOS atleast=$ATLEAST"

RESP="$(curl -fsSL --max-time 30 "$URL")" || die "wallhaven API 请求失败（检查网络或代理）"

if [[ "$(jq -r '.error // empty' <<<"$RESP")" != "" ]]; then
  die "wallhaven API 返回错误: $(jq -r '.error' <<<"$RESP")"
fi

TOTAL="$(jq -r '.meta.total // 0' <<<"$RESP")"
[[ "$TOTAL" -gt 0 ]] || die "没有匹配的壁纸，试试放宽 --purity / --ratios / --atleast"
log "匹配 $TOTAL 张，本次取 $COUNT 张"

# 只列不下载
if [[ "$LIST_ONLY" -eq 1 ]]; then
  jq -r '.data[] | "\(.id)\t\(.resolution)\t\(.path)"' <<<"$RESP"
  exit 0
fi

# ---- 下载 ------------------------------------------------------------------
mkdir -p "$DEST"

mapfile -t PATHS < <(jq -r ".data[0:${COUNT}][] | .path" <<<"$RESP")
mapfile -t IDS   < <(jq -r ".data[0:${COUNT}][] | .id"   <<<"$RESP")

[[ ${#PATHS[@]} -gt 0 ]] || die "搜索结果为空，无法下载"

DOWNLOADED=()
for i in "${!PATHS[@]}"; do
  url="${PATHS[$i]}"
  id="${IDS[$i]}"
  ext="${url##*.}"
  out="$DEST/${id}.${ext}"

  # 已存在就跳过下载（同一 seed 重跑时不重复拉）
  if [[ -s "$out" ]]; then
    log "已存在，跳过: $(basename "$out")"
    DOWNLOADED+=("$out")
    continue
  fi

  # 先下到临时文件再原子改名，避免中断留下半个文件被当成有效壁纸
  tmp="$out.part"
  if curl -fsSL --max-time 120 -o "$tmp" "$url"; then
    if [[ -s "$tmp" ]]; then
      mv -f "$tmp" "$out"
      log "已下载: $(basename "$out") ($(du -h "$out" | cut -f1))"
      DOWNLOADED+=("$out")
    else
      rm -f "$tmp"
      log "WARN: 下载结果为空，跳过 $url"
    fi
  else
    rm -f "$tmp"
    log "WARN: 下载失败 $url"
  fi
done

[[ ${#DOWNLOADED[@]} -gt 0 ]] || die "所有下载都失败了，未应用任何壁纸"

# ---- 清理：只保留最近 $KEEP 张 ---------------------------------------------
if [[ "$KEEP" -gt 0 ]]; then
  mapfile -t ALL < <(find "$DEST" -maxdepth 1 -type f \
    \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) \
    -printf '%T@\t%p\n' | sort -rn | cut -f2-)
  if [[ ${#ALL[@]} -gt $KEEP ]]; then
    for f in "${ALL[@]:$KEEP}"; do
      rm -f -- "$f"
      log "已清理旧壁纸: $(basename "$f")"
    done
  fi
fi

# ---- 应用 ------------------------------------------------------------------
if [[ "$APPLY" -eq 0 ]]; then
  log "已下载 ${#DOWNLOADED[@]} 张（--no-apply，未切换）"
  exit 0
fi

# 应用与取色全部交给 wallpaper-apply.sh（awww 渲染 + matugen 取色）。
# 它自己会处理视频/静态分发，并停掉旧的 mpvpaper，不再需要单独清层。
APPLY_SH="${XDG_CONFIG_HOME:-$HOME/.config}/matugen/scripts/wallpaper-apply.sh"
[[ -x "$APPLY_SH" ]] || die "找不到 $APPLY_SH（matugen 模块没部署？）"

# 多张时随机挑一张应用，避免每次都固定第一张
pick="${DOWNLOADED[$((RANDOM % ${#DOWNLOADED[@]}))]}"
if "$APPLY_SH" "$pick"; then
  log "已应用壁纸: $(basename "$pick")"
else
  die "wallpaper-apply.sh 失败，详见 ~/.local/state/wallpaper/apply.log"
fi
