#!/usr/bin/env python3
"""Measures a recording of the --autopilot test run.

Usage: analyse.py RECORDING.wav GAME.log

The game log has "MARK: t=..." and "EVENT: t=..." lines on the game clock.
The first sound in the recording is the start of "noise left", which lines
the clock up with the recording.

It prints, for each placed sound: level difference between the ears (ILD),
the same for 2 to 8 kHz only, the time difference (ITD), and the balance of
high to low sound; then for front against behind, above and below, the
bands where the HRTF changes the spectrum most. Then whether the lasers,
hits and explosion stand out from the background, and clipping.
Exit code 1 when a check fails.
"""
import re
import sys

import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt, correlate

wav, log = sys.argv[1], sys.argv[2]
x, sr = sf.read(wav, always_2d=True)
marks, events = [], []
for line in open(log, errors="replace"):
    m = re.match(r"(MARK|EVENT): t=([0-9.]+) (.*)", line.strip())
    if m:
        (marks if m.group(1) == "MARK" else events).append((float(m.group(2)), m.group(3)))

env = np.abs(x).max(axis=1)
onset = int(np.argmax(env > 2e-3))
t0 = dict((n, t) for t, n in marks)["start noise left"]
offset = onset / sr - t0


def seg(t_a, t_b):
    a = int((t_a + offset) * sr)
    b = int((t_b + offset) * sr)
    return x[max(a, 0):max(b, 0)]


def rms(a):
    return float(np.sqrt((a ** 2).mean() + 1e-20))


def db(v):
    return 20 * np.log10(v + 1e-12)


band = butter(4, [2000, 8000], "bandpass", fs=sr, output="sos")
low = butter(4, 1200, "lowpass", fs=sr, output="sos")
fails = []

print(f"Recording: {len(x) / sr:.1f} s, first sound at {onset / sr:.3f} s, clock offset {offset:+.3f} s")
print()
spectra = {}
results = {}
for part in ["noise", "engine"]:
    print(f"== Placed sound: {'pink noise test sound' if part == 'noise' else 'the enemy engine'}, 30 m away")
    for place in ["left", "right", "front", "behind", "above", "below"]:
        start = dict((n, t) for t, n in marks)[f"start {part} {place}"]
        s = seg(start + 0.3, start + 1.9)
        L, R = s[:, 0], s[:, 1]
        ild = db(rms(L) / rms(R))
        ild_hi = db(rms(sosfilt(band, L)) / rms(sosfilt(band, R)))
        l2, r2 = sosfilt(low, L), sosfilt(low, R)
        c = correlate(l2, r2, "full", method="fft")
        lags = np.arange(-len(r2) + 1, len(l2))
        win = np.abs(lags) <= int(0.0012 * sr)
        itd = -lags[win][np.argmax(c[win])] / sr * 1000  # + means left ear first
        mono = s.mean(axis=1)
        hilo = db(rms(sosfilt(band, mono)) / rms(sosfilt(low, mono)))
        f = np.abs(np.fft.rfft(mono * np.hanning(len(mono)))) ** 2
        fr = np.fft.rfftfreq(len(mono), 1 / sr)
        edges = 500 * 2 ** (np.arange(0, 15) / 3)  # third octaves 500 Hz to 16 kHz
        bands = np.array([f[(fr >= a) & (fr < b)].sum() for a, b in zip(edges[:-1], edges[1:])])
        spectra[(part, place)] = (edges, 10 * np.log10(bands + 1e-20))
        results[(part, place)] = (ild, ild_hi, itd, hilo)
        print(f"  {place:7s} level {db(rms(mono)):6.1f} dBFS  ILD {ild:+5.1f} dB  ILD 2-8 kHz {ild_hi:+5.1f} dB  "
              f"ITD {itd:+.2f} ms (+ = left ear first)  high/low {hilo:+5.1f} dB")
    lr = results[(part, "left")], results[(part, "right")]
    if not (lr[0][1] > 6 and lr[1][1] < -6 and lr[0][2] > 0.2 and lr[1][2] < -0.2):
        fails.append(f"{part}: left/right not clearly apart")
    for a, b in [("front", "behind"), ("above", "below"), ("front", "above")]:
        e, sa = spectra[(part, a)]
        _, sb = spectra[(part, b)]
        d = sa - sb
        overall = d.mean()
        d -= overall  # same loudness: only the shape of the spectrum counts
        order = np.argsort(-np.abs(d))[:3]
        desc = ", ".join(f"{e[i] / 1000:.1f}-{e[i + 1] / 1000:.1f} kHz {d[i]:+.1f} dB" for i in sorted(order))
        print(f"  {a} minus {b}: spectral shape differs by up to {np.abs(d).max():.1f} dB ({desc}); "
              f"overall {overall:+.1f} dB")
    print()

# ---- the fight
print("== Fight (part C and D)")
fight = dict((n, t) for t, n in marks)["fight enemy_front"]
bg = seg(fight + 1.5, fight + 2.9)
bg_rms = rms(bg)
print(f"  background (own engine, enemy engine, space): {db(bg_rms):6.1f} dBFS")
peaks = []
for t, name in events:
    if t < fight:
        continue
    kind = name.split()[0]
    length = {"fire": 0.25, "hit": 0.4, "explosion": 1.5, "player_hit": 0.5, "enemy_fire": 0.6, "lock": 0.3}.get(kind, 0.3)
    s = seg(t, t + length)
    if len(s) == 0:
        continue
    # The loudest 50 ms: what the ear catches of a short sound.
    w50 = int(0.05 * sr)
    short = max(rms(s[i:i + w50]) for i in range(0, max(1, len(s) - w50), w50 // 2))
    lvl = db(short) - db(bg_rms)
    L, R = rms(sosfilt(band, s[:, 0])), rms(sosfilt(band, s[:, 1]))
    peaks.append(np.abs(s).max())
    print(f"  {name:28s} {db(rms(s)):6.1f} dBFS, loudest 50 ms {lvl:+5.1f} dB over background, peak {db(np.abs(s).max()):5.1f} dBFS, "
          f"left minus right (2-8 kHz) {db(L / R):+5.1f} dB")
    if kind in ("fire", "hit", "explosion", "player_hit") and lvl < 6:
        fails.append(f"{name} not above background")

# The missed enemy shot comes from behind on the left and passes 6 m to your
# right: its sound should move from the left ear to the right ear.
miss = [t for t, n in events if n.startswith("enemy_fire hit=false") and t > fight]
if miss:
    traj = []
    for k in range(8):
        s = seg(miss[0] + k * 0.1, miss[0] + (k + 1) * 0.1)
        traj.append(db(rms(sosfilt(band, s[:, 0])) / rms(sosfilt(band, s[:, 1]))))
    print("  missed shot flying past, left minus right (2-8 kHz) every 0.1 s:",
          " ".join(f"{v:+.0f}" for v in traj))
    if not (max(traj[:3]) > 3 and min(traj[3:]) < -3):
        fails.append("missed shot does not move from left to right")

clipped = int((np.abs(x) >= 0.999).sum())
print()
limited = float((np.abs(x) >= 10 ** (-1.5 / 20)).mean() * 100)
print(f"== Whole recording: peak {db(np.abs(x).max()):.1f} dBFS, samples at full scale: {clipped}, "
      f"samples at the limiter (above -1.5 dBFS): {limited:.3f} percent")
if clipped:
    fails.append("clipping")
print()
print("RESULT:", "PASS" if not fails else "FAIL: " + "; ".join(fails))
sys.exit(1 if fails else 0)
