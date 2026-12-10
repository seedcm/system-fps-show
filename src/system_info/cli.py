"""system-info: daemon, status, doctor and preview helpers."""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import time
from typing import Any

from . import __version__, paths
from .collector import Collector
from .daemon import run_daemon
from .mock import build_mock_state
from .util import atomic_write_json, read_text


def human_bytes(value: float | int | None, digits: int = 1) -> str:
    if value is None:
        return "-"
    number = float(value)
    for unit in ("B", "KiB", "MiB", "GiB", "TiB"):
        if abs(number) < 1024 or unit == "TiB":
            return f"{number:.{digits}f} {unit}"
        number /= 1024
    return f"{number:.{digits}f} TiB"


def human_rate(value: float | int | None) -> str:
    return f"{human_bytes(value)}/s" if value is not None else "-"


def load_state(max_age: float = 8.0) -> tuple[dict[str, Any] | None, bool]:
    try:
        with open(paths.state_path(), "r", encoding="utf-8") as handle:
            state = json.load(handle)
    except (OSError, ValueError):
        return (None, False)
    if not isinstance(state, dict):
        return (None, False)
    age = time.time() - float(state.get("generated_at") or 0)
    return (state, age <= max_age)


def pretty(state: dict[str, Any]) -> str:
    window = state.get("window") or {}
    process = state.get("process") or {}
    cpu = state.get("cpu") or {}
    gpu = state.get("gpu") or {}
    memory = state.get("memory") or {}
    disk = state.get("disk") or {}
    network = state.get("network") or {}
    display = state.get("display") or {}
    fps = state.get("fps") or {}
    lines: list[str] = []
    title = window.get("title") or window.get("class") or "桌面"
    cls = window.get("class") or "-"
    lines.append(f"Window   {title}  ({cls}, pid {window.get('pid') or '-'})")
    if fps.get("available"):
        source = fps.get("source") or "-"
        api = fps.get("api")
        source = f"{source}/{api}" if api else source
        lines.append(
            f"FPS      {fps.get('value')} fps   {fps.get('frametime_ms')} ms   {source}"
        )
    else:
        lines.append("FPS      unavailable" + (" (launch with system-info-launch)" if fps.get("hint") else ""))
    cpu_line = (
        f"CPU      {cpu.get('process_percent', 0)}% process   "
        f"{cpu.get('system_percent', 0)}% system"
    )
    if cpu.get("temperature_c") is not None:
        cpu_line += f"   {cpu['temperature_c']}°C"
    if cpu.get("frequency_max_mhz"):
        cpu_line += f"   {cpu['frequency_max_mhz']:.0f} MHz"
        if cpu.get("frequency_cap_mhz"):
            cpu_line += f" (max {cpu['frequency_cap_mhz']:.0f})"
    cpu_line += f"   load {', '.join(map(str, cpu.get('load') or []))}"
    lines.append(cpu_line)

    gpu_process = gpu.get("process_percent")
    gpu_line = f"GPU      {gpu_process}% process" if gpu_process is not None else "GPU      — process"
    if gpu.get("name"):
        gpu_line += f"   {gpu['name']}"
    if gpu.get("system_percent") is not None:
        gpu_line += f"   {gpu['system_percent']}% device"
    if gpu.get("temperature_c") is not None:
        gpu_line += f"   {gpu['temperature_c']}°C"
    if gpu.get("frequency_mhz"):
        gpu_line += f"   {gpu['frequency_mhz']:.0f} MHz"
    if gpu.get("power_w") is not None:
        gpu_line += f"   {gpu['power_w']:.1f} W"
    lines.append(gpu_line)

    memory_line = (
        f"Memory   {human_bytes(memory.get('process_bytes'))} process   "
        f"{human_bytes(memory.get('system_used_bytes'))} / {human_bytes(memory.get('system_total_bytes'))}"
    )
    if memory.get("process_percent") is not None:
        memory_line += f"   {memory['process_percent']}%"
    if memory.get("swap_total_bytes"):
        memory_line += (
            f"   swap {human_bytes(memory.get('swap_used_bytes'))}"
            f" / {human_bytes(memory.get('swap_total_bytes'))}"
        )
    lines.append(memory_line)

    disk_line = (
        f"Disk     R {human_rate(disk.get('system_read_bps'))}   "
        f"W {human_rate(disk.get('system_write_bps'))}   "
        f"process R {human_rate(disk.get('process_read_bps'))} W {human_rate(disk.get('process_write_bps'))}"
    )
    if disk.get("busy_percent") is not None:
        disk_line += f"   busy {disk['busy_percent']}%"
    if disk.get("temperature_c") is not None:
        disk_line += f"   {disk['temperature_c']}°C"
    lines.append(disk_line)
    net_line = (
        f"Network  ↓ {human_rate(network.get('rx_bps'))}   "
        f"↑ {human_rate(network.get('tx_bps'))}"
    )
    if network.get("interfaces"):
        net_line += "   " + ", ".join(
            f"{item['name']} ↓{human_rate(item.get('rx_bps'))} ↑{human_rate(item.get('tx_bps'))}"
            for item in network["interfaces"][:2]
        )
    lines.append(net_line)
    if display:
        lines.append(
            f"Display  {display.get('name')} {display.get('width')}x{display.get('height')} "
            f"@ {display.get('refresh_hz')} Hz (scale {display.get('scale')})"
        )
    for item in disk.get("paths") or []:
        lines.append(
            f"Disk {item.get('path')}  {item.get('used_percent')}% used, "
            f"{human_bytes(item.get('free_bytes'))} free"
        )
    if state.get("errors"):
        lines.append("Errors   " + "; ".join(state["errors"]))
    return "\n".join(lines)


def cmd_status(args: argparse.Namespace) -> int:
    state, fresh = load_state()
    if state is None or (not fresh and not args.no_live):
        collector = Collector()
        try:
            state = collector.collect()
            time.sleep(0.35)
            state = collector.collect()
        finally:
            collector.close()
    if state is None:
        print("no state", file=sys.stderr)
        return 1
    if args.json:
        print(json.dumps(state, ensure_ascii=False, indent=2))
    else:
        print(pretty(state))
        if not fresh:
            print("(live snapshot: the daemon is not running)")
    return 0


def _check(ok: bool, label: str, hint: str = "") -> None:
    mark = "OK " if ok else "XX "
    suffix = f"  - {hint}" if hint and not ok else ""
    print(f"[{mark}] {label}{suffix}")


def _info(label: str, hint: str = "") -> None:
    print(f"[-- ] {label}" + (f"  - {hint}" if hint else ""))


def cmd_doctor(args: argparse.Namespace) -> int:
    print(f"system-info {__version__}")
    print(f"state: {paths.state_path()}")
    state, fresh = load_state()
    _check(fresh, "state file is fresh", "start the daemon: systemctl --user start system-info")
    service = "unknown"
    if shutil.which("systemctl"):
        try:
            result = subprocess.run(
                ["systemctl", "--user", "is-active", "system-info.service"],
                capture_output=True,
                text=True,
                timeout=2,
                check=False,
            )
            service = result.stdout.strip() or "inactive"
        except (OSError, subprocess.SubprocessError):
            pass
        _check(service == "active", f"user service is {service}", "start: systemctl --user start system-info")
    else:
        _info("systemd user service (optional)", "not installed; run: system-info daemon")

    try:
        from .hyprland import Hyprland

        hypr = Hyprland()
        window = hypr.active_window()
        _check(True, f"Hyprland IPC ({hypr._resolve().signature})")
        _check(window is not None, "focused window is visible")
    except Exception as error:  # noqa: BLE001
        _info("Hyprland IPC (optional)", str(error))

    try:
        from .gpu import discover_adapters

        adapters = discover_adapters()
        if adapters:
            _check(True, "GPU adapters: " + ", ".join(adapter.name for adapter in adapters))
        else:
            _info("GPU adapters (optional)", "no DRM adapter discovered")
    except Exception as error:  # noqa: BLE001
        _check(False, "GPU discovery", str(error))

    try:
        from . import thermal

        reading = thermal.cpu_temperature()
        if reading is not None:
            _check(True, f"CPU temperature: {reading.celsius}°C ({reading.label}, {reading.source})")
        else:
            _info("CPU temperature", "no hwmon package sensor")
        disks = thermal.disk_temperatures()
        if disks:
            _check(True, "Disk temperatures: " + ", ".join(
                f"{item['name']} {item['temperature_c']}°C" for item in disks
            ))
        else:
            _info("Disk temperatures", "no nvme/drivetemp hwmon sensor")
    except Exception as error:  # noqa: BLE001
        _check(False, "Thermal sensors", str(error))

    root = paths.install_root()
    for rel in ("probe/64/libsysteminfoprobe_gl.so", "probe/64/libsysteminfoprobe_vk.so"):
        path = os.path.join(root, rel)
        if os.path.exists(path):
            _check(True, f"probe {rel}")
        else:
            _info(f"probe {rel} (optional)", "not built; run ./install.sh with gcc/make")
    vk_manifest = os.path.join(root, "probe", "vk64", "system-info.json")
    if os.path.exists(vk_manifest):
        _check(True, "Vulkan layer manifest")
    else:
        _info("Vulkan layer manifest (optional)", "probes not installed")

    mangohud = os.path.join(paths.data_home(), "MangoHud")
    if os.path.isdir(mangohud):
        _check(True, "MangoHud logs")
    else:
        _info("MangoHud logs (optional)", f"not found at {mangohud}")

    if shutil.which("nvidia-smi"):
        _check(True, "nvidia-smi")
    else:
        _info("nvidia-smi (optional)", "not installed; NVIDIA GPUs are not sampled")
    if shutil.which("lspci"):
        _check(True, "lspci (GPU names)")
    else:
        _info("lspci (optional)", "GPU names fall back to PCI ids")

    if not shutil.which("omarchy"):
        _info("Omarchy widgets (optional)", "not installed; daemon + CLI work on any Linux")
    else:
        focus_plugin = paths.plugin_dir()
        global_plugin = paths.plugin_dir(paths.GLOBAL_PLUGIN_ID)
        if os.path.isdir(focus_plugin) and os.path.isdir(global_plugin):
            _check(True, "Omarchy widgets installed")
        else:
            _info("Omarchy widgets (optional)", "run ./install.sh to install them")
        shell_config = os.path.join(
            os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"),
            "omarchy",
            "shell.json",
        )
        try:
            shell = json.loads(read_text(shell_config, "{}"))
            layout = (shell.get("bar") or {}).get("layout") or {}
            on_bar = {
                entry.get("id")
                for section in layout.values()
                if isinstance(section, list)
                for entry in section
                if isinstance(entry, dict)
            }
            if paths.PLUGIN_ID in on_bar and paths.GLOBAL_PLUGIN_ID in on_bar:
                _check(True, "focus/global rows are on the bar")
            else:
                _info("bar rows (optional)", "run ./install.sh to place them")
        except ValueError:
            _info("shell.json is readable")

    shm = paths.shm_dir()
    _check(os.access(shm, os.W_OK), f"shm dir writable ({shm})")
    probe_files = []
    try:
        probe_files = [
            name
            for name in os.listdir(shm)
            if name.endswith(".bin") and os.path.getsize(os.path.join(shm, name)) > 0
        ]
    except OSError:
        pass
    if probe_files:
        _check(True, f"live probe files ({len(probe_files)})")
    else:
        _info("live probe files", "none yet; launch a game with system-info-launch %command%")

    if state:
        fps = state.get("fps") or {}
        if fps.get("available"):
            print(f"       current FPS: {fps.get('value')} ({fps.get('source')})")
        elif fps.get("hint"):
            print("       FPS unavailable: launch the app with  system-info-launch %command%")
    if args.json:
        print(json.dumps({"state": state}, ensure_ascii=False))
    return 0


def cmd_preview(args: argparse.Namespace) -> int:
    if args.clear:
        try:
            os.unlink(paths.state_path())
            print("removed preview state")
        except OSError:
            print("no preview state")
        return 0
    atomic_write_json(paths.state_path(), build_mock_state())
    print(f"wrote mock state to {paths.state_path()}")
    print("the widget will show it within a second; start the daemon afterwards")
    return 0


def cmd_config(args: argparse.Namespace) -> int:
    from .config import config_template

    if args.init:
        os.makedirs(paths.config_dir(), exist_ok=True)
        if os.path.exists(paths.config_path()) and not args.force:
            print(f"exists: {paths.config_path()}")
            return 0
        with open(paths.config_path(), "w", encoding="utf-8") as handle:
            json.dump(config_template(), handle, ensure_ascii=False, indent=2)
            handle.write("\n")
        print(f"wrote {paths.config_path()}")
        return 0
    print(json.dumps(config_template(), ensure_ascii=False, indent=2))
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="system-info",
        description="Focused-window and system metrics for Linux desktops",
    )
    parser.add_argument("--version", action="version", version=f"system-info {__version__}")
    sub = parser.add_subparsers(dest="command")

    daemon = sub.add_parser("daemon", help="run the background collector")
    daemon.add_argument("--interval", type=float, default=None, help="seconds between samples")
    daemon.add_argument("--once", action="store_true", help="print one sample and exit")
    daemon.add_argument("--json", action="store_true", help="with --once, print JSON (default)")
    daemon.add_argument("--mock", action="store_true", help="serve the mock state")
    daemon.add_argument("--no-write", action="store_true", help="do not touch state.json")
    daemon.add_argument("--keep-state", action="store_true", help="leave state.json on exit")
    daemon.add_argument("--verbose", action="store_true")

    status = sub.add_parser("status", help="print the current state")
    status.add_argument("--json", action="store_true")
    status.add_argument("--no-live", action="store_true", help="never collect a fresh sample")

    doctor = sub.add_parser("doctor", help="diagnose the installation")
    doctor.add_argument("--json", action="store_true")

    preview = sub.add_parser("preview", help="write a mock state for screenshots")
    preview.add_argument("--clear", action="store_true")

    config = sub.add_parser("config", help="print or create the config file")
    config.add_argument("--init", action="store_true")
    config.add_argument("--force", action="store_true")
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    if not args.command:
        parser.print_help()
        return 0
    if args.command == "daemon":
        return run_daemon(
            interval_s=args.interval,
            once=args.once,
            mock=args.mock,
            write_state=not args.no_write,
            verbose=args.verbose,
            keep_state=args.keep_state,
        )
    if args.command == "status":
        return cmd_status(args)
    if args.command == "doctor":
        return cmd_doctor(args)
    if args.command == "preview":
        return cmd_preview(args)
    if args.command == "config":
        return cmd_config(args)
    parser.print_help()
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
