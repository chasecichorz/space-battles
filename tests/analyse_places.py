#!/usr/bin/env python3
"""Measures sounds placed around the listener.

Usage: analyse_places.py RECORDING.wav GAME.log [FIRST_MARK]

The log has "MARK: t=... start NAME PLACE" and "stop NAME PLACE" lines. The
first sound in the recording is lined up with the first start mark (or
FIRST_MARK). For each NAME it prints, per place: level, the difference
between the ears from 2 to 8 kHz (ILD), the time difference (ITD), and for
front against behind and above against below how much the shape of the
spectrum differs. Exit code 1 if left and right are not clearly apart.
"""
import re
import sys

import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt, correlate

wav, log = sys.argv[1], sys.argv[2]
x, sr = sf.read(wav, always_2d=True)
marks = []
for line in open(log, errors="replace"):
    m = re.match(r"MARK: t=([0-9.]+) (.*)", line.strip())
    if m:
        marks.append((float(m.group(1)), m.group(2)))
starts = [(t, n) for t, n in marks if n.startswith("start ")]
first = sys.argv[3] if len(sys.argv) > 3 else starts[0][1]
t0 = dict((n, t) for t, n in marks)[first]
env = np.abs(x).max(axis=1)
onset = int(np.argmax(env > 2e-3))
offset = onset / sr - t0
band = butter(4, [2000, 8000], "bandpass", fs=sr, output="sos")
low = butter(4, 1200, "lowpass", fs=sr, output="sos")


def seg(a, b):
    return x[max(int((a + offset) * sr), 0):max(int((b + offset) * sr), 0)]


def rms(a):
    return float(np.sqrt((a ** 2).mean() + 1e-20))


def db(v):
    return 20 * np.log10(v + 1e-12)


def spectrum(mono):
    f = np.abs(np.fft.rfft(mono * np.hanning(len(mono)))) ** 2
    fr = np.fft.rfftfreq(len(mono), 1 / sr)
    edges = 500 * 2 ** (np.arange(0, 15) / 3)
    return edges, 10 * np.log10(np.array([f[(fr >= a) & (fr < b)].sum() for a, b in zip(edges[:-1], edges[1:])]) + 1e-20)


fails = []
names = []
for _, n in starts:
    nm = n.split()[1]
    if nm not in names:
        names.append(nm)
summary = {}
for nm in names:
    res = {}
    print(f"== {nm}")
    for t, n in starts:
        parts = n.split()
        if parts[1] != nm:
            continue
        place = parts[2]
        s = seg(t + 0.3, t + 1.9)
        L, R = s[:, 0], s[:, 1]
        ild = db(rms(sosfilt(band, L)) / rms(sosfilt(band, R)))
        l2, r2 = sosfilt(low, L), sosfilt(low, R)
        c = correlate(l2, r2, "full", method="fft")
        lags = np.arange(-len(r2) + 1, len(l2))
        win = np.abs(lags) <= int(0.0012 * sr)
        itd = -lags[win][np.argmax(c[win])] / sr * 1000
        mono = s.mean(axis=1)
        res[place] = (ild, itd, spectrum(mono), db(rms(mono)), db(np.abs(s).max()))
        print(f"  {place:7s} level {db(rms(mono)):6.1f} dBFS  peak {db(np.abs(s).max()):6.1f}  ILD 2-8 kHz {ild:+5.1f} dB  ITD {itd:+.2f} ms")
    if "left" in res and "right" in res:
        lr = res["left"][0] - res["right"][0]
        ok = res["left"][0] > 6 and res["right"][0] < -6 and res["left"][1] > 0.2 and res["right"][1] < -0.2
        if not ok:
            fails.append(f"{nm}: left/right not clearly apart")
    fb = ud = 0.0
    for a, b in [("front", "behind"), ("above", "below")]:
        if a in res and b in res:
            e, sa = res[a][2]
            _, sb = res[b][2]
            d = sa - sb
            d -= d.mean()
            v = float(np.abs(d).max())
            print(f"  {a} minus {b}: spectral shape differs by up to {v:.1f} dB")
            if a == "front":
                fb = v
            else:
                ud = v
    summary[nm] = (res.get("left", (0,))[0] - res.get("right", (0,))[0], fb, ud)
print()
print("Summary (left-right ILD spread, front/back and above/below spectral difference, dB):")
for nm, (lr, fb, ud) in summary.items():
    print(f"  {nm:24s} L/R {lr:5.1f}  front/back {fb:5.1f}  above/below {ud:5.1f}")
print("RESULT:", "PASS" if not fails else "FAIL: " + "; ".join(fails))
sys.exit(1 if fails else 0)
