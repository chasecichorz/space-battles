#!/usr/bin/env python3
"""Measures the occlusion test: level, and high (3-12 kHz) against low
(200-700 Hz) sound, for pink noise with and without an asteroid between.

Usage: analyse_occlusion.py RECORDING.wav GAME.log
Passes when the rock makes it at least 6 dB quieter and at least 6 dB
duller, moving the rock away brings it back, and moving it back blocks
it again.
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
onset = int(np.argmax(np.abs(x).max(axis=1) > 1e-4))
offset = onset / sr - marks["start clear"]
hi = butter(4, [3000, 12000], "bandpass", fs=sr, output="sos")
lo = butter(4, [200, 700], "bandpass", fs=sr, output="sos")


def rms(a):
    return float(np.sqrt((a ** 2).mean() + 1e-20))


def db(v):
    return 20 * np.log10(v + 1e-12)


res = {}
for step in ["clear", "rock", "moved", "back"]:
    a = int((marks["start " + step] + 0.4 + offset) * sr)
    s = x[a:a + int(1.4 * sr)].mean(axis=1)
    lvl = db(rms(s))
    hl = db(rms(sosfilt(hi, s)) / rms(sosfilt(lo, s)))
    res[step] = (lvl, hl, db(rms(sosfilt(lo, s))), db(rms(sosfilt(hi, s))))
    print(f"  {step:6s} level {lvl:6.1f} dBFS  low band {res[step][2]:6.1f}  high band {res[step][3]:6.1f}  high/low {hl:+6.1f} dB")
fails = []
quieter = res["clear"][0] - res["rock"][0]
duller = res["clear"][1] - res["rock"][1]
print(f"  behind the rock: {quieter:.1f} dB quieter, {duller:.1f} dB duller")
if quieter < 6:
    fails.append("not quieter behind the rock")
if duller < 6:
    fails.append("not duller behind the rock")
if abs(res["moved"][0] - res["clear"][0]) > 2:
    fails.append("moving the rock away does not bring the sound back")
if res["clear"][0] - res["back"][0] < 6:
    fails.append("moving the rock back does not block again")
print("RESULT:", "PASS" if not fails else "FAIL: " + "; ".join(fails))
sys.exit(1 if fails else 0)
