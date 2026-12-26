# The sound of the Google Play film. Every sound is made here, so no one else can lay claim to it on YouTube, which would take the
# film off Google Play. It follows film.py's own clock: a step sounds when a foot lands, a bird when it leaves.
import sys, wave
sys.argv = ["film.py", *(sys.argv[1:] or ["play"])]   # play or tall
import numpy as np, film
SR, LONG = 48000, film.LONG; N = int(SR * LONG); T = np.arange(N) / SR; rng = np.random.default_rng(8)
dry, wet = np.zeros((N, 2)), np.zeros((N, 2)); ss = film.ss

def band(x, lo, hi, soft=0.35):
    """Keeps what lies between lo and hi, with edges as soft as a room's."""
    n = len(x) * 2; f = np.fft.rfftfreq(n, 1 / SR); f[0] = 1e-3; g = 1 / (1 + (lo / f) ** (2 / soft)) / (1 + (f / hi) ** (2 / soft))
    return np.fft.irfft(np.fft.rfft(x, n) * g, n)[:len(x)]
def noise(sec, lo, hi): y = band(rng.standard_normal(int(sec * SR)), lo, hi); return y / np.sqrt(np.mean(y ** 2))
def put(at, y, gain, pan=0.0, room=0.3):
    i = int(at * SR); y = y[:max(0, N - i)] * gain; a = (pan + 1) * np.pi / 4
    for c, k in enumerate((np.cos(a), np.sin(a))): dry[i:i + len(y), c] += y * k * (1 - room); wet[i:i + len(y), c] += y * k * room
def bell(freq, sec, partials, strike=0.004):
    t = np.arange(int(sec * SR)) / SR; y = np.zeros_like(t)
    for ratio, amp, decay, beat in partials:   # each partial is two that are not quite in tune, which is what makes a bell shimmer
        y += amp * np.exp(-t / decay) * (np.sin(2 * np.pi * freq * ratio * t) + 0.35 * np.sin(2 * np.pi * (freq * ratio + beat) * t + 1)) / 1.35
    return y * np.clip(t / strike, 0, 1) * np.clip((sec - t) / 0.05, 0, 1)
def pluck(freq, sec=3.2):
    t = np.arange(int(sec * SR)) / SR; y = sum(np.sin(2 * np.pi * freq * k * np.sqrt(1 + 0.0004 * k * k) * t + k) * np.sin(k * 0.45) / k ** 1.5 * np.exp(-t * (1.3 + 0.75 * k)) for k in range(1, 11))
    return y * np.clip(t / 0.003, 0, 1) * np.clip((sec - t) / 0.05, 0, 1)
side = lambda x: np.clip(x / film.W * 2 - 1, -1, 1) * 0.6
NOTE = dict(D3=146.83, A3=220.0, B3=246.94, D4=293.66, E4=329.63, Fs4=369.99, A4=440.0, B4=493.88, D5=587.33, E5=659.26, Fs5=739.99)

# ---- air, all the way through
gust = 0.6 + 0.4 * np.sin(2 * np.pi * T / 9.3 + 1) * np.sin(2 * np.pi * T / 5.1)
for c, seed in enumerate((0, 1)):
    air = noise(LONG, 140, 620) * gust * 0.008 * ss(0, 1.5, T) * (1 - 0.45 * ss(15, 18, T)); dry[:, c] += air

# ---- walking: gravel under each foot, and the staff with every other step
at = np.arange(0, film.WALK[1], 0.001); phase = np.array([film.walker(t)[1] or 0.0 for t in at]); land = [at[i] for i in range(1, len(at)) for m in (0.25, 0.75) if phase[i - 1] < m <= phase[i]]
for n, t in enumerate(land):
    pan = side(film.walker(t)[0]); size = 0.85 + 0.3 * rng.random(); heel = np.arange(int(0.16 * SR)) / SR
    put(t, np.sin(2 * np.pi * (62 + 40 * np.exp(-heel * 60)) * heel) * np.exp(-heel * 34) * np.clip(heel / 0.004, 0, 1), 0.06 * size, pan, 0.12)
    crunch = noise(0.24, 900, 4200); k = np.arange(len(crunch)) / SR; grit = band((rng.random(len(k)) > 0.992).astype(float), 200, 3000); grit = np.clip(grit / (np.abs(grit).max() + 1e-9), 0, 1)
    put(max(0, t - 0.015), crunch * (0.35 + 1.6 * grit) * np.clip(k / 0.02, 0, 1) * np.exp(-k * 19), 0.095 * size, pan, 0.18)
    if n % 2 == 0: put(t + 0.05, bell(430, 0.25, [(1, 1, 0.022, 3), (2.6, 0.5, 0.012, 5), (4.3, 0.2, 0.007, 9)], 0.001), 0.07, pan + 0.05, 0.3)

# ---- the land arrives a note at a time
for t, n, g, pan in [(0.8, "D4", 1, -0.35), (1.9, "A4", 0.8, -0.3), (3.0, "Fs4", 0.9, -0.2), (4.15, "B4", 0.75, 0.0), (5.3, "A4", 0.85, 0.2), (6.45, "E4", 0.9, 0.35), (7.6, "D4", 0.9, 0.1),
                     (9.6, "Fs4", 0.6, 0.1), (11.4, "A4", 0.6, 0.2), (13.2, "E4", 0.6, 0.0)]: put(t, pluck(NOTE[n]), 0.13 * g, pan, 0.45)

# ---- talking: each word leaves with a flutter of wings, and now and then a small call
for i, t in enumerate(film.born):
    k = np.arange(int(0.75 * SR)) / SR; rate = 13 + 5 * rng.random(); beat = np.clip(np.sin(2 * np.pi * rate * k * (1 - 0.15 * k)), 0, 1) ** 2
    put(t, noise(0.75, 500, 2300) * beat * np.clip(k / 0.03, 0, 1) * np.exp(-k * 4.5), 0.024, side(film.CX + 60 + 500 * rng.random()), 0.35)
    if i % 4 == 1:
        for j in range(2 + i % 3):
            c = np.arange(int(0.11 * SR)) / SR; f0 = 2500 + 500 * (i % 5) / 4; f = f0 + 420 * np.sin(np.pi * c / 0.11) - 1800 * c
            put(t + 0.45 + j * 0.16, np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * c / 0.11) ** 2, 0.017 * (1 - 0.2 * j), side(1100 + 900 * rng.random()), 0.65)

# ---- sitting: a bowl, a drop for each ring, and then the lake
put(film.RING, bell(NOTE["D4"], 9, [(1, 1, 3.4, 0.7), (2.71, 0.45, 1.9, 1.3), (5.1, 0.16, 0.8, 2.1), (8.2, 0.05, 0.35, 3)], 0.012), 0.085, -0.15, 0.5)
for lag, g in ((0, 1), (0.9, 0.5), (1.8, 0.28)):
    k = np.arange(int(0.22 * SR)) / SR; f = 620 + 900 * (1 - np.exp(-k * 26)); put(film.RING + lag, np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-k * 24) * np.clip(k / 0.002, 0, 1), 0.1 * g, -0.2, 0.55)
for c, turn in enumerate((0.0, 1.7)):
    lap = np.clip(np.sin(2 * np.pi * T / 3.7 + turn) * 0.6 + np.sin(2 * np.pi * T / 2.3 + 2 * turn) * 0.4, 0, 1) ** 1.5; dry[:, c] += noise(LONG, 260, 1500) * (0.25 + lap) * 0.013 * ss(film.RING + 0.3, film.RING + 3, T)
for t in (15.6, 19.5): k = np.arange(int(3.9 * SR)) / SR; put(t, noise(3.9, 90, 420) * np.sin(np.pi * k / 3.9) ** 2, 0.007, 0.3, 0.3)

# ---- the moon: a slow chord under it, crickets, and one temple bell when the words come
swell = ss(film.RISE[0] - 0.6, film.RISE[1], T) * (1 - 0.35 * ss(26, 30, T))
for n, g in (("D3", 1), ("A3", 0.7), ("D4", 0.45), ("Fs4", 0.3), ("A4", 0.16)):
    for c, off in enumerate((-0.35, 0.35)):
        for d in (0, 0.6): wet[:, c] += 0.014 * g * swell * np.sin(2 * np.pi * (NOTE[n] + off + d) * T + rng.random() * 6) * (0.85 + 0.15 * np.sin(2 * np.pi * T / (5 + 3 * g)))
for f, pan, per, turn in ((4150, -0.5, 0.86, 0.1), (4420, 0.55, 1.07, 0.5)):
    chirp = (((T + turn) % per) < 0.2) * np.clip(np.sin(2 * np.pi * 27 * T), 0, 1) * np.sin(2 * np.pi * f * T); chirp = band(chirp, 3000, 5600) * ss(21.5, 24, T); put(0, chirp, 0.0045, pan, 0.55)
put(film.WORDS[0][0] + 0.2, bell(NOTE["D3"], 5.8, [(0.5, 0.35, 4.2, 0.4), (1, 1, 3.6, 0.55), (1.19, 0.42, 2.5, 0.8), (1.5, 0.28, 2.0, 1.1), (2.0, 0.4, 1.7, 0.9), (2.74, 0.2, 1.0, 1.7), (3.8, 0.1, 0.55, 2.3), (5.3, 0.05, 0.3, 3)], 0.006), 0.16, 0, 0.45)
for t, n in ((25.6, "A4"), (26.5, "D5"), (27.5, "Fs4")): put(t, pluck(NOTE[n]), 0.075, 0.3, 0.55)

# ---- one room for all of it
k = np.arange(int(3.2 * SR)) / SR; size = 2 ** 21; room = np.zeros((N, 2))
for c in range(2):
    ir = sum(band(rng.standard_normal(len(k)), lo, hi) * np.exp(-k * 6.9 / long) for lo, hi, long in ((120, 700, 3.0), (700, 2500, 2.2), (2500, 7000, 1.1))) * np.clip(k / 0.02, 0, 1); ir /= np.sqrt(np.sum(ir ** 2))
    room[:, c] = np.fft.irfft(np.fft.rfft(wet[:, c], size) * np.fft.rfft(ir, size), size)[:N]
out = (dry + room) * (np.clip(T / 0.05, 0, 1) * (1 - ss(28.7, LONG, T)))[:, None]
out = np.stack([out[:, c] - band(out[:, c], 0.01, 28) for c in range(2)], 1); out = np.tanh(out / np.abs(out).max() * 1.15) * 0.7
with wave.open(f"out/{film.ART}-sound.wav", "wb") as w: w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes((out * 32767).astype("<i2").tobytes())
if __name__ == "__main__": print("steps land at", [round(float(t), 2) for t in land])
