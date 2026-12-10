#!/usr/bin/env bash
# Remove system-info for the current user. Leaves config unless --purge.
set -euo pipefail

PREFIX=${PREFIX:-$HOME/.local}
BIN_DIR="$PREFIX/bin"
APP_DIR="$PREFIX/lib/system-info"
CONFIG_HOME=${XDG_CONFIG_HOME:-$HOME/.config}
SYSTEMD_DIR="$CONFIG_HOME/systemd/user"
PLUGIN_DEST="$CONFIG_HOME/omarchy/plugins/seedcm.system-info"
GLOBAL_PLUGIN_DEST="$CONFIG_HOME/omarchy/plugins/seedcm.system-info-global"
PURGE=0
for arg in "$@"; do
  case "$arg" in
    --purge) PURGE=1 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

echo "==> Stopping the user service"
if command -v systemctl >/dev/null 2>&1; then
  systemctl --user disable --now system-info.service >/dev/null 2>&1 || true
fi
rm -f "$SYSTEMD_DIR/system-info.service"
command -v systemctl >/dev/null 2>&1 && systemctl --user daemon-reload || true

echo "==> Removing files"
rm -rf "$APP_DIR"
rm -f "$BIN_DIR/system-info" "$BIN_DIR/system-info-launch"

if [ -f "$CONFIG_HOME/hypr/bindings.lua" ]; then
  sed -i '/^-- system-info shortcuts$/,$d' "$CONFIG_HOME/hypr/bindings.lua"
  sed -i '/^-- system-fps-show shortcuts$/,$d' "$CONFIG_HOME/hypr/bindings.lua"
  command -v hyprctl >/dev/null 2>&1 && hyprctl reload >/dev/null 2>&1 || true
fi

echo "==> Removing the bar widget"
rm -rf "$PLUGIN_DEST" "$GLOBAL_PLUGIN_DEST"
python3 - "$CONFIG_HOME/omarchy/shell.json" <<'PY'
import json
import os
import shutil
import sys
import time

path = sys.argv[1]
if not os.path.exists(path):
    raise SystemExit(0)
try:
    with open(path, "r", encoding="utf-8") as handle:
        data = json.load(handle)
except (OSError, ValueError):
    raise SystemExit(0)
layout = (data.get("bar") or {}).get("layout") or {}
changed = False
for section, entries in layout.items():
    if not isinstance(entries, list):
        continue
    kept = [entry for entry in entries if not (isinstance(entry, dict) and entry.get("id") in ("seedcm.system-info", "seedcm.system-info-global"))]
    if len(kept) != len(entries):
        layout[section] = kept
        changed = True
if changed:
    shutil.copy2(path, path + ".bak." + time.strftime("%Y%m%d%H%M%S"))
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(data, handle, ensure_ascii=False, indent=2)
        handle.write("\n")
    print("removed the widget from shell.json")
PY

echo "==> Removing runtime state"
rm -rf "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/system-info"
rm -rf /dev/shm/system-info

if [ "$PURGE" = 1 ]; then
  rm -rf "$CONFIG_HOME/system-info"
fi

echo "Done."
