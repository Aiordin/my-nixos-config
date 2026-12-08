# Fastfetch — 照搬 ech678/Nyxuri，配色改走 Noctalia 取色
{ ... }:
{
  # 来源：https://github.com/ech678/Nyxuri/blob/main/plugins/fastfetch/config.jsonc
  #
  # 布局、分组标题、模块顺序、图标全部沿用上游。
  #
  # 唯一的改动是颜色来源。上游用 ANSI 命名色（magenta），靠终端 16 色
  # 跟随壁纸；但终端 16 色是 Noctalia 按 vim 语义分配的，浅色主题下
  # 槽位不保证与背景有足够对比。实测当前壁纸：
  #   magenta(#a46064) on #fbf8ff = 4.50  ← 贴线，细字看着发虚
  # 所以改成 Noctalia 模板渲染，用 m3 语义角色：
  #   浅色 primary 6.13、深色 primary 10.91
  #
  # 渲染链：
  #   ~/.config/noctalia/templates/fastfetch.jsonc  （这里部署的模板）
  #       └─ Noctalia 替换取色占位符 ─→ ~/.config/fastfetch/config.jsonc
  #
  # 内联颜色标记 {#RRGGBB} 用 colors.<role>.default.hex_stripped 拼
  # （hex 变量自带 #，直接用会变成 {##rrggbb}）。
  #
  # home-manager 的 fastfetch 模块只在 settings 非空时才生成
  # ~/.config/fastfetch/config.jsonc，所以 settings 留空让出这个路径。
  programs.fastfetch = {
    enable = true;
    settings = { };
  };

  # 路径必须与 noctalia-config.toml 里的
  #   theme.templates.user.fastfetch.input_path 保持一致。
  xdg.configFile."noctalia/templates/fastfetch.jsonc" = {
    source = ./config.jsonc.tmpl;
    force = true;
  };
}
