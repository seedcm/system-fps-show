from __future__ import annotations

import json
import os
import tempfile
import unittest
from pathlib import Path

from system_fps_show.cli import human_bytes, human_rate, pretty
from system_fps_show.mock import build_mock_state
from system_fps_show.util import atomic_write_json


class StateTest(unittest.TestCase):
    def test_mock_schema(self) -> None:
        state = build_mock_state()
        self.assertEqual(state["schema"], 1)
        self.assertTrue(state["fps"]["available"])
        self.assertGreater(state["fps"]["value"], 0)
        self.assertIn("window", state)
        self.assertIn("gpu", state)
        self.assertIn("disk", state)
        self.assertIn("display", state)
        self.assertIn("temperature_c", state["cpu"])
        self.assertIn("frequency_mhz", state["cpu"])
        self.assertIn("swap_total_bytes", state["memory"])
        self.assertIn("busy_percent", state["disk"])
        self.assertIn("devices", state["disk"])
        self.assertIn("temperature_c", state["gpu"])
        self.assertIn("global_percent", state["gpu"])
        self.assertIn("system_percent", state["memory"])
        self.assertIn("rx_bps", state["network"])
        self.assertIn("tx_bps", state["network"])

    def test_pretty_contains_sections(self) -> None:
        text = pretty(build_mock_state())
        self.assertIn("FPS", text)
        self.assertIn("Window", text)
        self.assertIn("ELDEN RING", text)

    def test_atomic_write_is_readable(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "state.json"
            atomic_write_json(str(path), {"schema": 1, "value": 42})
            self.assertEqual(json.loads(path.read_text()), {"schema": 1, "value": 42})
            self.assertEqual(os.stat(path).st_mode & 0o777, 0o600)

    def test_human_bytes(self) -> None:
        self.assertEqual(human_bytes(0), "0.0 B")
        self.assertEqual(human_bytes(1536), "1.5 KiB")
        self.assertIn("/s", human_rate(1024))


if __name__ == "__main__":
    unittest.main()
