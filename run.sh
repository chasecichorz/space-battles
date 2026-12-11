#!/usr/bin/env bash
# Starts Space Battles from this folder, without building a Nix package.
# Uses godot from PATH if it is there, otherwise the one from nixpkgs.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
if [ ! -f "$here/game/addons/godot-steam-audio/bin/libphonon.so" ]; then
  echo "Fetching Steam Audio (about 60 MB, once)..."
  "$here/tools/get-steam-audio.sh"
fi
if command -v godot >/dev/null; then
  godot=(godot)
else
  godot=(nix run nixpkgs#godot --)
fi
if [ ! -f "$here/game/.godot/extension_list.cfg" ]; then
  echo "Preparing the sounds (once)..."
  "${godot[@]}" --headless --path "$here/game" --import >/dev/null 2>&1 || true
  "${godot[@]}" --headless --path "$here/game" --import >/dev/null 2>&1
fi
exec "${godot[@]}" --path "$here/game" -- "$@"
