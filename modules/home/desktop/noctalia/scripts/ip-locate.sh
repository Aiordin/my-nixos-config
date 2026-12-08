#!/usr/bin/env bash
# ip-locate —— 在 Clash / TUN 起来之前做一次 IP 定位
#
# 背景：Noctalia 的定位（天气、日夜调度）走 https://api.noctalia.dev/geolocate，
# 靠出口 IP 判断城市。Clash 的 TUN 一旦接管流量，出口就是代理节点：
# 实测缓存里存的是 37.4585, 126.7015（Incheon, South Korea），
# 天气和夜灯调度全都跟着漂。
#
# 所以：登录时（Clash 通常还没起）先定位一次，结果写到
#   ~/.local/state/noctalia/location-fixed.json
# 再让 Noctalia 用这组固定坐标（location.auto_locate = false），
# 它就不会自己在代理下重新 IP 定位。
# 日历的日出日落（china-calendar.py）也读同一个文件，两边共用一个位置。
#
# 用法：
#   ip-locate.sh           正常执行；检测到代理就复用已有结果
#   ip-locate.sh --force   无视代理检测，强制重新定位
set -uo pipefail

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/noctalia"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/noctalia"
LOCATION_FILE="$STATE_DIR/location-fixed.json"
NOCTALIA_CACHE="$CACHE_DIR/location.json"
WEATHER_CACHE="$CACHE_DIR/weather.json"

# 定位源，按顺序尝试。第一个与 Noctalia 原生实现一致；但它在中国大陆直连
# 可能不可达 —— 而“未开代理”正是本脚本要跑的时机，所以备两个公共源。
# ip-api 实测响应最快，放在前面；ipapi.co 偶发超时，放最后。（公共源只取
# 城市级坐标，不用于其他用途。）
LOCATE_SOURCES="
noctalia|https://api.noctalia.dev/geolocate
ipapi2|http://ip-api.com/json/?lang=zh-CN
ipapi|https://ipapi.co/json/
"

force=0
for arg in "$@"; do
    case "$arg" in
        --force) force=1 ;;
        -h | --help)
            sed -n '2,20p' "$0"
            exit 0
            ;;
    esac
done

log() { printf 'ip-locate: %s\n' "$*" >&2; }

# 手动钉住优先：china-calendar.toml 里手工写了坐标就不必再去猜 IP。
MANUAL_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/noctalia/china-calendar.toml"
if [ -f "$MANUAL_FILE" ] && grep -qE '^[[:space:]]*(latitude|longitude)[[:space:]]*=' "$MANUAL_FILE"; then
    log "$MANUAL_FILE 已手动指定坐标，跳过 IP 定位"
    exit 0
fi

# 代理是否已经在接管流量。TUN 设备、mihomo 进程、代理环境变量任一命中即可。
proxy_active() {
    if ip -o link show 2>/dev/null |
        grep -qE '^[0-9]+: (Mihomo|mihomo|tun[0-9]+|utun[0-9]+|clash[^:]*):'; then
        return 0
    fi
    if pgrep -x verge-mihomo >/dev/null 2>&1 || pgrep -x mihomo >/dev/null 2>&1; then
        return 0
    fi
    local env_proxy="${http_proxy:-}${https_proxy:-}${all_proxy:-}${HTTP_PROXY:-}${HTTPS_PROXY:-}${ALL_PROXY:-}"
    [ -n "$env_proxy" ]
}

# 把定位结果应用给正在运行的 Noctalia（写进 GUI 层 settings.toml，
# 那层优先级最高，能压过仓库里的 noctalia-config.toml）。
apply_to_noctalia() {
    command -v noctalia >/dev/null 2>&1 || return 0
    # 没有运行实例时 msg 会失败，静默跳过
    noctalia msg config-get location.auto_locate >/dev/null 2>&1 || return 0

    local lat=$1 lon=$2
    # 先把坐标写好，最后才关自动定位，避免中间态用 0,0 去抓天气
    noctalia msg config-set location.latitude "$lat" >/dev/null 2>&1 || true
    noctalia msg config-set location.longitude "$lon" >/dev/null 2>&1 || true
    noctalia msg config-set location.address "" >/dev/null 2>&1 || true
    noctalia msg config-set location.auto_locate false >/dev/null 2>&1 || true
}

reuse_saved() {
    [ -f "$LOCATION_FILE" ] || return 1
    local lat lon name
    lat=$(jq -r '.latitude // empty' "$LOCATION_FILE" 2>/dev/null) || return 1
    lon=$(jq -r '.longitude // empty' "$LOCATION_FILE" 2>/dev/null) || return 1
    name=$(jq -r '.name // "未知位置"' "$LOCATION_FILE" 2>/dev/null) || name="未知位置"
    [ -n "$lat" ] && [ -n "$lon" ] || return 1
    log "复用已保存的定位：$name ($lat, $lon)"
    apply_to_noctalia "$lat" "$lon"
    return 0
}

if [ "$force" -eq 0 ] && proxy_active; then
    if reuse_saved; then
        exit 0
    fi
    # 代理下拿到的必然是对端节点（实测 Tokyo / Incheon）。宁可不写，
    # 也不要污染坐标与天气缓存：等下次没开代理登录，或手动 --force。
    log "检测到代理且尚无已保存的定位，本次不写入（关掉 Clash 后跑 --force）"
    exit 0
fi

# 把不同源的 JSON 统一成 "lat\tlon\tname"，解析失败返回非 0。
# 注意：实测 api.noctalia.dev 的 city 字段可能为 null（只给 country），
# 所以名称需要逐级兜底，否则会出现坐标有值、名字却是“未知位置”。
parse_location() {
    local json=$1 kind=$2
    case "$kind" in
        noctalia)
            # {"lat":35.68,"lng":139.68,"city":"Tokyo","country":"Japan"}
            printf '%s' "$json" | jq -er '
                select((.lat | type) == "number" and (.lng | type) == "number")
                | [ (.lat | tostring), (.lng | tostring),
                    (if (.city // "") != "" and (.country // "") != "" then "\(.city), \(.country)"
                     elif (.city // "") != "" then .city
                     elif (.country // "") != "" then .country
                     else "未知位置" end) ]
                | @tsv'
            ;;
        ipapi)
            # ipapi.co：latitude / longitude / city / country_name
            printf '%s' "$json" | jq -er '
                select((.latitude | type) == "number" and (.longitude | type) == "number")
                | [ (.latitude | tostring), (.longitude | tostring),
                    (if (.city // "") != "" and (.country_name // "") != "" then "\(.city), \(.country_name)"
                     elif (.city // "") != "" then .city
                     elif (.country_name // "") != "" then .country_name
                     else "未知位置" end) ]
                | @tsv'
            ;;
        ipapi2)
            # ip-api.com：status / lat / lon / city / country
            printf '%s' "$json" | jq -er '
                select(.status == "success" and (.lat | type) == "number" and (.lon | type) == "number")
                | [ (.lat | tostring), (.lon | tostring),
                    (if (.city // "") != "" and (.country // "") != "" then "\(.city), \(.country)"
                     elif (.city // "") != "" then .city
                     elif (.country // "") != "" then .country
                     else "未知位置" end) ]
                | @tsv'
            ;;
        *) return 1 ;;
    esac
}

result=""
for spec in $LOCATE_SOURCES; do
    kind=${spec%%|*}
    url=${spec#*|}
    body=$(curl -fsS --noproxy '*' --max-time 5 "$url" 2>/dev/null) || {
        log "定位源 $kind 请求失败，试下一个"
        continue
    }
    if result=$(parse_location "$body" "$kind" 2>/dev/null) && [ -n "$result" ]; then
        log "定位源：$kind"
        break
    fi
    result=""
done

if [ -z "$result" ]; then
    log "所有定位源都不可用，保留原值"
    exit 1
fi

lat=$(printf '%s' "$result" | cut -f1)
lon=$(printf '%s' "$result" | cut -f2)
name=$(printf '%s' "$result" | cut -f3)

if [ -z "$lat" ] || [ -z "$lon" ]; then
    log "定位结果缺坐标，保留原值"
    exit 1
fi

mkdir -p "$STATE_DIR" "$CACHE_DIR"

# 记录变更前的坐标，用来判断天气缓存要不要丢掉
old_lat=""
old_lon=""
if [ -f "$LOCATION_FILE" ]; then
    old_lat=$(jq -r '.latitude // empty' "$LOCATION_FILE" 2>/dev/null) || old_lat=""
    old_lon=$(jq -r '.longitude // empty' "$LOCATION_FILE" 2>/dev/null) || old_lon=""
fi

tmp="$LOCATION_FILE.tmp"
if ! jq -n \
    --argjson lat "$lat" \
    --argjson lon "$lon" \
    --arg name "$name" \
    '{ address: "", auto_locate: false, latitude: $lat, longitude: $lon,
       name: $name, source_label: "自动（开机定位）" }' >"$tmp"; then
    log "写入 $LOCATION_FILE 失败"
    rm -f "$tmp"
    exit 1
fi
mv "$tmp" "$LOCATION_FILE"

# 同步一份 Noctalia 自己的缓存：hook 应用配置之前它也能读到正确位置。
# auto_locate 保持 true 与缓存语义一致；真正的锁死靠上面的 config-set。
tmp="$NOCTALIA_CACHE.tmp"
if jq -n \
    --argjson lat "$lat" \
    --argjson lon "$lon" \
    --arg name "$name" \
    '{ address: "", auto_locate: true, latitude: $lat, longitude: $lon,
       name: $name, source_label: "自动" }' >"$tmp"; then
    mv "$tmp" "$NOCTALIA_CACHE"
else
    rm -f "$tmp"
fi

# 位置变了就把天气缓存丢掉，逼 Noctalia 按新坐标重抓（纯缓存，可安全删除）
if [ -f "$WEATHER_CACHE" ] && { [ "$old_lat" != "$lat" ] || [ "$old_lon" != "$lon" ]; }; then
    rm -f "$WEATHER_CACHE"
    log "位置已变化，丢弃旧天气缓存"
fi

# started hook 之外的兜底：Noctalia 若已在运行，立刻生效
apply_to_noctalia "$lat" "$lon"

log "定位完成：$name ($lat, $lon)"
