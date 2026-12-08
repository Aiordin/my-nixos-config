#!/usr/bin/env python3
"""china-calendar —— 生成供 Noctalia 日历读取的 ICS 文件。

把「日程」换成四类信息：
  * 节日倒计时（元旦 / 春节 / 清明 / 劳动节 / 端午 / 中秋 / 国庆）
  * 二十四节气（当天单独一条事件）
  * 月亮状态（月相名称 + 月龄）
  * 日出 / 日落时间

Noctalia 内置日历面板只认 ICS 日程，所以这里把它拼成一个每天都在的
日历文件，由 systemd 定时器每天重算一次（日出日落和倒计时都是逐日变化的）。

农历节日（春节、端午、中秋）不自己维护农历表，直接调 lunar-info
（ICU 的 chinese 历法）拿农历月日，避免手工抄表抄错。

天文算法（太阳黄经、NOAA 日出日落、月球黄经）精度在分钟级，
用于「节气落在哪一天」「日出日落几点」足够；月相档位误差远小于 1 天。
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import math
import os
import subprocess
import sys

# 中国标准时间：固定 UTC+8，无夏令时。农历与节气都按北京时间分界。
TZ_OFFSET_HOURS = 8.0

# 观测点：默认北京。优先级：
#   1. ~/.config/noctalia/china-calendar.toml 里的 latitude / longitude（手动覆盖）
#   2. ~/.local/state/noctalia/location-fixed.json（ip-locate.sh 在 Clash 启动前的
#      IP 定位结果，与 Noctalia 天气用同一个位置）
#   3. 北京
DEFAULT_LATITUDE = 39.9042
DEFAULT_LONGITUDE = 116.4074

# 开机定位结果（ip-locate.sh 写入，Noctalia 天气也读它）
FIXED_LOCATION = "~/.local/state/noctalia/location-fixed.json"

# 二十四节气：太阳视黄经 → 名称
SOLAR_TERMS = {
    315.0: "立春",
    330.0: "雨水",
    345.0: "惊蛰",
    0.0: "春分",
    15.0: "清明",
    30.0: "谷雨",
    45.0: "立夏",
    60.0: "小满",
    75.0: "芒种",
    90.0: "夏至",
    105.0: "小暑",
    120.0: "大暑",
    135.0: "立秋",
    150.0: "处暑",
    165.0: "白露",
    180.0: "秋分",
    195.0: "寒露",
    210.0: "霜降",
    225.0: "立冬",
    240.0: "小雪",
    255.0: "大雪",
    270.0: "冬至",
    285.0: "小寒",
    300.0: "大寒",
}

# 公历固定日期的节日
SOLAR_FESTIVALS = {
    (1, 1): "元旦",
    (5, 1): "劳动节",
    (10, 1): "国庆节",
}

# 农历节日：(月, 日) → 名称；闰月不算节日
LUNAR_FESTIVALS = {
    (1, 1): "春节",
    (5, 5): "端午节",
    (8, 15): "中秋节",
}

MOON_PHASES = [
    (22.5, "新月"),
    (67.5, "蛾眉月"),
    (112.5, "上弦月"),
    (157.5, "盈凸月"),
    (202.5, "满月"),
    (247.5, "亏凸月"),
    (292.5, "下弦月"),
    (337.5, "残月"),
    (360.0, "新月"),
]

SYNODIC_MONTH = 29.530588861


# --------------------------------------------------------------------------
# 天文计算
# --------------------------------------------------------------------------
def _rad(deg: float) -> float:
    return deg * math.pi / 180.0


def julian_day(d: dt.date, hour: float = 12.0) -> float:
    """公历日期（+ 小时，UTC）→ 儒略日。"""
    y, m = d.year, d.month
    if m <= 2:
        y -= 1
        m += 12
    a = y // 100
    b = 2 - a + a // 4
    day = d.day + hour / 24.0
    return (
        math.floor(365.25 * (y + 4716))
        + math.floor(30.6001 * (m + 1))
        + day
        + b
        - 1524.5
    )


def jd_to_utc(jd: float) -> dt.datetime:
    return dt.datetime(2000, 1, 1, 12, tzinfo=dt.timezone.utc) + dt.timedelta(
        days=jd - 2451545.0
    )


def sun_longitude(jd: float) -> float:
    """太阳视黄经（度），Meeus 低精度公式，误差约 0.01°。"""
    n = jd - 2451545.0
    mean_lon = (280.460 + 0.9856474 * n) % 360.0
    mean_anom = (357.528 + 0.9856003 * n) % 360.0
    return (
        mean_lon
        + 1.915 * math.sin(_rad(mean_anom))
        + 0.020 * math.sin(_rad(2 * mean_anom))
    ) % 360.0


def _angle_diff(a: float, b: float) -> float:
    """a - b 归一到 (-180, 180]。"""
    d = (a - b) % 360.0
    return d - 360.0 if d > 180.0 else d


def find_solar_term_jd(target_deg: float, jd_guess: float) -> float:
    """求太阳视黄经等于 target_deg 的儒略日（牛顿迭代）。"""
    jd = jd_guess
    for _ in range(50):
        diff = _angle_diff(target_deg, sun_longitude(jd))
        if abs(diff) < 1e-7:
            break
        jd += diff / 0.9856474
    return jd


def moon_longitude(jd: float) -> float:
    """月球视黄经（度），Meeus 主要项，误差约 0.05°。"""
    n = jd - 2451545.0
    mean_lon = 218.316 + 13.176396 * n
    mean_anom = 134.963 + 13.064993 * n
    mean_elong = 297.850 + 12.190749 * n
    mean_arg = 93.272 + 13.229350 * n
    sun_anom = 357.528 + 0.9856003 * n
    return (
        mean_lon
        + 6.289 * math.sin(_rad(mean_anom))
        + 1.274 * math.sin(_rad(2 * mean_elong - mean_anom))
        + 0.658 * math.sin(_rad(2 * mean_elong))
        + 0.214 * math.sin(_rad(2 * mean_anom))
        - 0.186 * math.sin(_rad(sun_anom))
        - 0.114 * math.sin(_rad(2 * mean_arg))
    ) % 360.0


def moon_phase(d: dt.date) -> tuple[str, float]:
    """当天正午的月相名称与月龄（天）。"""
    jd = julian_day(d, hour=4.0)  # 北京时间正午 = UTC 04:00
    elong = (moon_longitude(jd) - sun_longitude(jd)) % 360.0
    age = elong / 360.0 * SYNODIC_MONTH
    for upper, name in MOON_PHASES:
        if elong < upper:
            return name, age
    return "新月", age


def sun_rise_set(d: dt.date, lat: float, lon: float) -> tuple[str, str] | None:
    """NOAA 日出日落（Wikipedia sunrise equation），返回本地 HH:MM 或 None（极昼/极夜）。"""
    jd_noon = julian_day(d, hour=12.0)
    n = jd_noon - 2451545.0
    mean_solar_noon = n - lon / 360.0
    solar_mean_anom = (357.5291 + 0.98560028 * mean_solar_noon) % 360.0
    center = (
        1.9148 * math.sin(_rad(solar_mean_anom))
        + 0.0200 * math.sin(_rad(2 * solar_mean_anom))
        + 0.0003 * math.sin(_rad(3 * solar_mean_anom))
    )
    ecliptic_lon = (solar_mean_anom + center + 180.0 + 102.9372) % 360.0
    transit = (
        2451545.0
        + mean_solar_noon
        + 0.0053 * math.sin(_rad(solar_mean_anom))
        - 0.0069 * math.sin(_rad(2 * ecliptic_lon))
    )
    decl = math.asin(math.sin(_rad(ecliptic_lon)) * math.sin(_rad(23.4397)))
    try:
        cos_omega = (
            math.sin(_rad(-0.833)) - math.sin(_rad(lat)) * math.sin(decl)
        ) / (math.cos(_rad(lat)) * math.cos(decl))
    except ZeroDivisionError:
        return None
    if cos_omega >= 1.0 or cos_omega <= -1.0:
        return None
    omega = math.degrees(math.acos(cos_omega))

    def local_hm(jd: float) -> str:
        utc = jd_to_utc(jd) + dt.timedelta(hours=TZ_OFFSET_HOURS)
        return f"{utc.hour:02d}:{utc.minute:02d}"

    return local_hm(transit - omega / 360.0), local_hm(transit + omega / 360.0)


# --------------------------------------------------------------------------
# 农历与节日
# --------------------------------------------------------------------------
def read_lunar(lunar_info: str, days: list[dt.date]) -> dict[dt.date, tuple[int, int, int]]:
    """批量取农历（月, 日, 是否闰月）。工具缺失时返回空表，脚本仍可用。"""
    if not lunar_info or not os.path.exists(lunar_info):
        return {}
    payload = "\n".join(d.isoformat() for d in days) + "\n"
    try:
        out = subprocess.run(
            [lunar_info], input=payload, capture_output=True, text=True, check=True
        ).stdout
    except (OSError, subprocess.CalledProcessError) as exc:
        print(f"china-calendar: lunar-info 调用失败: {exc}", file=sys.stderr)
        return {}

    result: dict[dt.date, tuple[int, int, int]] = {}
    for line in out.splitlines():
        parts = line.split()
        if len(parts) != 5 or parts[4] not in ("0", "1"):
            continue
        try:
            day = dt.date.fromisoformat(parts[0])
            result[day] = (int(parts[2]), int(parts[3]), int(parts[4]))
        except ValueError:
            continue
    return result


def festivals_for(days, lunar, terms) -> dict[dt.date, list[str]]:
    """每一天对应的节日名（公历节日 + 农历节日 + 清明）。

    清明是节气，日期不固定，由 terms 提供。
    """
    result: dict[dt.date, list[str]] = {}
    for d in days:
        names = []
        solar = SOLAR_FESTIVALS.get((d.month, d.day))
        if solar:
            names.append(solar)
        if terms.get(d) == "清明":
            names.append("清明节")
        lunar_md = lunar.get(d)
        if lunar_md and lunar_md[2] == 0:
            lunar_name = LUNAR_FESTIVALS.get((lunar_md[0], lunar_md[1]))
            if lunar_name:
                names.append(lunar_name)
        if names:
            result[d] = names
    return result


def solar_terms_in_range(start: dt.date, end: dt.date) -> dict[dt.date, str]:
    """范围内所有节气：{日期: 名称}。"""
    result: dict[dt.date, str] = {}
    day = start - dt.timedelta(days=2)
    prev_lon = sun_longitude(julian_day(day))
    while day <= end + dt.timedelta(days=2):
        day += dt.timedelta(days=1)
        cur_lon = sun_longitude(julian_day(day))
        # 找出这一天里跨过的所有 15° 整数倍黄经
        for target in sorted(SOLAR_TERMS):
            if _angle_diff(prev_lon, target) < 0 <= _angle_diff(cur_lon, target) or (
                _angle_diff(prev_lon, target) <= 0 < _angle_diff(cur_lon, target)
            ):
                jd = find_solar_term_jd(target, julian_day(day, hour=0.0))
                local = jd_to_utc(jd) + dt.timedelta(hours=TZ_OFFSET_HOURS)
                if start <= local.date() <= end:
                    result[local.date()] = SOLAR_TERMS[target]
        prev_lon = cur_lon
    return result


# --------------------------------------------------------------------------
# ICS 输出
# --------------------------------------------------------------------------
def fold_line(line: str) -> str:
    """RFC 5545 折行：每行不超过 75 字节，续行以一个空格开头。"""
    out: list[str] = []
    cur = ""
    cur_len = 0
    for ch in line:
        size = len(ch.encode("utf-8"))
        if cur_len + size > 75 and cur:
            out.append(cur)
            cur = " " + ch
            cur_len = 1 + size
        else:
            cur += ch
            cur_len += size
    out.append(cur)
    return "\r\n".join(out)


def escape_text(text: str) -> str:
    return (
        text.replace("\\", "\\\\")
        .replace(";", "\\;")
        .replace(",", "\\,")
        .replace("\n", "\\n")
    )


def build_ics(days, terms, festivals, lat, lon, version: str) -> str:
    stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    lines = [
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        "PRODID:-//nix-config//china-calendar//ZH",
        "CALSCALE:GREGORIAN",
        "METHOD:PUBLISH",
        f"X-WR-CALNAME:{escape_text('中国历法')}",
        f"X-WR-CALDESC:{escape_text('由 nix-config 自动生成（' + version + '）')}",
        "X-WR-TIMEZONE:Asia/Shanghai",
    ]

    today = days[0]

    def add_event(uid: str, day: dt.date, summary: str, categories: str) -> None:
        lines.extend(
            [
                "BEGIN:VEVENT",
                f"UID:{uid}@china-calendar.nix-config",
                f"DTSTAMP:{stamp}",
                f"DTSTART;VALUE=DATE:{day.strftime('%Y%m%d')}",
                f"DTEND;VALUE=DATE:{(day + dt.timedelta(days=1)).strftime('%Y%m%d')}",
                f"SUMMARY:{escape_text(summary)}",
                f"CATEGORIES:{categories}",
                "TRANSP:TRANSPARENT",
                "END:VEVENT",
            ]
        )

    # 节日 → 日期索引，用来算倒计时
    festival_days = sorted(festivals)

    for day in days:
        key = day.strftime("%Y%m%d")

        # 1. 日出日落
        times = sun_rise_set(day, lat, lon)
        if times:
            add_event(f"{key}-sun", day, f"日出 {times[0]} · 日落 {times[1]}", "日出日落")
        else:
            add_event(f"{key}-sun", day, "极昼 / 极夜", "日出日落")

        # 2. 月相 + 节日倒计时
        phase, age = moon_phase(day)
        parts = [f"{phase}（月龄 {age:.1f} 天）"]
        upcoming = [d for d in festival_days if d >= day]
        if upcoming and upcoming[0] == day:
            parts.append(f"今天：{'、'.join(festivals[day])}")
        elif upcoming:
            nxt = upcoming[0]
            delta = (nxt - day).days
            parts.append(f"距{'、'.join(festivals[nxt])} {delta} 天")
        add_event(f"{key}-moon", day, " · ".join(parts), "月相")

        # 3. 当天的节气
        term = terms.get(day)
        if term:
            add_event(f"{key}-term", day, f"节气：{term}", "节气")

        # 4. 当天的节日（清明已由上面的节气事件代表，不再重复）
        for idx, name in enumerate(festivals.get(day, [])):
            if name == "清明节" and term == "清明":
                continue
            add_event(f"{key}-fest-{idx}", day, f"节日：{name}", "节日")

    lines.append("END:VCALENDAR")
    return "\r\n".join(fold_line(line) for line in lines) + "\r\n"


# --------------------------------------------------------------------------
# 主流程
# --------------------------------------------------------------------------
def read_fixed_location() -> tuple[float, float] | None:
    """读开机定位结果（ip-locate.sh 在 Clash 启动前写的）。"""
    path = os.path.expanduser(FIXED_LOCATION)
    if not os.path.exists(path):
        return None
    try:
        with open(path, encoding="utf-8") as fh:
            data = json.load(fh)
        return float(data["latitude"]), float(data["longitude"])
    except (OSError, ValueError, KeyError, TypeError) as exc:
        print(f"china-calendar: 读取开机定位失败: {exc}", file=sys.stderr)
        return None


def read_location() -> tuple[float, float]:
    """定位优先级：手动配置 > 开机 IP 定位 > 北京。"""
    fixed = read_fixed_location()
    lat, lon = fixed if fixed else (DEFAULT_LATITUDE, DEFAULT_LONGITUDE)
    path = os.path.expanduser("~/.config/noctalia/china-calendar.toml")
    if not os.path.exists(path):
        return lat, lon
    try:
        with open(path, encoding="utf-8") as fh:
            for raw in fh:
                line = raw.split("#", 1)[0].strip()
                if "=" not in line:
                    continue
                key, _, value = line.partition("=")
                key = key.strip().lower()
                try:
                    num = float(value.strip())
                except ValueError:
                    continue
                if key == "latitude":
                    lat = num
                elif key == "longitude":
                    lon = num
    except OSError as exc:
        print(f"china-calendar: 读取位置配置失败: {exc}", file=sys.stderr)
    return lat, lon


def main() -> int:
    parser = argparse.ArgumentParser(description="生成 Noctalia 中国历法 ICS")
    parser.add_argument(
        "--output",
        default=os.path.expanduser("~/.local/share/calendars/china/china.ics"),
        help="ICS 输出路径",
    )
    parser.add_argument("--days", type=int, default=366, help="生成多少天（默认 366）")
    parser.add_argument("--lunar-info", default="", help="lunar-info 可执行文件路径")
    parser.add_argument("--latitude", type=float, default=None)
    parser.add_argument("--longitude", type=float, default=None)
    args = parser.parse_args()

    lat, lon = read_location()
    if args.latitude is not None:
        lat = args.latitude
    if args.longitude is not None:
        lon = args.longitude

    today = dt.date.today()
    days = [today + dt.timedelta(days=i) for i in range(args.days + 1)]

    lunar = read_lunar(args.lunar_info, days)
    if not lunar:
        print(
            "china-calendar: 未取到农历数据（lunar-info 缺失或失败），"
            "春节/端午/中秋不会被标出",
            file=sys.stderr,
        )
    terms = solar_terms_in_range(days[0], days[-1])
    festivals = festivals_for(days, lunar, terms)

    version = dt.datetime.now().strftime("%Y-%m-%d %H:%M")
    ics = build_ics(days, terms, festivals, lat, lon, version)

    out = os.path.expanduser(args.output)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    tmp = out + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="") as fh:
        fh.write(ics)
    os.replace(tmp, out)

    print(
        f"china-calendar: 写入 {out}（{len(days)} 天，"
        f"{len(terms)} 个节气，{len(festivals)} 个节日，位置 {lat:.4f},{lon:.4f}）"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
