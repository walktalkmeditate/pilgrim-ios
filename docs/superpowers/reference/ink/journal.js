// Journal: the land already walked, one moon under another. #theme=light|dark|star
const { W, H, PIG: P, mix, clamp, ss, noise, fbm, rng, Painting } = Emaki, K = Compose.kit, X = Scenes.kit, lerp = K.lerp;
const WORLD = location.hash.includes('world');
const theme = new URLSearchParams(location.hash.slice(1)).get('theme') || 'light', dark = theme !== 'light', B = 1900, paper = [0.955, 0.943, 0.912];
const MOONS = [{ day: 358, sun: 0, mx: 735, snow: 0.75 }, { day: 326, sun: -14, mx: 178, snow: 0, pass: 742 }, { day: 297, sun: 9, mx: 822, snow: 0, pass: 262 }].map((m, i) => {
  if (dark) m.sun = [-15, -20, -12][i];
  const L = K.along(K.YEAR, m.day), S = K.along(K.SKY, m.sun), d = ss(-12, -2, m.sun);
  return { ...m, y: i * B, L, S, hi: lerp(S.top, L.high, 0.45 * d), low: K.clean(lerp(S.low, L.air, 0.5 * d + 0.1)), my: i * B + (i ? 250 : 420), r: 88 };
});
// The trail never stops: beside each moon it goes over a shoulder of the mountain.
const tx = (y) => { let x = 500 + 92 * Math.sin(y / 170 + 0.7) + 60 * Math.sin(y / 97 + 2) + 22 * Math.sin(y / 41); for (const m of MOONS) if (m.pass) x = mix(x, m.pass + 34 * Math.sin(y / 74), Math.exp(-Math.pow((y - m.y - 240) / 250, 4))); return x; };
Painting.prototype.sky = function () {
  for (let y = 0; y < H; y++) { const m = MOONS[Math.min(2, (y / B) | 0)], t = y - m.y, reach = m.y ? 520 : 700;
    for (let x = 0; x < W; x++) {
      const i = y * W + x, k = i * 3; for (let c = 0; c < 3; c++) this.buf[k + c] = paper[c];
      if (t > reach * 1.3 || (WORLD && !m.y)) continue;
      const n = fbm(x * 0.0024, y * 0.0065, 4) - 0.5, yy = t / reach + n * 0.24, up = m.y ? ss(0.0, 0.32, yy) : 1;
      let d = m.S.d * up * Math.pow(1 - ss(m.y ? 0.25 : 0, 1.02, yy), 1.25) * (0.86 + 0.28 * noise(x * 0.005, y * 0.045)), d2 = m.S.d2 * 0.5 * Math.exp(-Math.pow((yy - 0.8) / 0.17, 2));
      const r = Math.hypot(x - m.mx, y - m.my), halo = Math.exp(-Math.max(0, r - m.r) / (m.r * 1.1)) * 0.5, e = m.r + (noise(x * 0.05, y * 0.05) - 0.5) * 1.6, on = 1 - ss(e - 1.4, e + 1.4, r);
      if (m.pass) { const out = m.pass > 500 ? m.pass - x : x - m.pass, side = ss(-20, 210, out + (fbm(x * 0.0045, y * 0.006, 4) - 0.5) * 330 - 90 * Math.cos(t / 95)) * ss(0, 170, t - 30 + (fbm(x * 0.005 + 9, y * 0.004, 3) - 0.5) * 190); d *= side; d2 *= side; } d *= 1 - halo; d2 *= 1 - halo * 0.4; if (on > 0) { d = mix(d, 0.015 + ss(0.46, 0.72, fbm(x * 0.02 + 3, y * 0.02 + 9, 4)) * 0.085, on); d2 *= 1 - on; }
      this.ink(i, d, m.hi); if (d2 > 0.002) this.ink(i, d2, m.low);
    } }
};
const spec = { ...MOONS[0].L, id: 11, hz: 0.1, paper, moon: { x: 0, y: 0, r: 0.01 }, damp: 1 };
const p = new Painting(spec); Object.assign(p, { spec, left: true, lean: 0 });
const r = rng(4), use = (m) => Object.assign(p.spec, m.L);
const hill = (cx, w, h, base, seed, tone, o = {}) => p.ridge({ cx, w, h, base, seed, tone, pig: p.spec.pig, pig2: p.spec.pig2, sharp: 1.3, mist: 1, ...o });
const rock = (cx, w, y, seed) => hill(cx, w, 34, y, seed, 0.95, { sharp: 0.1, rough: 1.8, mist: 0.6 });
MOONS.forEach((m, j) => { use(m); const o = { snow: m.snow, mist: 1.15 }, b = m.y + (j ? 520 : 760), f = j === 1 ? -1 : 1, x = (v) => 500 + f * (v - 500);
  if (m.sun < -8 && !(WORLD && !j)) { const q = rng(5 + j); for (let i = 0; i < 170; i++) { const X_ = q() * W, y = m.y + 40 + Math.pow(q(), 1.3) * 420, R = 0.5 + q() * q() * q() * 2.6; if (Math.hypot(X_ - m.mx, y - m.my) > m.r * 1.4) K.dot(p, X_, y, R, 0.35 + q() * 0.6, [0.99, 0.97, 0.9]); } }
  if (m.pass) [[210, 380, 170, 60, 1.5], [60, 300, 90, 165, 0.5], [250, 430, 200, 300, 1.2], [20, 330, 100, 395, 0.6]].forEach(([dx, w, h, y, sharp], i) => hill(m.pass + (m.pass > 500 ? 1 : -1) * dx, w, h, m.y + y, 71 + i * 9.3 + j * 13, 0.38 + i * 0.05, { sharp, mist: 1.1 }));
  if (WORLD && !j) return;
  hill(x(140), 350, [270, 210, 250][j], b, 8.7 + j * 9.1, 0.4, o); hill(x(850), 360, [330, 300, 230][j], b + 6, 2.1 + j * 12.7, 0.44, { ...o, sharp: 1.7 }); hill(x(500), 300, 120, b + 14, 5.4 + j * 7, 0.42, o);
  hill(x(30), 300, 150, b + 80, 21.3 + j * 5, 0.66, o); hill(x(980), 300, 170, b + 90, 33.7 + j * 3, 0.66, o);
});
// low hills all the way down, larger toward the edges
const ROLL = [[60, 380, 120, 1180, .5], [960, 400, 150, 1330, .55], [430, 420, 60, 1420, .34], [20, 360, 130, 1560, .55], [900, 420, 110, 1690, .5], [180, 420, 90, 1850, .45], [760, 420, 70, 1900, .4]];
MOONS.forEach((m, j) => { use(m); ROLL.forEach(([x, w, h, y, t], i) => { const yy = m.y + y - (j ? 190 : 0); if (yy > H + 60) return; hill(j === 1 ? W - x : x, w, h * (0.85 + 0.4 * r()), yy, i * 7.7 + j * 31 + 3, t, { sharp: 0.45, mist: 1.05, snow: m.snow * 0.5 }); }); });
for (let y = 600; y < H; y++) for (let x = 0; x < W; x++) { const m = MOONS[Math.min(2, (y / B) | 0)], t = y - m.y; if (t > 520) p.ink(y * W + x, 0.07 * ss(520, 900, t) * ss(0.4, 0.75, fbm(x * 0.0035, y * 0.009, 3)), m.L.pig2); }
for (const m of MOONS.slice(1)) for (let y = m.y - 260; y < m.y + 130; y++) for (let x = 0; x < W; x++) p.lift(y * W + x, 0.97 * Math.exp(-Math.pow((y - m.y + 40 + (fbm(x * 0.003, y * 0.008, 4) - 0.5) * 190) / 85, 2)), paper);
// one trail through every moon
const covered = (y) => { let c = 1; MOONS.forEach((m, j) => { const b = m.y + (j ? 520 : 760); if (!j) c *= ss(b + 40, b + 90, y); }); return c; };
let run = []; const runs = []; for (let y = WORLD ? 640 : 760; y < H + 30; y += 9) { const c = covered(y); if (c > 0.06) run.push([tx(y), y, 8.5 * c * (0.7 + 0.7 * noise(y * 0.012, 4))]); else if (run.length) { runs.push(run); run = []; } } runs.push(run);
use(MOONS[2]); for (const q of runs) X.flow(p, q, { pig: lerp(P.ochre, P.slate, 0.4), tone: 0.85, flat: 1 });

// a walk is its own route, in one stroke of the brush
const ROUTES = window.ROUTES = {
  loop: (t) => [Math.cos(t * 6.1 + 0.5) * (1 + 0.16 * Math.sin(t * 19)), Math.sin(t * 6.1 + 0.5) * (0.72 + 0.12 * Math.cos(t * 13))],
  bean: (t) => [Math.cos(t * 6.2 + 2) * (1 + 0.1 * Math.sin(t * 25)), Math.sin(t * 6.2 + 2) * 0.8 + 0.4 * Math.cos(t * 12.4)],
  river: (t) => [mix(-1.1, 1.1, t), 0.36 * Math.sin(t * 7) + 0.2 * Math.sin(t * 15 + 1)],
  climb: (t) => [mix(-0.9, 0.8, t) + 0.18 * Math.sin(t * 24), mix(0.8, -0.8, t) + 0.12 * Math.cos(t * 17)],
  city: (t) => { const q = [[-1, 0.6], [-1, -0.1], [-0.4, -0.15], [-0.35, -0.75], [0.5, -0.7], [0.52, -0.1], [1, -0.05], [0.96, 0.6], [0.1, 0.65], [-0.6, 0.62]], k = t * (q.length - 1), i = Math.min(q.length - 2, k | 0), u = k - i; return [mix(q[i][0], q[i + 1][0], u), mix(q[i][1], q[i + 1][1], u)]; },
  eight: (t) => [Math.sin(t * 6.2) * 1.05, Math.sin(t * 12.4) * 0.52 + 0.12 * Math.sin(t * 5)],
};
function water(kind, cx, cy, s, seed) {
  const N = 260, pts = [], open = kind === 'river' || kind === 'climb' || kind === 'eight', under = dark ? [0.52, 0.6, 0.7] : paper;
  for (let i = 0; i <= N; i++) { const [a, b] = ROUTES[kind](i / N), wob = (k) => (fbm(i * 0.055 + seed, k, 3) - 0.5) * 0.42 * (open ? 1 : Math.sin((i / N) * Math.PI)); pts.push([cx + (a + wob(3)) * s, cy + (b + wob(9)) * s * 0.8]); }
  if (open) X.veiled(p, under, () => X.flow(p, pts.map(([x, y], i) => [x, y, s * 0.062 * (0.5 + 1.1 * noise(i * 0.045 + seed, 1))]), { flat: 1.25, tone: dark ? 0.7 : 1.25 }));
  else { const ys = pts.map((q) => q[1]), xs = pts.map((q) => q[0]), w = Math.max(...xs) - Math.min(...xs), h = Math.max(...ys) - Math.min(...ys); X.lake(p, { route: pts }, cx, cy, w, { tilt: h / w, deep: 0.5, tone: dark ? 0.7 : 1.1, s: 0.62, under }); }
}
const WALKS = window.WALKS || [];
const mark = { // what the walk left behind, across the trail from it
  red: (x, y) => { rock(x, 150, y + 6, y); p.blossom(x, y, 205, rng(12), 0.88, Dress.RED); },
  bloom: (x, y) => { rock(x, 150, y + 6, y); p.blossom(x, y, 205, rng(31), 0.8, Dress.PINK); },
  pines: (x, y) => { rock(x, 170, y + 6, y); [-70, -24, 26, 72].forEach((d, i) => p.pine(p.g, x + d, y + (i % 2) * 6, [115, 178, 150, 105][i], r, (r() - 0.5) * 0.3)); p.press(p.spec.pig, 1.3, [x - 220, y - 340, x + 220, y + 24], 0.35); },
  lake: (x, y) => { const s = []; for (let i = 0; i < 200; i++) { const a = (i / 200) * 6.283, k = 1 + 0.12 * Math.sin(a * 3 + 1) + 0.07 * Math.sin(a * 5); s.push([Math.cos(a) * k, Math.sin(a) * k]); } X.lake(p, { route: s }, x, y - 30, 430, { tilt: 0.24, deep: 0.5, tone: 1, s: 0.8 }); },
  gate: (x, y) => { rock(x, 150, y + 8, y); X.gateIn(p, x, y, 180, 0.9); },
  birds: (x, y) => K.murmur(p, 40, x / W, y - 90, { t: 0.35 }, rng(7)),
  lantern: (x, y) => { rock(x, 130, y + 6, y); K.lantern(p, x, y - 40, 24); },
  heron: (x, y) => { rock(x, 140, y + 6, y); Marks.animal(p, 'heron', x, y, 130, -1); },
  deer: (x, y) => { rock(x, 150, y + 6, y); Marks.animal(p, 'deer', x, y, 125, 1); },
};
WALKS.forEach((w) => { const m = MOONS[(w.y / B) | 0]; use(m); const side = w.side, gx = side < 0 ? 235 : 765, mx = w.mx ?? (side < 0 ? 880 : 120); if (w.mark && w.mark !== 'birds') mark[w.mark](mx, w.y + (w.my || 168)); w.gx = gx; });
if (dark) { // the same scroll by moonlight
  const c = theme === 'star' ? [1.55, 1.5, 0.95] : [1.12, 1.08, 1.04]; for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { let g = 0; for (const m of MOONS) { if (WORLD && !m.y) continue; const d = Math.hypot(x - m.mx, y - m.my); if (d < 700) g = Math.max(g, d < m.r ? 0.9 : 0.4 * Math.exp(-(d - m.r) / 150)); } const t = y - MOONS[Math.min(2, (y / B) | 0)].y; const m = MOONS[Math.min(2, (y / B) | 0)], open = m.pass ? ss(120, 380, m.pass > 500 ? m.pass - x : x - m.pass) : 1, sky = open * (y < B ? (WORLD ? 0 : 1 - ss(200, 700, t)) : ss(20, 240, t) * (1 - ss(300, 700, t))); p.ink(y * W + x, (0.7 + 0.2 * fbm(x * 0.004, y * 0.012, 3)) * (1 - g) * (1 - 0.5 * sky), c); p.ink(y * W + x, 0.62 * (1 - g) * (1 - sky), P.indigo); }
  if (theme === 'star') { const q = rng(15); for (let i = 0; i < 900; i++) K.dot(p, q() * W, q() * H, 0.5 + q() * q() * q() * 2.6, 0.2 + q() * 0.5, [0.93, 0.9, 1]); }
}
WALKS.forEach((w, i) => { if (location.hash.includes('skip') && !i) return; water(w.route, w.gx, w.y, w.s || 122, i * 3.7 + 1); if (dark) K.dot(p, tx(w.y), w.y, 7, 0.95, [0.95, 0.9, 0.8]); else { p.g.globalAlpha = 1; p.g.beginPath(); p.g.arc(tx(w.y), w.y, 7, 0, 7); p.g.fill(); p.press(P.sumi, 1.6, [tx(w.y) - 14, w.y - 14, tx(w.y) + 14, w.y + 14], 0.3); } });

const v = document.createElement('canvas'); v.width = W; v.height = H; v.getContext('2d').drawImage(p.render(), 0, 0); document.body.append(v);
