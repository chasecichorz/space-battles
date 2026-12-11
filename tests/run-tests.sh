#!/usr/bin/env bash
# All checks of test flight one. Needs Nix. Plays nothing aloud: sound goes
# to a private PipeWire with no sound cards, and is recorded to files.
# Usage: tests/run-tests.sh [OUT_DIR]     (default: /tmp/space-battles-recordings)
# Set GODOT to a godot binary to skip "nix build nixpkgs#godot".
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
echo "== 1. Controls (made-up key and controller events)"
HOME=$gh "$GODOT" --headless --path "$here/game" -- --test-input > "$out/input.txt" 2>&1 || fail=1
grep -E '^(FAIL|INPUT TEST)' "$out/input.txt"
echo "== 1b. Game flow: pause, game over, fly again"
HOME=$gh "$GODOT" --headless --path "$here/game" -- --autopilot-flow 2>&1 | grep -E '^FLOW' | tee "$out/flow.txt"
grep -q 'FLOW RESULT: PASS' "$out/flow.txt" || fail=1
echo "== 2. Measured flight: placed sounds, a fight, damage (recorded privately)"
"$here/tests/private-sound/outer.sh" "$here/tests/private-sound/record-run.sh" "$out/autopilot.wav" --autopilot 2>&1 | grep -E 'STOP|game exit'
"${py[@]}" "$here/tests/analyse.py" "$out/autopilot.wav" "$out/autopilot.log" || fail=1
echo "== 3. A typical fight, with speech, on a hidden display (recorded privately)"
"$here/tests/private-sound/outer.sh" "$here/tests/private-sound/record-x11.sh" "$out/demo-fight.wav" --demo=50 2>&1 | grep -E 'STOP|game exit|taken'
grep -E '^(SAY|EVENT: .* (hit|explosion|player_hit))' "$out/demo-fight.log" | head -40
grep -q 'Parameter "synth" is null' "$out/demo-fight.log" && { echo "FAIL: speech did not start"; fail=1; }
rm -rf "$gh"
echo "Recordings: $out"
[ $fail = 0 ] && echo "ALL PASSED" || echo "SOMETHING FAILED"
exit $fail
