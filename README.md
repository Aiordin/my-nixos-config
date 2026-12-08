# nix-config

基于 Nix Flake 的 NixOS + Home Manager 配置，声明式管理整个系统环境。

## 结构

```
nix-config/
├── flake.nix                  # Flake 入口：inputs + 输出两个入口
├── flake.lock                 # 版本锁定（包版本由它决定，见「更新配置」）
│
├── hosts/                     # 本机实际配置（换机器改这里）
│   └── nixos/
│       ├── configuration.nix  # NixOS 系统入口，按分类 import 下面各模块
│       ├── hardware-configuration.nix  # nixos-generate-config 生成
│       └── home.nix           # Home Manager 入口
│
├── modules/                   # 可复用模块
│   ├── nixos/                 # 系统级（root / 全局）
│   │   ├── core/              # 引导、网络、防火墙、SSH、系统包
│   │   ├── hardware/          # 驱动与固件、KVM 虚拟化
│   │   ├── desktop/           # 合成器、greeter、Stylix、字体、locale
│   │   └── services/          # docker / flatpak / waydroid / samba / clash
│   └── home/                  # 用户级（每个用户）
│       ├── desktop/           # niri、noctalia、kitty、umbriel、luciole
│       ├── shell/             # fcitx5、starship、fastfetch
│       ├── apps/              # neovim、vscode、godot、ai
│       └── tools/             # 终端工具链、devbox
│
├── overlays/                  # nixpkgs 包叠加
│   └── nordic-cursors.nix     # 仓库内 vendored 的光标主题
│
├── assets/                    # 随仓库分发的静态资源（光标文件等）
├── docs/                      # 笔记
└── .gitignore
```

### 为什么分 hosts/ 和 modules/

- **`hosts/`** 里的东西是「这台机器特有的」：硬件 UUID、主机名、用户、
  启用哪些服务。换一台机器就复制一份新的 `hosts/<name>/`。
- **`modules/`** 里是可复用的逻辑，不包含具体机器信息。
  `hosts/nixos/configuration.nix` 只是一个 import 清单。

### 模块归属速查

| 想改什么 | 去哪里 |
| --- | --- |
| 开机引导、内核参数 | `modules/nixos/core/boot.nix` |
| 显卡/NVIDIA/蓝牙/电源档位 | `modules/nixos/hardware/hardware.nix` |
| 窗口管理器、登录界面、主题、字体 | `modules/nixos/desktop/` |
| 系统服务（docker、虚拟机、共享） | `modules/nixos/services/` |
| 状态栏、壁纸、取色规则 | `modules/home/desktop/noctalia/` |
| niri 快捷键 | `modules/home/desktop/niri/binds.kdl` |
| 输入法/候选窗样式 | `modules/home/shell/fcitx5/` |
| 安装的终端工具 | `modules/home/tools/programs.nix` |


## 快速开始

```bash
# 克隆仓库
git clone https://github.com/Aiordin/nix-config.git
cd nix-config

# 应用系统配置
sudo nixos-rebuild switch --flake .#nixos

# 应用用户配置（首次）
home-manager switch --flake .#kid@nixos
```

## 主要特性

### Noctalia — 桌面 Shell

状态栏、锁屏、通知、启动器、空闲管理都由 [Noctalia](https://github.com/noctalia-dev/noctalia) 统一提供，替代了 waybar / swaylock / swayidle / mako。

- **配置**：`modules/home/desktop/noctalia/noctalia-config.toml`
- **取色**：Noctalia 官方从壁纸取色（`theme.source = "wallpaper"`，m3-tonal-spot），内置模板分发到 kitty / niri / qt / luciole / btop；壁纸管理见下节
- **硬件适配**：内置屏钉 2560x1440@165Hz、桌面组件按 1.5 倍缩放居中、主电池低电量阈值、仅用内置背光（`enable_ddcutil = false`）
- **Hooks**：明暗模式、锁屏/解锁、电源模式切换有对应脚本（`modules/home/desktop/noctalia/scripts/`）
- **定位**：天气与夜灯调度不跟着代理走。Clash 的 TUN 会让 IP 定位落到节点所在地（实测仁川/东京），所以 `ip-locate.sh` 在登录时（Clash 启动前）定位一次，存到 `~/.local/state/noctalia/location-fixed.json`，`location-apply.sh` 再写进 GUI 层并关掉 `auto_locate`；检测到代理时只复用旧值。日历的日出日落读同一个文件
- **中国历法日历**：`china-calendar` 每天生成一份本地 ICS（节气 / 月相 / 日出日落 / 节日倒计时），交给 Noctalia 日历面板读取

### 壁纸管理 — Noctalia 官方（面板 + mpvpaper/wallhaven 插件）

壁纸的渲染、挑选、视频壁纸与取色都由 Noctalia 自己负责，配置在
`modules/home/desktop/noctalia/`。不再依赖 waypaper / awww / matugen。

- **静态壁纸**：`Mod+W` 打开官方壁纸面板；目录 `~/Wallpapers`，fill mode 为 crop，
  面板里可以收藏、排序、按显示器分别设置
- **视频/动态壁纸**：官方 `noctalia/mpvpaper` 插件，视频目录 `~/Wallpapers/video`，
  支持多显示器与目录幻灯片；`Mod+Shift+W` 打开视频壁纸面板
- **在线壁纸**：官方 `noctalia/wallhaven` 插件，`Mod+Shift+Alt+W` 打开浏览器，
  下载的图保存到 Noctalia 壁纸目录
- **取色**：官方从当前壁纸提取 Material You 色板（`m3-tonal-spot`），
  经内置模板分发到 kitty / niri / qt / luciole / btop；starship 与 fcitx5 的
  nyxmellow 皮肤走 user 模板。btop 的主题由官方模板写到
  `~/.config/btop/themes/noctalia.theme`，并在切色后自动重载终端里的 btop。

  **Starship / Fastfetch** 都照搬 [ech678/Nyxuri](https://github.com/ech678/Nyxuri)，
  结构、布局、图标与上游一致，但**颜色来源换成了 m3 语义角色**：

  - starship 用 `palette` 机制：结构只写命名色（`magenta`/`red`/`cyan`），
    真色在文件末尾的 `[palettes.noctalia]` 段。模板：
    `modules/home/shell/starship.toml.tmpl`
  - fastfetch 走 Noctalia 模板渲染，`display.color` 与 logo 色号都用
    m3 角色：`modules/home/shell/fastfetch/config.jsonc.tmpl`
  - 为什么不直接照搬上游的终端 16 色槽位：那些槽位是 Noctalia 按 vim
    语义分配的，浅色主题下不保证对比度。实测同一张壁纸：

    ```
    槽位（上游写法）        浅色            m3 角色        浅色
    cyan    #8f6a6c       4.49 FAIL        tertiary      6.16 AA
    magenta #a46064       4.50 AA          primary       6.13 AA
    ```

    深色下 m3 角色全部 10.8–10.9:1（AAA）。
  - 终端不支持文字描边（text-shadow / stroke 是图形文本渲染的能力），
    所以可读性只能靠取色和字重解决；starship 的两个边框符号
    `╭╴` `╰─` 已加粗，避免细笔画在浅色下发虚。

  **关键：kitty 用 user 模板接管重载**

  切换明暗时配色文件会重写，但运行中的终端必须重载才生效。Noctalia
  内置的 kitty 模板用 `pkill -USR1 kitty`，而 kitty 在 Nix 下的真实
  进程名是 `.kitty-wrapped`，**匹配不到**（和 fcitx5 同一个坑）。
  后果：切到浅色后 `noctalia.conf` 已是 `#fbf8ff`，终端却仍显示上一套
  的深色背景，而 starship/fastfetch 已拿到深色字 → 深字压深底。

  修法：kitty 改用 user 模板（`modules/home/desktop/kitty/noctalia-theme.conf.tmpl`），
  `post_hook` 按真实进程名发信号，并从 `builtin_ids` 里移除 kitty 避免
  两边抢同一个输出路径。

  `background_opacity` 也从 `0.9` 提到 `0.97`：0.9 时浅色背景会被壁纸
  稀释成 `#e3e1e8` 的浅灰，对比度从 6.1 降到 ~5.3。
- **Codewhale**：它的 `theme` 只接受固定值（`light`/`dark` 加几个命名主题），
  没有 auto。`theme-sync.sh` 在明暗切换时回写 `~/.codewhale/settings.toml`，
  改完需重开 codewhale 才生效
- **Hook**：锁屏/解锁与电源模式切换时通过插件 IPC（`noctalia msg plugin
  noctalia/mpvpaper:service all pause|resume`）暂停/恢复视频壁纸；
  取色不走 hook，由 shell 直接读当前壁纸

壁纸快捷键（niri）：

| 快捷键 | 作用 |
| --- | --- |
| `Mod+W` | 打开 Noctalia 壁纸面板 |
| `Mod+Shift+W` | 打开视频壁纸面板（mpvpaper 插件） |
| `Mod+Ctrl+W` | 下一张（按目录顺序） |
| `Mod+Alt+W` | 随机一张（避开当前） |
| `Mod+Shift+Alt+W` | 打开 wallhaven 在线壁纸浏览器 |

壁纸目录：

- 静态与视频都在 `~/Wallpapers`，视频放 `~/Wallpapers/video`
  （`home-manager switch` 时自动创建）
- wallhaven 插件默认下载到同一个壁纸目录，可在插件设置里改

运行时依赖由 noctalia 模块安装：`mpvpaper`、`mpv`、`ffmpeg`、`socat`。

> waypaper + matugen 的旧方案已完全移除（原 `modules/home/desktop/waypaper/`、
> `modules/home/desktop/matugen/`），避免与 Noctalia 抢壁纸入口、
> 重复写 kitty/niri 配色。如需回退，从 git 历史取回对应提交即可。

### 壁纸定时轮换（可选）

默认关闭。开启后由 systemd 定时器调用 `noctalia msg wallpaper-random`，
目录、当前壁纸状态与取色都由官方壁纸管理负责：

```nix
noctaliaWallpaper.rotation.enable = true;
noctaliaWallpaper.rotation.interval = "2h";   # 默认 30min
```

故障排查：

```bash
noctalia msg wallpaper-get        # 当前壁纸
noctalia msg plugins list | grep mpvpaper   # 视频壁纸插件状态
cat ~/.local/state/noctalia/hook.log       # wallpaper_changed 等 Hook 日志
pgrep -a mpvpaper                          # 视频壁纸进程
```


### niri + Umbriel — 两套 Wayland 会话

niri 是默认会话；[Umbriel](https://github.com/noctalia-dev/umbriel)（Noctalia 官方合成器，wlroots + scenefx）作为可选会话一并注册到 greeter，登录时可切换。两者共用同一套 home-manager 配置与 Noctalia 取色。

- Umbriel 配置：`modules/home/desktop/umbriel.nix`（键位对齐 niri，自动拉起 noctalia）
- 系统侧注册：`modules/nixos/desktop/desktop.nix` 的 `programs.umbriel`

X11 / XWayland：

- X11 应用由 niri 自动拉起的 `xwayland-satellite` 承载（`modules/home/tools/programs.nix`）
- niri 不再设置 `ELECTRON_OZONE_PLATFORM_HINT`，让 Electron 自行探测 Wayland，
  旧版应用回退 XWayland（与 [ech678/Nyxuri](https://github.com/ech678/Nyxuri) 的做法一致）
- `rules.kdl` 里有 Wine/Proton 系统托盘占位窗口的规避规则，避免 XWayland 下
  `explorer.exe` 在屏幕中央留下黑条

### Luciole — 文件管理器

[Luciole](https://github.com/noctalia-dev/luciole) 是 Noctalia 生态的原生 Wayland 文件管理器，也是本配置唯一的文件管理器：Nautilus 已从包列表与 niri 规则中移除，`inode/directory` 默认关联到 `dev.noctalia.luciole.desktop`。配色由 Noctalia 写入 `~/.config/luciole/colors.toml` 并即时生效。niri 里 `Mod+E` 启动它，其他应用里「打开文件夹」也会走 Luciole。

### Devbox + direnv — 项目级隔离开发环境

每个项目可以拥有独立的开发环境，进入目录时自动激活，离开时自动卸载。

```bash
cd my-project
devbox init                  # 初始化
devbox add go@latest nodejs  # 添加依赖
devbox generate direnv        # 生成 .envrc
direnv allow                  # 信任配置
# 之后每次 cd 进入该目录即自动激活环境
```

详情见 `modules/home/tools/devbox.nix`。

### Neovim — LazyVim 发行版

基于 [LazyVim](https://github.com/LazyVim/LazyVim) 的 Neovim 配置。插件通过 Nix 管理，无需网络即可构建；自定义配置放在 `lua/` 目录下。

- **主题**：Catppuccin / TokyoNight（LazyVim 内置多主题切换）
- **LSP**：自动补全、跳转、悬浮文档、诊断面板
- **格式化**：保存时自动格式化（conform.nvim）
- **Git**：行内变更标记 + 交互式面板
- **搜索**：Telescope + fzf-native
- **快捷键**：Space 作为 leader，which-key 菜单提示

自定义配置目录：`modules/home/apps/neovim/lua/`

## 更新配置

### 配置改动 vs 包版本 —— 两者是分开的

这是最容易混淆的地方：

| 你改了 | 需要跑什么 | 包版本会变吗 |
| --- | --- | --- |
| `.nix` / `.toml` / `.kdl` 等配置 | `home-manager switch` / `nixos-rebuild switch` | **不会** |
| `flake.nix` 的 input url | `nix flake lock` | **不会**（除非换了 rev/分支） |
| 想让包升级 | **`nix flake update`** | **会** |

`flake.nix` 里的 `url = "github:nixos/nixpkgs/nixos-unstable"` 只说明“从哪拿”，
真正钉死版本的是 `flake.lock` 里记录的 rev。只要不跑 `nix flake update`，
**nixpkgs 就一直停在 lock 里那个 commit** —— 所以 `git pull` 固然不会升级包，
反复 `switch` 也不会。

这也解释了为什么“上游已经发了新版本，本地还是旧的”：不是配置没写对，
而是 lock 没动。

### 常规流程

```bash
cd nix-config
git pull

# 只改配置时
home-manager switch --flake .#kid@nixos
sudo nixos-rebuild switch --flake .#nixos
```

### 升级包版本

```bash
# 1. 更新全部 input（或指定某个：nix flake update nixpkgs）
nix flake update

# 2. 看看到底升了什么
git diff flake.lock

# 3. 先构建不切换，确认能过再 switch
sudo nixos-rebuild build --flake .#nixos
home-manager build --flake .#kid@nixos

# 4. 应用
sudo nixos-rebuild switch --flake .#nixos
home-manager switch --flake .#kid@nixos
```

注意：本仓用了两个不在 nixpkgs 里的包 —— `umbriel`（合成器）与 `luciole`（文件管理器），
它们来自各自的 flake，`cache.nixos.org` 没有预构建，升级后需要本地编译。
如果只想升 nixpkgs 不重编它们：`nix flake update nixpkgs`。

> GitHub API 限流时 `nix flake update` 会报 `HTTP error 403`。
> 可改用 `nix flake update <input>` 逐个更新（有本地缓存时仍能成功），
> 或用 `nix flake lock --override-input <name> github:owner/repo/<具体rev>` 绕过 HEAD 解析。
