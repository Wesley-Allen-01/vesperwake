"""Tiny numpy DSP kit for the VESPERWAKE sound bake (no external assets)."""
import numpy as np, subprocess, wave, os
SR = 44100
PI2 = 2 * np.pi
rng = np.random.default_rng(1977)

def mtof(m): return 440.0 * 2 ** ((np.asarray(m, float) - 69) / 12)
def tt(n): return np.arange(n) / SR
def noise(n): return rng.standard_normal(n)

def _bc(f, n): return np.broadcast_to(np.asarray(f, float), (n,))

def saw(f, n, ph0=0.0):
    dt = _bc(f, n) / SR
    p = (ph0 + np.cumsum(dt)) % 1.0
    s = 2 * p - 1
    m = p < dt; x = p[m] / dt[m]; s[m] -= (2 * x - x * x - 1)
    m = p > 1 - dt; x = (p[m] - 1) / dt[m]; s[m] -= (x * x + 2 * x + 1)
    return s

def sine(f, n, ph0=0.0): return np.sin(PI2 * (ph0 + np.cumsum(_bc(f, n)) / SR))
def pulse(f, n, w=0.3): return (saw(f, n) - saw(f, n, w)) * 0.7

# ---- FFT filters (zero phase, circular => loop safe) ----
def _filt(x, H):
    n = len(x); f = np.fft.rfftfreq(n, 1 / SR)
    return np.fft.irfft(np.fft.rfft(x) * H(np.maximum(f, 1e-3)), n)
def lp(x, fc, o=2): return _filt(x, lambda f: 1 / np.sqrt(1 + (f / fc) ** (2 * o)))
def hp(x, fc, o=2): return _filt(x, lambda f: np.sqrt((f / fc) ** (2 * o) / (1 + (f / fc) ** (2 * o))))
def band(x, lo, hi): return hp(lp(x, hi, 2), lo, 2)
def formant(x, fc, bw): return _filt(x, lambda f: np.exp(-0.5 * ((f - fc) / bw) ** 2))
def resonant(x, fc, q): return _filt(x, lambda f: 1 / (1 + (q * (f / fc - fc / f)) ** 2))
def swell_lp(x, lo, hi, tau):
    e = 1 - np.exp(-tt(len(x)) / tau)
    return lp(x, lo) * (1 - e) + lp(x, hi) * e
def lp_sweep(x, fc_curve, nb):
    fc_curve = np.asarray(fc_curve)
    if not isinstance(nb, (int, np.integer)) or nb < 2:
        raise ValueError("a low-pass sweep needs at least two bands")
    if len(x) == 0 or fc_curve.shape != (len(x),):
        raise ValueError("a low-pass sweep needs one cutoff per sample")
    if not np.all(np.isfinite(fc_curve)) or np.any(fc_curve <= 0):
        raise ValueError("low-pass sweep cutoffs must be positive and finite")
    lo = max(fc_curve.min(), 40)
    hi = min(fc_curve.max(), 18000)
    if lo >= hi * 0.999:
        raise ValueError("a low-pass sweep needs varying cutoffs in its supported range; use lp for a static filter")
    cuts = np.geomspace(lo, hi, nb)
    ys = np.stack([lp(x, c) for c in cuts])
    pos = (np.log(np.clip(fc_curve, cuts[0], cuts[-1])) - np.log(cuts[0])) / (np.log(cuts[-1]) - np.log(cuts[0])) * (nb - 1)
    i = np.minimum(pos.astype(int), nb - 2); w = pos - i
    k = np.arange(len(x))
    return ys[i, k] * (1 - w) + ys[i + 1, k] * w

def smooth(x): x = np.clip(x, 0, 1); return x * x * (3 - 2 * x)
def env_ad(n, a, tau): t = tt(n); return smooth(t / max(a, 1e-4)) * np.exp(-t / tau)
def env_asr(n, a, r):
    t = tt(n); d = n / SR
    return smooth(t / a) * smooth((d - t) / r)

def conv(x, ir):
    n = len(x) + len(ir)
    return np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)[: len(x) + len(ir) - 1]

def make_ir(dur, seed, damp=1800, pre=0.012):
    r = np.random.default_rng(seed); n = int(dur * SR); t = tt(n)
    out = np.zeros((n, 2))
    for c in range(2):
        x = r.standard_normal(n) * np.exp(-6.9 * t / dur)
        w = np.exp(-3.0 * t / dur)
        x = x * w + lp(x, damp, 1) * (1 - w)
        x *= smooth(t / 0.02)
        out[:, c] = x
    out = np.roll(out, int(pre * SR), axis=0)
    return out / np.sqrt((out ** 2).sum() / 2)

def reverb(buf, irr, wet):
    N = buf.shape[0]; out = buf.copy()
    for c in range(2):
        out[:, c] += wet * np.fft.irfft(np.fft.rfft(buf[:, c]) * np.fft.rfft(irr[:, c], N), N)
    return out

def pingpong(buf, time, fb, mix, taps=7):
    out = buf.copy(); cur = buf
    for _ in range(taps):
        cur = np.roll(cur, int(time * SR), axis=0)[:, ::-1] * fb
        out += cur * mix
    return out

def put(buf, x, start, pan=0.0, gain=1.0):
    N = buf.shape[0]; x = x[:N]; n = len(x)
    idx = (int(start) + np.arange(n)) % N
    a = (pan + 1) * np.pi / 4
    buf[idx, 0] += x * np.cos(a) * gain
    buf[idx, 1] += x * np.sin(a) * gain

def putst(buf, x, start, gain=1.0):
    N = buf.shape[0]; x = x[:N]
    idx = (int(start) + np.arange(len(x))) % N
    buf[idx] += x * gain

def widen(buf, k=1.3):
    m = (buf[:, 0] + buf[:, 1]) / 2; s = (buf[:, 0] - buf[:, 1]) / 2 * k
    return np.stack([m + s, m - s], 1)

def finalize_stem(buf, rms_db=-20.0, hpf=28):
    buf = buf.copy()
    for c in range(buf.shape[1]): buf[:, c] = hp(buf[:, c], hpf, 2)
    r = np.sqrt((buf ** 2).mean()) + 1e-9
    buf *= 10 ** (rms_db / 20) / r
    return np.tanh(buf * 0.9) / 0.9

def to_ogg(buf, path, q=5):
    mono = buf.ndim == 1
    d = (np.clip(buf, -1, 1) * 32767).astype('<i2').tobytes()
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-f', 's16le', '-ar', str(SR), '-ac', '1' if mono else '2',
                    '-i', '-', '-c:a', 'libvorbis', '-q:a', str(q), path], input=d, check=True)

def to_wav(x, path):
    d = (np.clip(x, -1, 1) * 32767).astype('<i2')
    with wave.open(path, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(d.tobytes())
