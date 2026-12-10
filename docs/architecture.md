# 架构

```
┌──────────────────────────┐
│       Omarchy shell      │
│  ┌────────────────────┐  │
│  │ seedcm.system-fps- │  │
│  │ show  BarWidget    │  │
│  └─────────┬──────────┘  │
└────────────┼─────────────┘
             │ read every change (FileView) + 1 s fallback
             ▼
  $XDG_RUNTIME_DIR/system-info/state.json
             ▲
             │ atomic write, 2 Hz
┌────────────┴─────────────┐        ┌─────────────────────────┐
│  system-info daemon (Python)│◀──────▶│ Hyprland command socket │
│                          │        └─────────────────────────┘
│  /proc  DRM fdinfo       │
│  nvidia-smi   statvfs    │
│  /dev/shm probe files    │◀──────┐
└──────────────────────────┘       │ frame timestamps
                                   │
                    ┌──────────────┴───────────────┐
                    │  libsysteminfoprobe_gl.so (EGL/GLX) │
                    │  libsysteminfoprobe_vk.so (Vulkan)  │
                    └──────────────────────────────┘
```

## 守护进程

`system-info daemon` 是一个 systemd 用户服务（`system-info.service`）。它每 `interval_ms` 执行一轮：

1. 从 Hyprland 命令 socket 取焦点窗口与显示器 JSON（不是每轮 fork `hyprctl`）。
2. 用 `/proc/<pid>/task/<pid>/children` 递归得到窗口进程树（最多 512 个 pid）。
3. 采样 CPU、内存、进程 IO、整机磁盘 IO、显卡和 FPS 探针文件。
4. 组装状态并用 `tempfile + fsync + os.replace` 原子写 `state.json`（权限 0600，目录 0700）。
5. 进程退出时删除状态文件，栏上会立刻显示“后台服务未运行”。

第一次采样没有前值，CPU / 磁盘速率显示 0；第二个周期开始是真实值。焦点切换后进程树变了，也会从 0 重新建立基线。

### 模块

| 文件 | 职责 |
| --- | --- |
| `hyprland.py` | AF_UNIX 命令 socket、窗口/显示器缓存 |
| `procfs.py` | `/proc` 解析、同可执行文件上溯到应用根 + PPid 全量后代（related）、CPU/磁盘/内存/网络增量计量 |
| `procnet.py` | `ss -tinp` TCP socket 字节按焦点 PID 汇总与速率 |
| `gpu.py` | DRM fdinfo 每进程 GPU 时间、NVIDIA pmon 线程、适配器发现 |
| `thermal.py` | hwmon 温度、cpufreq / GPU 频率、NVMe / SATA 硬盘温度 |
| `fps.py` | 探针共享内存读取、MangoHud 日志回退、FPS 平滑与历史 |
| `collector.py` | 汇总一轮状态，单点容错（某个采集器失败不影响其它字段） |
| `daemon.py` | 锁、信号、节拍、原子写、单次模式 |
| `cli.py` | `status` / `doctor` / `preview` / `config` |
| `mock.py` | 固定的示例状态，供截图和 UI 测试 |

## 顶栏呈现与告警

- 两个独立插件：右上 `seedcm.system-info-global` 显示整机 CPU / GPU / 磁盘 / 内存 / 网络 / 分辨率；左下 `seedcm.system-info` 显示可选的焦点名称/PID，以及焦点进程 CPU + CPU 温度、GPU + GPU 温度、网络、实时 FPS。
- 整机插件支持 `merged` 合并模式：用一个组件上下显示全局信息和焦点信息，`mergedOrder` 决定 `globalTop` / `focusTop`；焦点插件通过 `barHidden` 隐藏自己的栏项，但仍保留全屏 Overlay。合并时信息面板立即切换为共享外观，字号可生效到 16 px，行高压缩到栏高内。
- 两个插件各有 `rowVisible`：关闭后整行隐藏（合并模式下只隐藏对应那一行）；信息面板同时提供“显示焦点信息 / 显示全局信息”开关。
- 各列使用固定宽度（随字号按比例缩放），默认字号为 `Style.font.body`，与菜单栏一致；数值变化不会引起布局抖动，两个插件互不挤压。
- 显示设置按行独立写在各自 shell.json 条目：`showCpu` / `showGpu` / `showDisk` / `showMem` / `showNet` / `showRes`（整机）或 `showCpu` / `showGpu` / `showNet` / `showFps`（焦点），以及每行独立的 `gap`、`fontSize`、`refreshMs`。信息面板通过 `omarchy bar set` 写入；停靠通过 `omarchy bar move` 调整。
- 左键任意一行由整机插件打开系统概览；右键打开共享信息面板。焦点插件的左/右键通过 `omarchy-shell seedcm.system-info-global openInfo/openSettings` 转发。
- 整机网络来自 `/proc/net/dev`；焦点信息网络来自 `ss -tinp` 的 TCP socket `bytes_sent/bytes_received`，只汇总焦点进程树，不使用整机数字。UDP/QUIC 暂不覆盖，无 TCP socket 时显示 `--`。 QEMU 用户态网络通过域名匹配 `-name guest=*` 关联 qemu 进程；TAP/bridge 后端没有 host socket，无法按进程统计。
- 阈值从各自 shell.json 的插件条目读取（整机：`warnCpu`、`warnGpu`、`warnMem`、`warnTemp`、`warnDisk`、`warnNetMBps`；焦点：`warnProcessCpu`、`warnGpu`、`warnTemp`、`warnNetMBps`、`warnFps`），超过时由 QML 给对应数值块加黄色背景，后端不参与告警判定。
- 全屏时 bar 窗口被盖住，焦点插件额外创建一个 Overlay 的 PanelWindow，只显示焦点信息；FPS 始终包含，即使栏上隐藏了 FPS；不占栏位、不抢输入。

## State JSON

```json
{
  "schema": 1,
  "app": {"name": "system-info", "version": "1.0.0", "pid": 198209},
  "generated_at": 1796546648.9,
  "uptime_s": 3600.0,
  "interval_ms": 500,
  "hyprland": {"ok": true, "signature": "...", "error": null},
  "window": {
    "title": "ELDEN RING", "class": "steam_app_1245620", "address": "0x...",
    "pid": 4242, "xwayland": true, "fullscreen": 1,
    "monitor": "eDP-2", "workspace": "2",
    "size": {"width": 3072, "height": 1920},
    "position": {"x": 0, "y": 0}
  },
  "process": {
    "pid": 4242, "name": "eldenring.exe", "cmdline": "...", "threads": 38,
    "pids": [4242, 4243], "pids_total": 3, "rss_bytes": 6710000000
  },
  "cpu": {
    "process_percent": 143.2, "system_percent": 22.8, "cores": 16,
    "load": [3.21, 2.74, 2.12],
    "temperature_c": 51.0, "temperature_label": "Package id 0",
    "frequency_mhz": 2800.0, "frequency_max_mhz": 3800.0,
    "frequency_cap_mhz": 4800.0, "governor": "powersave"
  },
  "gpu": {
    "name": "NVIDIA GeForce RTX 4060 Laptop GPU", "vendor": "nvidia",
    "pdev": "0000:01:00.0", "process_percent": 67.8, "system_percent": 68.0,
    "memory_process_bytes": 2147000000, "memory_used_bytes": 2800000000,
    "memory_total_bytes": 8589934592, "temperature_c": 62.0,
    "frequency_mhz": 2100.0, "power_w": 45.2, "source": "nvidia-smi",
    "global_percent": 68.0, "global_temperature_c": 62.0, "global_frequency_mhz": 2100.0,
    "adapters": [{"name": "...", "vendor": "nvidia", "pdev": "...", "process_percent": 67.8, "system_percent": 68.0, "temperature_c": 62.0, "frequency_mhz": 2100.0}]
  },
  "memory": {
    "process_bytes": 6710000000, "process_percent": 20.3,
    "system_percent": 40.9,
    "system_used_bytes": 13200000000, "system_total_bytes": 33067139072,
    "system_available_bytes": 19179315200,
    "swap_total_bytes": 41657765888, "swap_used_bytes": 599212032
  },
  "disk": {
    "process_read_bps": 12800000, "process_write_bps": 1450000,
    "system_read_bps": 48200000, "system_write_bps": 9800000,
    "busy_percent": 4.2, "temperature_c": 43.9,
    "devices": [{"name": "nvme0n1", "model": "XG7000-2TB 2242", "temperature_c": 43.9, "sensor": "Composite", "source": "nvme"}],
    "paths": [{"path": "/", "total_bytes": 931000000000, "free_bytes": 412000000000, "used_bytes": 519000000000, "used_percent": 55.7}]
  },
  "network": {
    "rx_bps": 1600000, "tx_bps": 240000, "scope": "system",
    "interfaces": [{"name": "wlan0", "rx_bps": 1600000, "tx_bps": 240000}]
  },
  "display": {"name": "eDP-2", "width": 3072, "height": 1920, "logical_width": 2304, "logical_height": 1440, "refresh_hz": 165.0, "scale": 1.333, "x": 0, "y": 0},
  "fps": {
    "available": true, "value": 118.4, "frametime_ms": 8.44,
    "source": "probe", "api": "vulkan", "pid": 4242,
    "frames": 118, "age_ms": 12, "idle": false, "hint": null,
    "history": [118.2, 118.4, 118.6]
  },
  "errors": []
}
```

单位约定：

- CPU / GPU 百分比：`0–100`；进程 CPU 可以超过 100（多线程，和 `top` 一样）。
- 内存、显存、磁盘：字节。
- 磁盘吞吐：字节/秒。
- 分辨率：物理像素；`logical_*` 是除以 `scale` 后的逻辑像素。
- `fps.value` 是最近 `fps_window_s` 内帧间隔中位数的倒数，再做指数平滑；`idle` 表示超过 400 ms 没有新帧。
- `cpu.temperature_c`、`gpu.temperature_c`、`disk.temperature_c` 是设备级传感器读数；进程没有独立温度。`gpu.adapters[]` 保留每块显卡各自的温度/频率，便于区分 iGPU 与 dGPU。
- `cpu.frequency_mhz` 是各策略当前频率的平均值，`frequency_max_mhz` 是当前最高核，`frequency_cap_mhz` 是硬件上限。
- `disk.busy_percent` 是各整盘 `io_ticks` 增量除以时间后的最大值。
- `cpu.cores_percent` 是每个逻辑核心的整机占用百分比；焦点 CPU 由 `process_percent/100` 得到核心当量，与总核数 `cpu.cores` 一起显示。
- `network` 是整机统计（`scope: "system"`）；`network.process` 是焦点进程树的 TCP 统计（`scope: "process"`，`source: "ss"`），带 `sockets` 数量，单位字节/秒。

前端只依赖 `schema`、`generated_at` 和上述字段；缺字段时全部按“无数据”处理，不假设后端版本。

## 性能

- 默认 2 Hz；实测守护进程约 1–2% 单核（22 线程机器上约 1.2%）。
- 全局 GPU 的 fdinfo 估算：已知带 DRM fd 的进程每 3 秒采样一次，每 10 秒才完整遍历一次 `/proc`；焦点进程通过 hint 立即纳入。
- 温度 / 频率 / 盘温按 1 秒缓存，避免 2 Hz 重复读几十个 hwmon / cpufreq 文件。
- NVIDIA `pmon` 是慢查询，放在单独线程里，每 3 秒一次；主循环不等它。
- 焦点进程树的 fd 扫描只覆盖当前窗口子树；只有全局 GPU 估算需要周期性全进程发现。
- 探针每个呈现帧只做一次 `clock_gettime` 和几次共享内存写，正常游戏里开销可以忽略。

## 快捷键

- 统一入口 `Super+Alt+P` 打开独立 Overlay 快捷键面板（全屏高亮 + 按键卡片），面板获得键盘焦点后直接处理 `S` 设置、`O` 概览、`M/T` 合并/顺序、`J/K` 整行开关、数字详情和 Ctrl 开关。每个动作执行后自动关闭；`Super+Alt+C` 是系统级关闭键，任意焦点下都能关闭总览、设置和快捷键面板；点击背景也可关闭。
- 指标详情：子映射内 `1..6` 为整机，`Shift+1..6` 为焦点；`Ctrl+1..6` / `Ctrl+Shift+1..6` 切换焦点/整机显示项。具体绑定由 `hypr/fps-shortcuts.lua` 安装。

## 安全

- 守护进程不执行网络请求，不接受外部输入命令。
- `state.json` 由用户私有目录保护；探针文件同样 0600。
- 窗口标题、class、进程名都视为不可信文本：QML 里使用 `Text.PlainText`，共享 tooltip 先转义 `& < >`。
- 探针只拦截呈现调用计数，不读游戏内存；但第三方 Vulkan 层/预加载仍可能被反作弊拦截。
