#!/usr/bin/env bash
# A private PipeWire with one null sink "spacerec". Stops only what it started.
set -u
R=$SPACE_TEST_DIR
[ "${XDG_RUNTIME_DIR:-}" = "$R/run" ] || { echo "STOP: not private runtime dir"; exit 9; }
[ "$HOME" = "$R/home" ] && [ "$XDG_CONFIG_HOME" = "$R/config" ] || { echo "STOP: home/config not private"; exit 9; }
[ -z "${DISPLAY:-}" ] || { echo "STOP: DISPLAY set"; exit 9; }
case "${DBUS_SESSION_BUS_ADDRESS:-}" in *"/run/user/1000/bus"*|"") echo "STOP: dbus not private: ${DBUS_SESSION_BUS_ADDRESS:-}"; exit 9;; esac
export PIPEWIRE_RUNTIME_DIR=$R/run PULSE_SERVER=unix:$R/run/pulse/native
unset PULSE_RUNTIME_PATH
mkdir -p "$XDG_CONFIG_HOME/wireplumber/wireplumber.conf.d"
cat > "$XDG_CONFIG_HOME/wireplumber/wireplumber.conf.d/90-no-hardware.conf" <<'WPC'
wireplumber.profiles = {
  main = {
    monitor.alsa = disabled
    monitor.alsa-midi = disabled
    monitor.bluez = disabled
    monitor.bluez.midi = disabled
    monitor.v4l2 = disabled
    monitor.libcamera = disabled
  }
}
WPC
PW=$(dirname "$(readlink -f "$(command -v pipewire)")")
WP=$(readlink -f "$(command -v wireplumber)")
"$PW/pipewire" > "$R/pipewire.log" 2>&1 & P1=$!
for i in $(seq 50); do [ -S "$R/run/pipewire-0" ] && break; sleep 0.1; done
"$WP" > "$R/wireplumber.log" 2>&1 & P2=$!
"$PW/pipewire-pulse" > "$R/pulse.log" 2>&1 & P3=$!
for i in $(seq 50); do [ -S "$R/run/pulse/native" ] && break; sleep 0.1; done
sleep 1.5
stop() { kill $P3 $P2 $P1 2>/dev/null; wait $P3 $P2 $P1 2>/dev/null; }
server=$(pactl info 2>/dev/null | sed -n 's/^Server String: //p')
if [ "$server" != "unix:$R/run/pulse/native" ]; then echo "STOP: not the private sound system ($server)"; stop; exit 9; fi
if pactl list short sinks | grep -q alsa_; then echo "STOP: private PipeWire sees real sound cards"; stop; exit 9; fi
pactl load-module module-null-sink sink_name=spacerec rate=48000 channels=2 sink_properties=device.description=SpaceRec >/dev/null
sleep 0.5
pactl set-default-sink spacerec
echo "rig: private sound ready, default sink $(pactl get-default-sink)"
"$@"; code=$?
stop
exit $code
