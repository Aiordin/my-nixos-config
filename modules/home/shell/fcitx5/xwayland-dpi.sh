#!/bin/sh
# ============================================================
# 让 fcitx5 的 X11 候选窗按屏幕缩放绘制
# ============================================================
# 背景：
#   fcitx5 的 classicui 在 XWayland 下会忽略 PerScreenDPI，只用
#   RESOURCE_MANAGER 里的 Xft.dpi（读不到就退回按 root 尺寸推算的 DPI）。
#   xwayland-satellite 只做 XSettings manager，不写 RESOURCE_MANAGER，
#   于是 Xft.dpi 缺失 → fcitx5 按 96 DPI（scale 1.0）绘制候选窗。
#   而 X 根窗口是物理分辨率（2560x1440），被合成器按 scale 缩小显示，
#   结果候选窗比 Wayland 原生的明显小一圈。
#
# 做法：
#   等 XWayland 可连接后，把 Xft.dpi = 96 × niri 输出缩放 写进 X 资源库，
#   再让 fcitx5 重启一次（它在启动时读 Xft.dpi）。
#
# 只在 Xft.dpi 尚未设置时动手，重复运行无副作用。
# ============================================================

set -eu

# 等 XWayland socket 出现（satellite 按需启动，最多等 60 秒）
i=0
while [ "$i" -lt 60 ]; do
    if xrdb -query >/dev/null 2>&1; then
        break
    fi
    i=$((i + 1))
    sleep 1
done

if ! xrdb -query >/dev/null 2>&1; then
    echo "xwayland-dpi: XWayland 未就绪，跳过" >&2
    exit 0
fi

# 已经有 Xft.dpi 就不动（可能是用户自己设的，或上一次已经设过）
if xrdb -query 2>/dev/null | grep -q '^Xft\.dpi:'; then
    exit 0
fi

# 取主输出的缩放；拿不到就按 1.0 处理
scale=$(niri msg --json outputs 2>/dev/null \
    | grep -o '"scale":[0-9.]*' | head -1 | cut -d: -f2 || true)
[ -n "${scale:-}" ] || scale=1
dpi=$(awk "BEGIN { printf \"%d\", 96 * $scale }")

printf 'Xft.dpi:\t%s\n' "$dpi" | xrdb -nocpp -merge -

# fcitx5 在启动时读 Xft.dpi，改完要重启才会生效。
# 用 D-Bus 的 Restart 而不是杀进程，systemd 与 D-Bus 名字都能平滑接管。
sleep 0.3
dbus-send --session --type=method_call --dest=org.fcitx.Fcitx5 \
    /controller org.fcitx.Fcitx.Controller1.Restart >/dev/null 2>&1 || true

echo "xwayland-dpi: Xft.dpi 设为 $dpi（scale $scale）"
