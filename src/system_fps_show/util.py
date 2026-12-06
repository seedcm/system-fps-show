"""Small helpers shared by the collector modules."""

from __future__ import annotations

import json
import math
import os
import tempfile
import time
from typing import Any


def read_text(path: str, default: str = "") -> str:
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as handle:
            return handle.read()
    except OSError:
        return default


def read_int(path: str, default: int | None = None) -> int | None:
    try:
        return int(read_text(path).strip())
    except (TypeError, ValueError):
        return default


def parse_key_values(path: str, separator: str = ":") -> dict[str, str]:
    values: dict[str, str] = {}
    for line in read_text(path).splitlines():
        key, sep, value = line.partition(separator)
        if sep:
            values[key.strip()] = value.strip()
    return values


def clamp(value: float, low: float, high: float) -> float:
    return max(low, min(high, value))


def safe_div(numerator: float, denominator: float, default: float = 0.0) -> float:
    if not denominator:
        return default
    return numerator / denominator


def percent(part: float, whole: float) -> float:
    return clamp(safe_div(part, whole) * 100.0, 0.0, 100.0)


def mean(values: list[float]) -> float:
    return sum(values) / len(values) if values else 0.0


def median(values: list[float]) -> float:
    if not values:
        return 0.0
    ordered = sorted(values)
    middle = len(ordered) // 2
    if len(ordered) % 2:
        return ordered[middle]
    return (ordered[middle - 1] + ordered[middle]) / 2.0


def monotonic_ns() -> int:
    return time.monotonic_ns()


def wall_time() -> float:
    return time.time()


def atomic_write_json(path: str, payload: Any, mode: int = 0o600) -> None:
    """Write JSON atomically so a reader never sees a partial document."""
    directory = os.path.dirname(path) or "."
    fd, tmp_path = tempfile.mkstemp(prefix=".state.", suffix=".tmp", dir=directory)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(payload, handle, ensure_ascii=False, separators=(",", ":"))
            handle.flush()
            os.fsync(handle.fileno())
        os.chmod(tmp_path, mode)
        os.replace(tmp_path, path)
    except BaseException:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        raise


def finite(value: float | None) -> float | None:
    if value is None:
        return None
    if isinstance(value, float) and (math.isnan(value) or math.isinf(value)):
        return None
    return value


def round_or_none(value: float | None, digits: int = 1) -> float | None:
    if value is None:
        return None
    return round(value, digits)


def int_or_none(value: int | None) -> int | None:
    return int(value) if value is not None else None
