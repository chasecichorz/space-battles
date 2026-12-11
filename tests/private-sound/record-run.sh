#!/usr/bin/env bash
# Inside rig.sh: record the private null sink while the game runs.
# Usage: record-run.sh OUT.wav GAME_ARGS...
out=$(readlink -f "$1"); shift
cd "$(dirname "$0")/../.."
pw-record --target spacerec.monitor -P '{ stream.capture.sink=true }' --rate 48000 --channels 2 --format f32 "$out" & REC=$!
sleep 0.7
timeout ${GAME_TIMEOUT:-300} "${GODOT:-godot}" --display-driver headless --audio-driver PulseAudio --path game -- "$@" > "${out%.wav}.log" 2>&1
code=$?
sleep 0.5; kill -INT $REC; wait $REC
echo "game exit $code"
