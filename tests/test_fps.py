from __future__ import annotations

import os
import struct
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

from system_fps_show import fps


def write_probe(
    path: Path,
    *,
    pid: int,
    api: str = "vulkan",
    timestamps: list[int] | None = None,
    seq: int = 2,
    start_ns: int = 1,
) -> None:
    stamps = [0] * fps.RING
    for index, stamp in enumerate((timestamps or [])[-fps.RING :]):
        stamps[index] = stamp
    index_value = len(timestamps or [])
    payload = fps.SHM_STRUCT.pack(
        b"FPSPROBE",
        fps.VERSION,
        2,
        pid,
        fps.RING,
        start_ns,
        seq,
        index_value,
        *stamps,
        index_value,
        0,
        api.encode(),
    )
    path.write_bytes(payload)


class ProbeReaderTest(unittest.TestCase):
    def test_reads_header_and_ring(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "123-vulkan.bin"
            write_probe(path, pid=123, timestamps=[10, 20, 30])
            sample = fps.read_probe_file(str(path))
            self.assertIsNotNone(sample)
            assert sample is not None
            self.assertEqual(sample.pid, 123)
            self.assertEqual(sample.api, "vulkan")
            self.assertEqual(sample.total_frames, 3)
            self.assertEqual(sample.timestamps, (10, 20, 30))

    def test_odd_sequence_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "123-vulkan.bin"
            write_probe(path, pid=123, timestamps=[10, 20], seq=3)
            self.assertIsNone(fps.read_probe_file(str(path)))

    def test_fps_and_frametime(self) -> None:
        now = time.monotonic_ns()
        step = int(1e9 / 60)
        stamps = [now - (60 - index) * step for index in range(61)]
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / f"{os.getpid()}-vulkan.bin"
            write_probe(path, pid=os.getpid(), timestamps=stamps)
            reader = fps.ProbeFps(directory, window_s=1.0)
            reading = reader.read([os.getpid()], now)
            self.assertIsNotNone(reading)
            assert reading is not None
            self.assertEqual(reading.source, "probe")
            self.assertEqual(reading.api, "vulkan")
            self.assertAlmostEqual(reading.value, 60.0, delta=1.0)
            self.assertAlmostEqual(reading.frametime_ms, 16.67, delta=0.3)

    def test_cleanup_removes_dead_pid(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "999999-vulkan.bin"
            write_probe(path, pid=999999, timestamps=[])
            old = time.time() - 120
            os.utime(path, (old, old))
            reader = fps.ProbeFps(directory)
            with mock.patch("system_fps_show.fps.os.kill", side_effect=ProcessLookupError):
                reader.read([], time.monotonic_ns())
            self.assertFalse(path.exists())


class MangoHudTest(unittest.TestCase):
    def test_reads_last_fresh_row(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            logs = Path(directory) / "MangoHud"
            logs.mkdir()
            log = logs / "Game_2026-01-01_00-00-00.log"
            log.write_text(
                "fps,frametime,cpu_load,gpu_load\n"
                "60.0,16.67,10,20\n"
                "59.8,16.72,11,21\n",
                encoding="utf-8",
            )
            previous = os.environ.get("XDG_DATA_HOME")
            os.environ["XDG_DATA_HOME"] = directory
            try:
                reader = fps.MangoHudFps(enabled=True)
                reading = reader.read([], time.time())
                self.assertIsNotNone(reading)
                assert reading is not None
                self.assertEqual(reading.value, 59.8)
                self.assertEqual(reading.frametime_ms, 16.72)
            finally:
                if previous is None:
                    os.environ.pop("XDG_DATA_HOME", None)
                else:
                    os.environ["XDG_DATA_HOME"] = previous

    def test_ambiguous_logs_without_a_name_are_ignored(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            logs = Path(directory) / "MangoHud"
            logs.mkdir()
            for index in range(2):
                (logs / f"other{index}_2026-01-01.log").write_text(
                    "fps,frametime\n60.0,16.67\n",
                    encoding="utf-8",
                )
            previous = os.environ.get("XDG_DATA_HOME")
            os.environ["XDG_DATA_HOME"] = directory
            try:
                reader = fps.MangoHudFps(enabled=True)
                self.assertIsNone(reader.read([], time.time()))
            finally:
                if previous is None:
                    os.environ.pop("XDG_DATA_HOME", None)
                else:
                    os.environ["XDG_DATA_HOME"] = previous


if __name__ == "__main__":
    unittest.main()
