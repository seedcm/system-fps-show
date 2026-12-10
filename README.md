# system-fps-show · FPS 显示器

[简体中文](README.md) | [English](README.en.md)

在 Omarchy 顶栏放两个独立组件：**右上角是整机行，左下角是当前焦点窗口/进程行**。整机行包含 CPU、GPU、内存、硬盘、网络、温度和分辨率；焦点行可显示焦点名称、PID、CPU 占用/温度、GPU 占用/温度、网络和实时 FPS，其中名称和 PID 可独立开关。全屏时只保留焦点行，显示在右上角。

![顶栏与整机概览](docs/screenshot.png)

## 特性

- **左右拆分**：右上角是整机行，左下角是焦点行；两个独立插件，互不挤压。
- **可合并为上下两行**：设置中可把两行合并成一个双行组件，并选择整机行在上或焦点行在上；合并时焦点栏自动隐藏，字号压缩到栏高内。
- **焦点行**：可选显示焦点名称和 PID，再显示 CPU 占用 + 温度、GPU 占用 + 温度、网络、实时 FPS；名称/PID 有独立开关。
- **固定列宽、默认栏字体**：两个组件的每个指标都有固定像素宽度（随字号缩放），数值变化不会让布局左右跳动，也不会互相覆盖；默认字号与菜单栏字体一致。
- **焦点窗口级 FPS**：OpenGL / Vulkan 探针统计真实呈现帧数，游戏（含 Steam / Proton 下的 Vulkan 游戏）也能拿到；FPS 固定在焦点行最后。
- **进程树聚合**：焦点窗口的进程、Wine/Proton 子进程、启动器的 CPU / GPU 时间合并统计。
- **整机行**：CPU、封装温度、GPU、显存、温度、频率、功耗、磁盘吞吐/忙碌/盘温、内存、网络、分辨率。
- **整机概览弹窗**：左键任意一行打开右上角的系统概览（CPU / GPU / 磁盘 / 内存 / 网络 / 分辨率）。
- **可配置显示**：右键任意一行打开显示设置，可勾选两行各自显示的信息、间距、字号、界面刷新间隔和左右停靠位置。
- **温度**：CPU 封装、GPU、硬盘温度显示在整机行；温度是设备级读数，不是某个进程的份额。
- **全屏只显示焦点行**：全屏窗口盖住顶栏时，只在右上角叠加焦点行（CPU/GPU/温度/网络/FPS）；即使焦点行设置里隐藏了 FPS，全屏 HUD 也始终保留 FPS。
- **黄色告警**：CPU / GPU / 内存 / 温度 / 磁盘 / 网络 / 低 FPS 超过阈值时，对应数值块背景变黄。
- **低开销**：后台守护进程直接读 `/proc`、DRM fdinfo、hwmon 和 Hyprland IPC，不轮询 shell 命令；全局 GPU 只周期性发现新进程，温度 1 秒缓存，实测约 1% 单核占用。

## 安装

要求：Omarchy（Hyprland + Omarchy shell）、Python 3.10+、gcc、make、iproute2（焦点行的逐进程 TCP 统计使用 ss）。全部安装在当前用户目录，不需要 sudo。

```bash
git clone https://github.com/seedcm/system-fps-show.git
cd system-fps-show
./install.sh
```

Gitee 镜像：

```bash
git clone https://gitee.com/seedcm/system-fps-show.git
```

安装脚本会：

1. 编译 64 位和 32 位 OpenGL / Vulkan 探针；
2. 把守护进程装到 `~/.local/lib/system-fps-show`；
3. 安装 `fps-show`、`fps-launch` 命令；
4. 安装并启动 `system-fps-show.service`（systemd 用户服务，登录自启）；
5. 安装两个插件：`seedcm.system-fps-show` 放在左下（workspaces 之后），`seedcm.system-fps-show-global` 放在右上（右侧 section 开头）；
6. 幂等追加 `Super+Alt+…` 快捷键到 `~/.config/hypr/bindings.lua`。

可选参数：

```bash
./install.sh --no-plugin     # 只装后台和探针
./install.sh --no-bar        # 装插件但不改栏布局
./install.sh --no-service    # 不启用/启动 systemd 服务
./install.sh --no-probes     # 跳过探针编译（FPS 只能来自 MangoHud）
PREFIX=/opt ./install.sh      # 自定义安装前缀
```

安装后自检：

```bash
fps-show doctor
fps-show status
```

## 使用

### 顶栏

两个独立组件：

**右上：整机行**（`seedcm.system-fps-show-global`）

```text
󰘚 23% 51°  󰟽 68% 62°  󰋊 55.3M/s 4% 44°  󰍛 12.3G/30.8G  󰛳 ↓1.5M/s ↑234K/s  󰍹 3072×1920@165
```

**左下：焦点行**（`seedcm.system-fps-show`）

```text
󰣆 eldenring.exe  󰟷 4242  󰘚 343% 51°  󰟽 68% 62°  󰛳 ↓1.5M/s ↑234K/s  󰓅 118
```

- **整机行**：CPU 全局占用 + 封装温度、GPU 全局占用 + 温度、磁盘总读写 + 忙碌率 + 盘温、内存已用/总量、网络、分辨率/刷新率。
- **焦点行**：焦点名称、PID、CPU 占用 + CPU 温度、GPU 占用 + GPU 温度、网络、实时 FPS。
- 焦点行网络只统计焦点进程树的 TCP socket，不使用整机网络数字。
- **左键任意一行**：打开右上角的整机概览弹窗。
- **右键任意一行**：打开显示设置菜单。
- 所有列固定宽度（随字号缩放），数值变化不会左右跳动。

命令行打开整机概览：

```bash
omarchy-shell seedcm.system-fps-show toggle
omarchy-shell seedcm.system-fps-show open
omarchy-shell seedcm.system-fps-show close
```

### 显示设置

右键整机行或焦点行，打开同一个设置菜单：

![显示设置](docs/settings.png)

合并后的双行形态（焦点在上示例）：

![合并双行](docs/merged.png)

- **整机行显示项**：CPU、GPU、硬盘、内存、网络、分辨率，可逐项勾选。
- **焦点行显示项**：名称、PID、CPU、GPU、网络、FPS，可逐项勾选；全屏 HUD 的 FPS 始终保留。
- **合并开关**：打开后两行合成一个上下双行组件，焦点栏隐藏；可选择整机行在上或焦点行在上。合并模式会立即把设置菜单切换为统一外观（两行共用间距/字号/刷新），并压缩行距以适配栏高。
- **整行开关**：焦点行和整机行可以分别关闭；合并模式下只隐藏对应那一行，另一行仍保留。
- **分开模式**：左右两行分别设置显示项、间距、字号和界面刷新；合并模式则用一组共享外观设置，避免两行字号不一致。
- **整行开关**：每行有独立的“显示焦点行 / 显示整机行”开关。
- **间距 / 字号 / 界面刷新**：每行独立保存；字号不设置时跟随栏字体（当前 `Style.font.body`，14 px）；界面刷新只控制插件读取 `state.json` 的频率，守护进程仍 500 ms 采样。
- **停靠**：整机行和焦点行可以分别停靠到左侧 workspaces 之后或右侧 section 开头。

每行设置写入 `~/.config/omarchy/shell.json` 中各自的插件条目并热加载；也可以命令行分别设置，例如：

```bash
omarchy bar set seedcm.system-fps-show fontSize 14 --json
omarchy bar set seedcm.system-fps-show gap 6 --json
omarchy bar set seedcm.system-fps-show-global fontSize 12 --json
omarchy bar set seedcm.system-fps-show-global showMem false --json
```

固定位置（如果被移动过）：

```bash
omarchy bar move seedcm.system-fps-show --section left --after omarchy.workspaces
omarchy bar move seedcm.system-fps-show-global --section right --index 0
```

### 点击查看详情

左键点击焦点行或整机行里的某一个具体指标（CPU、GPU、硬盘、内存、网络、分辨率、名称、PID、FPS），除了打开系统概览，还会在概览下方用高亮卡片显示该指标的详细内容；点击行内空白仍只打开概览。

![指标详情](docs/detail.png)

### 键盘快捷键

只保留一个入口键，打开全屏 FPS 快捷键面板后再按第二级命令。安装脚本会幂等写入 `~/.config/hypr/bindings.lua`：

| 按键 | 功能 |
| --- | --- |
| `Super+Alt+P` | 打开 FPS 快捷键面板 |
| `S` | 打开显示设置 |
| `O` | 打开系统概览 |
| `M / T` | 开关合并双行 / 切换上下顺序 |
| `J / K` | 开关焦点行 / 整机行 |
| `1…6` | 整机 CPU/GPU/硬盘/内存/网络/分辨率详情 |
| `Shift+1…6` | 焦点 名称/PID/CPU/GPU/网络/FPS 详情 |
| `Ctrl+1…6` | 开关焦点行各显示项 |
| `Ctrl+Shift+1…6` | 开关整机行各显示项 |
| `Super+Alt+C` | 关闭任意已打开的 FPS 信息界面 |

按下入口后，整个屏幕会显示半透明高亮背景和快捷键卡片；每个命令执行一次后自动关闭。按 `Super+Alt+C`，或点击背景/关闭按钮也会关闭。

![快捷键提示](docs/shortcuts.png)

入口为 `Super+Alt+P`，不会占用系统已有的 `Super+Alt+F`（全宽）；面板打开时按键只在面板内生效。概览和设置弹窗底部也会显示这组提示；`Super+Alt+C` 是系统级关闭键，不依赖窗口焦点。

### 告警阈值

每个数值块可以单独设置阈值；超过阈值时该块背景变黄、文字变深色。任意一项设为 `0` 即关闭。

两个插件各自读取自己条目里的阈值。整机行用 `seedcm.system-fps-show-global`，焦点行用 `seedcm.system-fps-show`：

| 设置 | 默认 | 插件 | 判定 |
| --- | ---: | --- | --- |
| `warnCpu` | 90 | global | 整机 CPU% |
| `warnProcessCpu` | 70 | focus | 焦点进程 CPU 占整机百分比（0–100） |

焦点 CPU 百分比按 `已用核心当量 / 总核数` 计算：例如 `7.1/22 32.3%` 表示使用 7.1 个核心，占 22 核机器的 32.3%。括号里的 `710%` 是核心累计值，仅用于说明；告警阈值 `warnProcessCpu` 使用 0–100 的整机百分比。

焦点 CPU 列显示 `核心当量/总核数 + 进程百分比`，例如 `12/22 1200%` 表示用了 12 个核心、进程累计 1200%；点击 CPU 详情会列出每个核心的整机占用百分比。焦点 GPU 列显示 `焦点窗口 GPU% / 整机 GPU%`。

CPU 温度显示的是 `coretemp` 的 `Package id 0` 封装温度，属于整机设备口径，不是焦点进程温度。即使焦点进程闲置，只要其他进程或后台任务在跑，封装温度仍可能较高；详情会标注温度来源。
| `warnGpu` | 90 | 两者 | 整机 GPU%，或焦点进程 GPU% |
| `warnMem` | 90 | global | 整机内存已用% |
| `warnTemp` | 80 | 两者 | CPU / GPU / 硬盘温度 °C |
| `warnDisk` | 90 | global | 整机磁盘忙碌 % |
| `warnNetMBps` | 0 | 两者 | 整机网络 MiB/s；焦点行用焦点 TCP MiB/s；0 关闭 |
| `warnFps` | 0 | focus | 焦点 FPS 低于此值；0 关闭 |

```bash
# 整机行
omarchy bar set seedcm.system-fps-show-global warnCpu 80
omarchy bar set seedcm.system-fps-show-global warnGpu 85
omarchy bar set seedcm.system-fps-show-global warnMem 85
omarchy bar set seedcm.system-fps-show-global warnTemp 75
omarchy bar set seedcm.system-fps-show-global warnDisk 80
omarchy bar set seedcm.system-fps-show-global warnNetMBps 10

# 焦点行
omarchy bar set seedcm.system-fps-show warnProcessCpu 250
omarchy bar set seedcm.system-fps-show warnGpu 85
omarchy bar set seedcm.system-fps-show warnTemp 75
omarchy bar set seedcm.system-fps-show warnNetMBps 10
omarchy bar set seedcm.system-fps-show warnFps 30
```

阈值保存在 `~/.config/omarchy/shell.json` 的插件条目里，保存即热加载。

### 全屏应用

全屏窗口盖住顶栏时，只显示焦点行的右上角 Overlay 小条（独立 `WlrLayer.Overlay` 表面，不占栏位、不抢输入），整机行不显示；焦点行的 FPS 始终包含，即使栏上隐藏了 FPS。退出全屏后自动隐藏。

![全屏叠加](docs/fullscreen.png)

### 网络口径

整机行使用 `/proc/net/dev` 统计物理网卡总量。

焦点行不再使用整机网络数字。它用 `ss -tinp` 读取 TCP socket 的 `bytes_sent` / `bytes_received`，只汇总焦点进程树（窗口进程及其子进程）的 socket，再按时间差计算速率。没有焦点 TCP socket、`ss` 不可用或没有权限时显示 `--`，不会回退到整机速率。

限制：UDP / QUIC 没有可用的逐进程字节计数，当前只覆盖 TCP；共享同一 socket 的多进程也只会在首个 PID 上计入一次。

关联规则：从窗口 PID 出发，沿相同可执行文件的父进程上溯到应用根进程，再收集它的全部后代；从 `ss -tinp` 里找出这些进程中真正持有 TCP socket 的 PID，只汇总这些网络进程。这样 Chromium 的 renderer/sibling network service、Steam 的沙箱网络进程都能覆盖。进程树使用 `/proc/*/stat` 的 PPid 关系，而不是 `/proc/<pid>/children`。

虚拟机窗口（`virt-manager` / `virt-viewer` / `remote-viewer`）会从标题取域名，匹配 QEMU 的 `-name guest=<domain>`，把对应 `qemu-system-*` 进程及其网络 socket 一并纳入。QEMU 使用 user-mode networking 时，guest 的 TCP 连接会以 QEMU 的 host socket 出现；TAP/bridge 等不使用 host socket 的后端无法按此统计。

### 游戏 FPS：Steam 启动项

系统没有“某个窗口现在多少帧”的通用接口，探针需要在游戏启动时装载：

Steam → 游戏 → 属性 → 启动选项：

```text
fps-launch %command%
```

它会给进程设置 `LD_PRELOAD`（EGL / GLX）和 `VK_LAYER_PATH` + `VK_INSTANCE_LAYERS`（Vulkan 层），并自动识别 32 位游戏。识别失败时可强制：

```bash
FPS_SHOW_32=1 fps-launch %command%
```

原生游戏：

```bash
fps-launch ./MyGame
```

没有用 `fps-launch` 启动的程序不会显示 FPS（显示 `--`）。这是预期行为，不会用刷新率或 GPU 占用伪造。

> 兼容性提示：第三方 Vulkan 层 / `LD_PRELOAD` 可能与反作弊冲突，建议只在单机或离线游戏上使用。

### 命令行

```bash
fps-show status              # 当前状态（人类可读）
fps-show status --json       # 原始 state.json
fps-show doctor              # 安装、Hyprland、GPU、温度、探针、栏位自检
fps-show daemon --once       # 前台采集一次并打印 JSON
fps-show preview             # 写一份模拟数据看 UI（先停服务）
fps-show preview --clear
fps-show config --init       # 生成配置文件
```

服务管理：

```bash
systemctl --user restart system-fps-show
systemctl --user status system-fps-show
journalctl --user -u system-fps-show -f
```

## 配置

`~/.config/system-fps-show/config.json`（全部可选）：

```json
{
  "interval_ms": 500,
  "fps_window_s": 1.0,
  "fps_history": 60,
  "disk_paths": ["/"],
  "enable_mangohud": true,
  "enable_nvidia": true,
  "process_subtree": true
}
```

| 字段 | 说明 |
| --- | --- |
| `interval_ms` | 采集与写状态周期，100–5000 |
| `fps_window_s` | FPS 取最近多少秒的呈现帧，0.25–5 |
| `fps_history` | 弹窗 FPS 历史柱数 |
| `disk_paths` | 弹窗显示的挂载点，例如 `["/", "/DATA"]` |
| `enable_mangohud` | 是否读 MangoHud 日志作为备用 FPS |
| `enable_nvidia` | 是否启动 `nvidia-smi` 采样线程 |
| `process_subtree` | 是否聚合窗口进程的所有子进程 |

改完重启服务生效。

## 数据来源

| 项目 | 来源 |
| --- | --- |
| 焦点窗口、窗口尺寸、显示器 | Hyprland 命令 socket |
| FPS | OpenGL / Vulkan 探针（`/dev/shm/system-fps-show/<pid>-<api>.bin`）；其次 MangoHud 日志 |
| CPU | `/proc/stat`、`/proc/<pid>/stat`、`/proc/<pid>/status` |
| CPU 温度 / 频率 | `/sys/class/hwmon`、`/sys/devices/system/cpu/cpufreq` |
| GPU（Intel / AMD） | `/proc/<pid>/fdinfo` 的 `drm-engine-*` 时间差；全进程 fdinfo 估算全局占用；hwmon / sysfs 温度频率 |
| GPU（NVIDIA） | `nvidia-smi`（利用率、显存、温度、频率、功耗）+ `nvidia-smi pmon`（每进程） |
| 内存 | `/proc/meminfo`、`/proc/<pid>/status` |
| 硬盘 | `/proc/diskstats`、`/proc/<pid>/io`、`statvfs`；`nvme` / `drivetemp` hwmon |
| 网络 | 整机 `/proc/net/dev`；焦点进程 TCP 由 `ss -tinp` 按 PID 汇总 |
| 全屏叠加 | 焦点插件的独立 `WlrLayer.Overlay` PanelWindow（只含焦点行） |

状态文件：`$XDG_RUNTIME_DIR/system-fps-show/state.json`。字段说明见 [docs/architecture.md](docs/architecture.md)。

## 故障排查

```bash
fps-show doctor
journalctl --user -u system-fps-show -f
```

- **栏上没有焦点行**：`omarchy bar put seedcm.system-fps-show --section left --after omarchy.workspaces`。
- **栏上没有整机行**：`omarchy bar put seedcm.system-fps-show-global --section right --index 0`。
- **位置不对**：`omarchy bar move seedcm.system-fps-show --section left --after omarchy.workspaces`，以及 `omarchy bar move seedcm.system-fps-show-global --section right --index 0`。
- **显示“后台服务未运行”**：`systemctl --user start system-fps-show`。
- **FPS 一直是 `--`**：
  1. 确认游戏通过 `fps-launch %command%` 启动；
  2. `ls /dev/shm/system-fps-show/` 应出现 `<pid>-vulkan.bin` 或 `<pid>-opengl.bin`；
  3. 用 `VK_LOADER_DEBUG=error fps-launch %command%` 看 Vulkan 层错误；
  4. 在线游戏可能因反作弊拒绝注入，这是预期行为。
- **GPU 显示 `--`**：焦点进程本身不用 GPU 时正常；全局 GPU 在 NVIDIA 上来自 `nvidia-smi`，Intel / AMD 为 fdinfo 估算。
- **温度显示 `--`**：该设备没有暴露 hwmon 传感器；Intel iGPU 常见。
- **全屏时看不到叠加**：确认 `seedcm.system-fps-show`（焦点插件）已启用且版本正确；只有它负责全屏 Overlay。
- **弹窗是旧内容**：`omarchy-shell shell reloadPlugins`，必要时 `omarchy restart shell`。

## 卸载

```bash
./uninstall.sh           # 保留 ~/.config/system-fps-show
./uninstall.sh --purge   # 连配置一起删
```

## 开发

```text
bin/fps-show           CLI / 守护进程入口
bin/fps-launch         带探针启动游戏
probe/                 C 探针：OpenGL 预加载库 + Vulkan 层
plugin/                左下焦点行插件（BarWidget.qml + i18n）
plugin-global/         右上整机行插件（BarWidget.qml + i18n）
src/system_fps_show/   守护进程、/proc、GPU、温度、FPS 聚合
docs/                  架构与 FPS 说明
tests/                 Python 单元测试
```

```bash
make probe        # 64 位探针
make probe32      # 32 位探针
make test         # 单元测试
./bin/fps-show daemon --once
omarchy plugin validate ~/.config/omarchy/plugins/seedcm.system-fps-show
omarchy agent look plugin ~/.config/omarchy/plugins/seedcm.system-fps-show
```

探针原理、共享内存格式和 Vulkan 层链见 [docs/fps.md](docs/fps.md)，状态字段与整体架构见 [docs/architecture.md](docs/architecture.md)。

## 许可

MIT。见 [LICENSE](LICENSE)。
