"""Per-process TCP throughput from ss(8).

/proc/<pid>/net/dev is network-namespace scoped, so it cannot answer how much
a process sent. TCP socket byte counters from ss -tinp can: the kernel exposes
bytes_sent/bytes_received per socket together with the owning PID. We sum only
the focused process tree's sockets and never fall back to system-wide counters.

This covers TCP; UDP traffic has no byte counters in ss and therefore shows as
"--" when there is no TCP socket.
"""

from __future__ import annotations

import re
import subprocess
from typing import Iterable

_PID_RE = re.compile(r"pid=(\d+)")
_SENT_RE = re.compile(r"bytes_sent:(\d+)")
_RECV_RE = re.compile(r"bytes_received:(\d+)")


def parse_ss_tcp(text: str) -> dict[int, tuple[int, int, int]]:
    """Return pid -> (bytes_sent, bytes_received, socket_count)."""
    totals: dict[int, tuple[int, int, int]] = {}
    current_pid: int | None = None
    current_sent: int | None = None
    current_recv: int | None = None

    def commit() -> None:
        nonlocal current_pid, current_sent, current_recv
        if current_pid is not None and current_sent is not None and current_recv is not None:
            old = totals.get(current_pid)
            if old is None:
                totals[current_pid] = (current_sent, current_recv, 1)
            else:
                totals[current_pid] = (
                    old[0] + current_sent,
                    old[1] + current_recv,
                    old[2] + 1,
                )
        current_sent = None
        current_recv = None

    for line in text.splitlines():
        if not line.strip():
            commit()
            current_pid = None
            continue
        if line.startswith("State") or line.startswith("Netid"):
            continue
        if not line[0].isspace():
            commit()
            pids = _PID_RE.findall(line)
            current_pid = int(pids[0]) if pids else None
            sent = _SENT_RE.search(line)
            recv = _RECV_RE.search(line)
            current_sent = int(sent.group(1)) if sent else None
            current_recv = int(recv.group(1)) if recv else None
            continue
        if current_pid is None:
            continue
        sent = _SENT_RE.search(line)
        recv = _RECV_RE.search(line)
        if sent:
            current_sent = int(sent.group(1))
        if recv:
            current_recv = int(recv.group(1))
    commit()
    return totals


def _process_name(pid: int) -> str:
    try:
        with open(f"/proc/{pid}/comm", "r", encoding="utf-8", errors="replace") as handle:
            return handle.read().strip()
    except OSError:
        return ""


class ProcessNetworkMeter:
    """Rates for a focused PID subtree, using ss TCP byte deltas."""

    def __init__(self, interval_s: float = 1.0) -> None:
        self.interval_ns = int(max(0.2, interval_s) * 1e9)
        self._last_scan_ns = 0
        self._previous: dict[int, tuple[int, int]] = {}
        self._rates: dict[int, tuple[float, float]] = {}
        self._sockets: dict[int, int] = {}
        self._available = True

    def _scan(self, now_ns: int) -> None:
        try:
            proc = subprocess.run(
                ["ss", "-tinp"],
                capture_output=True,
                text=True,
                timeout=1.0,
                check=False,
            )
        except (OSError, subprocess.TimeoutExpired):
            self._available = False
            self._rates = {}
            self._sockets = {}
            self._previous = {}
            self._last_scan_ns = now_ns
            return

        raw = parse_ss_tcp(proc.stdout)
        elapsed = (now_ns - self._last_scan_ns) / 1e9 if self._last_scan_ns else 0.0
        rates: dict[int, tuple[float, float]] = {}
        sockets: dict[int, int] = {}
        for pid, (sent, recv, socket_count) in raw.items():
            sockets[pid] = socket_count
            previous = self._previous.get(pid)
            if previous is not None and elapsed > 0:
                rates[pid] = (
                    max(0.0, (recv - previous[1]) / elapsed),
                    max(0.0, (sent - previous[0]) / elapsed),
                )
            else:
                rates[pid] = (0.0, 0.0)
        self._available = True
        self._rates = rates
        self._sockets = sockets
        self._previous = {pid: (sent, recv) for pid, (sent, recv, _count) in raw.items()}
        self._last_scan_ns = now_ns

    def sample(self, pids: Iterable[int], now_ns: int) -> dict[str, object]:
        pids = list(pids)
        if not pids:
            return {
                "rx_bps": 0.0,
                "tx_bps": 0.0,
                "scope": "process",
                "source": "ss",
                "available": self._available,
                "sockets": 0,
                "network_pids": [],
                "processes": [],
            }
        if not self._last_scan_ns or now_ns - self._last_scan_ns >= self.interval_ns:
            self._scan(now_ns)
        rx = sum(self._rates.get(pid, (0.0, 0.0))[0] for pid in pids)
        tx = sum(self._rates.get(pid, (0.0, 0.0))[1] for pid in pids)
        sockets = sum(self._sockets.get(pid, 0) for pid in pids)
        network_pids = sorted(pid for pid in pids if self._sockets.get(pid, 0) > 0)
        processes = [
            {
                "pid": pid,
                "name": _process_name(pid),
                "sockets": self._sockets.get(pid, 0),
            }
            for pid in network_pids[:8]
        ]
        return {
            "rx_bps": round(rx, 1),
            "tx_bps": round(tx, 1),
            "scope": "process",
            "source": "ss",
            "available": self._available,
            "sockets": sockets,
            "network_pids": network_pids[:16],
            "processes": processes,
        }
