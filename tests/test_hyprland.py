from __future__ import annotations

import time
import unittest

from system_fps_show.hyprland import Hyprland


class MonitorSelectionTest(unittest.TestCase):
    def test_prefers_window_monitor(self) -> None:
        client = Hyprland()
        client._monitors = [
            {"id": 0, "name": "eDP-2", "focused": False},
            {"id": 1, "name": "DP-3", "focused": True},
        ]
        client._monitors_at = time.monotonic()
        monitor = client.monitor_for({"monitor": 0})
        assert monitor is not None
        self.assertEqual(monitor["name"], "eDP-2")

    def test_falls_back_to_focused_monitor(self) -> None:
        client = Hyprland()
        client._monitors = [
            {"id": 0, "name": "eDP-2", "focused": True},
            {"id": 1, "name": "DP-3", "focused": False},
        ]
        client._monitors_at = time.monotonic()
        monitor = client.monitor_for(None)
        assert monitor is not None
        self.assertEqual(monitor["name"], "eDP-2")


if __name__ == "__main__":
    unittest.main()
