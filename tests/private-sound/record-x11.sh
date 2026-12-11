#!/usr/bin/env bash
# Inside rig.sh: a private hidden display :93, record the private sink,
# run the game with its real (X11) display driver so speech is used too.
out=$(readlink -f "$1"); shift
[ -e /tmp/.X11-unix/X93 ] && { echo "display :93 is taken"; exit 1; }
Xvfb :93 -screen 0 1280x720x24 -nolisten tcp > /dev/null 2>&1 & X=$!
sleep 1
# A speech-dispatcher of our own, on the private runtime folder; its sound
# goes to the private sound system, so speech is recorded too.
mkdir -p "$XDG_RUNTIME_DIR/speech-dispatcher" $SPACE_TEST_DIR/spdlog
speech-dispatcher -s -t 0 -c unix_socket -S "$XDG_RUNTIME_DIR/speech-dispatcher/speechd.sock" \
  -P $SPACE_TEST_DIR/spd.pid -L $SPACE_TEST_DIR/spdlog > $SPACE_TEST_DIR/spd.out 2>&1 & SPD=$!
sleep 1
cd "$(dirname "$0")/../.."
pw-record --target spacerec.monitor -P '{ stream.capture.sink=true }' --rate 48000 --channels 2 --format f32 "$out" & REC=$!
sleep 0.7
DISPLAY=:93 timeout ${GAME_TIMEOUT:-300} "${GODOT:-godot}" --display-driver x11 --rendering-driver opengl3 --audio-driver PulseAudio --path game -- "$@" > "${out%.wav}.log" 2>&1
code=$?
sleep 2; kill -INT $REC; wait $REC
kill $SPD; wait $SPD 2>/dev/null
kill $X; wait $X 2>/dev/null
echo "game exit $code"
