#!/usr/bin/env python3
"""Measures the radar sweep of radar_test: for each tone, the side it is
heard on (ILD 2-8 kHz), its pitch (strongest partial), and whether it
sounds once or twice; then front against behind.

Usage: analyse_radar.py RECORDING.wav GAME.log
Passes when: the right contact is heard right and the left one left (6 dB
or more), the one ahead and the one behind differ in spectral shape by
6 dB or more, only the one behind sounds twice, and the near contact is
higher than the far one.
"""
import re
import sys

import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt

x, sr = sf.read(sys.argv[1], always_2d=True)
marks, events = {}, []
for line in open(sys.argv[2], errors="replace"):
    m = re.match(r"(MARK|EVENT): t=([0-9.]+) (.*)", line.strip())
    if m:
        if m.group(1) == "MARK":
            marks[m.group(3)] = float(m.group(2))
        else:
            events.append((float(m.group(2)), m.group(3)))
env = np.abs(x).max(axis=1)
# The sweep is the first sound after 1.5 seconds of silence (the arrival
# sounds of the contacts come before it).
loud = np.where(env > 1e-4)[0]
quiet_before = int(1.5 * sr)
gaps = np.where(np.diff(loud) > quiet_before)[0]
sweep_start = int(loud[gaps[0] + 1])
# Line up on the first tone: the first sample after the sweep's start that
# is louder than the soft start sound can be (-24 dBFS).
first_tone = sweep_start + int(np.argmax(env[sweep_start:] > 0.063))
first_event = min(t for t, n in events if n.startswith("radar_tone"))
offset = first_tone / sr - first_event - 0.002
band = butter(4, [2000, 8000], "bandpass", fs=sr, output="sos")


def seg(a, b):
    return x[int((a + offset) * sr):int((b + offset) * sr)]


def rms(a):
    return float(np.sqrt((a ** 2).mean() + 1e-20))


def db(v):
    return 20 * np.log10(v + 1e-12)


def shape(mono):
    f = np.abs(np.fft.rfft(mono * np.hanning(len(mono)), 8192)) ** 2
    fr = np.fft.rfftfreq(8192, 1 / sr)
    edges = 500 * 2 ** (np.arange(0, 15) / 3)
    return 10 * np.log10(np.array([f[(fr >= a) & (fr < b)].sum() for a, b in zip(edges[:-1], edges[1:])]) + 1e-20)


tones = []
for t, name in events:
    if not name.startswith("radar_tone"):
        continue
    parts = name.split()
    place = parts[2]
    s = seg(t, t + 0.065)
    L, R = s[:, 0], s[:, 1]
    ild = db(rms(sosfilt(band, L)) / rms(sosfilt(band, R)))
    mono = s.mean(axis=1)
    f = np.abs(np.fft.rfft(mono * np.hanning(len(mono)), 16384))
    fr = np.fft.rfftfreq(16384, 1 / sr)
    # The pitch: the lowest strong partial (the fundamental), as the ear
    # placement can make a higher partial the loudest.
    m = (fr > 400) & (fr < 3000)
    fm, ff = f[m], fr[m]
    strong = np.where(fm > fm.max() * 0.3)[0]
    first = strong[0]
    end = first
    while end + 1 < len(fm) and fm[end + 1] >= fm[end]:
        end += 1
    f0 = ff[end]
    # Count separate bursts in the next 0.19 s.
    w = seg(t, t + 0.19).mean(axis=1)
    hop = int(0.005 * sr)
    e = np.array([rms(w[i:i + hop]) for i in range(0, len(w) - hop, hop)])
    on = e > e.max() * 0.25
    bursts = int(on[0]) + int(((~on[:-1]) & on[1:]).sum())
    tones.append({"place": place, "ild": ild, "f0": f0, "bursts": bursts, "shape": shape(mono), "name": name, "level": db(rms(mono))})
    print(f"  {name:58s} level {db(rms(mono)):6.1f} dBFS  ILD {ild:+5.1f} dB  pitch {f0:6.0f} Hz  sounds {bursts}x")
fails = []
by = {t["place"]: t for t in tones}
if len(tones) != 4:
    fails.append(f"{len(tones)} tones, not 4")
else:
    if not by["right"]["ild"] < -6:
        fails.append("right contact not heard on the right")
    if not by["left"]["ild"] > 6:
        fails.append("left contact not heard on the left")
    d = by["ahead"]["shape"] - by["behind"]["shape"]
    d -= d.mean()
    print(f"  ahead minus behind: spectral shape differs by up to {np.abs(d).max():.1f} dB")
    if np.abs(d).max() < 6:
        fails.append("ahead and behind sound alike")
    if by["behind"]["bursts"] != 2 or any(t["bursts"] != 1 for t in tones if t["place"] != "behind"):
        fails.append("only the contact behind should sound twice")
    if not by["ahead"]["f0"] > by["right"]["f0"] > by["left"]["f0"]:
        fails.append("pitch does not fall with distance (40 m, 80 m, 250 m)")
    order = [t["place"] for t in tones]
    print("  order:", ", ".join(order))
    if order != ["ahead", "right", "behind", "left"]:
        fails.append("not clockwise from ahead")
clip = int((np.abs(x) >= 0.999).sum())
print(f"  whole recording peak {db(np.abs(x).max()):.1f} dBFS, clipped samples {clip}")
print("RESULT:", "PASS" if not fails else "FAIL: " + "; ".join(fails))
sys.exit(1 if fails else 0)
