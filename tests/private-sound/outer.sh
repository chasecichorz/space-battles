#!/usr/bin/env bash
# Makes private folders and a private D-Bus session, then runs rig.sh.
# Nothing here touches the real session's sound, speech or display.
# Usage: outer.sh CMD...
S=$(cd "$(dirname "$0")" && pwd)
R=${SPACE_TEST_DIR:-/tmp/space-battles-test-$(id -u)}
rm -rf "$R"; mkdir -p "$R/run" "$R/home" "$R/state" "$R/config"; chmod 700 "$R/run"
exec env -u WAYLAND_DISPLAY -u DISPLAY -u DBUS_SESSION_BUS_ADDRESS -u PULSE_SERVER -u PIPEWIRE_REMOTE \
  SPACE_TEST_DIR="$R" XDG_RUNTIME_DIR="$R/run" HOME="$R/home" XDG_CONFIG_HOME="$R/config" XDG_STATE_HOME="$R/state" \
  XDG_DATA_HOME="$R/home/.local/share" XDG_CACHE_HOME="$R/home/.cache" \
  dbus-run-session -- "$S/rig.sh" "$@"
