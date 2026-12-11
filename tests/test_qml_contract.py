"""Static contract checks for the large QML widget.

QML validation is not available on every CI distro; these checks catch the
kind of cleanup mistake that would otherwise only appear at runtime, such as
calling a root method that was deleted with dead code.
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WIDGET = ROOT / "plugin-global" / "BarWidget.qml"


class QmlContractTest(unittest.TestCase):
    def setUp(self) -> None:
        self.text = WIDGET.read_text(encoding="utf-8")

    def test_all_root_calls_are_defined(self) -> None:
        called = set(re.findall(r"root\.([A-Za-z_]\w*)\(", self.text))
        defined = set(re.findall(r"function\s+([A-Za-z_]\w*)\s*\(", self.text))
        # setting() comes from the Omarchy BarWidget base class.
        self.assertEqual(called - defined - {"setting"}, set())

    def test_panel_navigation_functions_exist(self) -> None:
        for name in (
            "panelColumns",
            "panelEntries",
            "panelSelection",
            "panelSetSelection",
            "shortcutMove",
            "shortcutAdjust",
            "panelConfirm",
        ):
            self.assertIn(f"function {name}(", self.text)

    def test_dead_settings_panel_is_gone(self) -> None:
        for marker in ("settingsCard", "settingsOpen", "runPanelKey", "ShortcutLine"):
            self.assertNotIn(marker, self.text)


if __name__ == "__main__":
    unittest.main()
