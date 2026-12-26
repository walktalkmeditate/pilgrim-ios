# One walk, told in ink. Lays the parts from film.js over each other for every frame. Run by make.sh, which finds numpy and OpenCV.
#   film.py            the whole film
#   film.py 7.5 12     only these moments, as pictures
import subprocess, sys, os
from multiprocessing import Pool
import numpy as np, cv2
cv2.setNumThreads(1)
W, H, HZ, Y0, FPS, LONG = 2560, 1098, 742, 750, 30, 20.0
MX, MY, MR = 1280, 462, 345
PAPER = np.array([0.95, 0.941, 0.913], np.float32); INDIGO = np.array([1.35, 0.88, 0.5], np.float32); SUMI = np.array([1.0, 0.97, 0.9], np.float32); INK = np.array([34, 30, 24], np.float32)

# ---- when things happen, in seconds
OUT = 2.0                      # the finished painting starts to wash away
WALK = (4.7, 10.1)             # the walker comes in, and arrives
TALK = 7.7                     # the first word leaves as a bird
SIT = (10.4, 11.3); STAND = (15.4, 16.3)
RING = 11.3                    # the water is found
RISE = (12.9, 16.2)
WORDS = [(16.0, 2.0 + LONG), (5.4, 7.3), (7.8, 9.9), (10.7, 12.7)]   # last line, Walk, Talk, Sit still

ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
def load(name, w, h, c=1): a = np.fromfile(f"out/plates/{name}.f32", np.float32); return a.reshape(h, w, c) if c > 1 else a.reshape(h, w)
G = {}
def setup():
    for k in ("dark", "glow", "top"): G[k] = load(k, W, Y0, 3)
    for k in ("stars", "hills", "night", "shore"): G[k] = load(k, W, Y0, 6)
    R = 2 * (MR + 12); G["disc"], G["mare"] = load("disc", R, R), load("mare", R, R)
    G["mist"] = load("mist", W, H, 6); G["islet"] = load("islet", 600, 140, 6); G["road"] = load("road", 1800, 160, 6)
    for i in range(20): G["walk", i] = load(f"walk{i}", 300, 220, 6)
    for i in range(25): G["sit", i] = load(f"sit{i}", 300, 220, 6)
    for k in ("sway", "chop", "streak"): G[k] = [load(f"{k}-{s}", W, H - Y0) for s in "ab"]
    G["soak"] = load("soak", W, H) - 0.5; G["grain"] = load("grain", W, H)[..., None]; G["water"] = np.fromfile("out/plates/water.f32", np.float32)
    y, x = np.mgrid[0:H, 0:W].astype(np.float32); G["x"], G["y"] = x, y
    words = 255 - cv2.imread("out/words.png", cv2.IMREAD_GRAYSCALE); G["words"] = [words[i * 1646:(i + 1) * 1646].astype(np.float32) / 255 for i in range(4)]
    G["soak4"] = cv2.resize(G["soak"], (3840, 1647))[:1646]; G["x4"] = np.arange(3840, dtype=np.float32)[None, :] / 3840

def lay(bg, part, k, bloom=0.0):
    """Ink soaking in: k is how much of it has arrived. The wet edge runs a little darker."""
    T, C = part[..., :3], part[..., 3:]
    if np.isscalar(k):
        return bg if k <= 0 else bg * (1 - k) + (T * bg + C) * k
    k = k[..., None]; out = bg * (1 - k) + (T * bg + C) * k
    if bloom: out *= np.exp(-bloom * 4 * k * (1 - k) * np.clip(1 - T.mean(-1, keepdims=True), 0, 1) * INDIGO)
    return out
def stamp(bg, part, x, y, k):
    """A small part, moved to x, y between the pixels."""
    if k <= 0: return
    h, w = part.shape[:2]; xi, yi = int(np.floor(x)), int(np.floor(y)); fx, fy = x - xi, y - yi
    M = np.array([[1, 0, fx], [0, 1, fy]], np.float32); f = lambda a, v: cv2.warpAffine(a, M, (w, h), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=v)
    T, C = f(part[..., :3].copy(), (1, 1, 1)), f(part[..., 3:].copy(), (0, 0, 0)); x0, y0, x1, y1 = max(0, xi), max(0, yi), min(W, xi + w), min(H, yi + h)
    if x1 <= x0 or y1 <= y0: return
    s = np.s_[y0:y1, x0:x1]; q = np.s_[y0 - yi:y1 - yi, x0 - xi:x1 - xi]; bg[s] = bg[s] * (1 - k) + (T[q] * bg[s] + C[q]) * k

# ---- the walker
SPEED = 720 / (WALK[1] - WALK[0])
def ease_in(t, a):  return 0 if t <= 0 else (t * t / (2 * a) if t < a else t - a / 2)
def walker(t):
    """x, how far through a step (None standing), how far seated, how much of them there is"""
    if t < WALK[0]:
        d = SPEED * ease_in(t - OUT - 0.1, 0.5); return 1280 + d, (d / 92) % 1 if d > 0 else None, 0, 1 - ss(3.7, 4.5, t)
    left = SPEED * ease_in(WALK[1] - t, 0.5)
    return 1280 - left, (-left / 92) % 1 if left > 0 else None, ss(*SIT, t) * (1 - ss(*STAND, t)), ss(WALK[0], WALK[0] + 0.6, t)
ground = lambda x: 790 - 17 * max(0.0, 1 - ((x - 1280) / 250) ** 2)

# ---- words become birds
rng = np.random.default_rng(12); N = 30
born = TALK + np.sort(rng.random(N)) * 2.0; slot = np.linspace(-1, 1, 11); lead = np.sort(rng.permutation(N)[:11])
size = 12 + rng.random(N) * 7; beat = 1.5 + rng.random(N) * 0.8; phase = rng.random(N); away = np.stack([2100 + rng.random(N) * 700, 60 + rng.random(N) * 330], 1); bend = np.stack([1380 + rng.random(N) * 240, 600 + rng.random(N) * 70], 1)
def birds(t):
    if t < 5: t += LONG
    ink = np.zeros((Y0, W), np.float32); j = 0
    for i in range(N):
        a = t - born[i]; own = i in lead
        if own: s = slot[j]; j += 1
        if a <= 0: continue
        wx, _, _, _ = walker(min(born[i], WALK[1])); p0 = np.array([wx + 22, 668.0])
        if own: end = np.array([1800 + s * 165 + 7 * np.sin(i * 9.1), 372 + abs(s) * 26 + 9 * np.sin(i * 5.3)]); dur = 4.6
        else: end, dur = away[i], 5.4
        u = min(1.0, a / dur); u = 1 - (1 - u) ** 1.7; p = (1 - u) ** 2 * p0 + 2 * u * (1 - u) * bend[i] + u * u * end
        p = p + [11.0 * max(0, a - dur * 0.5), -1.2 * max(0, a - dur * 0.5) + 2.5 * np.sin(a * 1.3 + i)]
        k = min(1, a / 0.35) * (1 if own else 1 - ss(4.2, 6.0, a)) * (1 - ss(LONG + OUT + 0.4, LONG + OUT + 1.8, t))
        if k <= 0: continue
        S = size[i] * (0.45 + 0.55 * min(1, a / 1.2)); flap = np.sin((a * beat[i] + phase[i]) * 6.2832) * (0.9 if u < 0.98 else 0.45); up = 0.42 + 0.38 * flap
        pts = []
        for d in (-1, 1):
            q = np.linspace(0, 1, 7)[:, None]; A = p; B = p + [d * S * 0.45, -S * up]; C = p + [d * S, -S * (0.08 + 0.5 * flap * 0.6)]
            pts.append((1 - q) ** 2 * A + 2 * q * (1 - q) * B + q * q * C)
        x0, y0 = int(p[0]) - 24, int(p[1]) - 24
        big = np.zeros((192, 192), np.uint8)
        for c in pts: cv2.polylines(big, [np.round((c - [x0, y0]) * 4 * 16).astype(np.int32)], False, 255, max(1, int(round(S * 0.13 * 4))), cv2.LINE_AA, 4)
        m = cv2.resize(big, (48, 48), interpolation=cv2.INTER_AREA).astype(np.float32) / 255 * k
        X0, Y_0, X1, Y1 = max(0, x0), max(0, y0), min(W, x0 + 48), min(Y0, y0 + 48)
        if X1 > X0 and Y1 > Y_0: ink[Y_0:Y1, X0:X1] = np.maximum(ink[Y_0:Y1, X0:X1], m[Y_0 - y0:Y1 - y0, X0 - x0:X1 - x0])
    return ink

def frame(t):
    x, y, soak = G["x"], G["y"], G["soak"]; first = t < WALK[0]; up = np.s_[:Y0]
    gone = lambda late=0.0: (1 - ss(0, 1.0, t - (OUT + 0.1 + late + 1.2 * x / W + 0.9 * soak))) * (1 - ss(4.1, 4.6, t))
    come = lambda a, long: ss(0, long, t - a)
    if first: hills = shore = glow = stars = gone(); dark = gone(0.1); wet = islet = hills; rise = 1.0
    else:
        high = np.clip((HZ - y) / 520, 0, 1)
        hills = come(5.3 + 3.6 * x / W + 1.5 * high + 1.6 * soak, 1.1); shore = come(7.0 + 2.2 * x / W + 1.3 * high + 1.6 * soak, 1.1)
        glow = come(6.2 + 2.0 * x / W + 2 * soak, 2.2); dark = come(12.0 + 1.9 * np.abs(y / HZ) + 2.2 * soak, 2.0); stars = come(14.2 + 3 * soak, 1.4)
        far = np.hypot(x - 1280, (y - 790) * 2.6); wet = come(RING + far / 760 + 0.9 * soak, 0.7); islet = come(9.2 + 1.2 * soak, 1.0); u = np.clip((t - RISE[0]) / (RISE[1] - RISE[0]), 0, 1); rise = 1 - (1 - u) ** 2.4
    cy = MY + (1 - rise) * (Y0 + MR + 14 - MY)
    # the sky, and the moon in it
    r = np.hypot(x[up] - MX, y[up] - cy); halo = np.exp(-np.maximum(0, r - MR) / (MR * 0.75)) * 0.5 * min(1, rise * 1.4); inside = np.zeros((Y0, W), np.float32); mare = np.zeros((Y0, W), np.float32)
    R = MR + 12; oy = cy - R; M = np.array([[1, 0, MX - R], [0, 1, oy]], np.float32)
    if oy < Y0: inside = cv2.warpAffine(G["disc"], M, (W, Y0), flags=cv2.INTER_LINEAR); mare = cv2.warpAffine(G["mare"], M, (W, Y0), flags=cv2.INTER_LINEAR)
    d = (1 - halo) * (1 - inside) * dark[up]; g = (1 - 0.4 * halo) * (1 - inside) * glow[up] * (0.55 + 0.45 * dark[up])
    U = PAPER * np.exp(-(G["dark"] * d[..., None] + G["glow"] * g[..., None] + G["top"] * (mare * inside * rise * dark[up])[..., None]))
    tw = 0.82 + 0.18 * np.sin(6.2832 * (3 * t / LONG + 40 * soak[up])); U = lay(U, G["stars"], stars[up] * (1 - inside) * tw)
    U = lay(U, G["hills"], hills[up], 0.5); n = dark[up][..., None]; U *= 1 - n * (1 - G["night"][..., :3]); U = lay(U, G["shore"], shore[up], 0.3)
    b = birds(t); U *= np.exp(-1.35 * b[..., None] * SUMI)
    # the water holds what is above it, more clearly the longer they sit
    turn = lambda k, n, mid=0.0: (lambda A, B: mid + (A - mid) * np.cos(6.2832 * n * t / LONG) + (B - mid) * np.sin(6.2832 * n * t / LONG))(*G[k])
    calm = 1.0 if first else 1 + 2.6 * (1 - ss(RING + 0.6, RING + 3.4, t)); D = y[Y0:] - Y0; q = D / (H - Y0); wx = x[Y0:]
    sx = wx + turn("sway", 4) * (2 + 60 * q) * 0.8125 * calm; sy = Y0 - 1 - D * 0.985 + turn("chop", 5) * (2 + 14 * q) * calm
    if RING - 0.1 < t < RING + 5:
        far = np.hypot(wx - 1280, (y[Y0:] - 790) * 2.6)
        for lag, amp in ((0, 1.0), (0.9, 0.6), (1.8, 0.35)):
            f = far - 620 * (t - RING - lag)
            if t > RING + lag: w = np.exp(-(f / 60) ** 2) * amp * (1 - ss(2.6, 4.6, t - RING - lag)); sy += 26 * w * np.sin(f / 15); sx += 12 * w * np.cos(f / 15)
    held = cv2.remap(U, sx.astype(np.float32), np.clip(sy, 0, Y0 - 1).astype(np.float32), cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE); a = (0.88 - 0.46 * q)[..., None]
    streak = ss(0.64, 0.8, turn("streak", 2, 0.5)) * 0.15 * ss(0.02, 0.3, q); ink = 0.07 + 0.1 * q + streak
    if RING - 0.1 < t < RING + 5:
        for lag, amp in ((0, 1.0), (0.9, 0.6), (1.8, 0.35)):
            if t > RING + lag: f = far - 620 * (t - RING - lag); ink = ink + 0.3 * amp * np.exp(-(f / 7) ** 2) * (1 - ss(1.6, 3.6, t - RING - lag))
    L = (PAPER * (1 - a) + held * a) * np.exp(-ink[..., None] * G["water"]); k = wet[Y0:][..., None]; L = PAPER * (1 - k) + L * k
    F = np.concatenate([U, L]).astype(np.float32); F[700:812] = lay(F[700:812], G["mist"][700:812], np.minimum(hills, wet)[700:812])
    # the walker's own line, until there is land to stand on
    wx0, step, sit, here = walker(t); rx = x[700:860, 400:2200]
    road = (ss(0, 30, wx0 - rx) * ss(-20, 60, rx - 1275) * ss(2.4, 3.2, t) * (1 - ss(3.7, 4.5, t))) if first else ss(0, 30, wx0 - rx) * ss(560, 700, rx) * (1 - ss(11.2, 12.4, t))
    if np.max(road) > 0: F[700:860, 400:2200] = lay(F[700:860, 400:2200], G["road"], road)
    F[720:860, 980:1580] = lay(F[720:860, 980:1580], G["islet"], islet[720:860, 980:1580])
    if step is None: i = int(round(sit * 24)); part = G["sit", i]; bob = 0
    else: part = G["walk", int(step * 20) % 20]; bob = -2.6 * abs(np.sin(step * 6.2832))
    stamp(F, part, wx0 - 150, ground(wx0) - 173 + bob, float(here))
    F = np.clip(F + G["grain"] * (0.45 + 0.75 * F), 0, 1) * 255
    F = cv2.resize(F, (3840, 1647), interpolation=cv2.INTER_CUBIC)[:1646]
    for word, (a0, a1) in zip(G["words"], WORDS):
        tt = t + LONG if a1 > LONG and t < a0 - 8 else t
        if a0 - 0.1 < tt < a1 + 1.2:
            k = ss(0, 0.7, tt - (a0 + 1.0 * (G["x4"] - 0.36) * 2 + 1.0 * G["soak4"])) * (1 - ss(0, 0.6, tt - (a1 + 0.8 * G["soak4"]))); m = (word * k)[..., None]; F = F * (1 - m) + INK * m
    return np.clip(F + 0.5, 0, 255).astype(np.uint8)

def job(i): return frame(i / FPS).tobytes()
if __name__ == "__main__":
    if len(sys.argv) > 1:
        from functools import partial
        with Pool(10, setup) as pool:
            for s, f in zip(sys.argv[1:], pool.map(frame, map(float, sys.argv[1:]))): cv2.imwrite(f"out/at-{float(s):05.2f}.png", f[..., ::-1])
        sys.exit()
    enc = subprocess.Popen(["ffmpeg", "-y", "-v", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "3840x1646", "-r", str(FPS), "-i", "-", "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo", "-shortest",
        "-vf", "scale=out_color_matrix=bt709:out_range=tv", "-c:v", "libx264", "-preset", "medium", "-profile:v", "high", "-level", "5.1", "-crf", "15", "-pix_fmt", "yuv420p", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-c:a", "aac", "-movflags", "+faststart", "out/Pilgrim-header-3840x1646.mp4"], stdin=subprocess.PIPE)
    with Pool(12, setup) as pool:
        for b in pool.imap(job, range(int(LONG * FPS)), chunksize=1): enc.stdin.write(b)
    enc.stdin.close(); sys.exit(enc.wait())
