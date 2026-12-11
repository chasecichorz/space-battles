#!/usr/bin/env bash
# Fetches the godot-steam-audio extension (MIT) with Valve's Steam Audio
# library (Apache 2.0) and puts the Linux parts into game/addons.
# Usage: tools/get-steam-audio.sh [ZIP]   (ZIP: an already downloaded copy)
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
url=https://github.com/stechyo/godot-steam-audio/releases/download/0.3.1/godot-steam-audio-v0.3.1.zip
sum=bac5b378e3a950859552305f59cca98c2b0a7788e5100ec179947b62df5d44ce
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
zip=${1:-}
if [ -z "$zip" ]; then
  zip=$tmp/gsa.zip
  curl -fsSL -o "$zip" "$url"
fi
echo "$sum  $zip" | sha256sum -c --quiet
dest=$here/game/addons/godot-steam-audio/bin
mkdir -p "$dest"
unzip -q -j -o "$zip" \
  addons/godot-steam-audio/bin/libphonon.so \
  'addons/godot-steam-audio/bin/libgodot-steam-audio.linux.*.x86_64.so' -d "$dest"
cp "$here/tools/steam-audio.gdextension" "$dest/libgodot-steam-audio.gdextension"
echo "Steam Audio is in $dest"
