# FPS 显示器 · system-fps-show

在 Omarchy 顶栏右侧实时显示**当前焦点窗口的 FPS、处理器、显卡、网络速度**，以及它背后的内存、硬盘和分辨率。点一下就能展开详情；没有焦点窗口时也能看到整机状态。

![顶栏与详情弹窗](docs/screenshot.png)

## 特性

- **焦点窗口级 FPS**：通过自带的 OpenGL / Vulkan 探针统计真实呈现帧数，游戏（含 Steam / Proton 下的 Vulkan 游戏）也能拿到，不只显示刷新率。
- **进程树聚合**：窗口进程、Wine/Proton 子进程、启动器的 CPU / 内存 / 硬盘 IO 都算在一起。
- **处理器**：进程 CPU、整机 CPU、封装温度、当前/最高频率、调度器、线程数、负载。
- **显卡**：Intel / AMD 走 DRM fdinfo 的每进程 GPU 时间；NVIDIA 走 `nvidia-smi pmon`。同时显示整卡利用率、显存、温度、频率和功耗（驱动支持时）。
- **内存**：进程 RSS 及占整机比例、整机已用 / 总量、Swap 用量。
- **硬盘**：进程读写吞吐、整机读写吞吐、磁盘忙碌比例、每块 NVMe / SATA 盘温度、挂载点用量。
- **温度**：CPU 封装、GPU、硬盘温度集中成一行；温度是设备级读数，不是“某个进程的份额”。
- **网络**：整机实时下行 / 上行速度，弹窗里列出活跃网卡的速率；Linux 没有通用的“每进程网络字节数”，所以这里是整机口径。
- **分辨率**：物理分辨率、刷新率、缩放，以及窗口尺寸。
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
5. 把 `seedcm.system-fps-show` 插件放到 `~/.config/omarchy/plugins/`，并插入顶栏右侧（`omarchy.monitor` 之后）。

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

右侧默认显示两行：

```
󰘚 143% 51°   󰟽 68% 62°   󰓅 118   󰛳 ↓1.5M/s ↑234K/s
󰍛 6.2G   󰋊 13.6M/s 44°   󰍹 3072×1920
```

第一行是焦点进程的 CPU（带封装温度）、GPU（带温度）、FPS，以及整机网络下行/上行速度；第二行是焦点进程内存、焦点进程磁盘读写合计（带最高硬盘温度）和分辨率。没有焦点窗口时，CPU / GPU / 内存 / 硬盘自动显示整机值。

- 左键：打开详情弹窗（再次左键或点外面关闭）。
- 右键：立即重新读取状态。
- 也可以从命令行开关弹窗：

```bash
omarchy-shell seedcm.system-fps-show toggle
omarchy-shell seedcm.system-fps-show open
omarchy-shell seedcm.system-fps-show close
```

默认全开（`cpu,gpu,fps,net,mem,disk,res`），可以按需裁剪：

```bash
omarchy bar set seedcm.system-fps-show segments "cpu,gpu,fps"
omarchy bar set seedcm.system-fps-show segments "cpu,gpu,fps,net"
omarchy bar set seedcm.system-fps-show segments "cpu,gpu,fps,net,mem,disk,res"
```

如果只要第一行（CPU / GPU / FPS / 网络）、隐藏内存/硬盘/分辨率，可以打开紧凑模式：

```bash
omarchy bar set seedcm.system-fps-show compact true
```

`mem` 是焦点进程内存，`disk` 是焦点进程读写合计，`res` 是当前输出分辨率；没有焦点窗口时自动切换为整机值。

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
