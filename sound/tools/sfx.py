"""Bakes layered sci-fi SFX (mono, spatialised in-engine by AudioStreamPlayer3D)."""
import numpy as np, os
from itertools import zip_longest
from dsp import *
from bank import BANK, OUTPUT
OUT = OUTPUT
def pad_to(x, n): return np.pad(x, (0, max(0, n - len(x))))[:n]
def fin(x, peak=0.89, fade=0.012):
    x = x - x.mean(); x = np.tanh(x / (np.abs(x).max() + 1e-9) * 1.25) / np.tanh(1.25)
    n = int(fade * SR); x[-n:] *= np.linspace(1, 0, n); x[:24] *= np.linspace(0, 1, 24)
    return x * peak
def ex(t, tau): return np.exp(-t / tau)
def tail(x, dur=0.3, seed=1, wet=.25):
    ir = make_ir(dur, seed, 3000, 0.002)[:, 0]
    return x + wet * conv(x, ir)[:len(x)]
def ring(t, base, ratios, taus, amps):
    return sum(a * np.sin(PI2 * base * r * t + .4 * r) * ex(t, tau) for r, tau, a in zip(ratios, taus, amps))

def shot(v):
    n = int(.34 * SR); t = tt(n); f0 = (2600, 2100, 3000)[v]
    f = f0 * ex(t, .045) + 240 + 40 * v
    ph = np.cumsum(f) / SR
    z = np.sin(PI2 * ph) + .45 * np.tanh(3 * np.sin(PI2 * ph * 2)) * ex(t, .05)
    fm = np.sin(PI2 * (f * 1.5 * t if False else np.cumsum(f * 1.5) / SR) + 4 * np.sin(PI2 * np.cumsum(f * .5) / SR)) * ex(t, .04)
    body = z * ex(t, .07) + .3 * fm
    crack = hp(noise(n), 3500) * ex(t, .010) * .9
    thump = np.sin(PI2 * np.cumsum(130 * ex(t, .05) + 45) / SR) * ex(t, .07) * .8
    x = lp(body, 9500, 1) + crack + thump
    return fin(tail(x, .28, 3 + v, .3))

def enemy_shot(v):
    n = int(.62 * SR); t = tt(n); base = (520, 430, 610)[v]
    f = base * ex(t, .22) + 130 + 55 * np.sin(PI2 * (30 + 6 * v) * t)
    ph = np.cumsum(f) / SR
    x = np.sin(PI2 * ph + 3.2 * ex(t, .14) * np.sin(PI2 * ph * .5)) * env_ad(n, .012, .16)
    sq = lp_sweep(noise(n), 500 + 1800 * smooth(t / .3), 5) * env_ad(n, .02, .13) * 1.4
    gran = (np.sin(PI2 * (80 + 15 * v) * t) > 0.2) * hp(noise(n), 1200) * ex(t, .09) * .4
    wet = lp(sq * np.sin(PI2 * 17 * t) ** 2, 2500) * .6
    return fin(tail(lp(x, 3000) * .9 + sq * .5 + gran + wet, .35, 9 + v, .3))

def hit(v):
    n = int(.7 * SR); t = tt(n); base = (430, 560, 340)[v]
    c = hp(noise(n), 1800) * ex(t, .007) * 1.1
    th = np.sin(PI2 * np.cumsum(190 * ex(t, .04) + 65) / SR) * ex(t, .06)
    rg = ring(t, base, (1, 2.76, 5.4, 8.93, 13.3), (.28, .19, .12, .08, .05), (.5, .45, .3, .2, .12)) * .8
    cr = band(noise(n), 1800, 6500) * ex(t, .05) * .55
    return fin(tail(c + th + rg + cr, .3, 15 + v, .25))

def kill(v):
    d = (1.4, 2.0, 2.8)[v]; n = int(d * SR); t = tt(n); r = np.random.default_rng(40 + v)
    boom = np.sin(PI2 * np.cumsum(85 * ex(t, .55) + 26) / SR) * ex(t, d * .33) * 1.2
    sub = np.sin(PI2 * 38 * t) * env_ad(n, .02, d * .35) * .6
    rum = lp_sweep(noise(n), 1900 * ex(t, .5) + 110, 6) * env_ad(n, .008, d * .3) * 1.3
    crack = hp(noise(n), 1500) * ex(t, .035) * .9
    flash = band(noise(n), 400, 5000) * env_ad(n, .003, .18) * .7
    deb = np.zeros(n)
    for _ in range(26 + 10 * v):
        s = int(r.uniform(.05, d * .8) ** 1.0 * SR); k = min(int(.05 * SR), n - s)
        if k > 10: deb[s:s + k] += hp(noise(k), 3000) * ex(tt(k), .012) * r.uniform(.1, .45) * ex(s / SR, d * .4)
    ft = 240 * ex(t, .4) + 60
    squelch = np.sin(PI2 * np.cumsum(ft) / SR + 3 * np.sin(PI2 * 23 * t)) * env_ad(n, .02, .3) * .35
    x = boom + sub + rum + crack + flash + deb + squelch
    return fin(tail(x, 1.0, 20 + v, .3), fade=.08)

def boost():
    d = 3.2; n = int(d * SR); t = tt(n)
    f = 85 + 430 * (1 - ex(t, .8)); f = f * (1 - .04 * smooth((t - 2.0) / 1.2))
    amp = smooth(t / .3) * np.where(t < 2.1, 1, ex(t - 2.1, .35))
    ph = np.cumsum(f) / SR
    x = sum(np.sin(PI2 * ph * h + h) * (1 / h ** .85) for h in range(1, 11)) * .45
    blade = 1 + .22 * np.sin(PI2 * np.cumsum(f * .14) / SR)
    whine = np.sin(PI2 * ph * 8.03) * .12 + np.sin(PI2 * ph * 12.01) * .06
    w = lp_sweep(noise(n), 250 + 4200 * smooth(t / 1.6) * ex(np.maximum(t - 2.1, 0), 1.0), 6) * 1.2
    sub = np.sin(PI2 * np.cumsum(38 + 25 * (1 - ex(t, .6))) / SR) * .6 * ex(np.maximum(t - 2.3, 0), .3)
    kick = hp(noise(n), 800) * ex(t, .05) * .5
    return fin(lp(x * blade + whine, 6500, 1) * amp + w * amp * .55 + sub + kick, fade=.09)

def evolve():
    d = 4.4; n = int(d * SR); t = tt(n); buf = np.zeros(n)
    rise = lp_sweep(noise(n), 200 + 7000 * smooth(t / 1.5) ** 2, 6) * smooth(t / 1.4) * np.where(t < 1.5, 1, ex(t - 1.5, .12)) * .9
    sw = np.sin(PI2 * np.cumsum(180 + 900 * smooth(t / 1.5) ** 2) / SR) * smooth(t / 1.4) * np.where(t < 1.5, 1, ex(t - 1.5, .05)) * .35
    hitt = int(1.5 * SR)
    boom = np.sin(PI2 * np.cumsum(120 * ex(t, .35) + 36) / SR) * ex(t, .6) * 1.1
    boom[:hitt] = 0; boom = np.roll(boom, hitt) * 1 if False else boom
    b = np.zeros(n); b[hitt:] = (np.sin(PI2 * np.cumsum(120 * ex(t[:n - hitt], .35) + 36) / SR) * ex(t[:n - hitt], .6) * 1.1)
    crunch = np.zeros(n); k = n - hitt
    crunch[hitt:] = (band(noise(k), 700, 7000) * ex(tt(k), .13) * .8 * (np.sin(PI2 * 45 * tt(k)) > -.3))
    for i, m in enumerate((62, 69, 74, 78, 81, 86)):
        s = int((1.5 + i * .13) * SR); bl = bell_fm(m, 2.6, 3.0)
        buf[s:s + len(bl)] += bl[:n - s] * .38
    chord = np.zeros(n)
    for m in (50, 57, 62, 66):
        f = float(mtof(m)); x = saw(f, n) + saw(f * 1.006, n)
        chord += lp(x, 1600) * smooth((t - 1.5) / .15) * ex(np.maximum(t - 1.5, 0), 1.5) * .22
    return fin(tail(rise + sw + b + crunch + buf + chord, 1.6, 33, .5), fade=.1)

def bell_fm(m, dur, idx=2.2):
    n = int(dur * SR); t = tt(n); f = float(mtof(m))
    return np.sin(PI2 * f * t + idx * ex(t, .3) * np.sin(PI2 * f * 3.5 * t)) * ex(t, dur * .3) * smooth(t / .002)

def damage(v):
    n = int((1.0 + .2 * v) * SR); t = tt(n); r = np.random.default_rng(60 + v)
    crunch = band(noise(n), 350, 3200) * ex(t, .1) * 1.0
    clank = ring(t, 300 + 80 * v, (1, 2.3, 3.9, 6.1), (.3, .2, .14, .1), (.6, .4, .3, .2)) * .8
    thud = np.sin(PI2 * np.cumsum(90 * ex(t, .05) + 40) / SR) * ex(t, .14) * 1.1
    el = np.zeros(n)
    for _ in range(40):
        s = int(r.uniform(0, .5) * SR); el[s:s + 30] += r.uniform(-1, 1) * np.hanning(30)
    el = hp(el, 2500) * 1.5
    alarm = np.zeros(n)
    for s in (.14, .34):
        k = int(.085 * SR); f = (880, 660)[v] * (1 if s < .3 else .75)
        alarm[int(s * SR):int(s * SR) + k] += np.tanh(3 * np.sin(PI2 * f * tt(k))) * np.hanning(k) * .22
    return fin(tail(crunch + clank + thud + el + alarm, .45, 70 + v, .3), fade=.05)

def boss():
    d = 4.6; n = int(d * SR); t = tt(n)
    f = 58 - 17 * smooth(t / 3.5) + 5 * np.sin(PI2 * 5.5 * t)
    s = saw(f, n) + saw(f * 1.5, n) * .5 + saw(f * 1.0595, n) * .6
    s = np.tanh(2.5 * lp_sweep(s, 220 + 1300 * np.sin(np.pi * np.clip(t / d, 0, 1)) ** 1.5, 6))
    s *= (1 + .5 * np.sin(PI2 * 26 * t)) * env_ad(n, .25, d * .5)
    hornf = 73.4 * (1 - .12 * smooth((t - 1.0) / 3))
    horn = sum(saw(hornf * m, n) for m in (1, 1.0595, 1.5)) / 3
    horn = swell_lp(horn, 300, 1800, .8) * env_ad(n, .6, 1.6) * .7
    boom = np.sin(PI2 * np.cumsum(70 * ex(t, .7) + 24) / SR) * ex(t, 1.1) * 1.3
    breath = band(noise(n), 200, 2200) * smooth(t / .5) * ex(t, 1.8) * .35 * (1 + .6 * np.sin(PI2 * 7 * t))
    return fin(tail(s * .9 + horn + boom + breath, 2.2, 88, .5), fade=.2)

def launch():
    d = 5.2; n = int(d * SR); t = tt(n)
    f = 52 * np.exp(2.15 * np.clip(t / 2.6, 0, 1) ** 1.3) * (1 - .08 * smooth((t - 2.6) / 2))
    ph = np.cumsum(f) / SR
    thr = (sum(np.sin(PI2 * ph * h) / h for h in range(1, 8)) + lp(saw(f, n), 1200)) * smooth(t / .5) * ex(np.maximum(t - 2.6, 0), 1.2)
    w = lp_sweep(noise(n), 200 + 5200 * smooth(t / 2.6), 6) * smooth(t / 1.0) * ex(np.maximum(t - 2.6, 0), .9)
    cl = np.zeros(n)
    c = ring(tt(int(1.2 * SR)), 240, (1, 2.4, 3.7, 5.3, 7.7), (.35, .25, .2, .12, .08), (.7, .5, .4, .25, .15))
    cl[:len(c)] += c * .9; c2 = c[:int(.7 * SR)] * .5; s2 = int(.55 * SR); cl[s2:s2 + len(c2)] += c2
    cl += hp(noise(n), 1500) * ex(t, .01) * .9
    gap = np.sin(PI2 * np.cumsum(70 * ex(np.maximum(t - 2.6, 0), .3) + 30) / SR) * ex(np.maximum(t - 2.6, 0), .6) * (t > 2.6) * 1.0
    return fin(tail(thr * .55 + w * .8 + cl + gap, 1.8, 99, .35), fade=.2)

def ui():
    n = int(.42 * SR); t = tt(n)
    x = (np.sin(PI2 * 1320 * t) * ex(t, .09) + .4 * np.sin(PI2 * 1980 * t) * ex(t, .07) + .18 * np.sin(PI2 * 3640 * t) * ex(t, .03)) * smooth(t / .001)
    x += hp(noise(n), 4000) * ex(t, .003) * .25
    return fin(tail(x, .25, 123, .25), .7, .03)

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    # Preserve the original shared noise RNG's draw order while taking filenames
    # and the number of variants from the manifest.
    files = BANK["cues"]
    # Variants the synths can voice: tuple-indexed cues stop at three, the rest are fixed.
    VARIANTS = {"shot": 3, "enemy_shot": 3, "hit": 3, "kill": 3, "damage": None,
                "boost": 1, "evolve": 1, "boss": 1, "launch": 1, "ui": 1}
    for cue, limit in VARIANTS.items():
        count = len(files.get(cue, []))
        if count < 1:
            raise ValueError(f"cue '{cue}' needs at least 1 variant in bank.json")
        if limit == 1 and count != 1:
            raise ValueError(f"cue '{cue}' needs exactly 1 variant in bank.json, found {count}")
        if limit and limit > 1 and count > limit:
            raise ValueError(f"cue '{cue}' supports at most {limit} variants in bank.json, found {count}")
    def bake(filename, samples):
        to_wav(samples, os.path.join(OUT, filename))

    voices = {"shot": shot, "enemy_shot": enemy_shot, "hit": hit, "kill": kill}
    for variant, row in enumerate(zip_longest(*(files[cue] for cue in voices))):
        for synth, filename in zip(voices.values(), row):
            if filename is not None:
                bake(filename, synth(variant))
    for variant, filename in enumerate(files["damage"]):
        bake(filename, damage(variant))
    for cue, synth in {"boost": boost, "evolve": evolve, "boss": boss, "launch": launch, "ui": ui}.items():
        for filename in files[cue]:
            bake(filename, synth())
    print(sum(map(len, files.values())), "sfx")
