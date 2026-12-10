"""The long-running collector: one state.json every interval_ms."""

from __future__ import annotations

import fcntl
import os
import signal
import sys
import threading
import time
import traceback
from typing import Any

from . import __version__, paths
from .collector import Collector
from .config import Config
from .mock import build_mock_state
from .util import atomic_write_json


def _acquire_lock():
    handle = open(paths.lock_path(), "w", encoding="ascii")
    try:
        fcntl.flock(handle.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        handle.close()
        return None
    handle.write(str(os.getpid()))
    handle.flush()
    return handle


def _log(message: str) -> None:
    print(f"[system-info] {message}", file=sys.stderr, flush=True)


def run_daemon(
    interval_s: float | None = None,
    once: bool = False,
    mock: bool = False,
    write_state: bool = True,
    verbose: bool = False,
    keep_state: bool = False,
) -> int:
    config = Config.load()
    interval = interval_s if interval_s is not None else config.interval_ms / 1000.0
    interval = max(0.1, min(5.0, interval))
    config.interval_ms = int(interval * 1000)

    lock = _acquire_lock() if not once else None
    if not once and lock is None:
        _log("daemon already running; nothing to do")
        return 0

    collector: Collector | None = None
    try:
        collector = Collector(config, mock=mock)
        if once:
            if mock:
                state = build_mock_state()
            else:
                state = collector.collect()
                # Warm up once so CPU/disk deltas and the nvidia sampler have
                # something to report, then collect a second time.
                time.sleep(min(0.8, interval))
                state = collector.collect()
            if write_state:
                atomic_write_json(paths.state_path(), state)
            print_json(state)
            return 0

        stop = threading.Event()

        def request_stop(signum, frame):  # noqa: ARG001
            stop.set()

        signal.signal(signal.SIGTERM, request_stop)
        signal.signal(signal.SIGINT, request_stop)
        _log(f"started (pid {os.getpid()}, {interval:.2f}s interval)")
        next_at = time.monotonic()
        while not stop.is_set():
            try:
                state = build_mock_state() if mock else collector.collect()
                if mock:
                    state["generated_at"] = round(time.time(), 3)
                if write_state:
                    atomic_write_json(paths.state_path(), state)
                if verbose:
                    window = state.get("window") or {}
                    fps = state.get("fps") or {}
                    _log(
                        f"{window.get('class', '-')}: fps={fps.get('value')} "
                        f"cpu={state['cpu']['process_percent']} "
                        f"gpu={state['gpu'].get('process_percent')}"
                    )
            except Exception as error:  # noqa: BLE001 - keep the daemon alive
                _log(f"collection failed: {error}")
                if verbose:
                    traceback.print_exc()
            next_at += interval
            delay = next_at - time.monotonic()
            if delay < 0:
                next_at = time.monotonic()
                delay = 0
            stop.wait(delay)
        _log("stopped")
        return 0
    finally:
        if collector is not None:
            collector.close()
        if not once and not keep_state:
            try:
                os.unlink(paths.state_path())
            except OSError:
                pass
        if lock is not None:
            lock.close()


def print_json(state: Any) -> None:
    import json

    print(json.dumps(state, ensure_ascii=False, separators=(",", ":")))
