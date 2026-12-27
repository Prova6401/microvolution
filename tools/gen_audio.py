#!/usr/bin/env python3
"""Sintetizza tutta la colonna sonora e gli effetti originali di MICROVOLUTION (numpy + ffmpeg).
Uso: python tools/gen_audio.py [prefisso]   es. python tools/gen_audio.py ui_"""
import os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from scipy.signal import butter, sosfilt, sosfiltfilt

SR = 44100
OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "assets", "audio"))
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)
T = lambda s: np.arange(int(s * SR)) / SR
midi = lambda n: 440.0 * 2 ** ((n - 69) / 12)

def filt(x, kind, f, order=2):
    return sosfilt(butter(order, f, kind, fs=SR, output="sos"), x, axis=0)

def env(n, a, r, curve=4.0):
    t = np.arange(n) / SR
    d = n / SR
    return np.minimum(t / max(a, 1e-4), 1.0) * np.exp(-curve * np.maximum(t - a, 0) / max(d, 1e-3)) * np.minimum((d - t) / max(r, 1e-4), 1.0)

def sweep(f0, f1, s, curve=1.0):
    t = T(s) / s
    f = f0 * (f1 / f0) ** (t ** curve)
    return np.sin(2 * np.pi * np.cumsum(f) / SR)

def noise(s): return rng.standard_normal(int(s * SR))

def loop_noise(n, lo, hi, tilt=0.0):
    """Rumore colorato perfettamente ciclico, costruito nello spettro."""
    f = np.fft.rfftfreq(n, 1 / SR)
    mag = np.where((f > lo) & (f < hi), 1.0, 0.0) * np.maximum(f, 20.0) ** (-tilt)
    k = np.exp(-((np.minimum(np.abs(f - lo), np.abs(f - hi))) / (lo * 0.5 + 20)) ** 2)
    x = np.fft.irfft((mag + 0.2 * k * mag.max()) * np.exp(1j * rng.uniform(0, 2 * np.pi, f.size)), n)
    return x / np.abs(x).max()

def reverb(x, s=3.0, wet=0.4, dark=3500.0):
    """Riverbero a convoluzione circolare: le code rientrano all'inizio, il loop non ha giunzioni."""
    n = x.shape[0]
    m = min(int(s * SR), n)
    ir = np.zeros((n, 2))
    ir[:m] = rng.standard_normal((m, 2)) * np.exp(-6.0 * np.arange(m) / m)[:, None]
    ir[:m] = filt(ir[:m], "low", dark)
    ir /= np.sqrt((ir ** 2).sum(0))
    if x.ndim == 1: x = np.stack([x, x], 1)
    y = np.fft.irfft(np.fft.rfft(x, axis=0) * np.fft.rfft(ir, axis=0), n, axis=0)
    return x * (1 - wet) + y * wet

def add(buf, sig, at, gain=1.0, pan=0.0):
    i = (int(at * SR) + np.arange(sig.size)) % buf.shape[0]
    np.add.at(buf, (i, 0), sig * gain * np.sqrt((1 - pan) / 2))
    np.add.at(buf, (i, 1), sig * gain * np.sqrt((1 + pan) / 2))

def bell(f, s, bright=1.5):
    t = T(s)
    return np.sin(2 * np.pi * f * t + bright * np.exp(-5 * t / s) * np.sin(2 * np.pi * f * 2.01 * t)) * env(t.size, 0.008, 0.2, 5.5)

def pad(f, s, bright=0.25):
    t = T(s)
    x = np.zeros(t.size)
    for det in (-0.13, 0.0, 0.11):
        ph = 2 * np.pi * (f + det) * t + rng.uniform(0, 6.28)
        x += np.sin(ph) + bright * np.sin(2 * ph + 0.6 * np.sin(2 * np.pi * 0.17 * t)) + bright * 0.4 * np.sin(3 * ph)
    e = np.sin(np.pi * np.clip(t / s, 0, 1)) ** 1.3
    return x * e / 3

def drop(f, s=0.09):
    return sweep(f, f * 1.9, s, 0.7) * env(int(s * SR), 0.003, 0.03, 5)

def write(name, x, peak=0.85, q=4):
    x = np.asarray(x, dtype=np.float64)
    if x.ndim == 1: x = np.stack([x, x], 1)
    x = np.tanh(x / max(np.abs(x).max(), 1e-9) * 1.15) / np.tanh(1.15) * peak
    pcm = (x * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", str(q), os.path.join(OUT, name + ".ogg")], input=pcm, check=True)
    return name

# --- musica: re dorico, lento, accordi aperti -------------------------------------------------
def music(length, chords, scale, bells, bass=True, seed=1, bright=0.22, pulse=0.0):
    r = np.random.default_rng(seed)
    buf = np.zeros((int(length * SR), 2))
    step = length / len(chords)
    for i, ch in enumerate(chords):
        for j, n in enumerate(ch):
            add(buf, pad(midi(n), step * 1.75, bright), i * step - step * 0.35, 0.16, (-1) ** j * 0.45)
        if bass: add(buf, pad(midi(ch[0] - 12), step * 1.4, 0.1), i * step - step * 0.15, 0.3)
        if pulse:
            for k in range(int(step / pulse)):
                t = T(0.5); add(buf, np.sin(2 * np.pi * midi(ch[0] - 12) * t) * env(t.size, 0.01, 0.1, 7), i * step + k * pulse, 0.34)
    t = 0.0
    while t < length:
        ch = chords[int(t / step) % len(chords)]
        n = r.choice([x + 24 for x in ch] + scale)
        add(buf, bell(midi(n), 3.2, r.uniform(0.6, 1.6)), t, r.uniform(0.03, 0.10) * bells, r.uniform(-0.8, 0.8))
        if r.random() < 0.3: add(buf, bell(midi(n + 7), 2.6, 0.8), t + 0.32, 0.04 * bells, r.uniform(-0.8, 0.8))
        t += r.choice([0.8, 1.2, 1.6, 2.4])
    return reverb(buf, 4.0, 0.5, 4200)

SCALE = [74, 76, 77, 81, 83, 86, 88]
CH_MENU = [[50, 57, 64, 69], [48, 55, 62, 67], [53, 60, 64, 69], [43, 55, 59, 66], [50, 57, 64, 72], [45, 57, 60, 67], [53, 60, 65, 72], [48, 55, 64, 71]]
CH_EXP = [[50, 57, 62, 65], [50, 57, 60, 67], [46, 58, 62, 69], [48, 55, 64, 67], [43, 55, 62, 70], [46, 53, 62, 65], [45, 57, 64, 67], [45, 57, 61, 64], [50, 57, 65, 72], [53, 60, 64, 69]]

def danger():
    buf = np.zeros((80 * SR, 2)); r = np.random.default_rng(5); beat = 0.5
    for k in range(int(80 / beat)):
        root = CH_EXP[int(k * beat / 8) % 10][0] - 12
        t = T(0.42)
        if k % 4 in (0, 3): add(buf, sweep(110, 42, 0.32, 0.4) * env(int(0.32 * SR), 0.003, 0.08, 6), k * beat, 0.75)
        saw = sum(np.sin(2 * np.pi * midi(root + 12) * h * t) / h for h in range(1, 7))
        add(buf, filt(saw * env(t.size, 0.006, 0.1, 6), "low", 700), k * beat, 0.24, 0.3 * (-1) ** k)
        if k % 2: add(buf, filt(noise(0.08), "band", [2500, 6000]) * env(int(0.08 * SR), 0.002, 0.03, 6), k * beat, 0.05, r.uniform(-0.6, 0.6))
        if k % 16 == 12: add(buf, pad(midi(root + 25), 3.0, 0.5), k * beat, 0.2, r.uniform(-0.5, 0.5))
    return reverb(buf, 1.8, 0.25, 3000)

# --- ambienti ------------------------------------------------------------------------------------
def ambience(rumble, hiss, bubbles, extra=None, seed=1, s=22):
    r = np.random.default_rng(seed); n = s * SR
    slow = 0.75 + 0.25 * np.sin(2 * np.pi * np.arange(n) / n * 3)
    buf = np.stack([(loop_noise(n, 30, 160, 0.7) * rumble + loop_noise(n, 300, 1400, 1.0) * hiss) * slow for _ in range(2)], 1) * 0.5
    for _ in range(int(bubbles * s)):
        at, f, k = r.uniform(0, s), r.uniform(280, 1100), r.integers(1, 6)
        for j in range(k): add(buf, drop(f * (1 + 0.09 * j), r.uniform(0.04, 0.12)), at + j * r.uniform(0.05, 0.13), r.uniform(0.02, 0.09), r.uniform(-0.9, 0.9))
    if extra: extra(buf, r, s)
    return reverb(buf, 2.4, 0.42, 2600)

def forest(buf, r, s):
    for _ in range(26): add(buf, filt(noise(0.7), "band", [500, 1800]) * env(int(0.7 * SR), 0.3, 0.3, 1.5), r.uniform(0, s), 0.035, r.uniform(-0.9, 0.9))
def volcano(buf, r, s):
    for _ in range(16): add(buf, filt(noise(1.8), "low", 130) * env(int(1.8 * SR), 0.25, 0.6, 2.5), r.uniform(0, s), 0.5, r.uniform(-0.6, 0.6))
def abyss(buf, r, s):
    for _ in range(6):
        t = T(5.0); f = r.uniform(70, 130)
        add(buf, np.sin(2 * np.pi * f * t + 5 * np.sin(2 * np.pi * 0.21 * t)) * np.sin(np.pi * t / 5) ** 2, r.uniform(0, s), 0.13, r.uniform(-0.8, 0.8))
def reef(buf, r, s):
    for _ in range(90): add(buf, filt(noise(0.02), "band", [2200, 7000]) * env(int(0.02 * SR), 0.001, 0.008, 6), r.uniform(0, s), r.uniform(0.02, 0.09), r.uniform(-1, 1))

def swell(buf, r, s):      # onde lente che passano sopra la testa
    for _ in range(5):
        x = filt(noise(5.5), "band", [180, 1500]); add(buf, x * np.sin(np.pi * np.arange(x.size) / x.size) ** 2, r.uniform(0, s), 0.06, r.uniform(-0.6, 0.6))
def kelp(buf, r, s):       # fronde che strusciano, scricchiolii
    forest(buf, r, s)
    for _ in range(14): add(buf, filt(noise(0.05), "band", [300, 1100]) * env(int(0.05 * SR), 0.002, 0.02, 5), r.uniform(0, s), 0.09, r.uniform(-0.9, 0.9))
def deep(buf, r, s):       # canti lontani nel blu
    for _ in range(4):
        t = T(4.2); f = r.uniform(150, 260)
        add(buf, np.sin(2 * np.pi * f * t + 9 * np.sin(2 * np.pi * r.uniform(0.12, 0.24) * t)) * np.sin(np.pi * t / 4.2) ** 2, r.uniform(0, s), 0.09, r.uniform(-0.8, 0.8))

# --- effetti -------------------------------------------------------------------------------------
def mix(*parts):
    n = max(int(at * SR) + x.size for x, at, g in parts); b = np.zeros(n)
    for x, at, g in parts: b[int(at * SR):int(at * SR) + x.size] += x * g
    return b
def tail(x, s=0.5, wet=0.25): return reverb(np.concatenate([x, np.zeros(int(s * SR))]), s, wet, 5000)
def E(x, a=0.004, r=0.04, c=5): return x * env(x.size, a, r, c)
def N(s, lo, hi): return filt(noise(s), "band", [lo, hi])

J = {
 "music_menu": lambda: music(64, CH_MENU, SCALE, 1.0, seed=3), "music_explore": lambda: music(80, CH_EXP, SCALE, 0.55, seed=9, bright=0.16), "music_danger": danger,
 "music_editor": lambda: music(48, CH_MENU[4:] + CH_MENU[:2], [x + 5 for x in SCALE], 1.5, seed=12, bright=0.12, pulse=0.0),
 "amb_surface": lambda: ambience(0.5, 0.55, 2.4), "amb_forest": lambda: ambience(0.6, 0.4, 1.5, forest, 2), "amb_sediment": lambda: ambience(1.0, 0.2, 1.0, None, 3),
 "amb_volcanic": lambda: ambience(1.0, 0.3, 3.4, volcano, 4), "amb_abyss": lambda: ambience(1.0, 0.08, 0.4, abyss, 5), "amb_reef": lambda: ambience(0.5, 0.45, 1.8, reef, 6),
 "amb_sea": lambda: ambience(0.7, 0.5, 0.8, swell, 7), "amb_kelp": lambda: ambience(0.75, 0.35, 0.6, kelp, 8), "amb_deep": lambda: ambience(1.0, 0.14, 0.3, deep, 9),
 "ui_hover": lambda: E(sweep(900, 1050, 0.05)) * 0.3, "ui_press": lambda: mix((drop(520, 0.08), 0, 0.8), (E(N(0.02, 1500, 5000), 0.001), 0, 0.15)), "ui_back": lambda: E(sweep(620, 380, 0.11)),
 "ui_confirm": lambda: tail(mix((bell(midi(74), 0.5), 0, 0.6), (bell(midi(81), 0.7), 0.09, 0.7))), "ui_error": lambda: E(mix((sweep(210, 170, 0.12), 0, 1), (sweep(180, 140, 0.16), 0.13, 1))), "ui_snap": lambda: E(sweep(1500, 1900, 0.03)) * 0.5,
 "ui_open": lambda: tail(mix((E(sweep(300, 720, 0.18)), 0, 0.5), (E(N(0.25, 400, 1800), 0.08), 0, 0.12))), "ui_unlock": lambda: tail(mix(*[(bell(midi(n), 1.1), i * 0.08, 0.6) for i, n in enumerate((74, 78, 81, 86, 90))]), 1.0), "ui_coin": lambda: tail(mix((bell(midi(86), 0.4), 0, 0.6), (bell(midi(93), 0.5), 0.06, 0.6))),
 "eat": lambda: mix((drop(420, 0.07), 0, 1), (E(N(0.05, 700, 2600), 0.002), 0.01, 0.25)), "eat_rare": lambda: tail(mix((drop(420, 0.09), 0, 0.7), (bell(midi(83), 0.7), 0.03, 0.5), (bell(midi(90), 0.8), 0.1, 0.4))),
 "bite": lambda: mix((E(sweep(260, 90, 0.13)), 0, 1), (E(N(0.09, 900, 4500), 0.002), 0, 0.5), (E(N(0.05, 1500, 6000), 0.001), 0.06, 0.4)), "hit": lambda: mix((E(sweep(190, 60, 0.18)), 0, 1), (E(N(0.12, 300, 2200), 0.002), 0, 0.6)), "hurt": lambda: mix((E(sweep(150, 48, 0.28)), 0, 1), (E(N(0.2, 150, 1200), 0.004), 0, 0.5)),
 "death": lambda: tail(mix((E(sweep(320, 38, 1.1, 0.5), 0.01, 0.4, 2.5), 0, 1), *[(drop(rng.uniform(200, 700), 0.1), 0.2 + i * 0.07, 0.25) for i in range(10)]), 1.4, 0.4), "kill": lambda: tail(mix((E(sweep(140, 60, 0.3)), 0, 0.9), (bell(midi(69), 0.9), 0.08, 0.4), (bell(midi(76), 1.0), 0.16, 0.4))),
 "ab_jet": lambda: E(N(0.42, 250, 2400), 0.02, 0.25, 4) + 0.6 * E(sweep(130, 420, 0.42), 0.01, 0.2, 4), "ab_fortify": lambda: tail(E(sweep(120, 180, 0.5) + 0.5 * sweep(361, 541, 0.5), 0.03, 0.2, 3)), "ab_shock": lambda: tail(E(np.sign(sweep(90, 60, 0.4)) * noise(0.4) * 0.5 + N(0.4, 2500, 9000) * (rng.random(int(0.4 * SR)) > 0.6), 0.001, 0.1, 5), 0.6),
 "ab_grab": lambda: mix((E(sweep(500, 160, 0.16)), 0, 0.8), (E(N(0.16, 400, 1600), 0.01), 0.04, 0.5)), "ab_cloud": lambda: E(N(0.9, 120, 900), 0.12, 0.5, 2.5), "ab_heal": lambda: tail(mix(*[(bell(midi(n), 1.2, 0.6), i * 0.1, 0.5) for i, n in enumerate((69, 74, 77, 81))]), 1.2, 0.4), "ab_surge": lambda: E(N(0.7, 300, 2600), 0.06, 0.4, 3) + 0.5 * E(sweep(160, 620, 0.7), 0.05, 0.4, 3), "ab_bite": lambda: E(sweep(300, 120, 0.12)),
 "dock": lambda: tail(E(sweep(180, 360, 1.0) + 0.5 * sweep(271, 541, 1.0), 0.3, 0.4, 1.5), 1.0, 0.4), "evolve": lambda: tail(mix((E(sweep(110, 660, 1.6, 1.4), 0.5, 0.5, 1.2), 0, 0.6), *[(bell(midi(n), 1.8), 0.5 + i * 0.12, 0.45) for i, n in enumerate((62, 69, 74, 77, 81, 86, 89))]), 2.0, 0.45),
 "level": lambda: tail(mix(*[(bell(midi(n), 1.6), i * 0.11, 0.5) for i, n in enumerate((69, 74, 78, 81, 86))]), 1.6, 0.4), "tier": lambda: tail(mix((E(sweep(70, 140, 0.9), 0.15, 0.4, 2), 0, 0.9), (bell(midi(74), 1.4), 0.12, 0.4), (bell(midi(79), 1.6), 0.24, 0.4))),
 "ping": lambda: tail(mix((bell(midi(88), 0.6, 0.8), 0, 0.6), (bell(midi(88), 0.7, 0.8), 0.16, 0.5))), "event": lambda: tail(mix((pad(midi(50), 2.2, 0.5), 0, 0.9), (pad(midi(57), 2.2, 0.4), 0.2, 0.7), (bell(midi(77), 1.8), 0.6, 0.4)), 1.6, 0.4), "respawn": lambda: tail(mix((E(sweep(90, 340, 0.9), 0.3, 0.3, 1.5), 0, 0.8), (bell(midi(74), 1.2), 0.5, 0.5))),
 "gulp": lambda: mix((E(sweep(330, 95, 0.16, 0.6), 0.004, 0.05, 3), 0, 1), (drop(240, 0.1), 0.1, 0.8), (E(N(0.1, 200, 1400), 0.01), 0.02, 0.3)),
 "ascend": lambda: tail(mix((E(sweep(42, 210, 3.4, 1.8), 2.2, 0.5, 0.6), 0, 0.9), (E(filt(noise(3.6), "band", [250, 3200]) * np.linspace(0, 1, int(3.6 * SR)) ** 2, 2.6, 0.6, 0.4), 0, 0.3), *[(drop(rng.uniform(220, 900), 0.1), 0.4 + 2.8 * (i / 26) ** 0.7, 0.22) for i in range(26)], *[(bell(midi(n), 2.6), 3.1 + i * 0.09, 0.42) for i, n in enumerate((50, 57, 62, 69, 74, 78, 81))]), 2.4, 0.42),
 "boost": lambda: tail(mix((E(sweep(240, 980, 0.32, 1.3), 0.02, 0.1, 2.5), 0, 0.6), *[(bell(midi(n), 0.9, 1.1), 0.05 + i * 0.055, 0.5) for i, n in enumerate((76, 81, 88))]), 0.8, 0.35),
 "ring": lambda: tail(mix((bell(midi(81), 0.8), 0, 0.6), (bell(midi(88), 0.9), 0.07, 0.6)), 0.7, 0.35),
 "win": lambda: tail(mix(*[(bell(midi(n), 1.5), t, 0.5) for t, n in ((0, 74), (0.1, 78), (0.2, 81), (0.34, 86), (0.34, 90), (0.5, 93))], (E(sweep(80, 160, 0.9), 0.1, 0.5, 2), 0, 0.6)), 1.6, 0.4),
 "bubble": lambda: mix(*[(drop(rng.uniform(300, 800), 0.08), i * 0.06, 0.6) for i in range(4)]), "countdown": lambda: E(sweep(660, 640, 0.09)),
}
if __name__ == "__main__":
    want = sys.argv[1] if len(sys.argv) > 1 else ""
    with ThreadPoolExecutor(4) as ex:
        done = list(ex.map(lambda k: write(k, J[k](), q=5 if k.startswith("music") else 4), [k for k in J if k.startswith(want)]))
    print(len(done), "suoni")
