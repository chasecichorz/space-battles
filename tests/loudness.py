#!/usr/bin/env python3
"""Loudness and peak of recordings (ITU-R BS.1770: K weighting, gated).

Usage: loudness.py FILE.wav...
Prints integrated loudness (LUFS), loudness range of 3 s windows (the
quietest and loudest tenth), sample peak and true-ish peak (4x upsampled).
Exit code 1 if any peak reaches 0 dBFS (clipping).
"""
import sys

import numpy as np
import soundfile as sf
from scipy.signal import lfilter, resample_poly


def k_weight(x, sr):
    # BS.1770-4 pre-filter coefficients for 48 kHz.
    assert sr == 48000, "48 kHz only"
    b1 = [1.53512485958697, -2.69169618940638, 1.19839281085285]
    a1 = [1.0, -1.69065929318241, 0.73248077421585]
    b2 = [1.0, -2.0, 1.0]
    a2 = [1.0, -1.99004745483398, 0.99007225036621]
    return lfilter(b2, a2, lfilter(b1, a1, x, axis=0), axis=0)


def loudness(x, sr):
    y = k_weight(x, sr)
    blk, hop = int(0.4 * sr), int(0.1 * sr)
    ms = np.array([(y[i:i + blk] ** 2).mean(axis=0).sum() for i in range(0, len(y) - blk, hop)])
    lk = -0.691 + 10 * np.log10(ms + 1e-20)
    g = lk > -70
    if not g.any():
        return -99.0
    rel = -0.691 + 10 * np.log10(ms[g].mean()) - 10
    g2 = g & (lk > rel)
    return -0.691 + 10 * np.log10(ms[g2].mean())


def short_term(x, sr):
    y = k_weight(x, sr)
    blk, hop = int(3 * sr), int(1 * sr)
    v = np.array([-0.691 + 10 * np.log10((y[i:i + blk] ** 2).mean(axis=0).sum() + 1e-20) for i in range(0, len(y) - blk, hop)])
    v = v[v > -70]
    return (np.percentile(v, 10), np.percentile(v, 95)) if len(v) else (-99, -99)


bad = False
for f in sys.argv[1:]:
    x, sr = sf.read(f, always_2d=True)
    peak = np.abs(x).max()
    tp = np.abs(resample_poly(x, 4, 1, axis=0)).max()
    lo, hi = short_term(x, sr)
    print(f"{f}: {len(x) / sr:.0f} s, loudness {loudness(x, sr):.1f} LUFS, short-term 10% {lo:.1f} / 95% {hi:.1f} LUFS, "
          f"peak {20 * np.log10(peak + 1e-12):.1f} dBFS, true peak {20 * np.log10(tp + 1e-12):.1f} dBTP")
    if peak >= 0.999:
        bad = True
sys.exit(1 if bad else 0)
