"""Bakes VESPERWAKE's adaptive score stems. Tempo and output filenames come from the shared bank manifest."""
import math
import numpy as np, os, sys
from dataclasses import dataclass
from dsp import *
from bank import BANK, OUTPUT

BPM = BANK["bpm"]; BEAT = 60 / BPM; BAR = BEAT * 4; STEP = BEAT / 4
N8 = int(round(8 * BAR * SR)); N16 = N8 * 2
OUT = OUTPUT

# D minor world: Dm9 | Bbmaj9 | Gm7 | A7(b9-ish) ; two bars each
@dataclass(frozen=True)
class Chord:
    notes: tuple[int, ...]
    root: int
    bars: int


PROGRESSION = (
    Chord((50, 53, 57, 60, 64), 38, 2),
    Chord((46, 50, 53, 57, 60), 34, 2),
    Chord((43, 50, 53, 58, 62), 31, 2),
    Chord((45, 52, 55, 61, 64), 33, 2),
)


def chord_starts(progression):
    bar = 0
    for chord in progression:
        yield bar, chord
        bar += chord.bars


def chords_by_bar():
    return [chord for chord in PROGRESSION for _ in range(chord.bars)]
# MOTIF "wake": A D F E D  (beat, midi, beats)
MOTIF = [(0, 69, 1), (1, 74, 1), (2, 77, 1.5), (3.5, 76, 0.5), (4, 74, 2.5)]
def at(bar, beat=0.0): return int((bar * BAR + beat * BEAT) * SR)
def pump(N, depth=0.55):
    tb = (np.arange(N) / SR) % BEAT
    return 1 - depth * np.exp(-tb / 0.13) * smooth(1 - tb / BEAT * 0 - 0) * (1 - np.exp(-tb / 0.004))

def save(name, buf, rms=-20.0, q=5, mono=False):
    b = finalize_stem(buf if not mono else buf[:, :1], rms)
    if mono: b = b[:, 0]
    to_ogg(b, os.path.join(OUT, BANK["stems"][name]), q)
    print('  stem', name, len(b) / SR, 's')

# ------------------------------------------------------------ voices
def pad_chord(notes, dur, seed, cents=11):
    n = int(dur * SR); t = tt(n); out = np.zeros((n, 2))
    for i, m in enumerate(notes):
        f = mtof(m)
        for k, (det, pan) in enumerate([(-cents, -0.85), (0, 0.0), (cents, 0.85)]):
            vib = det + 4 * np.sin(PI2 * (0.11 + 0.037 * i) * t + k + seed)
            s = saw(f * 2 ** (vib / 1200), n) * 0.33
            a = (pan + 1) * np.pi / 4
            out[:, 0] += s * np.cos(a); out[:, 1] += s * np.sin(a)
    sub = sine(mtof(notes[0]) / 2, n) * 0.5
    out[:, 0] += sub; out[:, 1] += sub
    sl = 0.5 + 0.5 * np.sin(PI2 * 0.07 * t + seed)
    for c in range(2):
        out[:, c] = lp(out[:, c], 650) * (1 - sl) + lp(out[:, c], 2600) * sl
    return out

def bell(m, dur, bright=1.0):
    n = int(dur * SR); t = tt(n); f = float(mtof(m))
    mod = bright * 2.2 * np.exp(-t / 0.35) * np.sin(PI2 * f * 3.5 * t)
    x = np.sin(PI2 * f * t + mod) * np.exp(-t / (dur * 0.33))
    x += 0.3 * np.sin(PI2 * f * 2.0 * t) * np.exp(-t / (dur * 0.2))
    x += 0.12 * np.sin(PI2 * f * 5.4 * t) * np.exp(-t / 0.2)
    return x * smooth(t / 0.003)

def brass(m, dur, bright=3200):
    n = int(dur * SR); t = tt(n)
    f = mtof(m) * (1 + 0.0035 * np.sin(PI2 * 5.3 * t) * smooth(t / 0.5))
    s = sum(saw(f * 2 ** (c / 1200), n, ph) for c, ph in ((-9, 0), (0, .3), (8, .6))) / 3
    s = swell_lp(s, 600, bright, 0.12)
    return s * env_asr(n, 0.05, min(0.25, dur * 0.4))

AH = ((800, 90, 1.0), (1150, 110, .6), (2800, 200, .25))
OH = ((450, 70, 1.0), (800, 90, .5), (2830, 200, .12))
OO = ((325, 60, 1.0), (700, 80, .35), (2700, 200, .08))
VOWELS = (AH, OH, OO)


def formant_voice(m, dur, vowel, seed=0):
    n = int(dur * SR); t = tt(n)
    f = mtof(m) * (1 + 0.004 * np.sin(PI2 * 5.0 * t + seed) * smooth(t / 0.8))
    s = sum(saw(f * 2 ** (c / 1200), n, ph) for c, ph in ((-14, 0), (0, .4), (13, .7))) / 3
    s += 0.05 * noise(n)
    return sum(g * formant(s, fc, bw) for fc, bw, g in vowel) * env_asr(n, 0.7, 1.0)

# ------------------------------------------------------------ drums
def kick(f0=48, punch=1.0):
    n = int(.45 * SR); t = tt(n)
    f = f0 + 125 * punch * np.exp(-t / 0.026)
    body = np.sin(PI2 * np.cumsum(f) / SR) * np.exp(-t / 0.17)
    click = lp(noise(n), 4500, 1) * np.exp(-t / 0.004) * 0.45
    return np.tanh(1.8 * (body + click))
def snare(bright=1.0):
    n = int(.45 * SR); t = tt(n)
    nz = band(noise(n), 1100, 9500 * bright) * np.exp(-t / 0.085)
    tone = np.sin(PI2 * np.cumsum(185 + 90 * np.exp(-t / 0.02)) / SR) * np.exp(-t / 0.055) * 0.8
    clap = np.zeros(n)
    for d in (0, .009, .019): 
        k = int(d * SR); clap[k:] += band(noise(n - k), 900, 6000) * np.exp(-tt(n - k) / 0.014) * 0.5
    return np.tanh(1.3 * (nz * 0.9 + tone + clap))
def hat(o=False):
    n = int((.4 if o else .09) * SR); t = tt(n)
    return hp(noise(n), 7000, 2) * np.exp(-t / (0.11 if o else 0.02)) * 0.6
def tom(f=110, tau=.28):
    n = int(.6 * SR); t = tt(n)
    ph = np.cumsum(f * (1 + 0.8 * np.exp(-t / 0.045))) / SR
    return np.tanh(1.5 * np.sin(PI2 * ph) * np.exp(-t / tau)) + lp(noise(n), 2000, 1) * np.exp(-t / .006) * 0.3
def crash(dur=3.0, tau=0.8):
    n = int(dur * SR); t = tt(n)
    return hp(noise(n), 3500, 2) * env_ad(n, 0.004, tau) * 0.5
def clank(f=640, tau=0.35):
    n = int(1.0 * SR); t = tt(n); x = np.zeros(n)
    for r, a in zip((1, 2.76, 5.4, 8.93, 11.3), (1, .8, .6, .35, .25)):
        x += a * np.sin(PI2 * f * r * t + 0.3 * r) * np.exp(-t / (tau / (0.6 + 0.4 * r)))
    return x * 0.3 + hp(noise(n), 3000) * np.exp(-t / .004) * 0.4

# ------------------------------------------------------------ stems
def stem_pad():
    buf = np.zeros((N16, 2)); IR = make_ir(5.0, 11)
    for j, (bar, chord) in enumerate(chord_starts(PROGRESSION * 2)):
        notes = chord.notes
        if j >= len(PROGRESSION):
            notes = [m + (12 if k >= 3 else 0) for k, m in enumerate(notes)]
        d = chord.bars * BAR + 3.2
        v = pad_chord(notes, d, j) * env_asr(int(d * SR), 1.5, 1.9)[:, None]
        putst(buf, v, at(bar) - int(0.9 * SR))
        # glass shimmer on top
        t = tt(int(d * SR)); sh = np.zeros_like(t)
        for k, m in enumerate(notes[-3:]):
            sh += np.sin(PI2 * mtof(m + 24) * t) * (0.5 + 0.5 * np.sin(PI2 * (0.09 + .04 * k) * t + k * 2)) ** 2
        pan = np.sin(PI2 * 0.06 * j)
        put(buf, sh * 0.05 * env_asr(len(t), 1.2, 1.8), at(bar) - int(0.7 * SR), pan)
    buf = reverb(buf, IR, 0.8)
    return widen(buf, 1.4)

def stem_air():
    buf = np.zeros((N16, 2)); IR = make_ir(6.0, 5)
    t = tt(N16)
    duration = len(t) / SR
    for c in range(2):
        x = noise(N16)
        cut = 500 * 2 ** (2.2 + 1.5 * np.sin(PI2 * (1 / duration * (1 + c)) * t + c))
        w = lp_sweep(hp(x, 180), np.clip(cut, 300, 7000), 6)
        buf[:, c] = w * (0.55 + 0.45 * np.sin(PI2 * (2 / duration) * t + c * 1.7))
    # cosmic whale glides
    for k, (st, f0, f1, pan) in enumerate([(2.0, 220, 165, -0.6), (13.0, 330, 392, 0.5), (22.0, 147, 110, 0.0)]):
        n = int(7 * SR); tl = tt(n); f = f0 + (f1 - f0) * smooth(tl / 7)
        f = f * (1 + 0.006 * np.sin(PI2 * 4.1 * tl))
        s = (sine(f, n) + 0.4 * sine(f * 2, n) + 0.15 * sine(f * 3, n)) * env_asr(n, 2.2, 3.0) * 0.28
        put(buf, s, int(st * SR), pan)
    rum = lp(noise(N16), 90, 2) * 4.0
    buf[:, 0] += rum; buf[:, 1] += np.roll(rum, 997)
    buf = reverb(buf, IR, 0.6)
    return widen(buf, 1.5)

def stem_bells():
    buf = np.zeros((N8, 2)); IR = make_ir(4.5, 21)
    def phrase(bar, shift, vel):
        for b, m, d in MOTIF:
            put(buf, bell(m + shift + 12, 3.2) * vel, at(bar, b * 1.0), 0.15 * (b - 2), 1)
    phrase(0, 0, .5); phrase(4, 5, .45)
    chords = chords_by_bar()
    for bar in (2, 6):
        for k in range(6):
            m = chords[bar].notes[[0, 2, 4, 3, 2, 4][k]] + 24
            put(buf, bell(m, 2.6, .8) * .25, at(bar, k * 1.25 + 0.3), (-1) ** k * 0.6)
    buf = pingpong(buf, BEAT * 0.75, 0.55, 0.5)
    buf = reverb(buf, IR, 1.0)
    return widen(buf, 1.4)

def stem_pulse():
    buf = np.zeros((N8, 2)); IR = make_ir(2.5, 31)
    k = lp(kick(45, 0.5), 400)
    sh = hp(noise(int(.12 * SR)), 6500) * np.exp(-tt(int(.12 * SR)) / .03)
    for bar in range(8):
        put(buf, k * (0.7 if bar % 2 == 0 else .5), at(bar, 0), 0, 1)
        put(buf, k * 0.35, at(bar, 2.5), 0, 1)
        for s in range(8): put(buf, sh * (.18 if s % 2 else .1), at(bar, s * 0.5), -0.5 + (s % 4) * 0.33)
    put(buf, bell(81, 3.0) * 0.12, at(0, 0), -0.5); put(buf, bell(74, 3.0) * 0.12, at(4, 0), 0.5)
    buf = pingpong(buf, BEAT * 0.75, 0.5, 0.4, 5)
    return widen(reverb(buf, IR, 0.5), 1.3)

def stem_drums():
    buf = np.zeros((N8, 2)); sn = np.zeros((N8, 2)); r = np.random.default_rng(3)
    K, S, H, HO = kick(), snare(), hat(), hat(True)
    toms = [tom(f) for f in (200, 160, 125, 95)]
    def hit(b, x, bar, st, g=1.0, pan=0.0, jit=0.0015):
        put(b, x, at(bar) + int((st * STEP + r.uniform(0, jit)) * SR), pan, g)
    for bar in range(8):
        B = bar >= 4
        kicks = [0, 4, 8, 10, 12] if not B else [0, 3, 4, 8, 11, 12, 15]
        if bar % 4 == 3: kicks = [0, 4, 8]
        for s in kicks: hit(buf, K, bar, s, 1.0 if s % 4 == 0 else .75)
        snares = [4, 12] if bar % 4 != 3 else [4]
        for s in snares: hit(sn, S, bar, s, 1.0)
        if B and bar % 4 != 3: hit(sn, S, bar, 15, .35)
        for s in range(0, 16, 2):
            hit(buf, H, bar, s, (.55 if s % 4 == 0 else .35) * r.uniform(.8, 1.1), -0.35 + 0.7 * ((s // 2) % 2))
        if B and bar % 4 != 3:
            for s in (3, 7, 11, 15): hit(buf, H, bar, s, .22, 0.5 * (-1) ** (s // 4))
        for s in ((6, 14) if not B else (6, 10)): hit(buf, HO, bar, s, .4, 0.3)
        if bar == 3:  # snare-roll fill
            for i, s in enumerate(range(8, 16)): hit(sn, S, bar, s, .35 + .08 * i)
        if bar == 7:  # tom cascade + crash lead
            for i, s in enumerate(range(4, 16)): hit(buf, toms[min(3, i // 3)], bar, s, .6 + .03 * i, -0.6 + 1.2 * (i / 12))
            for i, s in enumerate(range(12, 16)): hit(sn, S, bar, s, .5 + .1 * i)
    put(buf, crash(), at(0), 0.2, .55); put(buf, crash(2.5), at(4), -0.2, .35)
    sn = reverb(sn, make_ir(1.5, 41, 3000), 0.55)
    return widen(buf + sn, 1.2)

def stem_bass():
    buf = np.zeros((N8, 2))
    for bar, chord in enumerate(chords_by_bar()):
        root = chord.root + 12
        for s in range(0, 16, 2):
            m = root + (12 if s in (6, 14) and bar % 4 != 3 else 0)
            if bar % 4 == 3 and s >= 8: m = root + [0, 7, 12, 7][(s - 8) // 2 % 4]
            if s == 10 and bar >= 4: m = root + 7
            d = STEP * 1.9
            n = int(d * SR); f = float(mtof(m))
            x = (saw(f, n) * .6 + sine(f, n) * .9 + sine(f / 2, n) * .4) * env_ad(n, .003, d * .55)
            put(buf, x, at(bar) + int(s * STEP * SR), 0, 1)
    b = lp(buf[:, 0], 800, 2) * pump(N8, 0.65)
    return np.stack([b, b], 1)

def stem_arp():
    buf = np.zeros((N8, 2)); IR = make_ir(2.0, 51)
    pat = [0, 1, 2, 3, 2, 1, 2, 4, 0, 1, 2, 3, 2, 4, 3, 2]
    acc = [1, .5, .65, .5, .85, .5, .65, .5] * 2
    for bar, chord in enumerate(chords_by_bar()):
        ch = chord.notes; up = 12 if bar < 4 else 24
        for s in range(16):
            m = ch[pat[s]] + up
            n = int(STEP * 1.3 * SR); f = float(mtof(m))
            x = (pulse(f, n, .35) * .5 + saw(f * 1.004, n) * .5) * env_ad(n, .002, STEP * .5)
            put(buf, x * acc[s % 16], at(bar) + int(s * STEP * SR), math.sin(s * 0.9 + bar) * 0.7)
    for c in range(2): buf[:, c] = lp(buf[:, c], 4800, 2) * pump(N8, 0.5)
    buf = pingpong(buf, STEP * 3, 0.5, 0.5, 6)
    return widen(reverb(buf, IR, 0.5), 1.3)

def stem_strings():
    buf = np.zeros((N8, 2)); IR = make_ir(2.8, 61)
    rhythm = [0, 3, 6, 8, 11, 14]
    for bar, chord in enumerate(chords_by_bar()):
        ch = chord.notes
        if bar < 4:
            for s in rhythm:
                for k, i in enumerate((1, 2, 3)):
                    n = int(STEP * 1.6 * SR); f = float(mtof(ch[i] + 12))
                    x = sum(saw(f * 2 ** (c / 1200), n, p) for c, p in ((-8, 0), (7, .5))) * .5
                    put(buf, x * env_ad(n, .006, STEP * .65), at(bar) + int(s * STEP * SR), -0.7 + 0.7 * k)
        else:
            for i in (0, 2, 3, 4):
                d = BAR; n = int(d * SR) + int(0.5 * SR); f = float(mtof(ch[i] + (12 if i else 0)))
                x = sum(saw(f * 2 ** (c / 1200), n, p) for c, p in ((-10, 0), (0, .3), (9, .6))) / 3
                x = swell_lp(x, 700, 3800, 0.6) * env_asr(n, 0.4, 0.5)
                put(buf, x * .5, at(bar) - int(.1 * SR), -0.8 + 0.5 * i)
    for c in range(2): buf[:, c] = lp(buf[:, c], 5000) * pump(N8, 0.4)
    return widen(reverb(buf, IR, 0.7), 1.4)

def stem_brass():
    buf = np.zeros((N8, 2)); IR = make_ir(3.0, 71)
    def phrase(bar, sh, vel):
        for b, m, d in MOTIF:
            for dm, pan, g in ((0, -.2, 1), (-12, .2, .8), (-5, 0, .45)):
                put(buf, brass(m + sh - 12 + dm + 12, d * BEAT + .2) * vel * g, at(bar, b), pan)
    phrase(0, 0, .5); phrase(4, 5, .5)
    # answering fragments & climb to cadence
    for k, m in enumerate((69, 72, 74)):
        put(buf, brass(m - 12, BEAT * .9) * .55, at(2, 2 + k * 0.5), 0)
    for k, m in enumerate((72, 76, 79, 81)):
        put(buf, brass(m - 12, BEAT * .9) * .55, at(6, k), (k - 1.5) * .3)
    for bar, ch, b in ((3, 1, 3), (7, 3, 3)):
        for d, m in ((0, 0), (0, 7), (0, 12)):
            put(buf, brass(PROGRESSION[ch].notes[0] + 12 + m, BEAT * 0.9) * .5, at(bar, b), 0)
    for c in range(2): buf[:, c] = buf[:, c] * pump(N8, 0.3)
    return widen(reverb(buf, IR, 0.8), 1.3)

# ---------------- boss
BOSS_PROGRESSION = (
    Chord((50, 57, 62, 65), 38, 2),
    Chord((51, 55, 58, 63), 39, 2),
    Chord((50, 57, 62, 65), 38, 2),
    Chord((45, 52, 58, 64), 33, 2),
)
def stem_boss_drone():
    buf = np.zeros((N8, 2)); IR = make_ir(4.0, 81, 900); r = np.random.default_rng(9)
    for j, (bar, chord) in enumerate(chord_starts(BOSS_PROGRESSION)):
        d = chord.bars * BAR + 0.8; n = int(d * SR); t = tt(n); f = float(mtof(chord.root))
        x = sum(saw(f * 2 ** (c / 1200), n, p) for c, p in ((-12, 0), (0, .4), (11, .7))) / 3
        x = lp(x, 360) * (1 + .35 * np.sin(PI2 * 3.0 * t)) + sine(f / 2, n) * .7 + lp(saw(f * 2, n), 900) * .3
        put(buf, x * env_asr(n, .5, .6), at(bar) - int(.2 * SR), 0, 1)
        howl = resonant(noise(n), 900 + 300 * j, 14) * (0.5 + .5 * np.sin(PI2 * 0.4 * t)) * .15
        put(buf, howl * env_asr(n, 1.0, 1.0), at(bar), (-1) ** j * .7)
    for bar in range(8):
        put(buf, tom(55, .5) * .8, at(bar, 0), 0)
        if bar % 2: put(buf, clank(430 + 40 * bar, .5) * .35, at(bar, 2.5), (-1) ** bar * .6)
    put(buf, clank(260, .9) * .5, at(3, 3), -.5); put(buf, clank(330, .9) * .5, at(7, 3), .5)
    buf = reverb(buf, IR, 0.9)
    return widen(buf, 1.4)

def stem_boss_choir():
    buf = np.zeros((N8, 2)); IR = make_ir(5.5, 91, 2500)
    for j, (bar, chord) in enumerate(chord_starts(BOSS_PROGRESSION)):
        d = chord.bars * BAR + 1.2
        for k, m in enumerate(chord.notes):
            v = formant_voice(m, d, VOWELS[(j + k) % len(VOWELS)], j * 4 + k) * .35
            put(buf, v, at(bar) - int(.4 * SR), -0.9 + 0.6 * k)
    # dark Phrygian motif: A D F Eb D
    for bar, sh in ((0, -12), (4, -12)):
        for b, m, d in MOTIF:
            mm = m + sh - (1 if m == 76 else 0)
            put(buf, formant_voice(mm, d * BEAT + .6, AH) * .6, at(bar, b), 0.1)
    for b, m in ((0, 57), (1, 62), (2, 65), (3, 63)):
        put(buf, formant_voice(m - 12, BEAT * 1.4, OH) * .55, at(6, b), (b - 1.5) * .3)
    return widen(reverb(buf, IR, 1.0), 1.5)

def stem_boss_drums():
    buf = np.zeros((N8, 2)); sn = np.zeros((N8, 2)); r = np.random.default_rng(4)
    K, S = kick(40, 1.2), snare(.8)
    T = [tom(f, .4) for f in (140, 100, 78, 58)]
    def hit(b, x, bar, st, g=1, pan=0.0): put(b, x, at(bar) + int((st * STEP + r.uniform(0, .002)) * SR), pan, g)
    for bar in range(8):
        for s in ([0, 10] if bar < 6 else [0, 2, 4, 6, 8, 10, 12, 14]): hit(buf, K, bar, s, 1.0 if s in (0, 10) else .6)
        hit(sn, S, bar, 8, 1.0)
        for s in (2, 6, 14): hit(buf, clank(900 + 70 * (bar % 3), .15), bar, s, .12, (-1) ** s * .6)
        if bar in (2, 6):
            for i in range(6): hit(buf, T[i % 4], bar, 8 + i * 1.333, .7, -.5 + i * .2)
        if bar == 3:
            for i in range(8): hit(sn, S, bar, 8 + i, .3 + .1 * i)
        if bar == 7:
            for i in range(12): hit(buf, T[min(3, i // 3)], bar, 4 + i, .55 + .03 * i, -.6 + i * .1)
    put(buf, crash(3.4, 1.2), at(0), 0, .5)
    n = int(BAR * SR); rev = hp(noise(n), 2500) * smooth(tt(n) / BAR) ** 2 * .35  # reverse-crash riser
    put(buf, rev, at(7), 0)
    sn = reverb(sn, make_ir(2.2, 99, 2200), 0.8)
    return widen(buf + sn, 1.2)

# ---------------- stingers (one-shot)
def victory_stinger(buf):
    for k, m in enumerate((50, 57, 62, 66, 69, 74)):
        d = 10; nn = int(d * SR)
        x = sum(saw(float(mtof(m)) * 2 ** (c / 1200), nn, p) for c, p in ((-9, 0), (0, .4), (9, .7))) / 3
        x = swell_lp(x, 500, 3200, 1.5) * env_asr(nn, 1.5, 4.0)
        put(buf, x * .5, int(.3 * SR), -.8 + .32 * k)
    for k, (b, m, d) in enumerate(MOTIF):
        m2 = m + (1 if m == 77 else 0)
        for dm in (0, -12):
            put(buf, brass(m2 + dm, d * BEAT * 1.4 + .3) * .55, int((1.0 + b * BEAT * 1.15) * SR), 0.1)
    for k, m in enumerate((74, 78, 81, 86, 90, 93, 98)):
        put(buf, bell(m, 4.0) * .3, int((4.5 + k * .28) * SR), -0.8 + k * .26)
    for i in range(16): put(buf, tom(70, .5) * (.2 + .03 * i), int((.5 + i * .18) * SR), 0)
    put(buf, crash(5, 1.6), int(4.2 * SR), 0, .5); put(buf, kick(38, 1.3), int(4.2 * SR), 0, 1)


def defeat_stinger(buf):
    n = len(buf)
    f = np.linspace(110, 52, n) * (1 + .01 * np.sin(PI2 * 3 * tt(n)))
    x = lp(saw(f, n) + saw(f * 1.01, n), 300) * env_asr(n, .1, 5) * .6 + sine(f / 2, n) * .5 * env_asr(n, .1, 5)
    put(buf, x, 0, 0)
    for k, (b, m, d) in enumerate(MOTIF[:3]):
        put(buf, bell(m - 12 - k, 5.0, .6) * .4, int((1.0 + k * 1.6) * SR), (-1) ** k * .4)
    put(buf, bell(57 - 12, 7.0, .4) * .45, int(5.2 * SR), 0)
    put(buf, tom(50, 1.2) * 1.0, 0, 0); put(buf, hp(noise(int(2 * SR)), 1200) * env_ad(int(2 * SR), .5, .7) * .2, 0, 0)


STINGERS = {
    "victory": (victory_stinger, 12.0, 123),
    "defeat": (defeat_stinger, 10.0, 124),
}


def stinger(kind):
    if kind not in STINGERS:
        raise ValueError(f"unknown stinger: {kind}")
    render, duration, seed = STINGERS[kind]
    buf = np.zeros((int(duration * SR), 2))
    render(buf)
    IR = make_ir(6.0, seed, 2200)
    buf = widen(reverb(buf, IR, 0.9), 1.4)
    buf = finalize_stem(buf, -19)
    to_ogg(buf, os.path.join(OUT, BANK["stingers"][kind]), 5)
    print('  stinger', kind)

if __name__ == '__main__':
    only = sys.argv[1:]
    jobs = {
        "pad": (stem_pad, -21), "air": (stem_air, -24), "bells": (stem_bells, -22),
        "pulse": (stem_pulse, -22), "drums": (stem_drums, -19), "bass": (stem_bass, -19),
        "arp": (stem_arp, -22), "strings": (stem_strings, -22), "brass": (stem_brass, -21),
        "boss_drone": (stem_boss_drone, -20), "boss_choir": (stem_boss_choir, -22),
        "boss_drums": (stem_boss_drums, -19),
    }
    manifest_jobs = BANK["stems"].keys() | BANK["stingers"].keys()
    synth_jobs = jobs.keys() | STINGERS.keys()
    unknown = set(only) - (manifest_jobs & synth_jobs)
    if unknown:
        sys.exit("unknown music bake job: " + ", ".join(sorted(unknown)))
    os.makedirs(OUT, exist_ok=True)
    for name in BANK["stems"]:
        if only and name not in only:
            continue
        synth, rms = jobs[name]
        save(name, synth(), rms, 5, mono=(name == "bass"))
    for name in BANK["stingers"]:
        if not only or name in only:
            stinger(name)
