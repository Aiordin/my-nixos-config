{ ... }:
{
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    syntaxHighlighting.enable = true;
    autosuggestion.enable = true;

    # Clash Verge (mihomo) 代理管理（initContent 替代已弃用的 initExtra）：
    # - proxy on / proxy off 手动切换
    # - 启动时自动探测 7897 端口，仅在 mihomo 运行时启用，
    #   避免 clash 未启动时终端网络因 connection refused 全部失败
    initContent = ''
      # 手动切换代理
      proxy() {
        case "$1" in
          on)
            export http_proxy="http://127.0.0.1:7897"
            export https_proxy="http://127.0.0.1:7897"
            export all_proxy="socks5://127.0.0.1:7897"
            export no_proxy="localhost,127.0.0.1,::1"
            echo "proxy on: 127.0.0.1:7897"
            ;;
          off)
            unset http_proxy https_proxy all_proxy no_proxy \
                  HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY
            echo "proxy off"
            ;;
          *)
            if [[ -n "$http_proxy" ]]; then
              echo "proxy on: $http_proxy"
            else
              echo "proxy off"
            fi
            ;;
        esac
      }

      # 启动时自动探测：mihomo 监听 7897 才启用代理
      if ss -tln 2>/dev/null | grep -q ':7897 '; then
        proxy on >/dev/null
      fi
    '';
  };


  # ============================================================
  # Starship
  # ============================================================
  # 照搬 ech678/Nyxuri（见 starship.toml.tmpl 头部注释）。
  #
  # 它的设计是「结构用命名色 + palette 段提供真色」，所以这里走
  # Noctalia 的 user 模板：
  #
  #   ~/.config/noctalia/templates/starship.toml  （这里部署的模板）
  #       └─ Noctalia 替换 palette 段占位符 ─→ ~/.config/starship.toml
  #
  # 结构部分不参与渲染（只有 palette 段的 hex 是占位符），所以形状稳定，
  # 只有颜色跟着壁纸变。
  programs.starship = {
    enable = true;
    enableBashIntegration = true;
    enableZshIntegration = true;

    # 配置由 Noctalia 写，留空避免 home-manager 占用这个路径。
    # home-manager 的 starship 模块只在 settings 非空时才生成
    # ~/.config/starship.toml。
    settings = { };
  };

  # 模板本体（只读 store 链接），Noctalia 读它、渲染到 ~/.config/starship.toml。
  # 路径必须与 noctalia-config.toml 里的
  #   theme.templates.user.starship.input_path 保持一致。
  xdg.configFile."noctalia/templates/starship.toml" = {
    source = ./starship.toml.tmpl;
    force = true;
  };
}
