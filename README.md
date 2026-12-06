# system-fps-show · FPS 显示器

[简体中文](README.md) | [English](README.en.md)

在 Omarchy 顶栏左侧显示两行实时信息：**上面一行是整机状态，下面一行是当前焦点窗口/进程的状态**。包含 CPU、GPU、内存、硬盘、网络、温度、FPS 和分辨率；全屏应用之上也会显示一份右上角叠加条。

![顶栏与详情弹窗](docs/screenshot.png)

## 特性

- **两行分工**：上行只显示全局数据，下行只显示焦点窗口对应进程的数据，不混在一起。
- **固定列宽 + 左侧布局**：每个指标有固定像素宽度，数值变化不会让整行左右跳动；组件放在顶栏左侧 workspaces 之后，空间更充足。
- **焦点 FPS 后置**：下行最后一项固定是焦点窗口/进程的实时 FPS，不会因为分辨率或名称变长而挤掉。
- **焦点窗口级 FPS**：OpenGL / Vulkan 探针统计真实呈现帧数，游戏（含 Steam / Proton 下的 Vulkan 游戏）也能拿到。
- **进程树聚合**：焦点窗口的进程、Wine/Proton 子进程、启动器的 CPU / 内存 / 硬盘 IO 合并统计。
- **处理器**：整机 CPU、封装温度；焦点进程 CPU、线程数、负载。
- **显卡**：Intel / AMD 走 DRM fdinfo 每进程 GPU 时间，全进程引擎忙碌度估算全局 GPU；NVIDIA 走 `nvidia-smi` 与 `pmon`。显示温度、频率、显存、功耗（驱动支持时）。
- **内存**：整机已用 / 总量；焦点进程 RSS 及占整机比例；Swap。
- **硬盘**：整机吞吐、忙碌比例、每块 NVMe / SATA 盘温度、挂载点用量；焦点进程读写吞吐。
- **网络**：整机实时下行 / 上行速度；焦点进程网络见下方说明。
- **温度**：CPU 封装、GPU、硬盘温度显示在整机行；温度是设备级读数，不是某个进程的份额。
- **全屏叠加**：全屏窗口盖住顶栏时，在右上角显示独立的 Overlay 信息条，不占栏位、不抢输入。
- **黄色告警**：CPU / GPU / 内存 / 温度 / 磁盘 / 网络 / 低 FPS 超过阈值时，对应数值块背景变黄。
- **低开销**：后台守护进程直接读 `/proc`、DRM fdinfo、hwmon 和 Hyprland IPC，不轮询 shell 命令；全局 GPU 只周期性发现新进程，温度 1 秒缓存，实测约 1% 单核占用。

## 安装

要求：Omarchy（Hyprland + Omarchy shell）、Python 3.10+、gcc、make。全部安装在当前用户目录，不需要 sudo。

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
5. 安装 `seedcm.system-fps-show` 插件，放在**顶栏左侧 workspaces 之后**（左侧空间更充足）。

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

固定两行，位置在顶栏左侧、workspaces 之后：

```text
󰘚 23% 51°  󰟽 68% 62°  󰋊 55.3M/s 4% 44°  󰍛 12.3G/30.8G  󰛳 ↓1.5M/s ↑234K/s  󰍹 3072×1920@165
󰣆 eldenring.exe 4242  󰘚 343%  󰟽 68% 2.0G  󰋊 13.6M/s  󰍛 6.2G  󰛳 —  󰍹 3072×1920  󰓅 118
```

- **上行（整机）**：CPU 全局占用 + 封装温度、GPU 全局占用 + 温度、磁盘总读写 + 忙碌率 + 盘温、内存已用/总量、网络、分辨率/刷新率。
- **下行（焦点窗口/进程）**：进程名 + PID、该进程 CPU、GPU（有进程级显存时附带）、磁盘读写、内存、窗口分辨率，最后是该窗口的实时 FPS。各列固定宽度，数值不会因长度变化而左右跳动。
- 左键：打开详情弹窗；右键：立即刷新状态。

命令行开关弹窗：

```bash
omarchy-shell seedcm.system-fps-show toggle
omarchy-shell seedcm.system-fps-show open
omarchy-shell seedcm.system-fps-show close
```

只看整机行、隐藏焦点行：

```bash
omarchy bar set seedcm.system-fps-show compact true
```

### 告警阈值

每个数值块可以单独设置阈值；超过阈值时该块背景变黄、文字变深色。任意一项设为 `0` 即关闭。

| 设置 | 默认 | 判定 |
| --- | ---: | --- |
| `warnCpu` | 90 | 整机 CPU% |
| `warnProcessCpu` | 300 | 焦点进程 CPU%（多核合计，可超过 100） |
| `warnGpu` | 90 | 整机 GPU%，或焦点进程 GPU% |
| `warnMem` | 90 | 整机内存已用%，或焦点进程占整机内存% |
| `warnTemp` | 80 | CPU / GPU / 硬盘温度 °C |
| `warnDisk` | 90 | 整机磁盘忙碌 % |
| `warnDiskMBps` | 100 | 焦点进程磁盘读写合计 MiB/s |
| `warnNetMBps` | 0 | 整机网络合计 MiB/s；0 关闭 |
| `warnFps` | 0 | 焦点 FPS 低于此值；0 关闭 |

```bash
omarchy bar set seedcm.system-fps-show warnCpu 80
omarchy bar set seedcm.system-fps-show warnProcessCpu 250
omarchy bar set seedcm.system-fps-show warnGpu 85
omarchy bar set seedcm.system-fps-show warnMem 85
omarchy bar set seedcm.system-fps-show warnTemp 75
omarchy bar set seedcm.system-fps-show warnDisk 80
omarchy bar set seedcm.system-fps-show warnDiskMBps 50
omarchy bar set seedcm.system-fps-show warnNetMBps 10
omarchy bar set seedcm.system-fps-show warnFps 30
```

阈值保存在 `~/.config/omarchy/shell.json` 的插件条目里，保存即热加载。

### 全屏应用

全屏窗口盖住顶栏时，插件额外显示一个右上角 Overlay 小条（独立 `WlrLayer.Overlay` 表面，不占栏位、不抢输入），内容与两行一致；退出全屏后自动隐藏。

![全屏叠加](docs/fullscreen.png)

### 网络口径

上行整机行使用 `/proc/net/dev` 统计所有物理网卡的收发速率（跳过 `lo` 和 `veth` / `docker` / `br-` 等容器虚拟接口）。

下行焦点行显示 `—`：Linux 没有免 root 的通用逐进程网络字节计数，`/proc/<pid>/net/dev` 是网络命名空间级而不是进程级；要做到真正的逐进程网络需要 eBPF / nethogs（通常要 root）。这里不拿整机数字冒充进程数字。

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
| 网络 | `/proc/net/dev`（整机口径） |
| 全屏叠加 | 独立 `WlrLayer.Overlay` PanelWindow |

状态文件：`$XDG_RUNTIME_DIR/system-fps-show/state.json`。字段说明见 [docs/architecture.md](docs/architecture.md)。

## 故障排查

```bash
fps-show doctor
journalctl --user -u system-fps-show -f
```

- **栏上没有插件**：`omarchy bar put seedcm.system-fps-show --section left --after omarchy.workspaces`。
- **仍显示在旧位置**：`omarchy bar move seedcm.system-fps-show --section left --after omarchy.workspaces`。
- **显示“后台服务未运行”**：`systemctl --user start system-fps-show`。
- **FPS 一直是 `--`**：
  1. 确认游戏通过 `fps-launch %command%` 启动；
  2. `ls /dev/shm/system-fps-show/` 应出现 `<pid>-vulkan.bin` 或 `<pid>-opengl.bin`；
  3. 用 `VK_LOADER_DEBUG=error fps-launch %command%` 看 Vulkan 层错误；
  4. 在线游戏可能因反作弊拒绝注入，这是预期行为。
- **GPU 显示 `--`**：焦点进程本身不用 GPU 时正常；全局 GPU 在 NVIDIA 上来自 `nvidia-smi`，Intel / AMD 为 fdinfo 估算。
- **温度显示 `--`**：该设备没有暴露 hwmon 传感器；Intel iGPU 常见。
- **全屏时看不到叠加**：确认用的是本插件条目，且 `acceptsUnderFullscreen` 未被自定义修改。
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
plugin/                Omarchy 栏插件（BarWidget.qml + i18n）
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
