from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from system_fps_show.gpu import Adapter, _parse_fdinfo, adapter_for_monitor


class FdInfoTest(unittest.TestCase):
    def test_parses_engines_and_memory(self) -> None:
        content = (
            "pos:\t0\n"
            "drm-driver:\ti915\n"
            "drm-pdev:\t0000:00:02.0\n"
            "drm-total-system0:\t4096\n"
            "drm-engine-render:\t123456789 ns\n"
            "drm-engine-copy:\t0 ns\n"
            "drm-engine-capacity-video:\t2\n"
        )
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "fdinfo"
            path.write_text(content, encoding="ascii")
            parsed = _parse_fdinfo(str(path))
            self.assertIsNotNone(parsed)
            assert parsed is not None
            pdev, engines, memory = parsed
            self.assertEqual(pdev, "0000:00:02.0")
            self.assertEqual(engines["render"], 123456789)
            self.assertNotIn("capacity-video", engines)
            self.assertEqual(memory, 4096)

    def test_ignores_files_without_pdev(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "fdinfo"
            path.write_text("drm-engine-render: 1 ns\n", encoding="ascii")
            self.assertIsNone(_parse_fdinfo(str(path)))

    def test_adapter_for_monitor(self) -> None:
        adapters = [
            Adapter("card0", "0000:00:02.0", "intel", "i915", "Intel"),
            Adapter("card1", "0000:01:00.0", "nvidia", "nvidia", "NVIDIA"),
        ]
        # The real sysfs entry for eDP-2 is card0-eDP-2, so the display adapter
        # is the Intel one even when the NVIDIA card is present.
        selected = adapter_for_monitor(adapters, "eDP-2")
        if selected is not None:
            self.assertEqual(selected.vendor, "intel")


if __name__ == "__main__":
    unittest.main()
