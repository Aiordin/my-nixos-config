# Kitty — NyxNiri Noctalia 终端配置
# 部署 kitty.conf + Noctalia 主题 + 用户自定义挂载点
{ ... }:
{
  programs.kitty = {
    enable = true;

    settings = {
      window_padding_width = 5;
      hide_window_decorations = "yes";
      # 0.9 会让浅色背景被壁纸稀释：0.9×(251,248,255) + 0.1×深色壁纸
      # ≈ #e3e1e8 的浅灰，starship/fastfetch 的深色字对比度从 6.1 降到 ~5.3。
      # 提到 0.97 保留一丝透感，同时几乎不改变取色结果。
      background_opacity = "0.97";
      # 必须用 Nerd Font 变体：系统只装了 nerd-fonts.jetbrains-mono，
      # 字体族名是 "JetBrainsMono Nerd Font"。写 "JetBrains Mono" 会匹配不到，
      # fontconfig 回落到 Noto Sans Mono CJK，那边没有 U+E0B0-E0C8
      # （powerline 分隔符）和 Nerd 图标区，starship 的色带箭头、
      # 语言图标、以及░▒▓ 渐入会全部变成豆腐块。
      font_family = "JetBrainsMono Nerd Font";
      font_size = "12.0";
      remember_window_size = "no";
      confirm_os_window_close = 0;
      cursor_trail = 1;
      cursor_shape = "block";
      shell_integration = "no-cursor";
    };

    extraConfig = ''
      # Noctalia 主题
      # 顺序很关键：后面的 include 会覆盖前面的同名设置。
      #   current-theme.conf —— home-manager 部署的静态 fallback
      #   themes/noctalia.conf —— noctalia 按壁纸渲染的动态色板
      #   （由 user 模板生成；首次渲染前不存在，kitty 只会警告，
      #     此时仍是 current-theme.conf 的颜色）
      include current-theme.conf
      include themes/noctalia.conf

      # Windows-like shortcuts
      map ctrl+c copy_or_interrupt
      map ctrl+v paste_from_clipboard
      map ctrl+backspace send_text all \x17
      map ctrl+delete send_text all \x1bd
      map ctrl+a pipe @text clipboard sh -c "wl-copy 2>/dev/null || xclip -selection clipboard"
      map ctrl+equal change_font_size all +1.0
      map ctrl+minus change_font_size all -1.0
      map ctrl+0 change_font_size all 0

      # 鼠标滚轮调字号。
      # kitty 的 mouse_map 语法是四段：button event modes action，
      # 且滚轮键名是 wheel_up / wheel_down（不是 scroll_up）。
      # 原写法 `mouse_map ctrl+scroll_up change_font_size all +1.0` 缺了
      # event/modes 两段且键名错误，启动时会报：
      #   Mouse button: ctrl+scroll_up not recognized, ignoring
      mouse_map ctrl+wheel_up press ungrabbed,grabbed change_font_size all +1.0
      mouse_map ctrl+wheel_down press ungrabbed,grabbed change_font_size all -1.0

      # 用户自定义配置挂载点
      include __custom__.conf
    '';
  };

  # Noctalia 主题文件（符号链接到 ~/.config/kitty/current-theme.conf）
  xdg.configFile = {
    "kitty/current-theme.conf" = {
      source = ./themes/current-theme.conf;
      force = true;
    };
    "kitty/__custom__.conf" = {
      source = ./__custom__.conf;
      force = false;
    };

    # Noctalia 的 kitty 取色模板（user 模板，不是内置的）。
    #
    # 为什么要自己接管内置模板：内置模板的 post_hook 是 apply.sh，
    # 里面写的是 `pkill -USR1 kitty`。但 kitty 的真实进程名是
    # `.kitty-wrapped`（Nix wrapper exec 之后的 comm），
    # `pkill -x kitty` 匹配不到 —— 和 fcitx5 完全一样的坑。
    # 结果是：切明暗时 noctalia.conf 写好了，但运行中的 kitty
    # 不重载，终端一直停在旧配色上。
    #
    # 浅色主题下尤其致命：starship/fastfetch 拿到的是浅色取色（深色字），
    # 而终端背景还是上一套的深色 → 深字压深底，就是「看不清」。
    #
    # 这里改成 user 模板并用自己的 post_hook，按真实进程名发信号。
    "noctalia/templates/kitty.conf" = {
      source = ./noctalia-theme.conf.tmpl;
      force = true;
    };
  };
}