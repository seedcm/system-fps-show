# system-info

[简体中文](README.md) | [English](README.en.md)

Two independent widgets for the Omarchy bar: **a global info in the top-right, a focused-window row in the bottom-left**. The global info covers CPU, GPU, memory, disk, network, temperatures and resolution; the focus info can show the focused process name, PID, CPU/temperature, GPU/temperature, network and live FPS, with independent name and PID toggles. Fullscreen mode shows only the focus info, overlaid in the top-right.

![Bar and system overview](docs/screenshot.png)

## Features

- **Split placement**: a global info in the top-right, a focus info in the bottom-left; two separate plugins that never squeeze each other.
- **Optional merged stacks**: merge both rows into one two-line widget and choose whether the global or focus info is on top; the focus bar hides and the font is compressed to fit the bar height.
- **Focus row**: optional focused-process name and PID, plus CPU usage + temperature, GPU usage + temperature, network and live FPS; name and PID have independent toggles.
- **Fixed columns, bar-native font**: every metric has a fixed pixel width (scaled with font size), so values never shift or overlap; the default font matches the bar font.
- **Focused-window FPS**: an OpenGL / Vulkan probe counts real presents, including Vulkan games under Steam / Proton. FPS is always the last item in the focus info.
- **Process-tree aggregation**: the focused window's process plus Wine/Proton children and launchers.
- **Global row**: CPU, package temperature, GPU, VRAM, temperature, clocks, power, disk throughput/busy/disk temperatures, memory, network and resolution.
- **System overview popup**: left-click either row to open the system overview in the top-right (CPU / GPU / disk / memory / network / resolution).
- **Configurable display**: Super+Alt+P opens a unified panel for row items, gap, font size, UI refresh interval and dock position.
- **Network**: system-wide rate in the global info; the focus info sums TCP socket counters from `ss -tinp` for the focused process tree and never falls back to system-wide numbers.
- **Temperatures**: CPU package, GPU and disk temperatures. These are device readings, not per-process shares.
- **Fullscreen focus-only overlay**: when a fullscreen window covers the bar, only the focus info is shown in the top-right corner on its own Overlay layer. It does not reserve space or take input, and it always keeps FPS even if FPS is hidden in the bar settings.
- **Yellow warnings**: any metric above its threshold gets a yellow background.
- **Low overhead**: the daemon reads `/proc`, DRM fdinfo, hwmon and Hyprland IPC directly; no per-tick shell polling. Full `/proc` GPU discovery runs rarely, temperatures are cached for a second, and the daemon measures around 1% of one core.

## Requirements

Linux + Python 3.10+. The daemon and CLI only need standard /proc and /sys; Omarchy (Hyprland + Omarchy shell) only affects the bar widgets. Optional: gcc + make for the FPS probes; iproute2 ss for per-process focus TCP; systemd user service for login autostart. Everything installs under the current user; no sudo.

```bash
git clone https://github.com/seedcm/system-info.git
cd system-info
./install.sh
```

Gitee mirror:

```bash
git clone https://gitee.com/seedcm/system-fps-show.git
```

The installer:

1. builds 64-bit and 32-bit OpenGL / Vulkan probes (skips gracefully when no compiler is available);
2. installs the daemon into `~/.local/lib/system-info`;
3. installs `system-info` and `system-info-launch`;
4. installs and starts `system-info.service` (systemd user service; skipped on non-systemd systems);
5. on Omarchy, installs two plugins: `seedcm.system-info` after the workspaces on the left, and `seedcm.system-info-global` at the start of the right section;
6. on Omarchy, idempotently appends the `Super+Alt+P/C` shortcuts to `~/.config/hypr/bindings.lua`.

Non-Omarchy distributions only need the daemon and CLI:

```bash
./install.sh --no-plugin              # daemon + CLI, probes optional
./install.sh --no-plugin --no-probes  # skip probe builds
~/.local/bin/system-info daemon &     # or use your init/service manager
```

Options:

```bash
./install.sh --no-plugin     # daemon and CLI only (non-Omarchy)
./install.sh --no-bar        # install the plugin, leave the bar layout alone
./install.sh --no-service    # do not enable/start the user service
./install.sh --no-probes     # skip probe builds (FPS only from MangoHud)
PREFIX=/opt ./install.sh      # custom prefix
```

Then check the installation:

```bash
system-info doctor
system-info status
```

### Supported Linux

- **Daemon / CLI**: any modern Linux with Python 3.10+ and /proc + /sys; no third-party Python dependencies.
- **Tested**: Arch Linux (Omarchy), Ubuntu and Fedora (CI matrix).
- **FPS probes**: need gcc/make; 64-bit only, or 32-bit when the toolchain exists.
- **Bar widgets**: Omarchy shell + Hyprland only; GNOME/KDE users can still use the CLI and daemon.
- **Per-process TCP**: needs iproute2 ss; without it focus network shows -- and other metrics keep working.
- **Service**: a systemd user service is installed when available; otherwise run `system-info daemon` under your init/service manager.

## Usage

### Bar

Two independent widgets:

**Top-right: global info** (`seedcm.system-info-global`)

```text
󰘚 23% 51°  󰟽 68% 62°  󰋊 55.3M/s 4% 44°  󰍛 12.3G/30.8G  󰛳 ↓1.5M/s ↑234K/s  󰍹 3072×1920@165
```

**Bottom-left: focus info** (`seedcm.system-info`)

```text
󰣆 eldenring.exe  󰟷 4242  󰘚 343% 51°  󰟽 68% 62°  󰛳 ↓1.5M/s ↑234K/s  󰓅 118
```

- **Global row**: system CPU + package temperature, GPU + temperature, disk I/O + busy + disk temperature, memory used/total, network, resolution/refresh rate.
- **Focus row**: focused-process name, PID, CPU + CPU temperature, GPU + GPU temperature, network and live FPS.
- The focus info's network is per-process TCP only (see “Network scope”).
- **Left-click either row**: open the system overview under the top-right row.
- **Super+Alt+P**: open the unified System Info panel (settings, overview and details).
- All columns have fixed widths (scaled with font size), so values never shift or overflow.

Open the overview from the CLI:

```bash
omarchy-shell seedcm.system-info toggle
omarchy-shell seedcm.system-info open
omarchy-shell seedcm.system-info close
```

### Unified panel and settings

Super+Alt+P opens the System Info panel:

![Unified panel](docs/shortcuts.png)

- The panel has Focus info / Global info / Views columns; ↑/↓ selects a row, ←/→ switches columns or adjusts a value, Enter enters edit/confirm, Esc cancels edit or closes.
- Every row shows its current state (on/off, value, order, dock); Enter shows a “◀ value ▶” edit state and a second Enter confirms. Arrow keys repeat while held.
- Settings cover both rows' items, merge mode/order, gap, font size, UI refresh and dock position.
- The right column holds the overview and global/focus detail entries; clicking a bar metric opens the overview at the pointer and shows that metric.
- No separate display-settings entry or duplicated rows: the panel opens only with Super+Alt+P.

### Warning thresholds

Each metric has its own threshold. When exceeded, its block turns yellow with dark text. Set a value to `0` to disable that warning.

Each plugin reads thresholds from its own shell.json entry: `seedcm.system-info-global` for the global info, `seedcm.system-info` for the focus info.

| Setting | Default | Plugin | Condition |
| --- | ---: | --- | --- |
| `warnCpu` | 90 | global | system CPU % |
| `warnProcessCpu` | 70 | focus | focused process CPU as a percentage of the whole machine (0–100) |



| `warnGpu` | 90 | both | system GPU % or focused process GPU % |
| `warnMem` | 90 | global | system memory used % |
| `warnTemp` | 80 | both | CPU / GPU / disk temperature, °C |
| `warnDisk` | 90 | global | system disk busy % |
| `warnNetMBps` | 0 | both | system network MiB/s; focus info uses focus TCP MiB/s; 0 = off |
| `warnFps` | 0 | focus | focused FPS below this value; 0 = off |

Focus CPU percent is `used core equivalents / total cores`: `7.1/22 32.3%` means 7.1 cores, 32.3% of a 22-core machine. The `710%` core-sum figure is shown only for context; `warnProcessCpu` uses the 0–100 normalized percentage.
The focus CPU block shows `core equivalent / total cores + process percent`, for example `12/22 1200%` means 12 cores used and 1200% process CPU. Clicking CPU detail lists each core's system utilization. The focus GPU block shows `focus GPU% / global GPU%`.
CPU temperature is the `coretemp` `Package id 0` package sensor and is device-wide, not a per-process temperature. A focused process can be idle while background work keeps the package hot; the detail view labels the sensor.

```bash
# global info
omarchy bar set seedcm.system-info-global warnCpu 80
omarchy bar set seedcm.system-info-global warnGpu 85
omarchy bar set seedcm.system-info-global warnMem 85
omarchy bar set seedcm.system-info-global warnTemp 75
omarchy bar set seedcm.system-info-global warnDisk 80
omarchy bar set seedcm.system-info-global warnNetMBps 10

# focus info
omarchy bar set seedcm.system-info warnProcessCpu 250
omarchy bar set seedcm.system-info warnGpu 85
omarchy bar set seedcm.system-info warnTemp 75
omarchy bar set seedcm.system-info warnNetMBps 10
omarchy bar set seedcm.system-info warnFps 30
```

Thresholds live in the plugin entry in `~/.config/omarchy/shell.json` and hot-reload.

### Fullscreen

A fullscreen window normally covers the bar. The focus plugin then shows only the focus info in a small top-right overlay on its own `WlrLayer.Overlay` surface; the global info is hidden. FPS is always kept, even if it is hidden in the bar settings. It reserves no space and takes no input, and disappears when fullscreen ends.

![Fullscreen overlay](docs/fullscreen.png)

### Network scope

The global info uses `/proc/net/dev`.

The focus info does not use the system-wide number. It reads TCP socket `bytes_sent` / `bytes_received` from `ss -tinp`, sums only sockets owned by the focused process tree, and derives a rate from the delta. If there is no focused TCP socket, `ss` is unavailable, or access is denied, it shows `--` instead of falling back to the global rate.

Limitation: UDP / QUIC has no per-process byte counter here; TCP is covered. A socket shared by several processes is counted once under the first PID.

Association rule: start at the window PID, ascend through parents running the same executable to the application root, then collect all its descendants. Intersect that set with the PIDs that own TCP sockets in `ss -tinp`; only those network processes are summed. This covers Chromium renderer/sibling network services and Steam's sandboxed network process. The tree is built from PPid in `/proc/*/stat`, not `/proc/<pid>/children`.

Virtual-machine windows (`virt-manager` / `virt-viewer` / `remote-viewer`) use the domain from the title to match QEMU `-name guest=<domain>`, adding the matching `qemu-system-*` process and its network sockets. With QEMU user-mode networking, guest TCP connections appear as QEMU host sockets; TAP/bridge backends without host sockets cannot be counted this way.

### Game FPS: Steam launch options

The system does not expose “frames presented by this window” generally, so the probe must be loaded at launch time.

Steam → game → Properties → Launch Options:

```text
system-info-launch %command%
```

It sets `LD_PRELOAD` for EGL/GLX and `VK_LAYER_PATH` + `VK_INSTANCE_LAYERS` for the Vulkan layer, and auto-detects 32-bit games. Force it if detection fails:

```bash
SYSTEM_INFO_32=1 system-info-launch %command%
```

Native games:

```bash
system-info-launch ./MyGame
```

Apps started without `system-info-launch` show `--` instead of a made-up number. This is intentional.

> Anti-cheat note: third-party Vulkan layers / `LD_PRELOAD` may conflict with anti-cheat. Use it for single-player/offline games only.

### CLI

```bash
system-info status              # readable snapshot
system-info status --json       # raw state.json
system-info doctor              # install / Hyprland / GPU / thermal / probe / bar checks
system-info daemon --once       # one sample, printed as JSON
system-info preview             # write mock state for UI work (stop the service first)
system-info preview --clear
system-info config --init       # create the config file
```

Service:

```bash
systemctl --user restart system-info
systemctl --user status system-info
journalctl --user -u system-info -f
```

## Configuration

`~/.config/system-info/config.json` (all optional):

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
| FPS | OpenGL / Vulkan probes (`/dev/shm/system-info/<pid>-<api>.bin`), then MangoHud logs |
| CPU | `/proc/stat`, `/proc/<pid>/stat`, `/proc/<pid>/status` |
| CPU temperature / clocks | `/sys/class/hwmon`, `/sys/devices/system/cpu/cpufreq` |
| GPU (Intel / AMD) | `drm-engine-*` deltas in `/proc/<pid>/fdinfo`; all-process fdinfo estimate for system utilisation; hwmon/sysfs temperatures and clocks |
| GPU (NVIDIA) | `nvidia-smi` (utilisation, VRAM, temperature, clocks, power) and `nvidia-smi pmon` (per process) |
| Memory | `/proc/meminfo`, `/proc/<pid>/status` |
| Disk | `/proc/diskstats`, `/proc/<pid>/io`, `statvfs`, `nvme` / `drivetemp` hwmon |
| Network | `ss -tinp` TCP counters per focused PID; `/proc/net/dev` for the global info |
| Fullscreen overlay | The focus plugin's separate `WlrLayer.Overlay` PanelWindow (focus info only) |

State file: `$XDG_RUNTIME_DIR/system-info/state.json`. Field reference: [docs/architecture.md](docs/architecture.md).

## Troubleshooting

```bash
system-info doctor
journalctl --user -u system-info -f
```

- **No focus info**: `omarchy bar put seedcm.system-info --section left --after omarchy.workspaces`.
- **No global info**: `omarchy bar put seedcm.system-info-global --section right --index 0`.
- **Wrong placement**: `omarchy bar move seedcm.system-info --section left --after omarchy.workspaces` and `omarchy bar move seedcm.system-info-global --section right --index 0`.
- **“Background service is not running”**: `systemctl --user start system-info`.
- **FPS stays at `--`**:
  1. launch the game with `system-info-launch %command%`;
  2. `ls /dev/shm/system-info/` should contain `<pid>-vulkan.bin` or `<pid>-opengl.bin`;
  3. use `VK_LOADER_DEBUG=error system-info-launch %command%` to inspect layer loading;
  4. anti-cheat may block injection in online games; that is expected.
- **GPU shows `--`**: the focused process may simply not use the GPU. Global NVIDIA data comes from `nvidia-smi`; Intel/AMD global utilisation is an fdinfo estimate.
- **Temperature shows `--`**: that device exposes no hwmon sensor; common for Intel iGPUs.
- **No overlay in fullscreen**: make sure the installed plugin is the current one and `acceptsUnderFullscreen` was not removed.
- **Popup shows stale content**: run `omarchy-shell shell reloadPlugins`, or `omarchy restart shell`.

## Uninstall

```bash
./uninstall.sh           # keep ~/.config/system-info
./uninstall.sh --purge   # remove config too
```

## Development

```text
bin/system-info           CLI / daemon entry point
bin/system-info-launch         launch a game with the probes
probe/                 C probes: OpenGL preload + Vulkan layer
plugin/                bottom-left focus-row plugin (BarWidget.qml + i18n)
plugin-global/         top-right global-row plugin (BarWidget.qml + i18n)
src/system_info/   daemon, /proc, GPU, thermal, FPS aggregation
docs/                  architecture and FPS notes (Chinese)
tests/                 Python unit tests
```

```bash
make probe        # 64-bit probes
make probe32      # 32-bit probes
make test         # unit tests
./bin/system-info daemon --once
omarchy plugin validate ~/.config/omarchy/plugins/seedcm.system-info
omarchy agent look plugin ~/.config/omarchy/plugins/seedcm.system-info
```

Probe internals: [docs/fps.md](docs/fps.md). State schema and architecture: [docs/architecture.md](docs/architecture.md).

## License

MIT. See [LICENSE](LICENSE).
