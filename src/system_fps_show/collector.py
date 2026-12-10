"""Build one state document from Hyprland, /proc, DRM and the probes."""

from __future__ import annotations

import os
import time
from typing import Any

from . import __version__, paths, procfs, thermal
from .config import Config
from .fps import FpsReader
from .gpu import GpuReader
from .hyprland import Hyprland, HyprlandUnavailable
from .procnet import ProcessNetworkMeter
from .util import monotonic_ns, wall_time


def _window_payload(window: dict[str, Any] | None, monitor: dict[str, Any] | None) -> dict[str, Any] | None:
    if window is None:
        return None
    size = window.get("size") or []
    position = window.get("at") or []
    size_payload = {
        "width": int(size[0]) if len(size) > 0 else 0,
        "height": int(size[1]) if len(size) > 1 else 0,
    }
    position_payload = {
        "x": int(position[0]) if len(position) > 0 else 0,
        "y": int(position[1]) if len(position) > 1 else 0,
    }
    workspace = window.get("workspace") or {}
    return {
        "title": str(window.get("title") or "")[:240],
        "class": str(window.get("class") or "")[:120],
        "address": str(window.get("address") or ""),
        "pid": int(window.get("pid") or 0),
        "xwayland": bool(window.get("xwayland")),
        "fullscreen": int(window.get("fullscreen") or 0),
        "monitor": str(monitor.get("name") if monitor else ""),
        "workspace": str(workspace.get("name") or ""),
        "size": size_payload,
        "position": position_payload,
    }


def _display_payload(monitor: dict[str, Any] | None) -> dict[str, Any] | None:
    if monitor is None:
        return None
    try:
        width = int(monitor.get("width") or 0)
        height = int(monitor.get("height") or 0)
        scale = float(monitor.get("scale") or 1.0)
        refresh = float(monitor.get("refreshRate") or 0.0)
    except (TypeError, ValueError):
        return None
    return {
        "name": str(monitor.get("name") or ""),
        "width": width,
        "height": height,
        "logical_width": int(round(width / scale)) if scale else width,
        "logical_height": int(round(height / scale)) if scale else height,
        "refresh_hz": round(refresh, 2),
        "scale": round(scale, 3),
        "x": int(monitor.get("x") or 0),
        "y": int(monitor.get("y") or 0),
    }


class Collector:
    def __init__(self, config: Config | None = None, mock: bool = False) -> None:
        self.config = config or Config.load()
        self.mock = mock
        self.started_at = wall_time()
        self.hypr = Hyprland()
        self.gpu = GpuReader(enable_nvidia=self.config.enable_nvidia)
        self.fps = FpsReader(
            window_s=self.config.fps_window_s,
            history=self.config.fps_history,
            enable_mangohud=self.config.enable_mangohud,
        )
        self.process_cpu = procfs.ProcessCpuMeter()
        self.system_cpu = procfs.SystemCpuMeter()
        self.per_core_cpu = procfs.PerCoreCpuMeter()
        self.disk_io = procfs.DiskIoMeter()
        self.network = procfs.NetworkMeter()
        self.process_network = ProcessNetworkMeter()
        self.process_io = procfs.ProcessIoMeter()
        self._process_rates = (0.0, 0.0)
        self._last_tick_ns: int | None = None
        self._thermal_at = 0
        self._thermal_cpu = None
        self._thermal_frequency: dict[str, object] = {}
        self._thermal_disks: list[dict[str, object]] = []
        self._last_error = ""

    def close(self) -> None:
        self.gpu.close()

    def collect(self) -> dict[str, Any]:
        now_ns = monotonic_ns()
        now = wall_time()
        elapsed = (
            min(5.0, max(0.02, (now_ns - self._last_tick_ns) / 1e9))
            if self._last_tick_ns is not None
            else self.config.interval_ms / 1000.0
        )
        self._last_tick_ns = now_ns
        errors: list[str] = []

        window: dict[str, Any] | None = None
        monitors: list[dict[str, Any]] = []
        monitor: dict[str, Any] | None = None
        signature = ""
        try:
            window = self.hypr.active_window()
            monitors = self.hypr.monitors()
            monitor = self.hypr.monitor_for(window)
            signature = self.hypr._resolve().signature
        except HyprlandUnavailable as error:
            errors.append(str(error))

        window_pid = int(window.get("pid") or 0) if window else 0
        pids: list[int] = []
        process_info = None
        if window_pid > 0:
            pids = (
                procfs.related(window_pid, window=window)
                if self.config.process_subtree
                else [window_pid]
            )
            process_info = procfs.process_info(window_pid)

        process_cpu = self.process_cpu.sample(pids, now_ns) if pids else 0.0
        system_cpu = self.system_cpu.sample(now_ns)
        core_cpu = self.per_core_cpu.sample(now_ns)
        memory = procfs.memory()

        if not self._thermal_at or now_ns - self._thermal_at >= 1_000_000_000:
            try:
                self._thermal_cpu = thermal.cpu_temperature()
                self._thermal_frequency = thermal.cpu_frequency()
                self._thermal_disks = thermal.disk_temperatures()
            except Exception as error:  # noqa: BLE001 - sensors are optional
                errors.append(f"thermal: {error}")
            self._thermal_at = now_ns
        cpu_temperature = self._thermal_cpu
        cpu_frequency = self._thermal_frequency
        disk_temperatures = self._thermal_disks

        process_rss = 0
        process_threads = 0
        for pid in pids:
            info = procfs.process_info(pid)
            if info is not None:
                process_rss += info.rss_bytes
                process_threads += info.threads

        process_read, process_write = self.process_io.sample(pids, now_ns) if pids else (0, 0)
        read_rate = process_read / elapsed if elapsed else 0.0
        write_rate = process_write / elapsed if elapsed else 0.0
        # Smooth the per-process numbers with the same weight the system
        # meter uses, so a single long frame does not make the bar jump.
        if window_pid:
            self._process_rates = (
                self._process_rates[0] * 0.35 + read_rate * 0.65
                if self._process_rates[0]
                else read_rate,
                self._process_rates[1] * 0.35 + write_rate * 0.65
                if self._process_rates[1]
                else write_rate,
            )
        else:
            self._process_rates = (0.0, 0.0)

        system_read, system_write, disk_busy = self.disk_io.sample(now_ns)
        network = self.network.sample(now_ns)
        network["process"] = self.process_network.sample(pids, now_ns)

        display = _display_payload(monitor)
        display_name = display["name"] if display else ""
        try:
            gpu = self.gpu.read(pids, now_ns, display_name)
        except Exception as error:  # noqa: BLE001 - one bad driver must not kill the daemon
            errors.append(f"GPU: {error}")
            gpu = {
                "name": "",
                "vendor": "",
                "pdev": "",
                "process_percent": None,
                "system_percent": None,
                "memory_process_bytes": 0,
                "memory_used_bytes": None,
                "memory_total_bytes": None,
                "temperature_c": None,
                "frequency_mhz": None,
                "power_w": None,
                "global_percent": None,
                "global_temperature_c": None,
                "global_frequency_mhz": None,
                "source": None,
                "adapters": [],
            }

        classes = str(window.get("class") or "").lower() if window else ""
        likely_game = bool(
            window
            and (
                window.get("fullscreen")
                or window.get("xwayland")
                or "steam" in classes
                or "gamescope" in classes
                or (gpu.get("process_percent") or 0) >= 20
            )
        )
        fps = self.fps.read(pids, now_ns, likely_game=likely_game)

        usage = []
        for path in self.config.disk_paths:
            if not os.path.isdir(path):
                continue
            item = procfs.disk_usage(path)
            if item is None:
                continue
            usage.append(
                {
                    "path": item.path,
                    "total_bytes": item.total_bytes,
                    "free_bytes": item.free_bytes,
                    "used_bytes": item.used_bytes,
                    "used_percent": round(item.used_percent, 1),
                }
            )

        load = procfs.load_average()
        hypr_error = next((item for item in errors if "Hyprland" in item), None)
        state: dict[str, Any] = {
            "schema": 1,
            "app": {
                "name": "system-fps-show",
                "version": __version__,
                "pid": os.getpid(),
            },
            "generated_at": round(now, 3),
            "uptime_s": round(now - self.started_at, 1),
            "interval_ms": int(self.config.interval_ms),
            "hyprland": {
                "ok": hypr_error is None,
                "signature": signature,
                "error": hypr_error,
            },
            "window": _window_payload(window, monitor),
            "process": {
                "pid": window_pid,
                "name": process_info.name if process_info else "",
                "cmdline": process_info.cmdline if process_info else "",
                "threads": process_threads,
                "pids": pids[:64],
                "pids_total": len(pids),
                "rss_bytes": process_rss,
            },
            "cpu": {
                "process_percent": round(process_cpu, 1),
                "system_percent": round(system_cpu, 1),
                "cores": procfs.CPU_COUNT,
                "cores_percent": core_cpu,
                "load": [round(value, 2) for value in load],
                "temperature_c": cpu_temperature.celsius if cpu_temperature else None,
                "temperature_label": cpu_temperature.label if cpu_temperature else None,
                "frequency_mhz": cpu_frequency.get("frequency_mhz"),
                "frequency_max_mhz": cpu_frequency.get("frequency_max_mhz"),
                "frequency_cap_mhz": cpu_frequency.get("frequency_cap_mhz"),
                "governor": cpu_frequency.get("governor"),
            },
            "gpu": gpu,
            "memory": {
                "process_bytes": process_rss,
                "process_percent": round(
                    (process_rss / memory["total_bytes"] * 100.0) if memory["total_bytes"] else 0.0, 1
                ),
                "system_percent": round(
                    (memory["used_bytes"] / memory["total_bytes"] * 100.0) if memory["total_bytes"] else 0.0, 1
                ),
                "system_total_bytes": memory["total_bytes"],
                "system_used_bytes": memory["used_bytes"],
                "system_available_bytes": memory["available_bytes"],
                "swap_total_bytes": memory["swap_total_bytes"],
                "swap_used_bytes": memory["swap_used_bytes"],
            },
            "disk": {
                "process_read_bps": int(self._process_rates[0]),
                "process_write_bps": int(self._process_rates[1]),
                "system_read_bps": int(system_read),
                "system_write_bps": int(system_write),
                "busy_percent": round(disk_busy, 1),
                "temperature_c": (
                    max((float(item["temperature_c"]) for item in disk_temperatures), default=None)
                ),
                "devices": disk_temperatures,
                "paths": usage,
            },
            "network": network,
            "display": display,
            "fps": fps,
            "errors": errors,
        }

        message = "; ".join(errors)
        if message != self._last_error:
            self._last_error = message
            if message:
                import sys

                print(f"[fps-show] {message}", file=sys.stderr, flush=True)
        return state
