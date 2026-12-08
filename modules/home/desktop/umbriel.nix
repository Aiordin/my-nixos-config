# Umbriel — Noctalia 官方 Wayland 合成器（wlroots + scenefx）
#
# 定位：与 niri 并存的「可选会话」。系统侧由
#   modules/nixos/desktop/desktop.nix 的 programs.umbriel 注册登录会话并提供包，
# 这里只负责用户侧的行为配置（TOML）与键位。
#
# 主题：noctalia 的 user 模板（noctalia-config.toml 里的 umbriel_colors）
# 会把 Material You 配色写到 ~/.config/umbriel/noctalia.toml。
# 两边分工：
#   config.toml   → 声明式（本文件，只读 store 链接）
#   noctalia.toml → noctalia 运行时生成（取色，可写）
# 因为 config.toml 只读，内置 umbriel 模板的 apply.sh 无法往里追加 include，
# 所以那边改用 user 模板（无 post_hook），include 直接写在本文件里。
{ ... }:
{
  xdg.configFile."umbriel/config.toml" = {
    force = true;
    text = ''
      # Umbriel 用户配置 — 由 home-manager 声明（只读）
      # 完整参考：https://docs.noctalia.dev/umbriel/

      # noctalia 生成的取色结果（同目录，运行时写入）
      [include.optional]
      files = ["/home/kid/.config/umbriel/noctalia.toml"]

      [general]
      # 登录后拉起 noctalia shell（状态栏 / 锁屏 / 通知 / 启动器）
      autostart = ["noctalia"]

      # ----------------------------------------------------------------------
      # 输入：与 niri 的 input__custom__.kdl 保持一致
      # ----------------------------------------------------------------------
      [input.keyboard]
      layout = "cn"
      numlock_toggle = false

      [input.touchpad]
      tap = true
      natural_scroll = true

      # ----------------------------------------------------------------------
      # 输出：内置屏 BOE NE156QHM-NY1
      # EDID 把 2560x1440@60 标为 preferred，niri 已显式钉住 165Hz，
      # 这里同样钉住；不写 scale 交给自动（面板 340x190mm → 1.5）。
      # ----------------------------------------------------------------------
      [output.eDP-1]
      mode = "2560x1440@165.001"

      # ----------------------------------------------------------------------
      # 键位：沿用 niri 的操作习惯（Mod = Super）
      # ----------------------------------------------------------------------
      [keybinds]
      # 会话与应用
      "Mod+Return" = "spawn kitty"
      "Mod+T" = "spawn kitty"
      "Mod+E" = "spawn luciole"
      "Mod+D" = "spawn noctalia msg panel-toggle launcher"
      "Mod+Q" = { action = "window-close", repeat = false }
      "Mod+L" = "spawn noctalia msg session lock"
      "Mod+Shift+E" = "session-quit"

      # 焦点
      "Mod+Left" = "window-focus-left"
      "Mod+Down" = "window-focus-down"
      "Mod+Up" = "window-focus-up"
      "Mod+Right" = "window-focus-right"
      "Mod+H" = "window-focus-left"
      "Mod+J" = "window-focus-down"
      "Mod+K" = "window-focus-up"
      # 注意：Mod+L 留给锁屏（与 niri 一致），焦点右移用方向键

      # 移动窗口
      "Mod+Shift+Left" = "column-move-left"
      "Mod+Shift+Down" = "window-move-down"
      "Mod+Shift+Up" = "window-move-up"
      "Mod+Shift+Right" = "column-move-right"

      # 窗口状态
      "Mod+Shift+T" = { action = "window-toggle-floating", repeat = false }
      "Mod+M" = { action = "window-toggle-maximize-to-edges", repeat = false }

      # 工作区
      "Mod+1" = "workspace-switch 1"
      "Mod+2" = "workspace-switch 2"
      "Mod+3" = "workspace-switch 3"
      "Mod+4" = "workspace-switch 4"
      "Mod+5" = "workspace-switch 5"
      "Mod+6" = "workspace-switch 6"
      "Mod+7" = "workspace-switch 7"
      "Mod+8" = "workspace-switch 8"
      "Mod+9" = "workspace-switch 9"
      "Mod+Shift+1" = "window-move-to-workspace 1"
      "Mod+Shift+2" = "window-move-to-workspace 2"
      "Mod+Shift+3" = "window-move-to-workspace 3"
      "Mod+Shift+4" = "window-move-to-workspace 4"
      "Mod+Shift+5" = "window-move-to-workspace 5"
      "Mod+Shift+6" = "window-move-to-workspace 6"
      "Mod+Shift+7" = "window-move-to-workspace 7"
      "Mod+Shift+8" = "window-move-to-workspace 8"
      "Mod+Shift+9" = "window-move-to-workspace 9"

      # 音量 / 亮度 / 媒体键：经 noctalia 处理，OSD 才会显示
      "XF86AudioRaiseVolume" = { action = "spawn noctalia msg volume-up", allow_when_locked = true }
      "XF86AudioLowerVolume" = { action = "spawn noctalia msg volume-down", allow_when_locked = true }
      "XF86AudioMute" = { action = "spawn noctalia msg volume-mute", allow_when_locked = true, repeat = false }
      "XF86AudioPlay" = { action = "spawn noctalia msg media toggle", allow_when_locked = true, repeat = false }
      "XF86AudioNext" = { action = "spawn noctalia msg media next", allow_when_locked = true }
      "XF86AudioPrev" = { action = "spawn noctalia msg media previous", allow_when_locked = true }
      "XF86MonBrightnessUp" = { action = "spawn noctalia msg brightness-up", allow_when_locked = true }
      "XF86MonBrightnessDown" = { action = "spawn noctalia msg brightness-down", allow_when_locked = true }
    '';
  };
}
