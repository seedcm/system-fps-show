# system-fps-show

[简体中文](README.md) | [English](README.en.md)

Two independent widgets for the Omarchy bar: **a global row in the top-right, a focused-window row in the bottom-left**. The global row covers CPU, GPU, memory, disk, network, temperatures and resolution; the focus row can show the focused process name, PID, CPU/temperature, GPU/temperature, network and live FPS, with independent name and PID toggles. Fullscreen mode shows only the focus row, overlaid in the top-right.

![Bar and system overview](docs/screenshot.png)

## Features

- **Split placement**: a global row in the top-right, a focus row in the bottom-left; two separate plugins that never squeeze each other.
- **Optional merged stacks**: merge both rows into one two-line widget and choose whether the global or focus row is on top; the focus bar hides and the font is compressed to fit the bar height.
- **Focus row**: optional focused-process name and PID, plus CPU usage + temperature, GPU usage + temperature, network and live FPS; name and PID have independent toggles.
- **Fixed columns, bar-native font**: every metric has a fixed pixel width (scaled with font size), so values never shift or overlap; the default font matches the bar font.
- **Focused-window FPS**: an OpenGL / Vulkan probe counts real presents, including Vulkan games under Steam / Proton. FPS is always the last item in the focus row.
- **Process-tree aggregation**: the focused window's process plus Wine/Proton children and launchers.
- **Global row**: CPU, package temperature, GPU, VRAM, temperature, clocks, power, disk throughput/busy/disk temperatures, memory, network and resolution.
- **System overview popup**: left-click either row to open the system overview in the top-right (CPU / GPU / disk / memory / network / resolution).
- **Configurable display**: right-click either row to choose which items each row shows, plus gap, font size, UI refresh interval and left/right dock.
- **Network**: system-wide rate in the global row; the focus row sums TCP socket counters from `ss -tinp` for the focused process tree and never falls back to system-wide numbers.
- **Temperatures**: CPU package, GPU and disk temperatures. These are device readings, not per-process shares.
- **Fullscreen focus-only overlay**: when a fullscreen window covers the bar, only the focus row is shown in the top-right corner on its own Overlay layer. It does not reserve space or take input, and it always keeps FPS even if FPS is hidden in the bar settings.
- **Yellow warnings**: any metric above its threshold gets a yellow background.
- **Low overhead**: the daemon reads `/proc`, DRM fdinfo, hwmon and Hyprland IPC directly; no per-tick shell polling. Full `/proc` GPU discovery runs rarely, temperatures are cached for a second, and the daemon measures around 1% of one core.

## Requirements

Omarchy (Hyprland + Omarchy shell), Python 3.10+, gcc, make and iproute2 (ss is used for per-process TCP in the focus row). Everything installs under the current user; no sudo.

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
5. installs two plugins: `seedcm.system-fps-show` after the workspaces on the left, and `seedcm.system-fps-show-global` at the start of the right section;
6. idempotently appends the `Super+Alt+…` shortcuts to `~/.config/hypr/bindings.lua`.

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

Two independent widgets:

**Top-right: global row** (`seedcm.system-fps-show-global`)

```text
󰘚 23% 51°  󰟽 68% 62°  󰋊 55.3M/s 4% 44°  󰍛 12.3G/30.8G  󰛳 ↓1.5M/s ↑234K/s  󰍹 3072×1920@165
```

**Bottom-left: focus row** (`seedcm.system-fps-show`)

```text
󰣆 eldenring.exe  󰟷 4242  󰘚 343% 51°  󰟽 68% 62°  󰛳 ↓1.5M/s ↑234K/s  󰓅 118
```

- **Global row**: system CPU + package temperature, GPU + temperature, disk I/O + busy + disk temperature, memory used/total, network, resolution/refresh rate.
- **Focus row**: focused-process name, PID, CPU + CPU temperature, GPU + GPU temperature, network and live FPS.
- The focus row's network is per-process TCP only (see “Network scope”).
- **Left-click either row**: open the system overview under the top-right row.
- **Right-click either row**: open the display settings.
- All columns have fixed widths (scaled with font size), so values never shift or overflow.

Open the overview from the CLI:

```bash
omarchy-shell seedcm.system-fps-show toggle
omarchy-shell seedcm.system-fps-show open
omarchy-shell seedcm.system-fps-show close
```

### Display settings

Right-click the global or focus row to open the shared settings menu:

![Display settings](docs/settings.png)

Merged two-line mode (focus on top shown):

![Merged rows](docs/merged.png)

- **Global row items**: CPU, GPU, disk, memory, network and resolution, each toggleable.
- **Focus row items**: name, PID, CPU, GPU, network and FPS, each toggleable; the fullscreen HUD always keeps FPS.
- **Merge toggle**: merge both rows into one stacked widget, hide the focus bar, and choose global-on-top or focus-on-top. Merged mode immediately switches the menu to shared appearance (one gap/font/refresh for both rows) and compresses line height to fit the bar.
- **Row switches**: the focus row and global row can be independently turned off; in merged mode only that row disappears and the other remains.
- **Split mode**: left and right rows each have their own item visibility, gap, font size and UI refresh. Merged mode uses one shared appearance so both rows stay consistent.
- **Row switches**: each row has its own “Show focus row / Show global row” switch.
- **Gap / font / UI refresh**: stored per row; when font size is unset it follows the bar font (`Style.font.body`, currently 14 px); UI refresh only controls how often the plugin reads `state.json`, while the daemon still samples at 500 ms.
- **Dock**: each row can independently dock after the workspaces on the left or at the start of the right section.

Each row stores its settings in its own plugin entry in `~/.config/omarchy/shell.json` and hot-reloads. They can be set independently from the CLI:

```bash
omarchy bar set seedcm.system-fps-show fontSize 14 --json
omarchy bar set seedcm.system-fps-show gap 6 --json
omarchy bar set seedcm.system-fps-show-global fontSize 12 --json
omarchy bar set seedcm.system-fps-show-global showMem false --json
```

Restore the placement if it was moved:

```bash
omarchy bar move seedcm.system-fps-show --section left --after omarchy.workspaces
omarchy bar move seedcm.system-fps-show-global --section right --index 0
```

### Click for details

Left-click a specific metric in either row (CPU, GPU, disk, memory, network, resolution, name, PID or FPS) to open the overview with a highlighted detail card underneath; clicking the row background opens the overview only.

![Metric detail](docs/detail.png)

### Keyboard shortcuts

There is one entry key that opens a full-screen FPS shortcut panel, then a second-level key map. The installer writes it idempotently to `~/.config/hypr/bindings.lua`:

| Key | Action |
| --- | --- |
| `Super+Alt+P` | Open the FPS shortcut panel |
| `S` | Open display settings |
| `O` | Open system overview |
| `M / T` | Toggle merged rows / swap order |
| `J / K` | Toggle focus row / global row |
| `1…6` | Global CPU/GPU/disk/memory/network/resolution detail |
| `Shift+1…6` | Focus name/PID/CPU/GPU/network/FPS detail |
| `Ctrl+1…6` | Toggle focus row items |
| `Ctrl+Shift+1…6` | Toggle global row items |
| `Super+Alt+C` | Close any open FPS info view |

After the entry key, the whole screen is dimmed with an accent highlight and a shortcut card. Each command runs once and closes the panel. Press `Super+Alt+C`, or click the background/the close button to close it.

![Shortcut overlay](docs/shortcuts.png)

The entry is `Super+Alt+P`, so it does not collide with the system `Super+Alt+F` (full width). Shortcut keys only exist while the panel is open. The same hint appears at the bottom of the overview and settings popups; `Super+Alt+C` is a system-wide close key that does not need window focus.

### Warning thresholds

Each metric has its own threshold. When exceeded, its block turns yellow with dark text. Set a value to `0` to disable that warning.

Each plugin reads thresholds from its own shell.json entry: `seedcm.system-fps-show-global` for the global row, `seedcm.system-fps-show` for the focus row.

| Setting | Default | Plugin | Condition |
| --- | ---: | --- | --- |
| `warnCpu` | 90 | global | system CPU % |
| `warnProcessCpu` | 70 | focus | focused process CPU as a percentage of the whole machine (0–100) |

Focus CPU percent is `used core equivalents / total cores`: `7.1/22 32.3%` means 7.1 cores, 32.3% of a 22-core machine. The `710%` core-sum figure is shown only for context; `warnProcessCpu` uses the 0–100 normalized percentage.

The focus CPU block shows `core equivalent / total cores + process percent`, for example `12/22 1200%` means 12 cores used and 1200% process CPU. Clicking CPU detail lists each core's system utilization. The focus GPU block shows `focus GPU% / global GPU%`.

CPU temperature is the `coretemp` `Package id 0` package sensor and is device-wide, not a per-process temperature. A focused process can be idle while background work keeps the package hot; the detail view labels the sensor.
| `warnGpu` | 90 | both | system GPU % or focused process GPU % |
| `warnMem` | 90 | global | system memory used % |
| `warnTemp` | 80 | both | CPU / GPU / disk temperature, °C |
| `warnDisk` | 90 | global | system disk busy % |
| `warnNetMBps` | 0 | both | system network MiB/s; focus row uses focus TCP MiB/s; 0 = off |
| `warnFps` | 0 | focus | focused FPS below this value; 0 = off |

```bash
# global row
omarchy bar set seedcm.system-fps-show-global warnCpu 80
omarchy bar set seedcm.system-fps-show-global warnGpu 85
omarchy bar set seedcm.system-fps-show-global warnMem 85
omarchy bar set seedcm.system-fps-show-global warnTemp 75
omarchy bar set seedcm.system-fps-show-global warnDisk 80
omarchy bar set seedcm.system-fps-show-global warnNetMBps 10

# focus row
omarchy bar set seedcm.system-fps-show warnProcessCpu 250
omarchy bar set seedcm.system-fps-show warnGpu 85
omarchy bar set seedcm.system-fps-show warnTemp 75
omarchy bar set seedcm.system-fps-show warnNetMBps 10
omarchy bar set seedcm.system-fps-show warnFps 30
```

Thresholds live in the plugin entry in `~/.config/omarchy/shell.json` and hot-reload.

### Fullscreen

A fullscreen window normally covers the bar. The focus plugin then shows only the focus row in a small top-right overlay on its own `WlrLayer.Overlay` surface; the global row is hidden. FPS is always kept, even if it is hidden in the bar settings. It reserves no space and takes no input, and disappears when fullscreen ends.

![Fullscreen overlay](docs/fullscreen.png)

### Network scope

The global row uses `/proc/net/dev`.

The focus row does not use the system-wide number. It reads TCP socket `bytes_sent` / `bytes_received` from `ss -tinp`, sums only sockets owned by the focused process tree, and derives a rate from the delta. If there is no focused TCP socket, `ss` is unavailable, or access is denied, it shows `--` instead of falling back to the global rate.

Limitation: UDP / QUIC has no per-process byte counter here; TCP is covered. A socket shared by several processes is counted once under the first PID.

Association rule: start at the window PID, ascend through parents running the same executable to the application root, then collect all its descendants. Intersect that set with the PIDs that own TCP sockets in `ss -tinp`; only those network processes are summed. This covers Chromium renderer/sibling network services and Steam's sandboxed network process. The tree is built from PPid in `/proc/*/stat`, not `/proc/<pid>/children`.

Virtual-machine windows (`virt-manager` / `virt-viewer` / `remote-viewer`) use the domain from the title to match QEMU `-name guest=<domain>`, adding the matching `qemu-system-*` process and its network sockets. With QEMU user-mode networking, guest TCP connections appear as QEMU host sockets; TAP/bridge backends without host sockets cannot be counted this way.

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
| Network | `ss -tinp` TCP counters per focused PID; `/proc/net/dev` for the global row |
| Fullscreen overlay | The focus plugin's separate `WlrLayer.Overlay` PanelWindow (focus row only) |

State file: `$XDG_RUNTIME_DIR/system-fps-show/state.json`. Field reference: [docs/architecture.md](docs/architecture.md).

## Troubleshooting

```bash
fps-show doctor
journalctl --user -u system-fps-show -f
```

- **No focus row**: `omarchy bar put seedcm.system-fps-show --section left --after omarchy.workspaces`.
- **No global row**: `omarchy bar put seedcm.system-fps-show-global --section right --index 0`.
- **Wrong placement**: `omarchy bar move seedcm.system-fps-show --section left --after omarchy.workspaces` and `omarchy bar move seedcm.system-fps-show-global --section right --index 0`.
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
plugin/                bottom-left focus-row plugin (BarWidget.qml + i18n)
plugin-global/         top-right global-row plugin (BarWidget.qml + i18n)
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
