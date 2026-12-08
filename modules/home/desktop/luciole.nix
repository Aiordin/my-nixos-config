# Luciole — Noctalia 官方的原生 Wayland 文件管理器
#
# 包来自 flake input `luciole`（nixpkgs 尚未收录）。
# 配色由 noctalia 的模板写到 ~/.config/luciole/colors.toml，Luciole 自动加载，
# 不需要 include 或重启；这里不覆盖它自己的 config.toml，交给程序保存状态。
{ inputs, pkgs, ... }:
{
  home.packages = [ inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default ];

  # 本仓唯一的文件管理器：把目录的默认打开方式固定到 Luciole，
  # 不再依赖 Nautilus 注册的 inode/directory 关联。
  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "inode/directory" = "dev.noctalia.luciole.desktop";
    };
  };

  # 保证 ~/.config/luciole 存在：noctalia 的取色模板会往这里写 colors.toml，
  # 而 Luciole 首次启动前这个目录可能还不存在。
  xdg.configFile."luciole/.keep".text = "";
}
