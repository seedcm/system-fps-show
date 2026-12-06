# system-fps-show

[简体中文](README.md) | [English](README.en.md)

A two-line live monitor for the Omarchy bar: **the top row is the whole machine, the bottom row is the focused window/process**. CPU, GPU, memory, disk, network, temperatures, FPS and resolution; a separate overlay also stays above fullscreen apps.

![Bar and details popup](docs/screenshot.png)

## Features

- **Two distinct rows**: global metrics on top, focused-window/process metrics below.
- **Fixed columns on the left**: every metric has a fixed pixel width, so values never shift the row; the widget sits after the workspaces on the left side of the bar.
- **FPS is last**: the focused window's live FPS is the final bottom-row item and never gets pushed out by a long process name or resolution.
- **Focused-window FPS**: an OpenGL / Vulkan probe counts real presents, including Vulkan games under Steam / Proton.
- **Process-tree aggregation**: the focused window's process plus Wine/Proton children and launchers.
- **CPU**: system CPU + package temperature; focused process CPU, threads and load.
- **GPU**: Intel / AMD per-process time from DRM fdinfo, plus an approximated whole-GPU busy time from all fdinfo; NVIDIA through `nvidia-smi` and `pmon`. Temperature, clocks, VRAM and power where the driver exposes them.
- **Memory**: system used / total; focused process RSS and share; swap.
- **Disk**: system throughput, busy ratio, per-NVMe/SATA temperatures, mount usage; focused process I/O.
- **Network**: system-wide receive / transmit rate. Per-process network is not available without root/eBPF; see below.
- **Temperatures**: CPU package, GPU and disk temperatures in the global row. These are device readings, not per-process shares.
- **Fullscreen overlay**: when a fullscreen window covers the bar, a compact overlay is shown in the top-right corner on its own Overlay layer. It does not reserve space or take input.
- **Yellow warnings**: any metric above its threshold gets a yellow background.
- **Low overhead**: the daemon reads `/proc`, DRM fdinfo, hwmon and Hyprland IPC directly; no per-tick shell polling. Full `/proc` GPU discovery runs rarely, temperatures are cached for a second, and the daemon measures around 1% of one core.

## Requirements

Omarchy (Hyprland + Omarchy shell), Python 3.10+, gcc and make. Everything installs under the current user; no sudo.

```bash
git clone https://github.com/seedcm/system-fps-show.git
cd system-fps-show
./install.sh
```

Gitee mirror:

```bash
git clone https://gitee.com/seedcm/system-fps-show.git
```

The installer:

1. builds 64-bit and 32-bit OpenGL / Vulkan probes;
2. installs the daemon into `~/.local/lib/system-fps-show`;
3. installs `fps-show` and `fps-launch`;
4. installs and starts `system-fps-show.service` (systemd user service);
5. installs the `seedcm.system-fps-show` plugin on the left of the bar, after the workspaces (more room there).

Options:

```bash
./install.sh --no-plugin     # daemon and probes only
./install.sh --no-bar        # install the plugin, leave the bar layout alone
./install.sh --no-service    # do not enable/start the user service
./install.sh --no-probes     # skip probe builds (FPS only from MangoHud)
PREFIX=/opt ./install.sh      # custom prefix
```

Then check the installation:

```bash
fps-show doctor
fps-show status
```

## Usage

### Bar

Two fixed rows on the left of the bar, after the workspaces:

```text
󰘚 23% 51°  󰟽 68% 62°  󰋊 55.3M/s 4% 44°  󰍛 12.3G/30.8G  󰛳 ↓1.5M/s ↑234K/s  󰍹 3072×1920@165
󰣆 eldenring.exe 4242  󰘚 343%  󰟽 68% 2.0G  󰋊 13.6M/s  󰍛 6.2G  󰛳 —  󰍹 3072×1920  󰓅 118
```

- **Top (global)**: system CPU + package temperature, system GPU + temperature, system disk I/O + busy + disk temperature, memory used/total, network, display resolution and refresh rate.
- **Bottom (focused)**: process name + PID, process CPU, process GPU (with process VRAM when known), process disk I/O, process memory, window resolution and the focused window's live FPS last. Columns have fixed widths so values never shift the layout.
- Left click opens the details popup; right click refreshes immediately.

Toggle the popup from the command line:

```bash
omarchy-shell seedcm.system-fps-show toggle
omarchy-shell seedcm.system-fps-show open
omarchy-shell seedcm.system-fps-show close
```

Show only the global row:

```bash
omarchy bar set seedcm.system-fps-show compact true
```

### Warning thresholds

Each metric has its own threshold. When exceeded, its block turns yellow with dark text. Set a value to `0` to disable that warning.

| Setting | Default | Condition |
| --- | ---: | --- |
| `warnCpu` | 90 | system CPU % |
| `warnProcessCpu` | 300 | focused process CPU % (multi-core sum, can exceed 100) |
| `warnGpu` | 90 | system GPU % or focused process GPU % |
| `warnMem` | 90 | system memory used %, or focused process share |
| `warnTemp` | 80 | CPU / GPU / disk temperature, °C |
| `warnDisk` | 90 | system disk busy % |
| `warnDiskMBps` | 100 | focused process disk I/O, MiB/s |
| `warnNetMBps` | 0 | system network total, MiB/s; 0 = off |
| `warnFps` | 0 | focused FPS below this value; 0 = off |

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

Thresholds live in the plugin entry in `~/.config/omarchy/shell.json` and hot-reload.

### Fullscreen

A fullscreen window normally covers the bar. The plugin then shows a small top-right overlay on its own `WlrLayer.Overlay` surface with the same two rows. It reserves no space and takes no input; it disappears when fullscreen ends.

![Fullscreen overlay](docs/fullscreen.png)

### Network scope

The global row uses `/proc/net/dev` and sums physical interfaces (skipping `lo` and container bridges such as `veth`, `docker` and `br-`).

The focused row shows `—` for network. Linux has no generic per-process byte counter without root/eBPF: `/proc/<pid>/net/dev` is per network namespace, not per process. Doing it properly needs eBPF or nethogs, usually with root. This project does not present the system number as if it were the process number.

### Game FPS: Steam launch options

The system does not expose “frames presented by this window” generally, so the probe must be loaded at launch time.

Steam → game → Properties → Launch Options:

```text
fps-launch %command%
```

It sets `LD_PRELOAD` for EGL/GLX and `VK_LAYER_PATH` + `VK_INSTANCE_LAYERS` for the Vulkan layer, and auto-detects 32-bit games. Force it if detection fails:

```bash
FPS_SHOW_32=1 fps-launch %command%
```

Native games:

```bash
fps-launch ./MyGame
```

Apps started without `fps-launch` show `--` instead of a made-up number. This is intentional.

> Anti-cheat note: third-party Vulkan layers / `LD_PRELOAD` may conflict with anti-cheat. Use it for single-player/offline games only.

### CLI

```bash
fps-show status              # readable snapshot
fps-show status --json       # raw state.json
fps-show doctor              # install / Hyprland / GPU / thermal / probe / bar checks
fps-show daemon --once       # one sample, printed as JSON
fps-show preview             # write mock state for UI work (stop the service first)
fps-show preview --clear
fps-show config --init       # create the config file
```

Service:

```bash
systemctl --user restart system-fps-show
systemctl --user status system-fps-show
journalctl --user -u system-fps-show -f
```

## Configuration

`~/.config/system-fps-show/config.json` (all optional):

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

| Key | Meaning |
| --- | --- |
| `interval_ms` | sampling / state write interval, 100–5000 |
| `fps_window_s` | FPS averaging window, 0.25–5 s |
| `fps_history` | number of FPS history bars in the popup |
| `disk_paths` | mount points shown in the popup, e.g. `["/", "/DATA"]` |
| `enable_mangohud` | read a live MangoHud log as an FPS fallback |
| `enable_nvidia` | start the `nvidia-smi` sampler |
| `process_subtree` | aggregate the focused window's child processes |

Restart the service after changing it.

## Data sources

| Metric | Source |
| --- | --- |
| Focused window, window size, display | Hyprland command socket |
| FPS | OpenGL / Vulkan probes (`/dev/shm/system-fps-show/<pid>-<api>.bin`), then MangoHud logs |
| CPU | `/proc/stat`, `/proc/<pid>/stat`, `/proc/<pid>/status` |
| CPU temperature / clocks | `/sys/class/hwmon`, `/sys/devices/system/cpu/cpufreq` |
| GPU (Intel / AMD) | `drm-engine-*` deltas in `/proc/<pid>/fdinfo`; all-process fdinfo estimate for system utilisation; hwmon/sysfs temperatures and clocks |
| GPU (NVIDIA) | `nvidia-smi` (utilisation, VRAM, temperature, clocks, power) and `nvidia-smi pmon` (per process) |
| Memory | `/proc/meminfo`, `/proc/<pid>/status` |
| Disk | `/proc/diskstats`, `/proc/<pid>/io`, `statvfs`, `nvme` / `drivetemp` hwmon |
| Network | `/proc/net/dev` (system-wide) |
| Fullscreen overlay | A separate `WlrLayer.Overlay` PanelWindow |

State file: `$XDG_RUNTIME_DIR/system-fps-show/state.json`. Field reference: [docs/architecture.md](docs/architecture.md).

## Troubleshooting

```bash
fps-show doctor
journalctl --user -u system-fps-show -f
```

- **No widget on the bar**: `omarchy bar put seedcm.system-fps-show --section left --after omarchy.workspaces`.
- **Widget in the wrong place**: `omarchy bar move seedcm.system-fps-show --section left --after omarchy.workspaces`.
- **“Background service is not running”**: `systemctl --user start system-fps-show`.
- **FPS stays at `--`**:
  1. launch the game with `fps-launch %command%`;
  2. `ls /dev/shm/system-fps-show/` should contain `<pid>-vulkan.bin` or `<pid>-opengl.bin`;
  3. use `VK_LOADER_DEBUG=error fps-launch %command%` to inspect layer loading;
  4. anti-cheat may block injection in online games; that is expected.
- **GPU shows `--`**: the focused process may simply not use the GPU. Global NVIDIA data comes from `nvidia-smi`; Intel/AMD global utilisation is an fdinfo estimate.
- **Temperature shows `--`**: that device exposes no hwmon sensor; common for Intel iGPUs.
- **No overlay in fullscreen**: make sure the installed plugin is the current one and `acceptsUnderFullscreen` was not removed.
- **Popup shows stale content**: run `omarchy-shell shell reloadPlugins`, or `omarchy restart shell`.

## Uninstall

```bash
./uninstall.sh           # keep ~/.config/system-fps-show
./uninstall.sh --purge   # remove config too
```

## Development

```text
bin/fps-show           CLI / daemon entry point
bin/fps-launch         launch a game with the probes
probe/                 C probes: OpenGL preload + Vulkan layer
plugin/                Omarchy bar plugin (BarWidget.qml + i18n)
src/system_fps_show/   daemon, /proc, GPU, thermal, FPS aggregation
docs/                  architecture and FPS notes (Chinese)
tests/                 Python unit tests
```

```bash
make probe        # 64-bit probes
make probe32      # 32-bit probes
make test         # unit tests
./bin/fps-show daemon --once
omarchy plugin validate ~/.config/omarchy/plugins/seedcm.system-fps-show
omarchy agent look plugin ~/.config/omarchy/plugins/seedcm.system-fps-show
```

Probe internals: [docs/fps.md](docs/fps.md). State schema and architecture: [docs/architecture.md](docs/architecture.md).

## License

MIT. See [LICENSE](LICENSE).
