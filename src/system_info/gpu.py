"""GPU discovery and per-process utilisation.

Linux exposes per-process GPU time through DRM fdinfo (i915, xe, amdgpu).
NVIDIA's proprietary driver does not, so nvidia-smi is used there, with its
own sampling thread so a slow query never stalls the 2 Hz bar updates.
"""

from __future__ import annotations

import glob
import os
import re
import shlex
import shutil
import subprocess
import threading
import time
from collections import defaultdict
from dataclasses import dataclass
from typing import Any, Iterable

from . import thermal
from .util import clamp, read_text

_VENDOR_IDS = {
    "0x8086": "intel",
    "0x10de": "nvidia",
    "0x1002": "amd",
    "0x1022": "amd",
    "0x13b5": "arm",
}
_DRM_TOTAL_RE = re.compile(r"^drm-total-(.+)$")
_DRM_MEMORY_RE = re.compile(r"^drm-memory-(.+)$")
_DRM_ENGINE_RE = re.compile(r"^drm-engine-([^:]+):\s*(\d+)\s+ns")


@dataclass(frozen=True)
class Adapter:
    card: str
    pdev: str
    vendor: str
    driver: str
    name: str


@dataclass
class GpuProcessSample:
    pid: int
    util_percent: float
    memory_bytes: int
    pdev: str


def _pci_name(pdev: str, vendor: str) -> str:
    lspci = shutil.which("lspci")
    if lspci:
        try:
            result = subprocess.run(
                [lspci, "-mm", "-s", pdev],
                capture_output=True,
                text=True,
                timeout=2,
                check=False,
            )
            output = result.stdout.strip()
            if output:
                parts = shlex.split(output)
                if len(parts) >= 4:
                    vendor_name = parts[2].replace(" Corporation", "").replace(" Inc.", "")
                    device_name = parts[3]
                    label = f"{vendor_name} {device_name}".strip()
                    label = re.sub(r"\s*\[[0-9a-fA-F]{4}:[0-9a-fA-F]{4}\]", "", label)
                    if label:
                        return label
        except (OSError, subprocess.SubprocessError, ValueError):
            pass
    fallback = {"intel": "Intel GPU", "nvidia": "NVIDIA GPU", "amd": "AMD GPU"}
    return f"{fallback.get(vendor, 'GPU')} ({pdev})"


def discover_adapters() -> list[Adapter]:
    adapters: list[Adapter] = []
    seen: set[str] = set()
    for path in sorted(glob.glob("/sys/class/drm/card[0-9]*")):
        card = os.path.basename(path)
        if not re.fullmatch(r"card\d+", card):
            continue
        device = os.path.join(path, "device")
        if not os.path.exists(device):
            continue
        pdev = os.path.basename(os.path.realpath(device))
        if pdev in seen:
            continue
        seen.add(pdev)
        vendor_id = read_text(os.path.join(device, "vendor")).strip()
        vendor = _VENDOR_IDS.get(vendor_id, vendor_id or "unknown")
        driver_path = os.path.join(device, "driver")
        driver = os.path.basename(os.path.realpath(driver_path)) if os.path.exists(driver_path) else ""
        adapters.append(
            Adapter(
                card=card,
                pdev=pdev,
                vendor=vendor,
                driver=driver,
                name=_pci_name(pdev, vendor),
            )
        )
    return adapters


def adapter_for_monitor(adapters: list[Adapter], monitor_name: str) -> Adapter | None:
    if not monitor_name:
        return None
    for path in glob.glob(f"/sys/class/drm/card[0-9]*-{monitor_name}"):
        card = os.path.basename(path).split("-", 1)[0]
        for adapter in adapters:
            if adapter.card == card:
                return adapter
    return None


def _parse_fdinfo(path: str) -> tuple[str, dict[str, int], int] | None:
    """Returns (pdev, engine nanoseconds, memory bytes) for one DRM fd."""
    try:
        with open(path, "r", encoding="ascii", errors="replace") as handle:
            lines = handle.readlines()
    except OSError:
        return None
    pdev = ""
    engines: dict[str, int] = {}
    total_bytes = 0
    legacy_kib = 0
    for line in lines:
        if line.startswith("drm-pdev:"):
            pdev = line.split(":", 1)[1].strip()
            continue
        match = _DRM_ENGINE_RE.match(line)
        if match:
            engines[match.group(1)] = int(match.group(2))
            continue
        key, separator, value = line.partition(":")
        if not separator:
            continue
        if _DRM_TOTAL_RE.match(key):
            try:
                total_bytes += int(value)
            except ValueError:
                pass
        elif _DRM_MEMORY_RE.match(key):
            try:
                legacy_kib += int(value)
            except ValueError:
                pass
    if not pdev:
        return None
    memory = total_bytes if total_bytes else legacy_kib * 1024
    return (pdev, engines, memory)


class FdInfoSampler:
    def __init__(self) -> None:
        # (pid, fd) -> (timestamp, pdev, {engine: nanoseconds})
        self._previous: dict[tuple[int, str], tuple[int, str, dict[str, int]]] = {}
        self._last_cleanup = 0

    def sample(
        self, pids: Iterable[int], now_ns: int
    ) -> tuple[dict[int, GpuProcessSample], dict[str, float]]:
        """Per-process samples, plus the busiest per-pdev utilisation this tick."""
        results: dict[int, GpuProcessSample] = {}
        per_pdev: dict[str, float] = {}

        for pid in pids:
            fd_dir = f"/proc/{pid}/fd"
            try:
                fds = os.listdir(fd_dir)
            except OSError:
                continue
            best_util = 0.0
            memory = 0
            pdev_for_pid = ""
            for fd in fds:
                try:
                    target = os.readlink(os.path.join(fd_dir, fd))
                except OSError:
                    continue
                if not target.startswith("/dev/dri/"):
                    continue
                parsed = _parse_fdinfo(f"/proc/{pid}/fdinfo/{fd}")
                if parsed is None:
                    continue
                pdev, engines, fd_memory = parsed
                memory += fd_memory
                if pdev and not pdev_for_pid:
                    pdev_for_pid = pdev

                previous = self._previous.get((pid, fd))
                util = 0.0
                if previous is not None and previous[1] == pdev:
                    elapsed = (now_ns - previous[0]) / 1e9
                    if elapsed > 0:
                        for engine, value in engines.items():
                            delta = max(0, value - previous[2].get(engine, value))
                            util = max(util, delta / 1e9 / elapsed * 100.0)
                self._previous[(pid, fd)] = (now_ns, pdev, engines)
                best_util = max(best_util, util)
                per_pdev[pdev] = max(per_pdev.get(pdev, 0.0), util)

            if pdev_for_pid:
                results[pid] = GpuProcessSample(
                    pid=pid,
                    util_percent=clamp(best_util, 0.0, 100.0),
                    memory_bytes=memory,
                    pdev=pdev_for_pid,
                )

        # Drop samples for fds that have not been seen for a while.
        if now_ns - self._last_cleanup > 30_000_000_000:
            self._last_cleanup = now_ns
            cutoff = now_ns - 5_000_000_000
            self._previous = {
                key: value for key, value in self._previous.items() if value[0] > cutoff
            }
        return results, per_pdev


class SystemGpuSampler(threading.Thread):
    """Approximate whole-GPU utilisation for drivers without a global counter.

    It sums the per-context engine busy time from DRM fdinfo. Contexts can
    overlap on one engine, so the result is clamped at 100% and is an
    estimate, not a hardware counter.

    A full /proc walk is expensive; it happens every few seconds. Between
    walks only PIDs already known to hold DRM fds (plus focused PIDs hinted by
    the collector) are sampled, which keeps the bar responsive at low cost.
    """

    FULL_SCAN_NS = 10_000_000_000

    def __init__(self, interval: float = 3.0) -> None:
        super().__init__(name="system-gpu-sampler", daemon=True)
        self.interval = interval
        self._stop = threading.Event()
        self._lock = threading.Lock()
        self._hint_lock = threading.Lock()
        self._previous: dict[tuple[int, str], tuple[int, str, dict[str, int]]] = {}
        self._known: set[int] = set()
        self._hint: set[int] = set()
        self._last_full = 0
        self._values: dict[str, float] = {}

    def hint(self, pids: Iterable[int]) -> None:
        with self._hint_lock:
            self._hint.update(pids)

    def _scan(self) -> None:
        now = time.monotonic_ns()
        full_scan = now - self._last_full >= self.FULL_SCAN_NS
        if full_scan:
            self._last_full = now
            try:
                pids = {int(entry.name) for entry in os.scandir("/proc") if entry.name.isdigit()}
            except OSError:
                return
        else:
            with self._hint_lock:
                hinted = set(self._hint)
                self._hint.clear()
            pids = {pid for pid in self._known if os.path.isdir(f"/proc/{pid}")} | hinted

        current: dict[tuple[int, str], tuple[int, str, dict[str, int]]] = {}
        totals: dict[str, float] = defaultdict(float)
        discovered: set[int] = set()
        for pid in pids:
            fd_dir = f"/proc/{pid}/fd"
            try:
                fds = os.listdir(fd_dir)
            except OSError:
                continue
            has_drm = False
            for fd in fds:
                try:
                    target = os.readlink(os.path.join(fd_dir, fd))
                except OSError:
                    continue
                if not target.startswith("/dev/dri/"):
                    continue
                has_drm = True
                parsed = _parse_fdinfo(f"/proc/{pid}/fdinfo/{fd}")
                if parsed is None:
                    continue
                pdev, engines, _ = parsed
                old = self._previous.get((pid, fd))
                if old is not None and old[1] == pdev:
                    elapsed = (now - old[0]) / 1e9
                    if elapsed > 0:
                        util = 0.0
                        for engine, value in engines.items():
                            delta = max(0, value - old[2].get(engine, value))
                            util = max(util, delta / 1e9 / elapsed * 100.0)
                        totals[pdev] += util
                current[(pid, fd)] = (now, pdev, engines)
            if has_drm:
                discovered.add(pid)

        if full_scan:
            self._known = discovered
            self._previous = current
        else:
            self._known.update(discovered)
            self._previous.update(current)
        self._known = {pid for pid in self._known if os.path.isdir(f"/proc/{pid}")}

        values = {pdev: round(clamp(value, 0.0, 100.0), 1) for pdev, value in totals.items()}
        with self._lock:
            self._values = values

    def run(self) -> None:
        while not self._stop.is_set():
            try:
                self._scan()
            except Exception:  # noqa: BLE001 - a scan failure must not kill the thread
                pass
            self._stop.wait(self.interval)

    def stop(self) -> None:
        self._stop.set()

    def snapshot(self) -> dict[str, float]:
        with self._lock:
            return dict(self._values)


class NvidiaSampler(threading.Thread):
    def __init__(self, interval: float = 3.0) -> None:
        super().__init__(name="nvidia-sampler", daemon=True)
        self.interval = interval
        self._stop = threading.Event()
        self._lock = threading.Lock()
        self._stats: dict[str, Any] = {
            "available": False,
            "name": "",
            "utilization": None,
            "memory_used": None,
            "memory_total": None,
            "temperature": None,
            "clock_mhz": None,
            "power_w": None,
            "processes": {},
            "updated_at": 0.0,
            "error": None,
        }
        self._binary = shutil.which("nvidia-smi")

    def _run(self, args: list[str], timeout: float = 3.0) -> str:
        if not self._binary:
            raise FileNotFoundError("nvidia-smi")
        result = subprocess.run(
            [self._binary, *args],
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        if result.returncode != 0:
            raise RuntimeError((result.stderr or result.stdout).strip()[:200])
        return result.stdout

    def _query(self) -> None:
        output = self._run(
            [
                "--query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu,clocks.current.graphics,power.draw",
                "--format=csv,noheader,nounits",
            ]
        )
        rows = [line for line in output.splitlines() if line.strip()]
        if not rows:
            raise RuntimeError("nvidia-smi returned no GPUs")
        parts = [item.strip() for item in rows[0].split(",")]
        if len(parts) < 7:
            raise RuntimeError("unexpected nvidia-smi output")
        name, util, used, total, temp, clock, power = parts[:7]
        processes: dict[int, float] = {}
        try:
            pmon = self._run(["pmon", "-c", "1"], timeout=3.5)
            for line in pmon.splitlines():
                if not line or line.lstrip().startswith("#"):
                    continue
                parts = line.split()
                if len(parts) < 4 or not parts[1].isdigit():
                    continue
                pid = int(parts[1])
                sm = parts[3]
                if sm not in ("-", "N/A"):
                    try:
                        processes[pid] = float(sm)
                    except ValueError:
                        pass
        except (RuntimeError, subprocess.SubprocessError, OSError):
            pass
        with self._lock:
            self._stats = {
                "available": True,
                "name": name,
                "utilization": float(util) if util not in ("", "[N/A]") else None,
                "memory_used": int(float(used) * 1024 * 1024) if used not in ("", "[N/A]") else None,
                "memory_total": int(float(total) * 1024 * 1024) if total not in ("", "[N/A]") else None,
                "temperature": float(temp) if temp not in ("", "[N/A]") else None,
                "clock_mhz": float(clock) if clock not in ("", "[N/A]") else None,
                "power_w": float(power) if power not in ("", "[N/A]") else None,
                "processes": processes,
                "updated_at": time.time(),
                "error": None,
            }

    def run(self) -> None:
        while not self._stop.is_set():
            try:
                self._query()
            except (RuntimeError, subprocess.SubprocessError, OSError) as error:
                with self._lock:
                    self._stats["available"] = False
                    self._stats["error"] = str(error)[:200]
            self._stop.wait(self.interval)

    def stop(self) -> None:
        self._stop.set()

    def snapshot(self) -> dict[str, Any]:
        with self._lock:
            return dict(self._stats)


class GpuReader:
    def __init__(self, enable_nvidia: bool = True) -> None:
        self.adapters = discover_adapters()
        self.fd_sampler = FdInfoSampler()
        self.system_sampler = SystemGpuSampler()
        self.system_sampler.start()
        self.nvidia = NvidiaSampler() if enable_nvidia and shutil.which("nvidia-smi") else None
        if self.nvidia is not None:
            self.nvidia.start()
        self._adapters_by_pdev = {adapter.pdev: adapter for adapter in self.adapters}

    def close(self) -> None:
        self.system_sampler.stop()
        if self.nvidia is not None:
            self.nvidia.stop()

    def adapter_named(self, monitor_name: str) -> Adapter | None:
        return adapter_for_monitor(self.adapters, monitor_name)

    def read(
        self,
        pids: Iterable[int],
        now_ns: int,
        display_monitor: str,
    ) -> dict[str, Any]:
        pids = list(pids)
        self.system_sampler.hint(pids)
        fd_samples, per_pdev = self.fd_sampler.sample(pids, now_ns)
        nvidia = self.nvidia.snapshot() if self.nvidia is not None else None
        nv_processes: dict[int, float] = nvidia.get("processes", {}) if nvidia else {}

        candidates: list[tuple[float, str, int, int | None]] = []
        for pid, sample in fd_samples.items():
            candidates.append((sample.util_percent, sample.pdev, sample.memory_bytes, pid))
        nv_util = None
        if nv_processes:
            values = [nv_processes[pid] for pid in pids if pid in nv_processes]
            if values:
                nv_util = clamp(sum(values), 0.0, 100.0)
        nv_adapter = next((a for a in self.adapters if a.vendor == "nvidia"), None)
        if nv_util is not None and nv_adapter is not None:
            candidates.append((nv_util, nv_adapter.pdev, 0, None))

        primary: tuple[float, str, int, int | None] | None = None
        if candidates:
            candidates.sort(key=lambda item: (item[0], item[3] is not None), reverse=True)
            primary = candidates[0]

        adapter = self._adapters_by_pdev.get(primary[1]) if primary else None
        if adapter is None:
            adapter = adapter_for_monitor(self.adapters, display_monitor)
        if adapter is None and self.adapters:
            adapter = self.adapters[0]

        system_values = self.system_sampler.snapshot()
        system_percent = None

        adapter_rows = []
        for item in self.adapters:
            temperature = thermal.gpu_temperature(item.card)
            frequency = thermal.gpu_frequency(item.card, item.vendor)
            row: dict[str, Any] = {
                "name": item.name,
                "vendor": item.vendor,
                "pdev": item.pdev,
                "process_percent": None,
                "system_percent": None,
                "temperature_c": temperature.celsius if temperature else None,
                "frequency_mhz": frequency,
            }
            if item.vendor == "nvidia" and nvidia and nvidia.get("available"):
                row["system_percent"] = nvidia.get("utilization")
                row["temperature_c"] = nvidia.get("temperature")
                row["frequency_mhz"] = nvidia.get("clock_mhz")
            elif item.pdev in system_values:
                row["system_percent"] = system_values[item.pdev]
            if item.pdev in per_pdev:
                row["process_percent"] = round(clamp(per_pdev[item.pdev], 0, 100), 1)
            adapter_rows.append(row)

        memory_process = primary[2] if primary else 0
        is_nvidia = bool(adapter is not None and adapter.vendor == "nvidia")
        temperature_c = None
        frequency_mhz = None
        power_w = None
        if adapter is not None:
            if is_nvidia and nvidia and nvidia.get("available"):
                temperature_c = nvidia.get("temperature")
                frequency_mhz = nvidia.get("clock_mhz")
                power_w = nvidia.get("power_w")
                system_percent = nvidia.get("utilization")
            else:
                thermal_reading = thermal.gpu_temperature(adapter.card)
                temperature_c = thermal_reading.celsius if thermal_reading else None
                frequency_mhz = thermal.gpu_frequency(adapter.card, adapter.vendor)
                system_percent = system_values.get(adapter.pdev)
        global_percent = max(
            (row["system_percent"] for row in adapter_rows
             if isinstance(row["system_percent"], (int, float))),
            default=None,
        )
        global_temperature = max(
            (row["temperature_c"] for row in adapter_rows
             if isinstance(row["temperature_c"], (int, float))),
            default=None,
        )
        global_frequency = max(
            (row["frequency_mhz"] for row in adapter_rows
             if isinstance(row["frequency_mhz"], (int, float))),
            default=None,
        )
        return {
            "name": (
                (nvidia.get("name") or adapter.name)
                if is_nvidia and nvidia and nvidia.get("available")
                else (adapter.name if adapter else "")
            ),
            "vendor": adapter.vendor if adapter else "",
            "pdev": adapter.pdev if adapter else "",
            "process_percent": round(clamp(primary[0], 0, 100), 1) if primary else None,
            "system_percent": round(system_percent, 1) if isinstance(system_percent, (int, float)) else None,
            "global_percent": round(global_percent, 1) if isinstance(global_percent, (int, float)) else None,
            "global_temperature_c": (
                round(global_temperature, 1) if isinstance(global_temperature, (int, float)) else None
            ),
            "global_frequency_mhz": (
                round(global_frequency, 0) if isinstance(global_frequency, (int, float)) else None
            ),
            "memory_process_bytes": memory_process,
            "memory_used_bytes": nvidia.get("memory_used") if is_nvidia and nvidia else None,
            "memory_total_bytes": nvidia.get("memory_total") if is_nvidia and nvidia else None,
            "temperature_c": temperature_c,
            "frequency_mhz": frequency_mhz,
            "power_w": power_w,
            "source": (
                "nvidia-smi"
                if primary and adapter is not None and adapter.vendor == "nvidia"
                else ("fdinfo" if primary else None)
            ),
            "adapters": adapter_rows,
        }
