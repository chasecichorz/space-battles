#!/usr/bin/env bash
# All checks of Space Battles. Needs Nix. Plays nothing aloud: sound goes
# to a private PipeWire with no sound cards, and is recorded to files.
# Usage: tests/run-tests.sh [OUT_DIR]     (default: /tmp/space-battles-recordings)
# Set GODOT to a godot binary to skip "nix build nixpkgs#godot".
# Set ONLY to a space separated list of section numbers to run only those.
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
out=$(readlink -f "${1:-/tmp/space-battles-recordings}"); mkdir -p "$out"
if [ -z "${GODOT:-}" ]; then
  # Only the program itself: path-info also names the manual page output.
  GODOT=$(nix build --no-link --print-out-paths 'nixpkgs#godot^out')/bin/godot
fi
export GODOT
py=(nix shell --impure --expr 'with import <nixpkgs> {}; python3.withPackages (p: [p.numpy p.scipy p.soundfile])' -c python3 -I)
[ -f "$here/game/addons/godot-steam-audio/bin/libphonon.so" ] || "$here/tools/get-steam-audio.sh"
gh=$(mktemp -d)
HOME=$gh "$GODOT" --headless --path "$here/game" --import >/dev/null 2>&1
HOME=$gh "$GODOT" --headless --path "$here/game" --import >/dev/null 2>&1 || { echo "FAIL: import"; exit 1; }
fail=0
want() { [ -z "${ONLY:-}" ] || [[ " $ONLY " == *" $1 "* ]]; }

# A headless run with a fresh, private home (so saved settings and
# progress start empty). Usage: headless LOGNAME GAME_ARGS...
headless() {
  local name=$1; shift
  local h; h=$(mktemp -d)
  HOME=$h XDG_DATA_HOME=$h/.local/share timeout 900 "$GODOT" --headless --audio-driver Dummy --path "$here/game" -- "$@" > "$out/$name.txt" 2>&1
  local code=$?
  rm -rf "$h"
  return $code
}
# A run in the private sound system, recorded. Usage: recorded OUT_NAME GAME_ARGS...
recorded() {
  local name=$1; shift
  "$here/tests/private-sound/outer.sh" "$here/tests/private-sound/record-run.sh" "$out/$name.wav" "$@" 2>&1 | grep -E 'STOP|game exit'
}
recorded_x11() {
  local name=$1; shift
  "$here/tests/private-sound/outer.sh" "$here/tests/private-sound/record-x11.sh" "$out/$name.wav" "$@" 2>&1 | grep -E 'STOP|game exit|taken'
}
loud() { "${py[@]}" "$here/tests/loudness.py" "$@"; }

if want 1; then
  echo "== 1. Controls (made-up key and controller events, remapping, inverted pitch)"
  headless input --test-input || fail=1
  grep -E '^(FAIL|INPUT TEST)' "$out/input.txt"
  echo "== 1b. Spoken menus (made-up keys and controller), remapping in the menu"
  headless menus --test=menu_test || fail=1
  grep -E '^(FAIL|MENU TEST)' "$out/menus.txt"
  echo "== 1c. Game flow: pause, game over, fly again"
  headless flow --autopilot-flow || fail=1
  grep -E '^FLOW' "$out/flow.txt"
  grep -q 'FLOW RESULT: PASS' "$out/flow.txt" || fail=1
  echo "== 1d. Difficulty: the robot pilot against one fighter, eight times each"
  headless difficulty --test=difficulty_test || fail=1
  grep -E '^DIFFICULTY' "$out/difficulty.txt"
fi
if want 2; then
  echo "== 2. Measured flight: placed sounds, a fight, damage (recorded privately)"
  recorded autopilot --autopilot
  "${py[@]}" "$here/tests/analyse.py" "$out/autopilot.wav" "$out/autopilot.log" || fail=1
  echo "== 2b. Every engine sound placed around you (recorded privately)"
  recorded engines --test=engine_compare
  "${py[@]}" "$here/tests/analyse_places.py" "$out/engines.wav" "$out/engines.log" | sed -n '/^Summary/,$p'
  grep -q 'RESULT: PASS' <("${py[@]}" "$here/tests/analyse_places.py" "$out/engines.wav" "$out/engines.log") || fail=1
fi
if want 4; then
  echo "== 4. Space feels real: distance, your cockpit, the radar (recorded privately)"
  recorded distance --test=distance_test
  "${py[@]}" "$here/tests/analyse_distance.py" "$out/distance.wav" "$out/distance.log" || fail=1
  recorded cockpit --test=cockpit_test
  grep -E '^COCKPIT' "$out/cockpit.log"
  grep -q 'COCKPIT RESULT: PASS' "$out/cockpit.log" || fail=1
  "${py[@]}" "$here/tests/analyse_cockpit.py" "$out/cockpit.wav" "$out/cockpit.log" || fail=1
  recorded radar --test=radar_test
  grep -E '^SAY' "$out/radar.log"
  "${py[@]}" "$here/tests/analyse_radar.py" "$out/radar.wav" "$out/radar.log" || fail=1
fi
if want 5; then
  echo "== 5. More to fight: enemy kinds, waves, missiles, flares, asteroids"
  headless types --test=enemy_types_test || fail=1
  grep -E '^TYPES: (PASS|FAIL|[a-z]+: average|one hit)' "$out/types.txt"
  headless waves --test=waves_test || fail=1
  grep -E '^WAVES: (FAIL|PASS: waves|PASS: several)|^WAVES RESULT' "$out/waves.txt"
  headless missiles --test=missile_test || fail=1
  grep -E '^MISSILE' "$out/missiles.txt" | grep -v trial
  headless rocks --test=asteroid_test || fail=1
  grep -E '^ROCKS' "$out/rocks.txt"
  echo "-- recorded: missile sounds, and a rock between you and a sound"
  recorded missile-sounds --test=missile_sound_test
  "${py[@]}" "$here/tests/analyse_missiles.py" "$out/missile-sounds.wav" "$out/missile-sounds.log" || fail=1
  recorded occlusion --test=occlusion_test
  "${py[@]}" "$here/tests/analyse_occlusion.py" "$out/occlusion.wav" "$out/occlusion.log" || fail=1
fi
if want 3; then
  echo "== 3. A typical fight, with speech, on a hidden display (recorded privately)"
  recorded_x11 demo-fight --demo=50
  grep -E '^(SAY|EVENT: .* (hit|explosion|player_hit))' "$out/demo-fight.log" | head -40
  grep -q 'Parameter "synth" is null' "$out/demo-fight.log" && { echo "FAIL: speech did not start"; fail=1; }
fi
rm -rf "$gh"
echo "Recordings: $out"
[ $fail = 0 ] && echo "ALL PASSED" || echo "SOMETHING FAILED"
exit $fail
