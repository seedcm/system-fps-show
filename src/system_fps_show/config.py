"""User configuration, loaded from ~/.config/system-fps-show/config.json."""

from __future__ import annotations

import json
from dataclasses import dataclass, field, fields
from typing import Any

from . import paths


@dataclass
class Config:
    # How often the daemon refreshes and rewrites state.json.
    interval_ms: int = 500
    # FPS is averaged over this window of presented frames.
    fps_window_s: float = 1.0
    # How many FPS samples the popup sparkline can draw.
    fps_history: int = 60
    # Filesystems shown in the popup.
    disk_paths: list[str] = field(default_factory=lambda: ["/"])
    # Read FPS out of a live MangoHud log when the probe is not loaded.
    enable_mangohud: bool = True
    # Ask nvidia-smi for dGPU utilisation and per-process data.
    enable_nvidia: bool = True
    # Include the process subtree of the focused window (Wine, launchers).
    process_subtree: bool = True

    @classmethod
    def load(cls, path: str | None = None) -> "Config":
        config = cls()
        raw = {}
        try:
            with open(path or paths.config_path(), "r", encoding="utf-8") as handle:
                raw = json.load(handle)
        except (OSError, ValueError):
            return config
        if not isinstance(raw, dict):
            return config
        known = {item.name: item for item in fields(cls)}
        for name, value in raw.items():
            if name not in known:
                continue
            expected = type(getattr(config, name))
            if expected is list and isinstance(value, list):
                setattr(config, name, [str(item) for item in value])
            elif expected is bool and isinstance(value, bool):
                setattr(config, name, value)
            elif expected is int and isinstance(value, int) and not isinstance(value, bool) and value > 0:
                setattr(config, name, value)
            elif expected is float and isinstance(value, (int, float)) and value > 0:
                setattr(config, name, float(value))
        config.interval_ms = max(100, min(5000, config.interval_ms))
        config.fps_window_s = max(0.25, min(5.0, config.fps_window_s))
        config.fps_history = max(10, min(240, config.fps_history))
        return config


def config_template() -> dict[str, Any]:
    return {
        "interval_ms": 500,
        "fps_window_s": 1.0,
        "fps_history": 60,
        "disk_paths": ["/"],
        "enable_mangohud": True,
        "enable_nvidia": True,
        "process_subtree": True,
    }
