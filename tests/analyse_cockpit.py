#!/usr/bin/env python3
"""Measures the cockpit test: hull hits from four sides (left/right by the
difference between the ears, front/behind by spectral shape), creaks
heard during the hard turn, and the reverb tail of a laser shot in the
cockpit against the same shot dry.

Usage: analyse_cockpit.py RECORDING.wav GAME.log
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
env = np.abs(x).max(axis=1)
onset = int(np.argmax(env > 2e-3))
offset = onset / sr - marks["start hit left"] - 0.02
band = butter(4, [2000, 8000], "bandpass", fs=sr, output="sos")


def seg(a, b):
    return x[int((a + offset) * sr):int((b + offset) * sr)]


def rms(a):
    return float(np.sqrt((a ** 2).mean() + 1e-20))


def db(v):
    return 20 * np.log10(v + 1e-12)


def shape(mono):
    f = np.abs(np.fft.rfft(mono * np.hanning(len(mono)), 16384)) ** 2
    fr = np.fft.rfftfreq(16384, 1 / sr)
    edges = 500 * 2 ** (np.arange(0, 15) / 3)
    return 10 * np.log10(np.array([f[(fr >= a) & (fr < b)].sum() for a, b in zip(edges[:-1], edges[1:])]) + 1e-20)


fails = []
res = {}
print("== Hull hits, alone")
for side in ["left", "right", "front", "behind"]:
    s = seg(marks["start hit " + side], marks["start hit " + side] + 0.4)
    ild = db(rms(sosfilt(band, s[:, 0])) / rms(sosfilt(band, s[:, 1])))
    res[side] = (ild, shape(s.mean(axis=1)))
    print(f"  {side:7s} level {db(rms(s)):6.1f} dBFS  peak {db(np.abs(s).max()):6.1f}  ILD 2-8 kHz {ild:+5.1f} dB")
if not (res["left"][0] > 6 and res["right"][0] < -6):
    fails.append("hits not on the right side")
d = res["front"][1] - res["behind"][1]
d -= d.mean()
print(f"  front minus behind: spectral shape differs by up to {np.abs(d).max():.1f} dB")
if np.abs(d).max() < 6:
    fails.append("front and behind hits alike")

print("== Creaks")
t = marks["start hard turn"]
turn = seg(t, t + 4.0).mean(axis=1)
straight = seg(marks["start straight"] + 1.0, marks["start straight"] + 4.0).mean(axis=1)
lowb = butter(4, [80, 1200], "bandpass", fs=sr, output="sos")
print(f"  80-1200 Hz during the hard turn {db(rms(sosfilt(lowb, turn))):.1f} dBFS, flying straight {db(rms(sosfilt(lowb, straight))):.1f} dBFS")

print("== Cockpit reverb")
tails = {}
for bus in ["Game", "Cockpit"]:
    s = seg(marks["start shot " + bus], marks["start shot " + bus] + 1.1).mean(axis=1)
    e = np.array([rms(s[i:i + 480]) for i in range(0, len(s) - 480, 480)])
    end = np.where(e > e.max() * 10 ** (-40 / 20))[0][-1] * 10
    tails[bus] = end
    print(f"  shot on the {bus} bus: falls 40 dB below its peak after {end} ms")
if tails["Cockpit"] < tails["Game"] + 30:
    fails.append("no reverb tail in the cockpit")
clip = int((np.abs(x) >= 0.999).sum())
print(f"== Whole recording peak {db(np.abs(x).max()):.1f} dBFS, clipped samples {clip}")
print("RESULT:", "PASS" if not fails else "FAIL: " + "; ".join(fails))
sys.exit(1 if fails else 0)
