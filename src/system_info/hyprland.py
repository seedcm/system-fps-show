"""Minimal Hyprland IPC client (no hyprctl process per poll).

The command socket speaks the same protocol hyprctl uses. The plugin only
needs the focused window and the monitor list, both of which are small JSON
documents.
"""

from __future__ import annotations

import glob
import json
import os
import socket
import time
from dataclasses import dataclass
from typing import Any


class HyprlandUnavailable(RuntimeError):
    pass


@dataclass
class HyprlandState:
    signature: str
    socket_path: str


class Hyprland:
    def __init__(self) -> None:
        self._state: HyprlandState | None = None
        self._monitors: list[dict[str, Any]] = []
        self._monitors_at = 0.0

    def _candidates(self) -> list[str]:
        runtime = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
        signature = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
        paths: list[str] = []
        if signature:
            paths.append(os.path.join(runtime, "hypr", signature, ".socket.sock"))
        paths.extend(glob.glob(os.path.join(runtime, "hypr", "*", ".socket.sock")))
        return paths

    def _resolve(self) -> HyprlandState:
        if self._state and os.path.exists(self._state.socket_path):
            return self._state
        candidates = [path for path in self._candidates() if os.path.exists(path)]
        if not candidates:
            raise HyprlandUnavailable(
                "Hyprland IPC socket not found (is HYPRLAND_INSTANCE_SIGNATURE set?)"
            )
        candidates.sort(key=lambda path: os.path.getmtime(path), reverse=True)
        chosen = candidates[0]
        self._state = HyprlandState(
            signature=os.path.basename(os.path.dirname(chosen)),
            socket_path=chosen,
        )
        return self._state

    def request(self, command: str, timeout: float = 1.5) -> str:
        state = self._resolve()
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        sock.settimeout(timeout)
        try:
            sock.connect(state.socket_path)
            sock.sendall(command.encode("utf-8"))
            chunks: list[bytes] = []
            while True:
                chunk = sock.recv(65536)
                if not chunk:
                    break
                chunks.append(chunk)
        except (OSError, socket.timeout) as error:
            self._state = None
            raise HyprlandUnavailable(f"Hyprland IPC failed: {error}") from error
        finally:
            sock.close()
        return b"".join(chunks).decode("utf-8", "replace")

    def json(self, command: str) -> Any:
        raw = self.request(command).strip()
        if not raw:
            return None
        try:
            return json.loads(raw)
        except ValueError as error:
            raise HyprlandUnavailable(f"Hyprland returned invalid JSON: {error}") from error

    def active_window(self) -> dict[str, Any] | None:
        data = self.json("j/activewindow")
        if not isinstance(data, dict) or not data:
            return None
        # Hyprland returns a dict full of empties when nothing is focused.
        if not data.get("address") or not data.get("pid"):
            return None
        return data

    def monitors(self, max_age: float = 3.0) -> list[dict[str, Any]]:
        now = time.monotonic()
        if self._monitors and now - self._monitors_at < max_age:
            return self._monitors
        data = self.json("j/monitors")
        if isinstance(data, list):
            self._monitors = [item for item in data if isinstance(item, dict)]
            self._monitors_at = now
        return self._monitors

    def monitor_for(self, window: dict[str, Any] | None) -> dict[str, Any] | None:
        monitors = self.monitors()
        if not monitors:
            return None
        if window is not None:
            index = window.get("monitor")
            for monitor in monitors:
                if monitor.get("id") == index:
                    return monitor
        for monitor in monitors:
            if monitor.get("focused"):
                return monitor
        return monitors[0]

    def version(self) -> str:
        try:
            return self.request("version").strip().splitlines()[0]
        except HyprlandUnavailable:
            return ""
