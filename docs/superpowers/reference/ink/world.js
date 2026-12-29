// Path: today's place. #mode=wander&sun=5&day=362&theme=light
const { W, H, PIG: P, mix, clamp, ss, noise, fbm, rng, Painting } = Emaki, K = Compose.kit, X = Scenes.kit, lerp = K.lerp;
const O = Object.fromEntries(new URLSearchParams(location.hash.slice(1))), mode = O.mode || 'wander', sun = +(O.sun ?? 5), day = +(O.day || 362), theme = O.theme || 'light', lit = +(O.lit ?? 0.8);
const LAND = K.along(K.YEAR, day), S = K.along(K.SKY, sun), dusk = ss(-12, -2, sun), hz = 1130, winter = day > 330 || day < 60;
const hi = lerp(S.top, LAND.high, 0.45 * dusk), low = K.clean(lerp(S.low, LAND.air, 0.5 * dusk + 0.1));
const M = { x: 742, y: 392, r: 92 };
Painting.prototype.sky = function () {
  const pc = this.m.paper;
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const i = y * W + x, k = i * 3; for (let c = 0; c < 3; c++) this.buf[k + c] = pc[c];
    const n = fbm(x * 0.0024, y * 0.0065, 4) - 0.5, yy = y / hz + n * 0.22;
    let d = S.d * Math.pow(1 - ss(0, 1.02, yy), 1.25) * (0.86 + 0.28 * noise(x * 0.005, y * 0.045)), d2 = S.d2 * 0.5 * Math.exp(-Math.pow((yy - 0.8) / 0.16, 2));
    const dx = x - M.x, dy = y - M.y, r = Math.hypot(dx, dy), halo = Math.exp(-Math.max(0, r - M.r) / (M.r * 1.1)) * 0.5 * lit;
    d *= 1 - halo; d2 *= 1 - halo * 0.4;
    // the lit part, with a soft terminator; waning, so the light is on the left
    const half = Math.sqrt(Math.max(0, M.r * M.r - dy * dy)), term = half * (2 * lit - 1) + (noise(x * 0.05, y * 0.05) - 0.5) * 3, e = M.r + (noise(x * 0.05, y * 0.05) - 0.5) * 1.6;
    const on = (1 - ss(e - 1.4, e + 1.4, r)) * (1 - ss(term - 5, term + 5, dx));
    if (on > 0) { d = mix(d, 0.015 + ss(0.46, 0.72, fbm(x * 0.02 + 3, y * 0.02 + 9, 4)) * 0.085, on); d2 *= 1 - on; }
    this.ink(i, d, hi); if (d2 > 0.002) this.ink(i, d2, low);
  }
};
const spec = { ...LAND, id: 11, hz: hz / H, paper: [0.955, 0.943, 0.912], moon: { x: 0, y: 0, r: 0.01 }, damp: 1 };
const p = new Painting(spec); Object.assign(p, { spec, left: true, lean: 0 });
const { pig, pig2 } = spec, r = rng(4), snow = winter ? 0.75 : 0;
const hill = (cx, w, h, base, seed, tone, o = {}) => p.ridge({ cx, w, h, base, seed, tone, pig, pig2, sharp: 1.3, mist: 1, ...o });
const night = 1 - ss(-9, -3, sun);
if (night) { const q = rng(5); for (let i = 0; i < 260 * night; i++) { const x = q() * W, y = Math.pow(q(), 1.4) * 900, R = 0.5 + q() * q() * q() * 2.6; if (Math.hypot(x - M.x, y - M.y) > M.r * 1.4) K.dot(p, x, y, R, 0.35 + q() * 0.6, [0.99, 0.97, 0.9]); } }
hill(120, 330, 250, hz + 10, 8.7, 0.34, { snow, mist: 1.2 }); hill(860, 360, 330, hz + 14, 2.1, 0.38, { snow, sharp: 1.7, mist: 1.2 }); hill(480, 300, 130, hz + 16, 5.4, 0.36, { mist: 1.2 });
hill(20, 330, 250, hz + 90, 21.3, 0.66, { snow: snow * 0.6 }); hill(1000, 330, 210, hz + 96, 33.7, 0.66, { snow: snow * 0.6 });
hill(300, 300, 80, hz + 130, 47.3, 0.6, { sharp: 0.5 }); hill(760, 330, 70, hz + 140, 57.3, 0.6, { sharp: 0.5 });
if (night) for (let y = 780; y < H; y++) for (let x = 0; x < W; x++) p.ink(y * W + x, night * 0.62 * ss(780, 1250, y) * (0.85 + 0.3 * fbm(x * 0.004, y * 0.012, 3)), P.indigo);
const under = night ? [0, 1, 2].map((c) => spec.paper[c] * Math.exp(-0.62 * night * P.indigo[c])) : spec.paper;
const veiled = (f) => X.veiled(p, under, f);
// a walk that closed on itself holds water
const shore = []; for (let i = 0; i < 200; i++) { const a = (i / 200) * 6.283, k = 1 + 0.12 * Math.sin(a * 3 + 1) + 0.07 * Math.sin(a * 5); shore.push([Math.cos(a) * k, Math.sin(a) * k]); }
veiled(() => X.lake(p, { route: shore }, 705, 1335, 350, { tilt: 0.2, deep: 0.5, tone: 0.95, s: 0.9, under }));
// low land all the way down, so there is something to pass on the way to the Journal
for (const [x, w, h, y, t] of [[960, 380, 90, 1800, 0.42], [40, 400, 100, 1950, 0.46], [900, 420, 110, 2120, 0.48], [150, 420, 80, 2290, 0.42], [800, 420, 80, 2440, 0.4]]) veiled(() => hill(x, w, h, y, x * 0.01 + y * 0.003, t, { sharp: 0.45, mist: 1.05, snow: snow * 0.5 }));
// the trail
const pts = [], far = mode === 'seek' ? 0.2 : 0; for (let i = 0; i <= 200; i++) { const v = far + (1 - far) * (i / 200), z = Math.pow(v, 1.75); pts.push([mix(470, 520, z) + Math.sin(v * 6.6 + 0.4) * mix(26, 150, v), mix(1268, 2260, z), mix(2.5, 74, Math.pow(v, 1.6))]); }
const D = 1516, PASS = [[1900, 742], [3800, 262]], jx = (y) => { let x = 500 + 92 * Math.sin(y / 170 + 0.7) + 60 * Math.sin(y / 97 + 2) + 22 * Math.sin(y / 41); for (const [m, at] of PASS) x = mix(x, at + 34 * Math.sin(y / 74), Math.exp(-Math.pow((y - m - 240) / 250, 4))); return x; };
{ const at = (y) => { const v = Math.pow(clamp((y - 1268) / 992), 1 / 1.75); return mix(470, 520, Math.pow(v, 1.75)) + Math.sin(v * 6.6 + 0.4) * mix(26, 150, v); }, from = pts[0][1]; pts.length = 0;
  for (let y = from; y < H + 40; y += y < 1330 ? 3 : 8) pts.push([mix(at(y), jx(y - D), ss(1660, 2160, y)), y, mix(2.5, 21, ss(1268, 1640, y)) * mix(1, 0.4, ss(1700, 2300, y)) * (0.85 + 0.3 * noise(y * 0.012, 4))]); }
const near = (y) => pts.reduce((a, q) => (Math.abs(q[1] - y) < Math.abs(a[1] - y) ? q : a))[0];
veiled(() => X.flow(p, pts, { pig: lerp(P.ochre, P.slate, night ? 0.75 : 0.5), tone: 0.7 }));
veiled(() => {
  for (const [x, h] of [[70, 150], [120, 215], [176, 180], [232, 130]]) p.pine(p.g, x, 1420 + (x % 7) * 2, h, r, (r() - 0.5) * 0.3); p.press(pig, 1.35, [0, 1150, 420, 1450], 0.35);
  if (mode !== 'seek') p.blossom(885, 1545, 215, rng(12), 0.85, day > 60 && day < 150 ? Dress.PINK : Dress.RED);
  if (mode === 'honor') { X.gateIn(p, near(1385), 1392, 300, 0.95); X.pilgrim(p, near(1420) + 4, 1424, 88, 1); }
});
if (mode === 'seek') { // the trail goes into mist, and something stands in it
  veiled(() => p.blossom(590, 1330, 260, rng(31), 0.5, Dress.PINK));
  const c = under; for (let y = 1050; y < 1640; y++) for (let x = 0; x < W; x++) { const a = 1.05 * Math.exp(-Math.pow((y - 1345 + (fbm(x * 0.004, y * 0.01, 4) - 0.5) * 260) / 125, 2)) * (0.86 + 0.2 * ss(100, 420, Math.abs(x - 590))); p.lift(y * W + x, clamp(a, 0, 0.96), c); }
}
if (!O.bare) veiled(() => X.pilgrim(p, near(1600), 1604, 165, 1));
if (O.bare); else if (day > 150 && day < 330) p.birds({ talk: 22, bx: 0.3, x: 0 }, { base: 1240, t: 0.45 }, rng(3)); else p.birds({ talk: 16, bx: 0.24, x: 0 }, { base: 1210, t: 0.35 }, rng(3));
// someone else is out walking at this moment
if (O.lantern !== '0') K.lantern(p, 404, 1262, night ? 17 : 12);
if (night && !O.bare) K.lantern(p, near(1600) + 46, 1540, 25);
// themes change the light the paper is read in
if (theme !== 'light') { const c = theme === 'dark' ? [1.1, 1.1, 1.14] : [1.5, 1.42, 0.92], D = +(O.dim || (night ? 0.5 : 1.0));
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { const dy = y - M.y, m = (1 - ss(M.r * 0.98, M.r * 1.02, Math.hypot(x - M.x, dy))) * (1 - ss(-4, 4, x - M.x - Math.sqrt(Math.max(0, M.r * M.r - dy * dy)) * (2 * lit - 1))), g = 0.35 * Math.exp(-Math.max(0, Math.hypot(x - M.x, y - M.y) - M.r) / 160); p.ink(y * W + x, D * (1 - Math.max(m * 0.85, g)) * mix(0.82, 1.12, ss(1200, H, y)), c); }
  if (theme === 'star') { const q = rng(15); for (let i = 0; i < 420; i++) { const x = q() * W, y = Math.pow(q(), 1.2) * 1150, R = 0.5 + q() * q() * q() * 3; if (Math.hypot(x - M.x, y - M.y) > M.r * 1.3) K.dot(p, x, y, R, 0.3 + q() * 0.65, [0.93, 0.9, 1]); } }
}
const v = document.createElement('canvas'); v.width = W; v.height = H; v.getContext('2d').drawImage(p.render(), 0, 0); document.body.append(v);
