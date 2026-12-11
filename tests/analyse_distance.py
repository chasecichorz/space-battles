#!/usr/bin/env python3
"""Measures the distance test: level, and the balance of high (4-12 kHz)
to low (300 Hz-1.2 kHz) sound, at each distance and for each condition.

Usage: analyse_distance.py RECORDING.wav GAME.log
Passes when, with air absorption, far sounds are clearly duller: the
high/low balance falls steadily with distance, by at least 6 dB from
15 to 200 m, and the level falls steadily too.
"""
import re
import sys

import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt

x, sr = sf.read(sys.argv[1], always_2d=True)
marks = [(float(m.group(1)), m.group(2)) for m in (re.match(r"MARK: t=([0-9.]+) (.*)", l.strip()) for l in open(sys.argv[2], errors="replace")) if m]
starts = [(t, n.split()[1], int(n.split()[2])) for t, n in marks if n.startswith("start ")]
onset = int(np.argmax(np.abs(x).max(axis=1) > 2e-4))
offset = onset / sr - starts[0][0]
hi = butter(4, [3000, 12000], "bandpass", fs=sr, output="sos")
lo = butter(4, [200, 700], "bandpass", fs=sr, output="sos")


def rms(a):
    return float(np.sqrt((a ** 2).mean() + 1e-20))


res = {}
for t, cond, d in starts:
    a = int((t + 0.3 + offset) * sr)
    s = x[a:a + int(1.2 * sr)].mean(axis=1)
    lvl = 20 * np.log10(rms(s))
    hl = 20 * np.log10(rms(sosfilt(hi, s)) / rms(sosfilt(lo, s)))
    res.setdefault(cond, []).append((d, lvl, hl))
fails = []
for cond, rows in res.items():
    print(f"== {cond}")
    for d, lvl, hl in rows:
        print(f"  {d:4d} m  level {lvl:6.1f} dBFS  high/low {hl:+6.1f} dB")
    hls = [r[2] for r in rows]
    lvls = [r[1] for r in rows]
    drop = hls[0] - [r[2] for r in rows if r[0] == 200][0]
    print(f"  duller from 15 to 200 m by {drop:.1f} dB; quieter by {lvls[0] - [r[1] for r in rows if r[0] == 200][0]:.1f} dB")
    if cond == "air":
        if not all(a > b for a, b in zip(hls, hls[1:])):
            fails.append("air: high/low does not fall steadily")
        if drop < 6:
            fails.append(f"air: only {drop:.1f} dB duller at 200 m")
        if not all(a > b for a, b in zip(lvls, lvls[1:])):
            fails.append("air: level does not fall steadily")
print("RESULT:", "PASS" if not fails else "FAIL: " + "; ".join(fails))
sys.exit(1 if fails else 0)
