"""Thin readers over /proc, plus the delta meters used by the daemon.

All percentages are computed from two samples, so the first tick after a
focus change reports 0 until the next tick has something to compare with.
"""

from __future__ import annotations

import os
import time
from dataclasses import dataclass
from typing import Iterable

from .util import clamp

CLK_TCK = os.sysconf("SC_CLK_TCK")
CPU_COUNT = len(os.sched_getaffinity(0)) if hasattr(os, "sched_getaffinity") else (os.cpu_count() or 1)

_WHOLE_DISK_EXCLUDES = ("loop", "ram", "zram", "dm-", "md", "sr", "fd", "nbd")


@dataclass(frozen=True, slots=True)
class ProcStat:
    state: str
    utime: int
    stime: int
    threads: int
    starttime: int

    @property
    def ticks(self) -> int:
        return self.utime + self.stime


@dataclass(frozen=True, slots=True)
class ProcessInfo:
    pid: int
    name: str
    cmdline: str
    rss_bytes: int
    threads: int


@dataclass(frozen=True, slots=True)
class DiskUsage:
    path: str
    total_bytes: int
    free_bytes: int
    used_bytes: int
    used_percent: float


def read_stat(pid: int) -> ProcStat | None:
    try:
        with open(f"/proc/{pid}/stat", "rb") as handle:
            data = handle.read()
    except OSError:
        return None
    # comm may contain spaces and parentheses; the last ')' ends it.
    right = data.rfind(b")")
    if right < 0:
        return None
    fields = data[right + 2 :].split()
    if len(fields) < 20:
        return None
    try:
        return ProcStat(
            state=fields[0].decode("ascii", "replace"),
            utime=int(fields[11]),
            stime=int(fields[12]),
            threads=int(fields[17]),
            starttime=int(fields[19]),
        )
    except (ValueError, IndexError):
        return None


def children(pid: int) -> list[int]:
    try:
        with open(f"/proc/{pid}/task/{pid}/children", "r", encoding="ascii") as handle:
            text = handle.read()
    except OSError:
        return []
    return [int(item) for item in text.split() if item.isdigit()]


def _parent_of(pid: int) -> int | None:
    try:
        with open(f"/proc/{pid}/stat", "r", encoding="utf-8", errors="replace") as handle:
            text = handle.read()
    except OSError:
        return None
    end = text.rfind(")")
    if end < 0:
        return None
    fields = text[end + 2 :].split()
    if len(fields) < 2:
        return None
    try:
        return int(fields[1])
    except ValueError:
        return None


def _process_parents() -> dict[int, int]:
    parents: dict[int, int] = {}
    try:
        entries = os.listdir("/proc")
    except OSError:
        return parents
    for entry in entries:
        if not entry.isdigit():
            continue
        child = int(entry)
        parent = _parent_of(child)
        if parent is not None:
            parents[child] = parent
    return parents


def _identity(pid: int) -> str:
    try:
        return os.readlink(f"/proc/{pid}/exe")
    except OSError:
        try:
            with open(f"/proc/{pid}/comm", "r", encoding="utf-8", errors="replace") as handle:
                return handle.read().strip()
        except OSError:
            return ""


def _descendants(
    root: int, children_by_parent: dict[int, list[int]], max_pids: int
) -> list[int]:
    found: list[int] = []
    queue = [root]
    queued = {root}
    while queue and len(found) < max_pids:
        current = queue.pop(0)
        found.append(current)
        for child in sorted(children_by_parent.get(current, ())):
            if child not in queued:
                queued.add(child)
                queue.append(child)
    return found


def subtree(pid: int, max_pids: int = 512) -> list[int]:
    """The window pid plus every descendant, breadth first."""
    if pid <= 0:
        return []
    parents = _process_parents()
    children_by_parent: dict[int, list[int]] = {}
    for child, parent in parents.items():
        children_by_parent.setdefault(parent, []).append(child)
    return _descendants(pid, children_by_parent, max_pids)


_VM_CLASSES = ("virt-manager", "virt-viewer", "remote-viewer")


def _read_cmdline(pid: int) -> list[str]:
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as handle:
            raw = handle.read()
    except OSError:
        return []
    return [part.decode("utf-8", "replace") for part in raw.split(b"\x00") if part]


def _qemu_guest_name(pid: int) -> str:
    args = _read_cmdline(pid)
    for index, arg in enumerate(args):
        if arg != "-name" or index + 1 >= len(args):
            continue
        value = args[index + 1]
        if value.startswith("guest="):
            value = value[len("guest="):]
        return value.split(",", 1)[0]
    return ""


def _vm_backend_pids(window: dict | None) -> list[int]:
    if not window:
        return []
    klass = str(window.get("class", "")).lower()
    if not any(name in klass for name in _VM_CLASSES):
        return []
    title = str(window.get("title", "")).strip()
    domain = title.split(" - ", 1)[0].strip()
    if not domain:
        return []
    found: list[int] = []
    try:
        entries = os.listdir("/proc")
    except OSError:
        return []
    for entry in entries:
        if not entry.isdigit():
            continue
        pid = int(entry)
        try:
            with open(f"/proc/{pid}/comm", "r", encoding="utf-8", errors="replace") as handle:
                comm = handle.read().strip()
        except OSError:
            continue
        if not comm.startswith("qemu-system"):
            continue
        if _qemu_guest_name(pid) == domain:
            found.append(pid)
    return found


def related(pid: int, max_pids: int = 512, window: dict | None = None) -> list[int]:
    """Processes associated with a window process.

    Walk up through parents while they run the same executable (browser
    renderer -> zygote -> browser, Electron helper -> main app), then take
    every descendant of that application root. This includes helper/sibling
    processes such as Chromium's network service and Steam's sandboxed
    steamwebhelper network process.
    """
    if pid <= 0:
        return []
    parents = _process_parents()
    identity = _identity(pid)
    root = pid
    seen = {root}
    while True:
        parent = parents.get(root)
        if parent is None or parent <= 1 or parent in seen:
            break
        if not identity or _identity(parent) != identity:
            break
        root = parent
        seen.add(root)

    children_by_parent: dict[int, list[int]] = {}
    for child, parent in parents.items():
        children_by_parent.setdefault(parent, []).append(child)
    found = _descendants(root, children_by_parent, max_pids)
    for backend in _vm_backend_pids(window):
        for child in _descendants(backend, children_by_parent, max_pids):
            if child not in found:
                found.append(child)
                if len(found) >= max_pids:
                    break
    return found


def process_name(pid: int) -> str:
    try:
        with open(f"/proc/{pid}/comm", "r", encoding="utf-8", errors="replace") as handle:
            return handle.read().strip()
    except OSError:
        return ""


def process_cmdline(pid: int, limit: int = 240) -> str:
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as handle:
            data = handle.read(4096)
    except OSError:
        return ""
    text = " ".join(part.decode("utf-8", "replace") for part in data.split(b"\0") if part)
    return text[:limit]


def process_info(pid: int) -> ProcessInfo | None:
    if pid <= 0:
        return None
    stat = read_stat(pid)
    if stat is None:
        return None
    rss = 0
    try:
        with open(f"/proc/{pid}/status", "r", encoding="utf-8", errors="replace") as handle:
            for line in handle:
                if line.startswith("VmRSS:"):
                    rss = int(line.split()[1]) * 1024
                    break
    except (OSError, ValueError, IndexError):
        pass
    return ProcessInfo(
        pid=pid,
        name=process_name(pid),
        cmdline=process_cmdline(pid),
        rss_bytes=rss,
        threads=stat.threads,
    )


def process_io(pid: int) -> tuple[int, int]:
    try:
        with open(f"/proc/{pid}/io", "r", encoding="ascii") as handle:
            text = handle.read()
    except OSError:
        return (0, 0)
    values: dict[str, int] = {}
    for line in text.splitlines():
        key, _, value = line.partition(":")
        if value.strip().isdigit():
            values[key.strip()] = int(value.strip())
    return (values.get("read_bytes", 0), values.get("write_bytes", 0))


def system_cpu_ticks() -> tuple[int, int]:
    try:
        with open("/proc/stat", "r", encoding="ascii") as handle:
            fields = handle.readline().split()
    except OSError:
        return (0, 1)
    if not fields or fields[0] != "cpu":
        return (0, 1)
    values = [int(item) for item in fields[1:] if item.isdigit()]
    if len(values) < 4:
        return (0, 1)
    idle = values[3] + (values[4] if len(values) > 4 else 0)
    total = sum(values)
    return (total - idle, total)


def per_core_cpu_ticks() -> list[tuple[int, int]]:
    """Busy/total tick pairs for each cpuN row in /proc/stat."""
    rows: list[tuple[int, int]] = []
    try:
        with open("/proc/stat", "r", encoding="ascii") as handle:
            for line in handle:
                fields = line.split()
                if not fields or not fields[0].startswith("cpu") or fields[0] == "cpu":
                    continue
                values = [int(item) for item in fields[1:] if item.isdigit()]
                if len(values) < 4:
                    continue
                idle = values[3] + (values[4] if len(values) > 4 else 0)
                rows.append((sum(values) - idle, sum(values)))
    except OSError:
        return []
    return rows


def memory() -> dict[str, int]:
    values: dict[str, int] = {}
    try:
        with open("/proc/meminfo", "r", encoding="ascii") as handle:
            for line in handle:
                key, _, rest = line.partition(":")
                parts = rest.split()
                if parts and parts[0].isdigit():
                    values[key.strip()] = int(parts[0]) * 1024
    except OSError:
        pass
    total = values.get("MemTotal", 0)
    available = values.get("MemAvailable")
    if available is None:
        available = values.get("MemFree", 0) + values.get("Buffers", 0) + values.get("Cached", 0)
    used = max(0, total - available)
    swap_total = values.get("SwapTotal", 0)
    swap_free = values.get("SwapFree", 0)
    return {
        "total_bytes": total,
        "available_bytes": available,
        "used_bytes": used,
        "free_bytes": values.get("MemFree", 0),
        "cached_bytes": values.get("Cached", 0),
        "swap_total_bytes": swap_total,
        "swap_used_bytes": max(0, swap_total - swap_free),
    }


def load_average() -> list[float]:
    try:
        with open("/proc/loadavg", "r", encoding="ascii") as handle:
            return [float(item) for item in handle.read().split()[:3]]
    except (OSError, ValueError):
        return [0.0, 0.0, 0.0]


def whole_disks() -> set[str]:
    try:
        names = os.listdir("/sys/block")
    except OSError:
        return set()
    return {name for name in names if not name.startswith(_WHOLE_DISK_EXCLUDES)}


def disk_activity() -> tuple[int, int, dict[str, int]]:
    """Sectors read/written and io_ticks (ms busy) for whole block devices."""
    disks = whole_disks()
    read_sectors = 0
    write_sectors = 0
    io_ticks: dict[str, int] = {}
    try:
        with open("/proc/diskstats", "r", encoding="ascii") as handle:
            for line in handle:
                fields = line.split()
                if len(fields) < 13 or fields[2] not in disks:
                    continue
                try:
                    read_sectors += int(fields[5])
                    write_sectors += int(fields[9])
                    io_ticks[fields[2]] = int(fields[12])
                except ValueError:
                    continue
    except OSError:
        return (0, 0, {})
    return (read_sectors, write_sectors, io_ticks)


def disk_sectors() -> tuple[int, int]:
    """Sectors read and written across whole block devices."""
    read_sectors, write_sectors, _ = disk_activity()
    return (read_sectors, write_sectors)


_VIRTUAL_NET_PREFIXES = ("lo", "veth", "docker", "br-", "virbr")


def network_counters() -> dict[str, tuple[int, int]]:
    """Cumulative rx/tx bytes per non-loopback interface."""
    counters: dict[str, tuple[int, int]] = {}
    try:
        with open("/proc/net/dev", "r", encoding="ascii") as handle:
            lines = handle.readlines()[2:]
    except OSError:
        return counters
    for line in lines:
        name, separator, rest = line.partition(":")
        if not separator:
            continue
        name = name.strip()
        if name.startswith(_VIRTUAL_NET_PREFIXES):
            continue
        fields = rest.split()
        if len(fields) < 9:
            continue
        try:
            counters[name] = (int(fields[0]), int(fields[8]))
        except ValueError:
            continue
    return counters


class NetworkMeter:
    def __init__(self) -> None:
        self._previous: tuple[dict[str, tuple[int, int]], int] | None = None

    def sample(self, now_ns: int) -> dict[str, object]:
        counters = network_counters()
        previous = self._previous
        self._previous = (counters, now_ns)
        if previous is None:
            interfaces: list[dict[str, object]] = []
            return {"rx_bps": 0, "tx_bps": 0, "scope": "system", "interfaces": interfaces}
        elapsed = max(1e-9, (now_ns - previous[1]) / 1e9)
        interfaces = []
        total_rx = 0
        total_tx = 0
        names = sorted(set(counters) | set(previous[0]))
        for name in names:
            old_rx, old_tx = previous[0].get(name, (0, 0))
            new_rx, new_tx = counters.get(name, (0, 0))
            rx = int(max(0, new_rx - old_rx) / elapsed)
            tx = int(max(0, new_tx - old_tx) / elapsed)
            total_rx += rx
            total_tx += tx
            if rx or tx:
                interfaces.append({"name": name, "rx_bps": rx, "tx_bps": tx})
        interfaces.sort(key=lambda item: int(item["rx_bps"]) + int(item["tx_bps"]), reverse=True)
        return {
            "rx_bps": total_rx,
            "tx_bps": total_tx,
            "scope": "system",
            "interfaces": interfaces,
        }


def disk_usage(path: str) -> DiskUsage | None:
    try:
        stats = os.statvfs(path)
    except OSError:
        return None
    total = stats.f_blocks * stats.f_frsize
    free = stats.f_bavail * stats.f_frsize
    used = max(0, total - free)
    return DiskUsage(
        path=path,
        total_bytes=total,
        free_bytes=free,
        used_bytes=used,
        used_percent=(used / total * 100.0) if total else 0.0,
    )


class ProcessCpuMeter:
    """CPU percent for a changing set of pids (can exceed 100 with threads)."""

    def __init__(self) -> None:
        self._previous: dict[int, tuple[int, int, int]] = {}

    def sample(self, pids: Iterable[int], now_ns: int) -> float:
        current: dict[int, tuple[int, int, int]] = {}
        for pid in pids:
            stat = read_stat(pid)
            if stat is not None:
                current[pid] = (stat.ticks, stat.starttime, now_ns)
        total = 0.0
        for pid, (ticks, starttime, stamp) in current.items():
            old = self._previous.get(pid)
            if old is None or old[1] != starttime:
                continue
            elapsed = (stamp - old[2]) / 1e9
            if elapsed <= 0:
                continue
            total += max(0, ticks - old[0]) / CLK_TCK / elapsed * 100.0
        self._previous = current
        return total


class SystemCpuMeter:
    def __init__(self) -> None:
        self._previous: tuple[int, int, int] | None = None

    def sample(self, now_ns: int) -> float:
        busy, total = system_cpu_ticks()
        previous = self._previous
        self._previous = (busy, total, now_ns)
        if previous is None:
            return 0.0
        busy_delta = busy - previous[0]
        total_delta = total - previous[1]
        if total_delta <= 0:
            return 0.0
        return max(0.0, min(100.0, busy_delta / total_delta * 100.0))


class PerCoreCpuMeter:
    """Per-core system CPU percentages from /proc/stat cpuN rows."""

    def __init__(self) -> None:
        self._previous: list[tuple[int, int]] | None = None

    def sample(self, now_ns: int) -> list[float]:
        current = per_core_cpu_ticks()
        previous = self._previous
        self._previous = current
        if previous is None:
            return [0.0 for _ in current]
        result: list[float] = []
        for index, (busy, total) in enumerate(current):
            if index >= len(previous):
                result.append(0.0)
                continue
            old_busy, old_total = previous[index]
            delta_total = total - old_total
            if delta_total <= 0:
                result.append(0.0)
                continue
            result.append(round(max(0.0, min(100.0, (busy - old_busy) / delta_total * 100.0)), 1))
        return result


class DiskIoMeter:
    def __init__(self) -> None:
        self._previous: tuple[int, int, dict[str, int], int] | None = None

    def sample(self, now_ns: int) -> tuple[int, int, float]:
        read_sectors, write_sectors, ticks = disk_activity()
        previous = self._previous
        self._previous = (read_sectors, write_sectors, ticks, now_ns)
        if previous is None:
            return (0, 0, 0.0)
        elapsed = max(1e-9, (now_ns - previous[3]) / 1e9)
        read_bps = max(0, read_sectors - previous[0]) * 512 / elapsed
        write_bps = max(0, write_sectors - previous[1]) * 512 / elapsed
        busy = 0.0
        for name, value in ticks.items():
            old = previous[2].get(name)
            if old is None:
                continue
            busy = max(busy, max(0, value - old) / (elapsed * 1000.0) * 100.0)
        return (int(read_bps), int(write_bps), clamp(busy, 0.0, 100.0))


class ProcessIoMeter:
    def __init__(self) -> None:
        self._previous: dict[int, tuple[int, int, int, int]] = {}

    def sample(self, pids: Iterable[int], now_ns: int) -> tuple[int, int]:
        current: dict[int, tuple[int, int, int, int]] = {}
        total_read = 0
        total_write = 0
        for pid in pids:
            stat = read_stat(pid)
            if stat is None:
                continue
            read_bytes, write_bytes = process_io(pid)
            current[pid] = (read_bytes, write_bytes, stat.starttime, now_ns)
            old = self._previous.get(pid)
            if old is None or old[2] != stat.starttime:
                continue
            elapsed = (now_ns - old[3]) / 1e9
            if elapsed <= 0:
                continue
            total_read += max(0, read_bytes - old[0])
            total_write += max(0, write_bytes - old[1])
        self._previous = current
        # The caller divides by elapsed if it wants a rate; keep bytes for now.
        return (total_read, total_write)


class Rate:
    """Turn cumulative byte counters into a smoothed bytes/second value."""

    def __init__(self) -> None:
        self._last: tuple[int, int] | None = None
        self._value = (0.0, 0.0)

    def update(self, read_bytes: int, write_bytes: int, elapsed: float) -> tuple[int, int]:
        if self._last is None or elapsed <= 0:
            self._last = (read_bytes, write_bytes)
            return (int(self._value[0]), int(self._value[1]))
        read_rate = max(0, read_bytes - self._last[0]) / elapsed
        write_rate = max(0, write_bytes - self._last[1]) / elapsed
        self._last = (read_bytes, write_bytes)
        # Exponential smoothing keeps the bar readable at 2 Hz.
        self._value = (
            read_rate if self._value[0] == 0 else self._value[0] * 0.5 + read_rate * 0.5,
            write_rate if self._value[1] == 0 else self._value[1] * 0.5 + write_rate * 0.5,
        )
        return (int(self._value[0]), int(self._value[1]))
