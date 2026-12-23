"""Oryginalny bit boom-bap w klimacie polskiego ulicznego rapu, wygenerowany kodem.
Użycie: python3 boombap.py wyjscie.wav
"""
import numpy as np, wave, sys

SR = 44100
BPM = 88
BEAT = 60 / BPM
BAR = 4 * BEAT
SWING = 0.58  # udział pierwszej 8-mki w ćwierćnucie (0.5 = prosto)
rng = np.random.default_rng(12)

# c-moll: Cm - Ab - Fm - G (mroczny, klasyczny ruch)
CHORDS = [[60, 63, 67], [56, 60, 63], [53, 56, 60], [55, 59, 62]]
ROOTS = [36, 32, 29, 31]

def hz(m): return 440 * 2 ** ((m - 69) / 12)

def env(n, a=0.005, r=0.08):
    e = np.ones(n)
    na, nr = min(int(a * SR), n), min(int(r * SR), n)
    if na: e[:na] = np.linspace(0, 1, na)
    if nr: e[-nr:] *= np.linspace(1, 0, nr)
    return e

def lowpass(x, alpha):
    # filtr jednobiegunowy, zwektoryzowany blokami przez cumsum nie jest stabilny — prosta pętla w blokach
    y = np.empty_like(x); acc = 0.0
    for i in range(len(x)):
        acc += alpha * (x[i] - acc); y[i] = acc
    return y

def piano(m, dur, vel=1.0):
    n = int(dur * SR); t = np.arange(n) / SR; f = hz(m)
    out = np.zeros(n)
    for k, amp in enumerate([1, 0.55, 0.3, 0.18, 0.1, 0.06], start=1):
        if f * k > 12000: break
        inh = 1 + 0.0004 * k * k
        out += amp * np.sin(2 * np.pi * f * k * inh * t) * np.exp(-t * (1.6 + k * 0.9))
    out *= env(n, 0.002, 0.15)
    return out * vel

def strings(m, dur):
    n = int(dur * SR); t = np.arange(n) / SR; f = hz(m)
    out = np.zeros(n)
    for d in (-0.003, 0.0, 0.003):
        for k in range(1, 6):
            out += np.sin(2 * np.pi * f * (1 + d) * k * t + rng.uniform(0, 6)) / (k * 1.4)
    trem = 1 + 0.08 * np.sin(2 * np.pi * 5 * t)
    return out * trem * env(n, 0.6, 0.6) / 3

def sub(m, dur):
    n = int(dur * SR); t = np.arange(n) / SR; f = hz(m)
    s = np.sin(2 * np.pi * f * t) + 0.25 * np.sin(4 * np.pi * f * t)
    return s * env(n, 0.01, 0.12) * np.exp(-t * 0.8)

def kick():
    n = int(0.45 * SR); t = np.arange(n) / SR
    f = 45 + 120 * np.exp(-t * 35)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 7)
    click = rng.uniform(-1, 1, n) * np.exp(-t * 400) * 0.3
    return np.tanh((body + click) * 1.8)

def snare():
    n = int(0.3 * SR); t = np.arange(n) / SR
    noise = rng.uniform(-1, 1, n)
    noise = noise - 0.5 * np.concatenate([[0], noise[:-1]])
    tone = np.sin(2 * np.pi * 180 * t) * np.exp(-t * 25)
    return np.tanh((noise * np.exp(-t * 13) * 0.9 + tone * 0.6) * 1.5)

def hat(open_=False):
    n = int((0.22 if open_ else 0.06) * SR); t = np.arange(n) / SR
    noise = rng.uniform(-1, 1, n)
    noise = noise - np.concatenate([[0], noise[:-1]])
    return noise * np.exp(-t * (12 if open_ else 60)) * 0.4

SECTIONS = [("intro", 4), ("zwrotka", 16), ("refren", 8), ("zwrotka", 16), ("refren", 8), ("outro", 4)]
total_bars = sum(b for _, b in SECTIONS)
L = int((total_bars * BAR + 3) * SR)
drums, bass, keys, pads = (np.zeros(L) for _ in range(4))

def add(buf, sig, t):
    i = int(t * SR); j = min(L, i + len(sig))
    if i < L: buf[i:j] += sig[: j - i]

def eighth(q, e):  # pozycja 8-mki ze swingiem
    return q * BEAT + (SWING * BEAT if e else 0)

# Motyw pianina (sampel w stylu boom-bap): para nut na takt, powtarzany
MOTIF = [  # (ósemka 0-7, przesunięcie od pryma akordu w półtonach, oktawa)
    (0, 0, 12), (1, 7, 12), (3, 3, 12), (4, 0, 12), (6, 7, 0), (7, 3, 12),
]

bar = 0
for name, nbars in SECTIONS:
    for b in range(nbars):
        t0 = bar * BAR
        c = (bar // 1) % 4
        chord, root = CHORDS[c], ROOTS[c]
        last = b == nbars - 1

        # Pianino: akord na "raz" + motyw
        vel = 0.5 if name in ("intro", "outro") else 0.42
        for m in chord:
            add(keys, piano(m - 12, BAR * 0.9, vel * 0.6), t0)
        for e8, off, octv in MOTIF:
            q, e = divmod(e8, 2)
            note = chord[0] + off + octv - 12
            add(keys, piano(note, BEAT * 1.2, vel * rng.uniform(0.75, 1.0)), t0 + eighth(q, e))

        # Smyczki w refrenie i outro
        if name in ("refren", "outro"):
            for m in chord:
                add(pads, strings(m - 12, BAR), t0)

        # Bas
        if name not in ("intro",) or b >= 2:
            add(bass, sub(root, BEAT * 1.8) * 0.9, t0)
            add(bass, sub(root, BEAT * 0.9) * 0.7, t0 + eighth(1, 1))
            add(bass, sub(root + (7 if c != 3 else 5), BEAT * 1.2) * 0.75, t0 + eighth(2, 1))

        # Perkusja boom-bap
        if name in ("zwrotka", "refren") or (name == "intro" and b >= 2) or (name == "outro" and b < 2):
            kicks = [(0, 0), (1, 1), (2, 1)] if bar % 2 == 0 else [(0, 0), (2, 0), (2, 1), (3, 1)]
            for q, e in kicks:
                add(drums, kick() * 0.95, t0 + eighth(q, e))
            for q in (1, 3):
                add(drums, snare() * 0.75, t0 + q * BEAT + 0.012)  # lekko "lazy"
            for q in range(4):
                for e in (0, 1):
                    op = name == "refren" and q == 3 and e == 1
                    add(drums, hat(op) * (0.55 if e == 0 else 0.35) * rng.uniform(0.8, 1), t0 + eighth(q, e))
            if last and name in ("zwrotka", "refren"):
                add(drums, snare() * 0.4, t0 + eighth(3, 1))
        bar += 1

# Ostatni akord wybrzmiewa
for m in CHORDS[0]:
    add(keys, piano(m - 12, 3.0, 0.5), bar * BAR)

# "Brud": filtr, winyl, saturacja
keys = lowpass(keys, 0.25)
pads = lowpass(pads, 0.08) * 0.35
crackle = np.zeros(L)
pops = rng.integers(0, L - 50, int(L / SR * 25))
for p in pops:
    crackle[p:p + 30] += rng.uniform(-1, 1) * np.exp(-np.arange(30) / 5)
crackle += lowpass(rng.normal(0, 1, L), 0.05) * 0.02
crackle *= 0.08

# Ducking melodii pod stopę
duck = np.ones(L)
for k in range(int(total_bars * 4)):
    i = int(k * BEAT * SR); n = int(BEAT * 0.5 * SR)
    duck[i:i + n] = np.minimum(duck[i:i + n], 0.6 + 0.4 * np.linspace(0, 1, n))

mel = (keys * 1.4 + pads) * duck
mixL = drums * 0.9 + bass * 0.8 + mel * 1.05 + crackle
mixR = drums * 0.9 + bass * 0.8 + mel * 0.95 + np.roll(crackle, 777)
st = np.tanh(np.stack([mixL, mixR], axis=1) * 1.4)
st /= np.max(np.abs(st)) * 1.05
fade = int(1.5 * SR); st[-fade:] *= np.linspace(1, 0, fade)[:, None]

with wave.open(sys.argv[1], "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((st * 32767).astype(np.int16).tobytes())
print("sekundy:", round(len(st) / SR, 1))
