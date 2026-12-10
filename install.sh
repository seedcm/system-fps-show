#!/usr/bin/env bash
# Install system-info for the current user (no sudo).
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PREFIX=${PREFIX:-$HOME/.local}
BIN_DIR="$PREFIX/bin"
APP_DIR="$PREFIX/lib/system-info"
CONFIG_HOME=${XDG_CONFIG_HOME:-$HOME/.config}
SYSTEMD_DIR="$CONFIG_HOME/systemd/user"
PLUGIN_DEST="$CONFIG_HOME/omarchy/plugins/seedcm.system-info"
GLOBAL_PLUGIN_DEST="$CONFIG_HOME/omarchy/plugins/seedcm.system-info-global"
WITH_PLUGIN=1
WITH_BAR=1
WITH_SERVICE=1
WITH_PROBES=1

for arg in "$@"; do
  case "$arg" in
    --no-plugin) WITH_PLUGIN=0 ;;
    --no-bar) WITH_BAR=0 ;;
    --no-service) WITH_SERVICE=0 ;;
    --no-probes) WITH_PROBES=0 ;;
    -h|--help)
      cat <<'EOF'
Usage: ./install.sh [options]

  --no-plugin    install the daemon and probes, not the Omarchy bar widget
  --no-bar       install the widget folder but leave the bar layout alone
  --no-service   do not enable or start the systemd user service
  --no-probes    skip building the OpenGL/Vulkan probes

PREFIX=/some/prefix overrides ~/.local.
EOF
      exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

say() { printf '  %s\n' "$*"; }
step() { printf '\n==> %s\n' "$*"; }

step "Installing the collector into $APP_DIR"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR"
cp -r "$ROOT/src/system_info" "$APP_DIR/"
find "$APP_DIR" -name __pycache__ -type d -prune -exec rm -rf {} +

step "Installing commands"
mkdir -p "$BIN_DIR"
install -m 0755 "$ROOT/bin/system-info" "$BIN_DIR/system-info"
install -m 0755 "$ROOT/bin/system-info-launch" "$BIN_DIR/system-info-launch"
say "$BIN_DIR/system-info"
say "$BIN_DIR/system-info-launch"

if [ "$WITH_PROBES" = 1 ]; then
  step "Building the frame probes"
  make -C "$ROOT/probe" clean >/dev/null
  make -C "$ROOT/probe" all >/dev/null
  HAVE32=0
  if make -C "$ROOT/probe" 32 >/dev/null 2>&1; then
    HAVE32=1
    say "built 64-bit and 32-bit probes"
  else
    say "built 64-bit probes (no 32-bit toolchain; 32-bit games will not report FPS)"
  fi

  INSTALL_PROBE="$APP_DIR/probe"
  mkdir -p "$INSTALL_PROBE/64" "$INSTALL_PROBE/vk64"
  install -m 0644 "$ROOT/probe/build/libsysteminfoprobe_gl.so" "$INSTALL_PROBE/64/"
  install -m 0644 "$ROOT/probe/build/libsysteminfoprobe_vk.so" "$INSTALL_PROBE/64/"
  install -m 0644 "$ROOT/probe/build/libsysteminfoprobe_vk.so" "$INSTALL_PROBE/vk64/"
  sed "s|@LIBRARY@|$INSTALL_PROBE/vk64/libsysteminfoprobe_vk.so|" \
    "$ROOT/probe/vk_layer.json.in" > "$INSTALL_PROBE/vk64/system-info.json"

  if [ "$HAVE32" = 1 ]; then
    mkdir -p "$INSTALL_PROBE/32" "$INSTALL_PROBE/vk32"
    install -m 0644 "$ROOT/probe/build32/libsysteminfoprobe_gl.so" "$INSTALL_PROBE/32/"
    install -m 0644 "$ROOT/probe/build32/libsysteminfoprobe_vk.so" "$INSTALL_PROBE/32/"
    install -m 0644 "$ROOT/probe/build32/libsysteminfoprobe_vk.so" "$INSTALL_PROBE/vk32/"
    sed "s|@LIBRARY@|$INSTALL_PROBE/vk32/libsysteminfoprobe_vk.so|" \
      "$ROOT/probe/vk_layer.json.in" > "$INSTALL_PROBE/vk32/system-info.json"
  fi
else
  say "skipped probes; FPS will only come from MangoHud logs"
fi

if [ "$WITH_PLUGIN" = 1 ]; then
  step "Installing the Omarchy bar widget"
  if ! command -v omarchy >/dev/null 2>&1; then
    say "omarchy not found; skip the widget"
  else
    rm -rf "$PLUGIN_DEST" "$GLOBAL_PLUGIN_DEST"
    mkdir -p "$PLUGIN_DEST" "$GLOBAL_PLUGIN_DEST"
    cp -r "$ROOT/plugin/." "$PLUGIN_DEST/"
    cp -r "$ROOT/plugin-global/." "$GLOBAL_PLUGIN_DEST/"
    if omarchy plugin validate "$PLUGIN_DEST" >/dev/null 2>&1 \
       && omarchy plugin validate "$GLOBAL_PLUGIN_DEST" >/dev/null 2>&1; then
      say "$PLUGIN_DEST"
      say "$GLOBAL_PLUGIN_DEST"
      if command -v omarchy-shell >/dev/null 2>&1; then
        omarchy-shell shell reloadPlugins >/dev/null 2>&1 || true
      fi
    else
      echo "plugin validation failed:" >&2
      omarchy plugin validate "$PLUGIN_DEST" >&2 || true
      omarchy plugin validate "$GLOBAL_PLUGIN_DEST" >&2 || true
      exit 1
    fi
    if [ "$WITH_BAR" = 1 ]; then
      if command -v omarchy-shell >/dev/null 2>&1 && omarchy-shell shell ping >/dev/null 2>&1; then
        if omarchy bar put seedcm.system-info --section left --after omarchy.workspaces >/dev/null 2>&1; then
          say "focus row placed on the left, after the workspaces"
        else
          say "could not place the focus row; run: omarchy bar put seedcm.system-info --section left --after omarchy.workspaces"
        fi
        if omarchy bar put seedcm.system-info-global --section right --index 0 >/dev/null 2>&1; then
          say "global row placed at the start of the right section"
        else
          say "could not place the global row; run: omarchy bar put seedcm.system-info-global --section right --index 0"
        fi
      else
        say "omarchy-shell is not running; widgets are installed but not placed"
      fi
    fi
    BINDINGS="$CONFIG_HOME/hypr/bindings.lua"
    if [ -f "$BINDINGS" ] && ! grep -q 'system-info shortcuts' "$BINDINGS"; then
      {
        echo ""
        cat "$ROOT/hypr/system-info-shortcuts.lua"
      } >> "$BINDINGS"
      say "keyboard shortcuts added to $BINDINGS"
      command -v hyprctl >/dev/null 2>&1 && hyprctl reload >/dev/null 2>&1 || true
    fi
  fi
fi

if [ "$WITH_SERVICE" = 1 ]; then
  step "Installing the systemd user service"
  mkdir -p "$SYSTEMD_DIR"
  sed "s|@EXECUTABLE@|$BIN_DIR/system-info|" \
    "$ROOT/systemd/system-info.service" > "$SYSTEMD_DIR/system-info.service"
  if command -v systemctl >/dev/null 2>&1; then
    systemctl --user daemon-reload
    systemctl --user enable system-info.service
    systemctl --user restart system-info.service
    say "system-info.service enabled and restarted"
  else
    say "systemctl not found; start $BIN_DIR/system-info daemon yourself"
  fi
fi

step "Done"
say "CLI:      $BIN_DIR/system-info status"
say "Steam:    Properties > Launch Options:  system-info-launch %command%"
say "Widgets:  focus row on the left (click for details) + global row on the right"
sleep 1
if [ -f "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/system-info/state.json" ]; then
  say "state:    ${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/system-info/state.json"
fi
