"""Temperatures and clock speeds from hwmon and cpufreq.

Temperatures are per device, not per process: the kernel exposes a CPU
package sensor, a GPU sensor and an NVMe composite sensor, not a reading for
each process's share of them. The daemon labels them accordingly.
"""

from __future__ import annotations

import glob
import os
import re
from dataclasses import dataclass

from .util import read_text

_CPU_HWMON_NAMES = ("coretemp", "k10temp", "zenpower", "cpu_thermal", "soc_thermal")
_CPU_LABEL_HINTS = ("package", "tctl", "tdie", "cpu")


@dataclass(frozen=True)
class Temperature:
    celsius: float
    label: str
    source: str


def _read_number(path: str) -> float | None:
    try:
        return int(read_text(path).strip()) / 1000.0
    except (TypeError, ValueError):
        return None


def _temp_entries(hwmon: str) -> list[tuple[str, float, str]]:
    entries: list[tuple[str, float, str]] = []
    for path in glob.glob(os.path.join(hwmon, "temp*_input")):
        value = _read_number(path)
        if value is None:
            continue
        label = read_text(path.replace("_input", "_label")).strip()
        entries.append((label, value, os.path.basename(path)))
    return entries


def cpu_temperature() -> Temperature | None:
    for hwmon in glob.glob("/sys/class/hwmon/hwmon*"):
        name = read_text(os.path.join(hwmon, "name")).strip()
        if name not in _CPU_HWMON_NAMES:
            continue
        entries = _temp_entries(hwmon)
        if not entries:
            continue
        preferred = [
            entry for entry in entries if any(hint in entry[0].lower() for hint in _CPU_LABEL_HINTS)
        ]
        selected = max(preferred or entries, key=lambda entry: entry[1])
        label = selected[0] or name
        return Temperature(celsius=round(selected[1], 1), label=label, source=name)
    return None


def gpu_temperature(card: str) -> Temperature | None:
    hwmons = glob.glob(os.path.join("/sys/class/drm", card, "device", "hwmon", "hwmon*"))
    for hwmon in sorted(hwmons):
        entries = _temp_entries(hwmon)
        if not entries:
            continue
        edge = [entry for entry in entries if "edge" in entry[0].lower()]
        selected = edge[0] if edge else entries[0]
        label = selected[0] or read_text(os.path.join(hwmon, "name")).strip()
        source = read_text(os.path.join(hwmon, "name")).strip() or "hwmon"
        return Temperature(celsius=round(selected[1], 1), label=label, source=source)
    return None


def gpu_frequency(card: str, vendor: str) -> int | None:
    if vendor == "intel":
        paths = glob.glob(os.path.join("/sys/class/drm", card, "gt", "gt*", "rps_cur_freq_mhz"))
        values: list[int] = []
        for path in paths:
            try:
                values.append(int(read_text(path).strip()))
            except (TypeError, ValueError):
                continue
        if values:
            return max(values)
        single = os.path.join("/sys/class/drm", card, "gt_cur_freq_mhz")
        try:
            return int(read_text(single).strip())
        except (TypeError, ValueError):
            return None
    if vendor == "amd":
        path = os.path.join("/sys/class/drm", card, "device", "pp_dpm_sclk")
        for line in read_text(path).splitlines():
            if "*" not in line:
                continue
            match = re.search(r"(\d+)\s*Mhz", line, re.IGNORECASE)
            if match:
                return int(match.group(1))
        return None
    return None


def disk_temperatures() -> list[dict[str, object]]:
    devices: dict[str, dict[str, object]] = {}
    for hwmon in glob.glob("/sys/class/hwmon/hwmon*"):
        name = read_text(os.path.join(hwmon, "name")).strip()
        if name not in ("nvme", "drivetemp"):
            continue
        entries = _temp_entries(hwmon)
        if not entries:
            continue
        composite = next((entry for entry in entries if "composite" in entry[0].lower()), entries[0])
        device_path = os.path.join(hwmon, "device")
        try:
            device = os.path.basename(os.path.realpath(device_path))
        except OSError:
            continue
        block = device
        if name == "nvme" and device.startswith("nvme"):
            candidate = f"{device}n1"
            if os.path.exists(os.path.join("/sys/class/block", candidate)):
                block = candidate
        temperature = composite[1]
        # Some virtual/CI hwmon nodes report absolute zero or other sentinel
        # values; do not surface them as real disk temperatures.
        if not -40.0 < temperature < 200.0:
            continue
        model = read_text(os.path.join("/sys/class/block", block, "device", "model")).strip()
        devices[block] = {
            "name": block,
            "model": model,
            "temperature_c": round(temperature, 1),
            "sensor": composite[0] or name,
            "source": name,
        }
    return sorted(devices.values(), key=lambda item: str(item["name"]))


def cpu_frequency() -> dict[str, object]:
    current: list[float] = []
    caps: list[float] = []
    governor = ""
    for path in sorted(glob.glob("/sys/devices/system/cpu/cpufreq/policy*/scaling_cur_freq")):
        try:
            current.append(int(read_text(path).strip()) / 1000.0)
        except (TypeError, ValueError):
            continue
        policy = os.path.dirname(path)
        try:
            caps.append(int(read_text(os.path.join(policy, "cpuinfo_max_freq")).strip()) / 1000.0)
        except (TypeError, ValueError):
            pass
        if not governor:
            governor = read_text(os.path.join(policy, "scaling_governor")).strip()

    if not current:
        for line in read_text("/proc/cpuinfo").splitlines():
            if line.startswith("cpu MHz"):
                try:
                    current.append(float(line.split(":", 1)[1].strip()))
                except (TypeError, ValueError):
                    continue
    if not current:
        return {
            "frequency_mhz": None,
            "frequency_max_mhz": None,
            "frequency_cap_mhz": None,
            "governor": governor or None,
        }
    return {
        "frequency_mhz": round(sum(current) / len(current), 0),
        "frequency_max_mhz": round(max(current), 0),
        "frequency_cap_mhz": round(max(caps), 0) if caps else None,
        "governor": governor or None,
    }
