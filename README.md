# FPS 显示器 · system-fps-show

在 Omarchy 顶栏右侧显示两行信息：**上面一行是整机状态，下面一行是当前焦点窗口/进程的状态**。包含 CPU、GPU、硬盘、内存、网络速度、温度、FPS 和分辨率；点一下展开完整详情。

![顶栏与详情弹窗](docs/screenshot.png)

## 特性

- **两行分工**：上行只显示整机数据，下行只显示焦点窗口对应的进程数据，不会把两者混在一起。
- **焦点窗口级 FPS**：通过自带的 OpenGL / Vulkan 探针统计真实呈现帧数，游戏（含 Steam / Proton 下的 Vulkan 游戏）也能拿到，不只显示刷新率。
- **进程树聚合**：窗口进程、Wine/Proton 子进程、启动器的 CPU / 内存 / 硬盘 IO 都算在一起。
- **处理器**：整机 CPU、封装温度；焦点进程 CPU、线程数、负载。
- **显卡**：Intel / AMD 走 DRM fdinfo 的每进程 GPU 时间和全进程引擎忙碌估算；NVIDIA 走 `nvidia-smi` 的整卡利用率与 `pmon` 的每进程利用率。包含温度、频率、显存、功耗（驱动支持时）。
- **内存**：整机已用 / 总量；焦点进程 RSS 及占整机比例；Swap。
- **硬盘**：整机读写吞吐、忙碌比例、盘温、挂载点用量；焦点进程读写吞吐。
- **网络**：整机实时下行 / 上行速度，弹窗里列出活跃网卡。Linux 没有通用的“每进程网络字节数”，所以下行焦点行的网络是 `—`，上行整机行才有数值。
- **温度**：CPU 封装、GPU、硬盘温度显示在上行整机行；温度是设备级读数，不是“某个进程的份额”。
- **全屏叠加**：检测到全屏窗口时，在屏幕右上角显示一份同样的两行信息（独立 Overlay 层），不会被全屏应用盖住。
- **黄色告警**：CPU / GPU / 内存 / 温度 / 磁盘 / 网络 / 低 FPS 超过阈值时，对应小块的背景变黄。
- **不轮询 shell 命令**：后台守护进程直接读 `/proc`、DRM fdinfo 和 Hyprland IPC，每 0.5 秒原子更新一份 `state.json`，插件只读这个小文件。
- 中英文界面跟随 Omarchy 语言设置；跟随主题色、字体、动画和栏位置。

## 安装

要求：Omarchy（Hyprland + Omarchy shell）、Python 3.10+、gcc、make。安装全部在当前用户目录，不需要 sudo。

```bash
git clone https://github.com/seedcm/system-fps-show.git
cd system-fps-show
./install.sh
```

安装脚本会：

1. 编译 64 位和 32 位的 OpenGL / Vulkan 探针；
2. 把守护进程装到 `~/.local/lib/system-fps-show`；
3. 安装 `fps-show`、`fps-launch` 两个命令；
4. 安装并启动 `system-fps-show.service`（systemd 用户服务，登录自启）；
5. 把 `seedcm.system-fps-show` 插件放到 `~/.config/omarchy/plugins/`，并插入顶栏右侧最前面（天气与托盘之间，托盘之前）。

可选参数：

```bash
./install.sh --no-plugin     # 只装后台和探针
./install.sh --no-bar        # 装插件但不改栏布局
./install.sh --no-service    # 不启用/启动 systemd 服务
./install.sh --no-probes     # 跳过探针编译（FPS 只能来自 MangoHud）
PREFIX=/opt ./install.sh      # 自定义安装前缀
```

安装完成后可以跑一次自检：

```bash
fps-show doctor
fps-show status
```

## 使用

### 顶栏

顶栏固定两行，位置在**天气与托盘之间**（右侧 section 的第一个）：

```
󰘚 2% 47°  󰟽 34% 41°  󰋊 0B/s 0% 45°  󰍛 14.1G/30.8G  󰛳 ↓14K/s ↑391B/s  󰍹 3072×1920@165
󰣆 qml6 315075  󰘚 0%  󰟽 0%  󰋊 0B/s  󰍛 142.4M  󰛳 —  󰓅 —  󰍹 2304×1440
```

- **上行（整机）**：CPU 全局占用 + 封装温度、GPU 全局占用 + 温度、磁盘总读写 + 忙碌率 + 盘温、内存已用/总量、网络下行/上行、显示器分辨率/刷新率。
- **下行（焦点窗口/进程）**：进程名 + PID、该进程 CPU、该进程 GPU（有进程级显存时附带）、该进程磁盘读写、该进程内存、FPS、窗口分辨率。
- 网络上行是整机口径；下行焦点进程的网络显示 `—`，因为 Linux 内核没有通用的逐进程网络字节计数接口（详见下方“网络口径”）。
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

每个数值块都可以单独设置告警阈值。超过阈值时该块背景变黄、文字变深色：

| 设置 | 默认 | 判定 |
| --- | --- | --- |
| `warnCpu` | 90 | 整机 CPU% |
| `warnProcessCpu` | 300 | 焦点进程 CPU%（多核合计，可超过 100） |
| `warnGpu` | 90 | 整机 GPU%，或焦点进程 GPU% |
| `warnMem` | 90 | 整机内存已用%，或焦点进程占整机内存% |
| `warnTemp` | 80 | CPU / GPU / 硬盘温度 °C |
| `warnDisk` | 90 | 整机磁盘忙碌 % |
| `warnDiskMBps` | 100 | 焦点进程磁盘读写合计 MiB/s |
| `warnNetMBps` | 0 | 整机网络合计 MiB/s；0 关闭 |
| `warnFps` | 0 | 焦点 FPS 低于此值；0 关闭 |

任意一项设为 `0` 即关闭该项告警。示例：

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

阈值写在 `~/.config/omarchy/shell.json` 的插件条目里，保存即热加载。

### 全屏应用

全屏窗口会盖住顶栏，插件会额外显示一个右上角 Overlay 小条（独立的 WlrLayer.Overlay 表面，不占栏位、不抢输入），内容与两行完全一致；退出全屏后自动隐藏。

![全屏叠加](docs/fullscreen.png)

### 网络口径

上行整机行使用 /proc/net/dev 统计所有物理网卡的收发速率（跳过 lo 和 veth / docker / br- 等容器虚拟接口）。

下行焦点行显示 —：Linux 没有免 root 的通用逐进程网络字节计数，/proc/<pid>/net/dev 是网络命名空间级而不是进程级；要做到游戏进程级需要 eBPF/nethogs（通常要 root）。这里不拿整机数字冒充进程数字。

把插件挪到其它位置：

```bash
omarchy bar move seedcm.system-fps-show --section right --index 0
```

### 游戏 FPS：Steam 启动项

系统本身不提供“某个窗口现在多少帧”的接口（Wayland 只把帧回调发给客户端自己）。所以探针需要在游戏启动时装载：

Steam → 游戏 → 属性 → 启动选项：

```
fps-launch %command%
```

`fps-launch` 会：

- 给进程设置 `LD_PRELOAD`，挂上 EGL / GLX 探针；
- 设置 `VK_LAYER_PATH` 和 `VK_INSTANCE_LAYERS`，挂上 Vulkan 层（Steam / Proton 的容器里同样生效，因为路径在 `$HOME` 下）；
- 自动识别 32 位游戏（看 `.exe` 的 PE 头或 ELF 位数），选 32 位探针。识别失败时可以强制：

```bash
FPS_SHOW_32=1 fps-launch %command%
```

原生游戏直接：

```bash
fps-launch ./MyGame
```

**没有用 `fps-launch` 启动的程序不会显示 FPS**（会显示 `--`）。这不是坏了：不注入进程就无法拿到它的呈现帧。程序不会用刷新率或 GPU 占用“猜”一个假 FPS。弹窗里会提示复制启动参数。

MangoHud 用户：如果已经开着 MangoHud 的日志（默认 F2 开始/结束，日志在 `~/.local/share/MangoHud/`），插件会自动读最新的一份日志作为备用 FPS 来源；不需要改启动项。

> 兼容性提示：探针注入的是渲染 API 的呈现调用，不读写游戏内存、不修改游戏逻辑。但带反作弊的在线游戏可能拦截第三方 Vulkan 层或 `LD_PRELOAD`，请只在单机/离线游戏上使用。

### 命令行

```bash
fps-show status              # 人类可读的当前状态
fps-show status --json       # 原始 state.json
fps-show doctor              # 安装、Hyprland IPC、GPU、探针、栏位自检
fps-show daemon --once       # 前台采集一次并打印 JSON
fps-show preview             # 写一份模拟数据，方便看 UI（先停掉服务，否则会被真实状态覆盖）
fps-show preview --clear     # 清掉模拟数据
fps-show config --init       # 生成 ~/.config/system-fps-show/config.json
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
| `fps_history` | 弹窗里保留多少个 FPS 样本画柱状图 |
| `disk_paths` | 弹窗里显示用量的挂载点，例如 `["/", "/DATA"]` |
| `enable_mangohud` | 是否读 MangoHud 日志 |
| `enable_nvidia` | 是否启动 `nvidia-smi` 采样线程 |
| `process_subtree` | 是否聚合窗口进程的所有子进程 |

改完重启服务：

```bash
systemctl --user restart system-fps-show.service
```

## 数据来源

| 项目 | 来源 |
| --- | --- |
| 焦点窗口、窗口尺寸、显示器、刷新率 | Hyprland 命令 socket（`j/activewindow`、`j/monitors`） |
| FPS | OpenGL / Vulkan 探针写入 `/dev/shm/system-fps-show/<pid>-<api>.bin`；其次 MangoHud 日志 |
| CPU | `/proc/stat`、`/proc/<pid>/stat`（含子进程） |
| CPU 温度 / 频率 | `/sys/class/hwmon`（coretemp / k10temp 等）、`/sys/devices/system/cpu/cpufreq` |
| GPU（Intel / AMD） | `/proc/<pid>/fdinfo/*` 的 `drm-engine-*` 时间差，`drm-pdev` 区分显卡；温度 / 频率走 hwmon 与 i915/amdgpu sysfs |
| GPU（NVIDIA） | `nvidia-smi` 整卡查询（利用率、显存、温度、频率、功耗）+ `nvidia-smi pmon` 每进程利用率 |
| 内存 | `/proc/meminfo`、`/proc/<pid>/status` |
| 硬盘 | `/proc/diskstats`、`/proc/<pid>/io`、`statvfs`；温度走 `nvme` / `drivetemp` hwmon |
| 网络 | `/proc/net/dev`（跳过 lo 和常见的容器虚拟网卡，整机口径） |
| 全屏叠加 | 独立的 WlrLayer.Overlay PanelWindow，由栏的 underFullscreen 状态驱动 |
| 分辨率 | Hyprland 显示器 `width/height/refreshRate/scale` + 窗口 `size` |

守护进程的单一输出是：

```
$XDG_RUNTIME_DIR/system-fps-show/state.json
```

顶层字段与单位见 [docs/architecture.md](docs/architecture.md#state-json)。

## 故障排查

```bash
fps-show doctor
systemctl --user status system-fps-show.service
journalctl --user -u system-fps-show -f
```

- **栏上没有插件**：`omarchy bar put seedcm.system-fps-show --section right --after omarchy.monitor`。
- **显示“后台服务未运行”**：`systemctl --user start system-fps-show.service`；弹窗里也有“启动后台”按钮。
- **FPS 一直是 `--`**：
  1. 确认游戏是通过 `fps-launch %command%` 启动的；
  2. `ls /dev/shm/system-fps-show/` 应该出现 `<pid>-vulkan.bin` 或 `<pid>-opengl.bin`；
  3. 用 `VK_LOADER_DEBUG=error fps-launch %command%` 看 Vulkan 层有没有加载错误；
  4. 在线游戏可能因反作弊拒绝注入，这是预期行为。
- **GPU 显示 `--`**：焦点进程本身没用 GPU 时就是这个值；NVIDIA 的整卡数据在详情里单独显示。
- **弹窗是旧内容**：改完插件后执行 `omarchy-shell shell reloadPlugins`；必要时 `omarchy restart shell`。

## 卸载

```bash
./uninstall.sh           # 保留 ~/.config/system-fps-show
./uninstall.sh --purge   # 连配置一起删
```

## 开发

目录：

```
bin/fps-show          命令行入口（仓库内和安装后都能跑）
bin/fps-launch        带探针启动游戏
probe/                C 探针：OpenGL 预加载库 + Vulkan 层
plugin/               Omarchy 栏插件（BarWidget.qml + 文案）
src/system_fps_show/  守护进程、/proc 解析、GPU、FPS 聚合
tests/                Python 单元测试
docs/                 架构与 FPS 说明
```

```bash
make probe        # 编译 64 位探针
make probe32      # 编译 32 位探针
make test         # 单元测试（不需要 root / 图形会话）
./bin/fps-show daemon --once
./bin/fps-show preview
omarchy plugin validate ~/.config/omarchy/plugins/seedcm.system-fps-show
omarchy agent look plugin ~/.config/omarchy/plugins/seedcm.system-fps-show
```

探针原理、共享内存格式和 Vulkan 层链的细节在 [docs/fps.md](docs/fps.md)。

## 许可

MIT。见 [LICENSE](LICENSE)。
