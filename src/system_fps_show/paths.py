"""Filesystem locations shared by the daemon, the CLI and the QML plugin.

Everything the plugin reads lives in the user's runtime directory, so no
configuration is needed on the QML side: it computes the same path from
XDG_RUNTIME_DIR.
"""

from __future__ import annotations

import os

APP_NAME = "system-fps-show"
PLUGIN_ID = "seedcm.system-fps-show"
GLOBAL_PLUGIN_ID = "seedcm.system-fps-show-global"
STATE_FILE = "state.json"


def _ensure_dir(path: str, mode: int = 0o700) -> str:
    os.makedirs(path, mode=mode, exist_ok=True)
    try:
        os.chmod(path, mode)
    except OSError:
        pass
    return path


def runtime_root() -> str:
    base = os.environ.get("XDG_RUNTIME_DIR") or f"/tmp/{APP_NAME}-{os.getuid()}"
    return _ensure_dir(os.path.join(base, APP_NAME))


def state_path() -> str:
    return os.path.join(runtime_root(), STATE_FILE)


def lock_path() -> str:
    return os.path.join(runtime_root(), "daemon.lock")


def shm_dir() -> str:
    path = os.environ.get("FPS_SHOW_SHM_DIR") or "/dev/shm/system-fps-show"
    return _ensure_dir(path)


def config_dir() -> str:
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    return os.path.join(base, APP_NAME)


def config_path() -> str:
    return os.path.join(config_dir(), "config.json")


def data_home() -> str:
    return os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")


def install_root() -> str:
    """Where install.sh puts the Python package and probes."""
    return os.environ.get("FPS_SHOW_ROOT") or os.path.expanduser(
        "~/.local/lib/system-fps-show"
    )


def plugin_dir(plugin_id: str = PLUGIN_ID) -> str:
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    return os.path.join(base, "omarchy", "plugins", plugin_id)
