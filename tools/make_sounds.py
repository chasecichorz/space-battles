#!/usr/bin/env python3
"""Turn the downloaded source sounds into the game's Ogg Vorbis files.

Usage: make_sounds.py SOURCE_DIR OUT_DIR FFMPEG

SOURCE_DIR is the folder the packs were unpacked into (see CREDITS.txt for
where each pack came from): sci-fi_sounds/, Digital_SFX_Set/,
Sci-Fi_Sound_Library/, qubodup/explosions/ and hjm-big_explosion_3.wav. Every step is plain: trim, fade, mix layers,
make loops seamless with a crossfade, set the level, encode.
"""
import os
import subprocess
import sys
import tempfile

import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt

SR = 48000
SRC, OUT, FFMPEG = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(OUT, exist_ok=True)

LR = "Sci-Fi_Sound_Library/Sci-Fi Sound Library/Wav/"
KS = "sci-fi_sounds/Audio/"
KD = "Digital_SFX_Set/"


def load(rel, mono=True):
    path = os.path.join(SRC, rel)
    with tempfile.TemporaryDirectory() as t:
        wav = os.path.join(t, "x.wav")
        subprocess.run([FFMPEG, "-v", "error", "-y", "-i", path, "-ar", str(SR),
                        "-c:a", "pcm_f32le", wav], check=True)
        x, sr = sf.read(wav, always_2d=True)
    assert sr == SR
    if mono:
        return x.mean(axis=1)
    if x.shape[1] == 1:
        x = np.repeat(x, 2, axis=1)
    return x


def trim(x, start=0.0, end=None):
    a = int(start * SR)
    b = len(x) if end is None else int(end * SR)
    return x[a:b]


def fade(x, fin=0.003, fout=0.05):
    x = x.copy()
    n_in, n_out = int(fin * SR), int(fout * SR)
    if n_in:
        x[:n_in] *= np.linspace(0, 1, n_in)[:, None] if x.ndim > 1 else np.linspace(0, 1, n_in)
    if n_out:
        r = np.linspace(1, 0, n_out) ** 2
        x[-n_out:] *= r[:, None] if x.ndim > 1 else r
    return x


def strip_silence(x, thresh=1e-3):
    env = np.abs(x) if x.ndim == 1 else np.abs(x).max(axis=1)
    idx = np.where(env > thresh)[0]
    if len(idx) == 0:
        return x
    return x[max(0, idx[0] - 32): idx[-1] + 1]


def loop(x, xfade=0.5):
    """Seamless loop: the tail is crossfaded (equal power) into the head."""
    c = int(xfade * SR)
    t = np.linspace(0, np.pi / 2, c)
    fin, fout = np.sin(t), np.cos(t)
    if x.ndim > 1:
        fin, fout = fin[:, None], fout[:, None]
    body = x[c:].copy()
    body[-c:] = x[-c:] * fout + x[:c] * fin
    return body


def peak_norm(x, db=-1.0):
    p = np.abs(x).max()
    return x * (10 ** (db / 20) / p) if p > 0 else x


def rms_norm(x, db=-18.0):
    r = np.sqrt((x ** 2).mean())
    y = x * (10 ** (db / 20) / r)
    p = np.abs(y).max()
    if p > 0.97:
        y *= 0.97 / p
    return y


def highpass(x, hz):
    return sosfilt(butter(4, hz, "highpass", fs=SR, output="sos"), x, axis=0)


def lowpass(x, hz):
    return sosfilt(butter(4, hz, "lowpass", fs=SR, output="sos"), x, axis=0)


def mix(*layers):
    n = max(len(a) for a, _ in layers)
    out = np.zeros(n) if layers[0][0].ndim == 1 else np.zeros((n, layers[0][0].shape[1]))
    for a, g in layers:
        out[:len(a)] += a * 10 ** (g / 20)
    return out


def save(name, x, quality=6):
    with tempfile.TemporaryDirectory() as t:
        wav = os.path.join(t, "x.wav")
        sf.write(wav, x.astype(np.float32), SR, subtype="FLOAT")
        subprocess.run([FFMPEG, "-v", "error", "-y", "-i", wav, "-c:a", "libvorbis",
                        "-q:a", str(quality), "-map_metadata", "-1",
                        os.path.join(OUT, name + ".ogg")], check=True)
    print(f"{name:24s} {len(x) / SR:6.2f} s  peak {np.abs(x).max():.2f}")


# --- Loops -------------------------------------------------------------
# Your own engine: a low rumble that is always there, and a thrust layer
# that grows with the throttle.
save("player_engine_low", rms_norm(loop(load(KS + "spaceEngineLow_004.ogg"), 0.8), -16))
save("player_engine_thrust", rms_norm(loop(load(LR + "SpaceShip_Engine_Small_Loop_00.wav"), 0.8), -18))
# The enemy: a pulsing, bright engine, easy to place by ear.
save("enemy_engine", rms_norm(loop(load(KS + "engineCircular_001.ogg"), 0.6), -16))
# Hiss of the manoeuvring thrusters while you turn.
save("turn_thrusters", rms_norm(loop(load(KS + "thrusterFire_004.ogg"), 0.8), -20))
# The hiss of an enemy shot flying past you (played on the moving shot).
# Only its hiss from 1.2 to 7 kHz is kept: that is what tells where it is.
save("bolt_whoosh", rms_norm(loop(lowpass(highpass(load(KS + "thrusterFire_002.ogg"), 1200), 7000), 0.8), -16))
# Deep space background, stereo, very quiet in the game.
save("ambience_space", rms_norm(loop(load(LR + "Ambience_Space_00.wav", mono=False), 2.0), -22))
# Shields low warning.
# This one is already a clean loop (a beep and a gap), so it is kept whole.
save("shield_alarm", peak_norm(load(LR + "Alarm_Loop_00.wav"), -6))

# --- Your lasers -------------------------------------------------------
for i, n in enumerate(["laserLarge_000", "laserLarge_002", "laserLarge_004"]):
    save(f"laser_player_{i + 1}", peak_norm(fade(strip_silence(load(KS + n + ".ogg")), 0.001, 0.08), -3))

# --- Enemy lasers (fly past you in 3D) ---------------------------------
for i, n in enumerate(["Laser/Laser_01", "Laser/Laser_03"]):
    x = strip_silence(load(LR + n + ".wav"))
    save(f"laser_enemy_{i + 1}", peak_norm(fade(trim(x, 0, 0.9), 0.001, 0.25), -3))

# --- Hits on the enemy: metal impact plus a small crunch ---------------
crunch = strip_silence(load(KS + "explosionCrunch_000.ogg"))
for i, n in enumerate(["impactMetal_001", "impactMetal_003", "impactMetal_002"]):
    hit = strip_silence(load(KS + n + ".ogg"))
    save(f"hit_enemy_{i + 1}", peak_norm(fade(mix((hit, 0), (crunch, -7)), 0.001, 0.15), -1))

# --- You are hit: shield flare plus metal ------------------------------
for i, (ff, mm) in enumerate([("forceField_000", "impactMetal_000"), ("forceField_003", "impactMetal_004")]):
    shield = strip_silence(load(KS + ff + ".ogg"))
    metal = strip_silence(load(KS + mm + ".ogg"))
    save(f"hit_player_{i + 1}", peak_norm(fade(mix((shield, -2), (metal, 0)), 0.001, 0.2), -1))

# --- Explosion: a positioned blast and a deep boom that is felt --------
blast = strip_silence(load("qubodup/explosions/explode.wav"))
crunch2 = strip_silence(load(KS + "explosionCrunch_004.ogg"))
save("explosion_blast", peak_norm(fade(mix((blast, 0), (crunch2, -6)), 0.001, 0.4), -1))
boom = strip_silence(load("hjm-big_explosion_3.wav"))
low = strip_silence(load(KS + "lowFrequency_explosion_000.ogg"))
save("explosion_boom", peak_norm(fade(mix((boom, 0), (low, -4)), 0.001, 1.0), -1))

# --- Targeting computer ------------------------------------------------
tone = strip_silence(load(KD + "tone1.mp3"))
save("aim_pip", peak_norm(fade(trim(tone, 0, 0.07), 0.002, 0.03), -6))
save("lock_on", peak_norm(fade(strip_silence(load(KD + "twoTone1.mp3")), 0.002, 0.1), -4))

# --- Events --------------------------------------------------------------
save("warp_in", peak_norm(fade(strip_silence(load(LR + "WarpDrive_00.wav")), 0.01, 0.5), -2))
save("game_over", peak_norm(fade(strip_silence(load(LR + "Jingle_Lose_00.wav", mono=False)), 0.005, 0.5), -2))
save("shields_full", peak_norm(fade(strip_silence(load(KD + "powerUp2.mp3")), 0.002, 0.1), -8))
save("menu_open", peak_norm(fade(strip_silence(load(LR + "Menu_Select_00.wav")), 0.002, 0.1), -6))
save("menu_close", peak_norm(fade(strip_silence(load(LR + "Menu_Select_01.wav")), 0.002, 0.1), -6))
