#!/usr/bin/env python3
"""Measures missile_sound_test: the seeker tone's pitch over time (it must
rise, then hold high when locked), and the incoming missile from the left
and from the right (it must be heard on that side).

Usage: analyse_missiles.py RECORDING.wav GAME.log
"""
import re
import sys

import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt

x, sr = sf.read(sys.argv[1], always_2d=True)
marks = {}
for line in open(sys.argv[2], errors="replace"):
    m = re.match(r"MARK: t=([0-9.]+) (.*)", line.strip())
    if m:
        marks[m.group(2)] = float(m.group(1))
onset = int(np.argmax(np.abs(x).max(axis=1) > 1e-3))
offset = onset / sr - marks["start sync"]
band = butter(4, [2000, 8000], "bandpass", fs=sr, output="sos")


def seg(a, b):
    return x[int((a + offset) * sr):int((b + offset) * sr)]


def rms(a):
    return float(np.sqrt((a ** 2).mean() + 1e-20))


def db(v):
    return 20 * np.log10(v + 1e-12)


def f0(mono, lo=150, hi=3000):
    f = np.abs(np.fft.rfft(mono * np.hanning(len(mono)), 1 << 16))
    fr = np.fft.rfftfreq(1 << 16, 1 / sr)
    m = (fr > lo) & (fr < hi)
    fm, ff = f[m], fr[m]
    first = np.where(fm > fm.max() * 0.3)[0][0]
    end = first
    while end + 1 < len(fm) and fm[end + 1] >= fm[end]:
        end += 1
    return ff[end]


fails = []
t = marks["start seeker"]
pitches = []
lock_band = butter(4, [1650, 1870], "bandpass", fs=sr, output="sos")
for k in range(11):
    s = seg(t + 0.1 + k * 0.2, t + 0.3 + k * 0.2).mean(axis=1)
    # The seeker (440-1000 Hz, above the aim ticks), and the locked tone.
    f = np.abs(np.fft.rfft(s * np.hanning(len(s)), 1 << 16))
    fr = np.fft.rfftfreq(1 << 16, 1 / sr)
    m = (fr > 440) & (fr < 1000)
    pitches.append((round(0.1 + k * 0.2, 1), fr[m][np.argmax(f[m])], db(rms(sosfilt(lock_band, s)))))
print("== Seeker tone (time after the enemy came ahead: seeker pitch, level at the locked tone's 1760 Hz)")
print("  " + "  ".join(f"{a:.1f}s {p:.0f}Hz {l:.0f}dB" for a, p, l in pitches))
# The seeker climbs while the lock firms. On a busy computer the game can
# start it late, and 440 Hz is only the edge of the band (no seeker heard),
# so look for the climb wherever it is: at least three readings in a row,
# each higher, rising more than 10 percent in all.
seek = [p for _, p, _ in pitches]
best = (1.0, 1.0)
for i in range(len(seek)):
    if seek[i] <= 450:
        continue
    j = i
    while j + 1 < len(seek) and seek[j + 1] > seek[j]:
        j += 1
    if j - i >= 2 and seek[j] / seek[i] > best[1] / best[0]:
        best = (seek[i], seek[j])
early, mid = best
if not (mid > early * 1.10):
    fails.append("the seeker tone does not rise")
if not (pitches[9][2] > pitches[1][2] + 10):
    fails.append("no locked tone after 1.5 s")
print("== Incoming missiles")
for side in ["left", "right"]:
    a, b = marks["start missile " + side], marks["stop missile " + side]
    s = seg(a + 0.3, b - 0.3)
    ild = db(rms(sosfilt(band, s[:, 0])) / rms(sosfilt(band, s[:, 1])))
    print(f"  from the {side}: {b - a:.1f} s until it hit, level {db(rms(s)):.1f} dBFS, ILD 2-8 kHz {ild:+.1f} dB")
    if (side == "left" and ild < 6) or (side == "right" and ild > -6):
        fails.append(f"missile from the {side} not heard there")
clip = int((np.abs(x) >= 0.999).sum())
print(f"== Whole recording peak {db(np.abs(x).max()):.1f} dBFS, clipped samples {clip}")
print("RESULT:", "PASS" if not fails else "FAIL: " + "; ".join(fails))
sys.exit(1 if fails else 0)
