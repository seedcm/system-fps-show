# system-info · 系统信息

[简体中文](README.md) | [English](README.en.md)

在 Omarchy 顶栏放两个独立组件：**右上角是全局信息，左下角是当前焦点窗口/进程行**。全局信息包含 CPU、GPU、内存、硬盘、网络、温度和分辨率；焦点信息可显示焦点名称、PID、CPU 占用/温度、GPU 占用/温度、网络和实时 FPS，其中名称和 PID 可独立开关。全屏时只保留焦点信息，显示在右上角。

![顶栏与整机概览](docs/screenshot.png)

## 特性

- **左右拆分**：右上角是全局信息，左下角是焦点信息；两个独立插件，互不挤压。
- **可合并为上下两行**：设置中可把两行合并成一个双行组件，并选择全局信息在上或焦点信息在上；合并时焦点栏自动隐藏，字号压缩到栏高内。
- **焦点信息**：可选显示焦点名称和 PID，再显示 CPU 占用 + 温度、GPU 占用 + 温度、网络、实时 FPS；名称/PID 有独立开关。
- **固定列宽、默认栏字体**：两个组件的每个指标都有固定像素宽度（随字号缩放），数值变化不会让布局左右跳动，也不会互相覆盖；默认字号与菜单栏字体一致。
- **焦点窗口级 FPS**：OpenGL / Vulkan 探针统计真实呈现帧数，游戏（含 Steam / Proton 下的 Vulkan 游戏）也能拿到；FPS 固定在焦点信息最后。
- **进程树聚合**：焦点窗口的进程、Wine/Proton 子进程、启动器的 CPU / GPU 时间合并统计。
- **全局信息**：CPU、封装温度、GPU、显存、温度、频率、功耗、磁盘吞吐/忙碌/盘温、内存、网络、分辨率。
- **整机概览弹窗**：左键任意一行打开右上角的系统概览（CPU / GPU / 磁盘 / 内存 / 网络 / 分辨率）。
- **可配置显示**：右键任意一行打开显示设置，可勾选两行各自显示的信息、间距、字号、界面刷新间隔和左右停靠位置。
- **温度**：CPU 封装、GPU、硬盘温度显示在全局信息；温度是设备级读数，不是某个进程的份额。
- **全屏只显示焦点信息**：全屏窗口盖住顶栏时，只在右上角叠加焦点信息（CPU/GPU/温度/网络/FPS）；即使焦点信息设置里隐藏了 FPS，全屏 HUD 也始终保留 FPS。
- **黄色告警**：CPU / GPU / 内存 / 温度 / 磁盘 / 网络 / 低 FPS 超过阈值时，对应数值块背景变黄。
- **低开销**：后台守护进程直接读 `/proc`、DRM fdinfo、hwmon 和 Hyprland IPC，不轮询 shell 命令；全局 GPU 只周期性发现新进程，温度 1 秒缓存，实测约 1% 单核占用。

## 安装

要求：Omarchy（Hyprland + Omarchy shell）、Python 3.10+、gcc、make、iproute2（焦点信息的逐进程 TCP 统计使用 ss）。全部安装在当前用户目录，不需要 sudo。

```bash
git clone https://github.com/seedcm/system-info.git
cd system-info
./install.sh
```

Gitee 镜像：

```bash
git clone https://gitee.com/seedcm/system-fps-show.git
```

安装脚本会：

1. 编译 64 位和 32 位 OpenGL / Vulkan 探针；
2. 把守护进程装到 `~/.local/lib/system-info`；
3. 安装 `system-info`、`system-info-launch` 命令；
4. 安装并启动 `system-info.service`（systemd 用户服务，登录自启）；
5. 安装两个插件：`seedcm.system-info` 放在左下（workspaces 之后），`seedcm.system-info-global` 放在右上（右侧 section 开头）；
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
system-info doctor
system-info status
```

## 使用

### 顶栏

两个独立组件：

**右上：全局信息**（`seedcm.system-info-global`）

```text
󰘚 23% 51°  󰟽 68% 62°  󰋊 55.3M/s 4% 44°  󰍛 12.3G/30.8G  󰛳 ↓1.5M/s ↑234K/s  󰍹 3072×1920@165
```

**左下：焦点信息**（`seedcm.system-info`）

```text
󰣆 eldenring.exe  󰟷 4242  󰘚 343% 51°  󰟽 68% 62°  󰛳 ↓1.5M/s ↑234K/s  󰓅 118
```

- **全局信息**：CPU 全局占用 + 封装温度、GPU 全局占用 + 温度、磁盘总读写 + 忙碌率 + 盘温、内存已用/总量、网络、分辨率/刷新率。
- **焦点信息**：焦点名称、PID、CPU 占用 + CPU 温度、GPU 占用 + GPU 温度、网络、实时 FPS。
- 焦点信息网络只统计焦点进程树的 TCP socket，不使用整机网络数字。
- **左键任意一行**：打开右上角的整机概览弹窗。
- **右键任意一行 / Super+Alt+P**：打开统一的系统信息面板（设置、概览与详情）。
- 所有列固定宽度（随字号缩放），数值变化不会左右跳动。

命令行打开整机概览：

```bash
omarchy-shell seedcm.system-info toggle
omarchy-shell seedcm.system-info open
omarchy-shell seedcm.system-info close
```

### 统一面板与设置

Super+Alt+P 打开同一个系统信息面板，右键任意一行也打开它：

![统一面板](docs/shortcuts.png)

- 面板内用 ↑/↓ 选择，←/→ 调整开关或数值，Enter 执行，Esc 关闭。
- 每一行都显示当前实际状态：开/关、数值、上下顺序或左/右停靠。
- 设置项包括整机/焦点信息显示项、合并开关、合并顺序、间距、字号、界面刷新和停靠位置。
- 详情入口包括系统概览，以及整机与焦点的 CPU/GPU/磁盘/内存/网络/分辨率/名称/PID/FPS 详情。
- 不再有单独的“显示设置”入口，也不再重复列出相同的设置项。

### 层级快捷键

不打开面板也能执行功能。先按层级入口，再按功能键：

| 入口 | 层级 | 功能键 |
| --- | --- | --- |
| Super+Alt+1 | 焦点信息 | 1 显示焦点信息 · 2 名称 · 3 PID · 4 CPU · 5 GPU · 6 网络 · 7 FPS · G 间距 · F 字体 · R 刷新 · D 停靠 |
| Super+Alt+2 | 全局信息 | 1 合并 · 2 顺序 · 3 显示全局信息 · 4 CPU · 5 GPU · 6 硬盘 · 7 内存 · 8 网络 · 9 分辨率 · G 间距 · F 字体 · R 刷新 · D 停靠 |
| Super+Alt+3 | 信息查看 | 1 系统概览 · 2-7 全局 CPU/GPU/硬盘/内存/网络/分辨率 · A-F 焦点 名称/PID/CPU/GPU/网络/FPS |

层级内按 Esc 退出；Super+Alt+P 打开完整可视面板，Super+Alt+C 强制关闭所有界面。面板同样分左（焦点信息）、中（全局信息）、右（信息查看）三栏，每行显示当前状态和对应层级键。

合并后的双行形态（焦点在上示例）：

![合并双行](docs/merged.png)

- **合并开关**：两行合并为上下双行，焦点栏隐藏；可选整机在上或焦点在上，并共享外观设置。
- **整行开关**：焦点信息和全局信息可分别关闭；合并模式下只隐藏对应一行。
- **间距 / 字号 / 界面刷新**：分开模式每行独立保存；合并模式使用一组共享值。字号为 0 时跟随栏字体。
- **停靠**：两行可分别停靠到左侧 workspaces 之后或右侧 section 开头。

设置仍写入 ~/.config/omarchy/shell.json 的插件条目并热加载，也可以命令行独立设置：

~~~bash
omarchy bar set seedcm.system-info fontSize 14 --json
omarchy bar set seedcm.system-info gap 4 --json
omarchy bar set seedcm.system-info-global fontSize 12 --json
omarchy bar set seedcm.system-info-global showMem false --json
~~~

### 告警阈值

每个数值块可以单独设置阈值；超过阈值时该块背景变黄、文字变深色。任意一项设为 `0` 即关闭。

两个插件各自读取自己条目里的阈值。全局信息用 `seedcm.system-info-global`，焦点信息用 `seedcm.system-info`：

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
| `warnNetMBps` | 0 | 两者 | 整机网络 MiB/s；焦点信息用焦点 TCP MiB/s；0 关闭 |
| `warnFps` | 0 | focus | 焦点 FPS 低于此值；0 关闭 |

```bash
# 全局信息
omarchy bar set seedcm.system-info-global warnCpu 80
omarchy bar set seedcm.system-info-global warnGpu 85
omarchy bar set seedcm.system-info-global warnMem 85
omarchy bar set seedcm.system-info-global warnTemp 75
omarchy bar set seedcm.system-info-global warnDisk 80
omarchy bar set seedcm.system-info-global warnNetMBps 10

# 焦点信息
omarchy bar set seedcm.system-info warnProcessCpu 250
omarchy bar set seedcm.system-info warnGpu 85
omarchy bar set seedcm.system-info warnTemp 75
omarchy bar set seedcm.system-info warnNetMBps 10
omarchy bar set seedcm.system-info warnFps 30
```

阈值保存在 `~/.config/omarchy/shell.json` 的插件条目里，保存即热加载。

### 全屏应用

全屏窗口盖住顶栏时，只显示焦点信息的右上角 Overlay 小条（独立 `WlrLayer.Overlay` 表面，不占栏位、不抢输入），全局信息不显示；焦点信息的 FPS 始终包含，即使栏上隐藏了 FPS。退出全屏后自动隐藏。

![全屏叠加](docs/fullscreen.png)

### 网络口径

全局信息使用 `/proc/net/dev` 统计物理网卡总量。

焦点信息不再使用整机网络数字。它用 `ss -tinp` 读取 TCP socket 的 `bytes_sent` / `bytes_received`，只汇总焦点进程树（窗口进程及其子进程）的 socket，再按时间差计算速率。没有焦点 TCP socket、`ss` 不可用或没有权限时显示 `--`，不会回退到整机速率。

限制：UDP / QUIC 没有可用的逐进程字节计数，当前只覆盖 TCP；共享同一 socket 的多进程也只会在首个 PID 上计入一次。

关联规则：从窗口 PID 出发，沿相同可执行文件的父进程上溯到应用根进程，再收集它的全部后代；从 `ss -tinp` 里找出这些进程中真正持有 TCP socket 的 PID，只汇总这些网络进程。这样 Chromium 的 renderer/sibling network service、Steam 的沙箱网络进程都能覆盖。进程树使用 `/proc/*/stat` 的 PPid 关系，而不是 `/proc/<pid>/children`。

虚拟机窗口（`virt-manager` / `virt-viewer` / `remote-viewer`）会从标题取域名，匹配 QEMU 的 `-name guest=<domain>`，把对应 `qemu-system-*` 进程及其网络 socket 一并纳入。QEMU 使用 user-mode networking 时，guest 的 TCP 连接会以 QEMU 的 host socket 出现；TAP/bridge 等不使用 host socket 的后端无法按此统计。

### 游戏 FPS：Steam 启动项

系统没有“某个窗口现在多少帧”的通用接口，探针需要在游戏启动时装载：

Steam → 游戏 → 属性 → 启动选项：

```text
system-info-launch %command%
```

它会给进程设置 `LD_PRELOAD`（EGL / GLX）和 `VK_LAYER_PATH` + `VK_INSTANCE_LAYERS`（Vulkan 层），并自动识别 32 位游戏。识别失败时可强制：

```bash
SYSTEM_INFO_32=1 system-info-launch %command%
```

原生游戏：

```bash
system-info-launch ./MyGame
```

没有用 `system-info-launch` 启动的程序不会显示 FPS（显示 `--`）。这是预期行为，不会用刷新率或 GPU 占用伪造。

> 兼容性提示：第三方 Vulkan 层 / `LD_PRELOAD` 可能与反作弊冲突，建议只在单机或离线游戏上使用。

### 命令行

```bash
system-info status              # 当前状态（人类可读）
system-info status --json       # 原始 state.json
system-info doctor              # 安装、Hyprland、GPU、温度、探针、栏位自检
system-info daemon --once       # 前台采集一次并打印 JSON
system-info preview             # 写一份模拟数据看 UI（先停服务）
system-info preview --clear
system-info config --init       # 生成配置文件
```

服务管理：

```bash
systemctl --user restart system-info
systemctl --user status system-info
journalctl --user -u system-info -f
```

## 配置

`~/.config/system-info/config.json`（全部可选）：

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
| FPS | OpenGL / Vulkan 探针（`/dev/shm/system-info/<pid>-<api>.bin`）；其次 MangoHud 日志 |
| CPU | `/proc/stat`、`/proc/<pid>/stat`、`/proc/<pid>/status` |
| CPU 温度 / 频率 | `/sys/class/hwmon`、`/sys/devices/system/cpu/cpufreq` |
| GPU（Intel / AMD） | `/proc/<pid>/fdinfo` 的 `drm-engine-*` 时间差；全进程 fdinfo 估算全局占用；hwmon / sysfs 温度频率 |
| GPU（NVIDIA） | `nvidia-smi`（利用率、显存、温度、频率、功耗）+ `nvidia-smi pmon`（每进程） |
| 内存 | `/proc/meminfo`、`/proc/<pid>/status` |
| 硬盘 | `/proc/diskstats`、`/proc/<pid>/io`、`statvfs`；`nvme` / `drivetemp` hwmon |
| 网络 | 整机 `/proc/net/dev`；焦点进程 TCP 由 `ss -tinp` 按 PID 汇总 |
| 全屏叠加 | 焦点插件的独立 `WlrLayer.Overlay` PanelWindow（只含焦点信息） |

状态文件：`$XDG_RUNTIME_DIR/system-info/state.json`。字段说明见 [docs/architecture.md](docs/architecture.md)。

## 故障排查

```bash
system-info doctor
journalctl --user -u system-info -f
```

- **栏上没有焦点信息**：`omarchy bar put seedcm.system-info --section left --after omarchy.workspaces`。
- **栏上没有全局信息**：`omarchy bar put seedcm.system-info-global --section right --index 0`。
- **位置不对**：`omarchy bar move seedcm.system-info --section left --after omarchy.workspaces`，以及 `omarchy bar move seedcm.system-info-global --section right --index 0`。
- **显示“后台服务未运行”**：`systemctl --user start system-info`。
- **FPS 一直是 `--`**：
  1. 确认游戏通过 `system-info-launch %command%` 启动；
  2. `ls /dev/shm/system-info/` 应出现 `<pid>-vulkan.bin` 或 `<pid>-opengl.bin`；
  3. 用 `VK_LOADER_DEBUG=error system-info-launch %command%` 看 Vulkan 层错误；
  4. 在线游戏可能因反作弊拒绝注入，这是预期行为。
- **GPU 显示 `--`**：焦点进程本身不用 GPU 时正常；全局 GPU 在 NVIDIA 上来自 `nvidia-smi`，Intel / AMD 为 fdinfo 估算。
- **温度显示 `--`**：该设备没有暴露 hwmon 传感器；Intel iGPU 常见。
- **全屏时看不到叠加**：确认 `seedcm.system-info`（焦点插件）已启用且版本正确；只有它负责全屏 Overlay。
- **弹窗是旧内容**：`omarchy-shell shell reloadPlugins`，必要时 `omarchy restart shell`。

## 卸载

```bash
./uninstall.sh           # 保留 ~/.config/system-info
./uninstall.sh --purge   # 连配置一起删
```

## 开发

```text
bin/system-info           CLI / 守护进程入口
bin/system-info-launch         带探针启动游戏
probe/                 C 探针：OpenGL 预加载库 + Vulkan 层
plugin/                左下焦点信息插件（BarWidget.qml + i18n）
plugin-global/         右上全局信息插件（BarWidget.qml + i18n）
src/system_info/   守护进程、/proc、GPU、温度、FPS 聚合
docs/                  架构与 FPS 说明
tests/                 Python 单元测试
```

```bash
make probe        # 64 位探针
make probe32      # 32 位探针
make test         # 单元测试
./bin/system-info daemon --once
omarchy plugin validate ~/.config/omarchy/plugins/seedcm.system-info
omarchy agent look plugin ~/.config/omarchy/plugins/seedcm.system-info
```

探针原理、共享内存格式和 Vulkan 层链见 [docs/fps.md](docs/fps.md)，状态字段与整体架构见 [docs/architecture.md](docs/architecture.md)。

## 许可

MIT。见 [LICENSE](LICENSE)。
