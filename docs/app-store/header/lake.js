// A wide night lake, painted with Emaki's own brush. The sky and the water are the app's "Still water" scene, let out past its page.
const { W, H, PIG: P, mix, clamp, ss, noise, fbm, rng, Painting } = Emaki, K = Compose.kit, X = Scenes.kit, lerp = K.lerp;
const LAND = K.along(K.YEAR, 332);
const Lake = {
  // o: horizon y, sun(x) height, moon {x,y,r,shade}, reach (how far the dark comes down), glow (rose band)
  begin(o) {
    const HOURS = Array.from({ length: 600 }, (_, j) => { const S = K.along(K.SKY, j / 20 - 28), day = ss(-12, -2, j / 20 - 28);
      return { S, top: lerp(S.top, LAND.high, 0.45 * day), low: K.clean(lerp(S.low, LAND.air, 0.5 * day + 0.1)) }; });
    Painting.prototype.sky = function () {
      const pc = this.m.paper, M = o.moon, s = o.s || 1;
      for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
        const i = y * W + x, k = i * 3; for (let c = 0; c < 3; c++) this.buf[k + c] = pc[c];
        const { S, top, low } = HOURS[clamp(Math.round((o.sun(x, y) + 28) * 20), 0, 599)];
        const n = fbm(x * 0.0024 / s, y * 0.0075 / s, 4) - 0.5, yy = (y - (o.y0 || 0)) / (o.hz - (o.y0 || 0)) + n * 0.24;
        let d = S.d * Math.pow(1 - ss(0, o.reach, yy), 1.35) * (0.86 + 0.28 * noise(x * 0.005 / s, y * 0.05 / s)), d2 = S.d2 * o.glow * Math.exp(-Math.pow((yy - o.band) / 0.17, 2));
        const r = Math.hypot(x - M.x, y - M.y), e = M.r + (noise(x * 0.05, y * 0.05) - 0.5) * 1.6, inside = 1 - ss(e - 1.4, e + 1.4, r), halo = Math.exp(-Math.max(0, r - M.r) / (M.r * (M.halo || 1.1))) * 0.5;
        d *= 1 - halo; d2 *= 1 - halo * 0.4;
        if (inside > 0) { const q = 300 / Math.max(300, M.r * 2.4); d = mix(d, 0.015 + ss(0.46, 0.72, fbm(x * 0.017 * q + 3, y * 0.017 * q + 9, 4)) * (M.shade ?? 0.085), inside); d2 *= 1 - inside; }
        this.ink(i, d, top); if (d2 > 0.002) this.ink(i, d2, low);
      }
    };
    const spec = { ...LAND, id: 11, hz: o.hz / H, paper: [0.95, 0.941, 0.913], moon: { x: o.moon.x / W, y: o.moon.y / H, r: o.moon.r / W }, damp: 1 };
    const p = new Painting(spec); return Object.assign(p, { spec, left: true, lean: 0 });
  },
  stars(p, n, moon, seed, keep = () => true) { const q = rng(seed); for (let i = 0; i < n; i++) { const x = q() * W, y = Math.pow(q(), 1.5) * p.spec.hz * H * 0.8, R = 0.5 + q() * q() * q() * 2.8, a = 0.35 + q() * 0.6; if (Math.hypot(x - moon.x, y - moon.y) < moon.r * 1.25 || !keep(x, y)) continue; K.dot(p, x, y, R, a, [0.99, 0.97, 0.9]); } },
  // Moonlight falls off toward the edges.
  night(p, moon, k) { for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { const n = ss(380, 1250, Math.hypot(x - moon.x, (y - moon.y) * 1.15) + (noise(x * 0.004, y * 0.006) - 0.5) * 160); if (n > 0) p.ink(y * W + x, k * n * (0.85 + 0.3 * fbm(x * 0.004, y * 0.012, 3)), P.indigo); } },
  // Everything painted so far, held in the water below y0.
  mirror(p, y0, depth, moon, clear = 0.75) {
    const b = p.buf, src = b.slice(0, (y0 + 1) * W * 3), pc = p.spec.paper;
    for (let y = y0; y < H; y++) for (let x = 0; x < W; x++) {
      const d = y - y0, q = clamp(d / depth), rp = (fbm(x * 0.01, y * 0.22, 2) - 0.5) * (2 + 60 * q) * mix(1.6, 0.55, clear);
      const sy = clamp((y0 - 1 - d * 0.985 + (noise(x * 0.015, y * 0.6) - 0.5) * (2 + 14 * q)) | 0, 0, y0 - 1), sx = clamp((x + rp) | 0, 0, W - 1), k = (sy * W + sx) * 3, i = (y * W + x) * 3, a = mix(0.88, 0.42, q);
      for (let c = 0; c < 3; c++) b[i + c] = mix(pc[c], src[k + c], a);
      p.ink(i / 3, 0.07 + 0.1 * q + ss(0.64, 0.8, fbm(x * 0.004, y * 0.2, 3)) * 0.15 * ss(0.02, 0.3, q), p.spec.water);
    }
    Lake.mist(p, y0, moon);
  },
  mist(p, y0, moon) {
    X.mist(p, y0 + 1, 9, 0.55, 2);
    // the mist on the waterline is lit by the moon as well, so it goes blue away from it
    for (let y = y0 - 26; y < y0 + 28; y++) for (let x = 0; x < W; x++) { const n = ss(420, 1100, Math.abs(x - moon.x)); if (n > 0) p.ink(y * W + x, 0.4 * n * Math.exp(-Math.pow((y - y0 - 1) / 9, 2)), P.indigo); }
  },
  // Land that stands in the dark water needs the water's color at its foot, not the paper's.
  afloat(p, f) { X.veiled(p, [0.74, 0.79, 0.85], f); },
  show(p) { const v = document.createElement('canvas'); v.width = W; v.height = H; v.getContext('2d').drawImage(p.render(), 0, 0); document.body.append(v); },
};
