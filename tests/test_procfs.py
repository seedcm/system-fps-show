from __future__ import annotations

import os
import subprocess
import unittest

from system_fps_show import procfs


class ProcfsTest(unittest.TestCase):
    def test_self_stat(self) -> None:
        stat = procfs.read_stat(os.getpid())
        self.assertIsNotNone(stat)
        assert stat is not None
        self.assertGreaterEqual(stat.threads, 1)
        self.assertGreaterEqual(stat.ticks, 0)

    def test_subtree_contains_self(self) -> None:
        pids = procfs.subtree(os.getpid())
        self.assertIn(os.getpid(), pids)

    def test_subtree_contains_child(self) -> None:
        child = subprocess.Popen(["sleep", "30"])
        try:
            pids = procfs.subtree(os.getpid())
            self.assertIn(child.pid, pids)
        finally:
            child.terminate()
            child.wait(timeout=5)

    def test_related_contains_child(self) -> None:
        child = subprocess.Popen(["sleep", "30"])
        try:
            pids = procfs.related(os.getpid())
            self.assertIn(child.pid, pids)
        finally:
            child.terminate()
            child.wait(timeout=5)

    def test_vm_backend_ignores_regular_window(self) -> None:
        self.assertEqual(
            procfs._vm_backend_pids({"class": "foot", "title": "term"}),
            [],
        )

    def test_process_info(self) -> None:
        info = procfs.process_info(os.getpid())
        self.assertIsNotNone(info)
        assert info is not None
        self.assertEqual(info.pid, os.getpid())
        self.assertGreater(info.rss_bytes, 0)

    def test_per_core_cpu_shape(self) -> None:
        rows = procfs.per_core_cpu_ticks()
        self.assertGreater(len(rows), 0)
        for busy, total in rows:
            self.assertGreaterEqual(busy, 0)
            self.assertGreater(total, 0)
            self.assertLessEqual(busy, total)

    def test_system_memory_and_cpu(self) -> None:
        memory = procfs.memory()
        self.assertGreater(memory["total_bytes"], 0)
        self.assertLessEqual(memory["used_bytes"], memory["total_bytes"])
        busy, total = procfs.system_cpu_ticks()
        self.assertGreater(total, 0)
        self.assertGreaterEqual(busy, 0)

    def test_disk_usage_and_sectors(self) -> None:
        usage = procfs.disk_usage("/")
        self.assertIsNotNone(usage)
        assert usage is not None
        self.assertGreater(usage.total_bytes, 0)
        self.assertGreaterEqual(usage.used_percent, 0)
        read_sectors, write_sectors = procfs.disk_sectors()
        self.assertGreaterEqual(read_sectors, 0)
        self.assertGreaterEqual(write_sectors, 0)


if __name__ == "__main__":
    unittest.main()
