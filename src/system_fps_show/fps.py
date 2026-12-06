"""FPS sources: the LD_PRELOAD/Vulkan-layer probe, then MangoHud logs.

The probe is the primary source because it measures actual presents. MangoHud
is read as a fallback when the user already runs it, without requiring any
launch-option change.
"""

from __future__ import annotations

import os
import struct
import time
from collections import deque
from dataclasses import dataclass
from glob import glob
from typing import Iterable

from . import paths, procfs
from .util import median, read_text

MAGIC = b"FPSPROBE"
VERSION = 1
RING = 512
# magic, version, api, pid, ring, start_ns, seq, total, ring[], index, reserved, api_name
SHM_STRUCT = struct.Struct("<8sIIiIQQQ512QII16s")
SHM_SIZE = SHM_STRUCT.size
SEQ_OFFSET = 32

API_NAMES = {1: "opengl", 2: "vulkan"}


@dataclass(frozen=True)
class ProbeSample:
    pid: int
    api: str
    timestamps: tuple[int, ...]
    total_frames: int
    last_ns: int


@dataclass(frozen=True)
class FpsReading:
    value: float
    frametime_ms: float
    source: str
    api: str | None
    pid: int | None
    frames: int
    age_ms: int
    idle: bool


def read_probe_file(path: str) -> ProbeSample | None:
    try:
        with open(path, "rb") as handle:
            data = handle.read(SHM_SIZE)
            handle.seek(SEQ_OFFSET)
            seq_after = handle.read(8)
    except OSError:
        return None
    if len(data) < SHM_SIZE:
        return None
    fields = SHM_STRUCT.unpack(data)
    magic = fields[0]
    version = fields[1]
    api_id = fields[2]
    pid = fields[3]
    ring = fields[4]
    start_ns = fields[5]
    seq = fields[6]
    total = fields[7]
    timestamps = fields[8 : 8 + RING]
    index = fields[8 + RING]
    api_name = fields[10 + RING].split(b"\0", 1)[0].decode("ascii", "replace")
    if magic != MAGIC or version != VERSION or ring != RING or pid <= 0:
        return None
    # A writer was mid-update, or updated between the two reads: try again on
    # the next tick rather than trusting a torn snapshot.
    if seq & 1 or seq_after != struct.pack("<Q", seq):
        return None
    if index > 1_000_000:
        return None
    now = 0  # filled by the caller's freshness check; ring validity is below
    valid = [stamp for stamp in timestamps if start_ns <= stamp <= 0x7FFFFFFFFFFFFFFF]
    return ProbeSample(
        pid=pid,
        api=api_name or API_NAMES.get(api_id, "unknown"),
        timestamps=tuple(valid),
        total_frames=total,
        last_ns=max(valid) if valid else 0,
    )


class ProbeFps:
    def __init__(self, shm_dir: str, window_s: float = 1.0, history: int = 60) -> None:
        self.shm_dir = shm_dir
        self.window_s = window_s
        self._ema: float | None = None
        self._key: tuple[int, str] | None = None
        self._last_cleanup = 0
        self.history: deque[float] = deque(maxlen=history)

    def _cleanup(self, now_ns: int) -> None:
        """Remove probe files whose process has exited (at most once a minute)."""
        if self._last_cleanup and now_ns - self._last_cleanup < 60_000_000_000:
            return
        self._last_cleanup = now_ns
        for path in glob(os.path.join(self.shm_dir, "*.bin")):
            try:
                pid = int(os.path.basename(path).split("-", 1)[0])
                age_s = time.time() - os.path.getmtime(path)
            except (OSError, ValueError):
                continue
            if age_s < 5:
                continue
            try:
                os.kill(pid, 0)
            except ProcessLookupError:
                try:
                    os.unlink(path)
                except OSError:
                    pass
            except PermissionError:
                continue

    def _candidates(self, pids: Iterable[int]) -> list[ProbeSample]:
        samples: list[ProbeSample] = []
        for pid in pids:
            for path in glob(os.path.join(self.shm_dir, f"{pid}-*.bin")):
                sample = read_probe_file(path)
                if sample is not None:
                    samples.append(sample)
        return samples

    def read(self, pids: Iterable[int], now_ns: int) -> FpsReading | None:
        self._cleanup(now_ns)
        samples = self._candidates(pids)
        now_ms = now_ns // 1_000_000
        fresh = [sample for sample in samples if now_ms - sample.last_ns // 1_000_000 < 2000]
        if not fresh:
            if self._ema is not None and samples:
                # The probe is loaded but the app has not presented for a
                # while: say idle rather than pretending the old rate holds.
                self._ema = None
            return None
        sample = max(fresh, key=lambda item: item.last_ns)
        recent = [
            stamp
            for stamp in sample.timestamps
            if now_ns - int(self.window_s * 1e9) <= stamp <= now_ns + 50_000_000
        ]
        recent.sort()
        last_age_ms = max(0, int((now_ns - sample.last_ns) / 1e6))
        idle = last_age_ms > 400

        value = 0.0
        frametime_ms = 0.0
        if len(recent) >= 2:
            diffs = [recent[index] - recent[index - 1] for index in range(1, len(recent))]
            diffs = [diff for diff in diffs if diff > 0]
            if diffs:
                frametime_ns = median(diffs)
                if frametime_ns > 0:
                    value = 1e9 / frametime_ns
                    frametime_ms = frametime_ns / 1e6
        elif sample.last_ns:
            value = 0.0

        key = (sample.pid, sample.api)
        if self._key != key:
            self._ema = None
            self._key = key
            self.history.clear()
        if idle:
            value = 0.0
        self._ema = value if self._ema is None else self._ema * 0.55 + value * 0.45
        if not idle:
            self.history.append(round(value, 1))

        return FpsReading(
            value=round(self._ema, 1),
            frametime_ms=round(frametime_ms, 2),
            source="probe",
            api=sample.api,
            pid=sample.pid,
            frames=len(recent),
            age_ms=last_age_ms,
            idle=idle,
        )


class MangoHudFps:
    def __init__(self, enabled: bool = True) -> None:
        self.enabled = enabled

    def _log_dirs(self) -> list[str]:
        candidates = [
            os.path.join(paths.data_home(), "MangoHud"),
            os.path.expanduser("~/.local/share/MangoHud"),
        ]
        seen: list[str] = []
        for path in candidates:
            if path not in seen and os.path.isdir(path):
                seen.append(path)
        return seen

    def _read_last_row(self, path: str) -> tuple[float, float] | None:
        try:
            size = os.path.getsize(path)
            with open(path, "rb") as handle:
                if size > 65536:
                    handle.seek(-65536, os.SEEK_END)
                data = handle.read()
        except OSError:
            return None
        for line in reversed(data.decode("utf-8", "replace").splitlines()):
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split(",")
            if len(parts) < 2:
                continue
            try:
                fps = float(parts[0])
                frametime = float(parts[1])
            except ValueError:
                continue
            if 0.5 <= fps <= 10000 and 0.02 <= frametime <= 5000:
                return (fps, frametime)
        return None

    def read(self, pids: Iterable[int], now: float) -> FpsReading | None:
        if not self.enabled:
            return None
        names = {procfs.process_name(pid).lower() for pid in pids}
        names = {name for name in names if len(name) >= 2}
        matches: list[tuple[bool, float, str, tuple[float, float]]] = []
        for directory in self._log_dirs():
            for path in glob(os.path.join(directory, "*.log")):
                try:
                    mtime = os.path.getmtime(path)
                except OSError:
                    continue
                if now - mtime > 10:
                    continue
                base = os.path.basename(path).lower()
                named = any(base.startswith(name) or name in base for name in names)
                row = self._read_last_row(path)
                if row is not None:
                    matches.append((named, mtime, path, row))
        if not matches:
            return None
        named_matches = [item for item in matches if item[0]]
        if named_matches:
            chosen = max(named_matches, key=lambda item: item[1])
        elif len(matches) == 1:
            # No process name in the file name (or no focused pids): only trust
            # the log when there is exactly one fresh candidate.
            chosen = matches[0]
        else:
            return None
        _, mtime, _, (fps, frametime) = chosen
        return FpsReading(
            value=round(fps, 1),
            frametime_ms=round(frametime, 2),
            source="mangohud",
            api=None,
            pid=None,
            frames=0,
            age_ms=max(0, int((now - mtime) * 1000)),
            idle=False,
        )


class FpsReader:
    def __init__(
        self,
        shm_dir: str | None = None,
        window_s: float = 1.0,
        history: int = 60,
        enable_mangohud: bool = True,
    ) -> None:
        self.probe = ProbeFps(shm_dir or paths.shm_dir(), window_s, history)
        self.mangohud = MangoHudFps(enable_mangohud)
        self.history = self.probe.history

    def read(
        self, pids: Iterable[int], now_ns: int, likely_game: bool = False
    ) -> dict[str, object]:
        pids = list(pids)
        reading = self.probe.read(pids, now_ns)
        if reading is None:
            reading = self.mangohud.read(pids, now_ns / 1e9)
        if reading is None:
            return {
                "available": False,
                "value": None,
                "frametime_ms": None,
                "source": None,
                "api": None,
                "pid": None,
                "frames": 0,
                "age_ms": None,
                "idle": False,
                "hint": "launch_probe" if likely_game else None,
                "history": list(self.history),
            }
        if reading.source == "mangohud":
            self.probe.history.append(reading.value)
        return {
            "available": True,
            "value": reading.value,
            "frametime_ms": reading.frametime_ms,
            "source": reading.source,
            "api": reading.api,
            "pid": reading.pid,
            "frames": reading.frames,
            "age_ms": reading.age_ms,
            "idle": reading.idle,
            "hint": None,
            "history": list(self.history),
        }
