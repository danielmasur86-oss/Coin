import numpy as np, wave, sys

SR = 44100
BPM = 118
BEAT = 60 / BPM
BAR = 4 * BEAT
rng = np.random.default_rng(7)

# Progression: Am - F - C - G
CHORDS = [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]]
ROOTS = [45, 41, 48, 43]

def hz(m): return 440 * 2 ** ((m - 69) / 12)

def env(n, a=0.01, r=0.1):
    e = np.ones(n)
    na, nr = int(a * SR), int(r * SR)
    na, nr = min(na, n), min(nr, n)
    if na: e[:na] = np.linspace(0, 1, na)
    if nr: e[-nr:] *= np.linspace(1, 0, nr)
    return e

def saw(f, dur, harm=12, detune=0.0):
    t = np.arange(int(dur * SR)) / SR
    out = np.zeros_like(t)
    for k in range(1, harm + 1):
        if f * k > 16000: break
        out += np.sin(2 * np.pi * f * (1 + detune) * k * t) / k
    return out

def square(f, dur, harm=9, vib=0.0):
    t = np.arange(int(dur * SR)) / SR
    ph = 2 * np.pi * f * t + vib * np.sin(2 * np.pi * 5.5 * t) * (t > 0.15)
    out = np.zeros_like(t)
    for k in range(1, harm * 2, 2):
        if f * k > 16000: break
        out += np.sin(k * ph) / k
    return out

def kick():
    n = int(0.35 * SR); t = np.arange(n) / SR
    f = 50 + 110 * np.exp(-t * 30)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 9)

def snare():
    n = int(0.22 * SR); t = np.arange(n) / SR
    noise = rng.uniform(-1, 1, n)
    noise = noise - np.concatenate([[0], noise[:-1]]) * 0.6
    return (noise * 0.7 + np.sin(2 * np.pi * 190 * t) * 0.5) * np.exp(-t * 18)

def hat(open_=False):
    n = int((0.18 if open_ else 0.05) * SR); t = np.arange(n) / SR
    noise = rng.uniform(-1, 1, n)
    noise = noise - np.concatenate([[0], noise[:-1]])
    return noise * np.exp(-t * (14 if open_ else 70)) * 0.5

SECTIONS = [("intro", 4), ("verse", 8), ("chorus", 8), ("verse", 4), ("chorus", 8), ("outro", 4)]
total_bars = sum(b for _, b in SECTIONS)
L = int((total_bars * BAR + 2) * SR)
drums, bass, pad, lead, arp = (np.zeros(L) for _ in range(5))

def add(buf, sig, t):
    i = int(t * SR); j = min(L, i + len(sig))
    buf[i:j] += sig[: j - i]

# Melodies (scale-degree MIDI notes, 8th-note grid; None = rest), one per bar for 4-bar loop
VERSE_MEL = [
    [69, None, 72, None, 71, 69, 67, None],
    [65, None, 69, None, 72, None, 69, None],
    [67, None, 72, None, 76, 74, 72, None],
    [71, None, 74, None, 71, 67, None, None],
]
CHORUS_MEL = [
    [76, 76, 74, 72, 74, None, 72, 69],
    [72, None, 69, 72, 77, None, 76, 74],
    [76, 76, 79, 76, 74, None, 72, None],
    [74, 74, 72, 71, 72, None, 71, 67],
]

bar = 0
for name, nbars in SECTIONS:
    for b in range(nbars):
        t0 = bar * BAR
        c = bar % 4
        chord, root = CHORDS[c], ROOTS[c]
        last_section_bar = b == nbars - 1

        # Pad
        if name != "outro" or b < 3:
            vol = 0.10 if name in ("intro", "verse") else 0.13
            for m in chord:
                s = saw(hz(m), BAR, harm=6) + saw(hz(m), BAR, harm=6, detune=0.004)
                add(pad, s * env(len(s), 0.3, 0.4) * vol, t0)

        # Drums
        if name in ("verse", "chorus") or (name == "intro" and b >= 2):
            for q in range(4):
                if name == "intro" and q % 2: continue
                add(drums, kick() * 0.9, t0 + q * BEAT)
            if name != "intro":
                for q in (1, 3):
                    add(drums, snare() * 0.6, t0 + q * BEAT)
            for e in range(8):
                add(drums, hat(open_=(name == "chorus" and e % 2 == 1)) * (0.35 if e % 2 else 0.25), t0 + e * BEAT / 2)
            if last_section_bar and name != "outro":
                for s16 in range(12, 16):
                    add(drums, snare() * (0.3 + 0.1 * (s16 - 12)), t0 + s16 * BEAT / 4)

        # Bass
        if name != "intro" or b >= 2:
            pattern = [0, 0, 12, 0, 0, 12, 0, 7] if name == "chorus" else [0, None, 0, None, 0, None, 7, None]
            for e, off in enumerate(pattern):
                if off is None: continue
                s = saw(hz(root + off), BEAT / 2 * 0.9, harm=8)
                add(bass, s * env(len(s), 0.005, 0.05) * 0.28, t0 + e * BEAT / 2)

        # Arpeggio (16ths) in chorus and intro
        if name in ("chorus", "intro"):
            notes = [chord[0] + 12, chord[1] + 12, chord[2] + 12, chord[1] + 12]
            for s16 in range(16):
                s = square(hz(notes[s16 % 4]), BEAT / 4 * 0.7, harm=4)
                add(arp, s * env(len(s), 0.003, 0.04) * (0.05 if name == "intro" else 0.06), t0 + s16 * BEAT / 4)

        # Lead melody
        mel = VERSE_MEL if name == "verse" else CHORUS_MEL if name == "chorus" else None
        if mel:
            line = mel[c]
            for e, m in enumerate(line):
                if m is None: continue
                dur = BEAT / 2
                k = e + 1
                while k < 8 and line[k] is None:
                    dur += BEAT / 2; k += 1
                s = square(hz(m + (12 if name == "chorus" else 0) - 12), dur * 0.95, harm=6, vib=0.25)
                add(lead, s * env(len(s), 0.01, 0.08) * 0.16, t0 + e * BEAT / 2)
        bar += 1

# Final chord ring
s = sum(saw(hz(m), 2.0, harm=6) for m in CHORDS[0])
add(pad, s * env(len(s), 0.02, 1.8) * 0.12, bar * BAR)
add(drums, kick(), bar * BAR)

def echo(x, delay, fb, mix):
    d = int(delay * SR); y = x.copy()
    for i in range(1, 5):
        y[d * i:] += x[: L - d * i] * (fb ** i) * mix
    return y

lead = echo(lead, BEAT * 0.75, 0.45, 0.6)
arp = echo(arp, BEAT * 0.5, 0.4, 0.5)

# Simple sidechain pumping on pad from kicks
pump = np.ones(L)
for k in range(int(total_bars * 4)):
    i = int(k * BEAT * SR); n = int(BEAT * 0.6 * SR)
    pump[i:i + n] = np.minimum(pump[i:i + n], 0.45 + 0.55 * np.linspace(0, 1, n) ** 0.7)

mixL = drums + bass + pad * pump * 1.0 + lead * 0.9 + arp * 1.2
mixR = drums + bass + pad * pump * 0.95 + lead * 1.0 + arp * 0.8
st = np.stack([mixL, mixR], axis=1)
st = np.tanh(st * 1.3)
st /= np.max(np.abs(st)) * 1.05
fade = int(0.05 * SR); st[-fade:] *= np.linspace(1, 0, fade)[:, None]

out = sys.argv[1]
with wave.open(out, "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((st * 32767).astype(np.int16).tobytes())
print("seconds:", len(st) / SR)
