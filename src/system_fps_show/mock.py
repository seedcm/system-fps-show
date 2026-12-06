"""A realistic state document for screenshots and for testing the plugin."""

from __future__ import annotations

import time

from . import __version__


def build_mock_state() -> dict:
    now = time.time()
    history = [
        118.4, 118.1, 117.9, 118.5, 118.8, 119.0, 118.7, 118.2, 117.6, 118.0,
        118.3, 118.9, 119.2, 118.6, 118.4, 118.1, 117.8, 118.2, 118.7, 119.1,
        119.3, 118.8, 118.3, 117.9, 118.4, 118.6, 118.9, 119.0, 118.5, 118.2,
    ]
    return {
        "schema": 1,
        "app": {"name": "system-fps-show", "version": __version__, "pid": 0},
        "generated_at": round(now, 3),
        "uptime_s": 3600.0,
        "interval_ms": 500,
        "hyprland": {"ok": True, "signature": "mock", "error": None},
        "window": {
            "title": "ELDEN RING",
            "class": "steam_app_1245620",
            "address": "0x55d3f0c2a1b0",
            "pid": 4242,
            "xwayland": True,
            "fullscreen": 1,
            "monitor": "eDP-2",
            "workspace": "2",
            "size": {"width": 3072, "height": 1920},
            "position": {"x": 0, "y": 0},
        },
        "process": {
            "pid": 4242,
            "name": "eldenring.exe",
            "cmdline": "Z:\\Games\\ELDEN RING\\Game\\eldenring.exe -steam",
            "threads": 38,
            "pids": [4242, 4243, 4244],
            "pids_total": 3,
            "rss_bytes": 6_710_000_000,
        },
        "cpu": {
            "process_percent": 143.2,
            "system_percent": 22.8,
            "cores": 16,
            "load": [3.21, 2.74, 2.12],
        },
        "gpu": {
            "name": "Intel Arc Graphics (Meteor Lake-P)",
            "vendor": "intel",
            "pdev": "0000:00:02.0",
            "process_percent": 67.8,
            "system_percent": None,
            "memory_process_bytes": 2_147_000_000,
            "memory_used_bytes": None,
            "memory_total_bytes": None,
            "temperature_c": None,
            "source": "fdinfo",
            "adapters": [
                {
                    "name": "Intel Arc Graphics (Meteor Lake-P)",
                    "vendor": "intel",
                    "pdev": "0000:00:02.0",
                    "process_percent": 67.8,
                    "system_percent": None,
                },
                {
                    "name": "NVIDIA GeForce RTX 4060 Laptop GPU",
                    "vendor": "nvidia",
                    "pdev": "0000:01:00.0",
                    "process_percent": None,
                    "system_percent": 3.0,
                },
            ],
        },
        "memory": {
            "process_bytes": 6_710_000_000,
            "system_total_bytes": 32_292_128 * 1024,
            "system_used_bytes": 13_200_000_000,
            "system_available_bytes": 19_092_128 * 1024,
        },
        "disk": {
            "process_read_bps": 12_800_000,
            "process_write_bps": 1_450_000,
            "system_read_bps": 48_200_000,
            "system_write_bps": 9_800_000,
            "paths": [
                {
                    "path": "/",
                    "total_bytes": 931_000_000_000,
                    "free_bytes": 412_000_000_000,
                    "used_bytes": 519_000_000_000,
                    "used_percent": 55.7,
                }
            ],
        },
        "display": {
            "name": "eDP-2",
            "width": 3072,
            "height": 1920,
            "logical_width": 2304,
            "logical_height": 1440,
            "refresh_hz": 165.0,
            "scale": 1.333,
            "x": 0,
            "y": 0,
        },
        "fps": {
            "available": True,
            "value": 118.4,
            "frametime_ms": 8.44,
            "source": "probe",
            "api": "vulkan",
            "pid": 4242,
            "frames": 118,
            "age_ms": 12,
            "idle": False,
            "hint": None,
            "history": history,
        },
        "errors": [],
    }
