// One walk, opened: its water as large as the page.
const { W, H, PIG: P, mix, clamp, ss, noise, fbm, rng, Painting } = Emaki, K = Compose.kit, X = Scenes.kit, lerp = K.lerp;
const O = Object.fromEntries(new URLSearchParams(location.hash.slice(1))), kind = O.route || 'bean', theme = O.theme || 'light', open = ['river', 'climb', 'eight'].includes(kind);
const ROUTES = {
  loop: (t) => [Math.cos(t * 6.1 + 0.5) * (1 + 0.16 * Math.sin(t * 19)), Math.sin(t * 6.1 + 0.5) * (0.72 + 0.12 * Math.cos(t * 13))],
  bean: (t) => [Math.cos(t * 6.2 + 2) * (1 + 0.1 * Math.sin(t * 25)), Math.sin(t * 6.2 + 2) * 0.8 + 0.4 * Math.cos(t * 12.4)],
  river: (t) => [mix(-1.1, 1.1, t), 0.36 * Math.sin(t * 7) + 0.2 * Math.sin(t * 15 + 1)],
  climb: (t) => [mix(-0.9, 0.8, t) + 0.18 * Math.sin(t * 24), mix(0.8, -0.8, t) + 0.12 * Math.cos(t * 17)],
  city: (t) => { const q = [[-1, 0.6], [-1, -0.1], [-0.4, -0.15], [-0.35, -0.75], [0.5, -0.7], [0.52, -0.1], [1, -0.05], [0.96, 0.6], [0.1, 0.65], [-0.6, 0.62]], k = t * (q.length - 1), i = Math.min(q.length - 2, k | 0), u = k - i; return [mix(q[i][0], q[i + 1][0], u), mix(q[i][1], q[i + 1][1], u)]; },
  eight: (t) => [Math.sin(t * 6.2) * 1.05, Math.sin(t * 12.4) * 0.52 + 0.12 * Math.sin(t * 5)],
};
const LAND = K.along(K.YEAR, 346), S = K.along(K.SKY, 4), hz = 800, paper = [0.955, 0.943, 0.912];
Painting.prototype.sky = function () { for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { const i = y * W + x, k = i * 3; for (let c = 0; c < 3; c++) this.buf[k + c] = paper[c]; const n = fbm(x * 0.0024, y * 0.0065, 4) - 0.5, yy = y / hz + n * 0.22; this.ink(i, S.d * Math.pow(1 - ss(0, 1.02, yy), 1.25) * (0.86 + 0.28 * noise(x * 0.005, y * 0.045)), lerp(S.top, LAND.high, 0.4)); this.ink(i, S.d2 * 0.5 * Math.exp(-Math.pow((yy - 0.8) / 0.16, 2)), K.clean(lerp(S.low, LAND.air, 0.5))); } };
const spec = { ...LAND, id: 11, hz: hz / H, paper, moon: { x: 0, y: 0, r: 0.01 }, damp: 1 }, p = new Painting(spec); Object.assign(p, { spec, left: true, lean: 0 });
const r = rng(4), hill = (cx, w, h, base, seed, tone, o = {}) => p.ridge({ cx, w, h, base, seed, tone, pig: spec.pig, pig2: spec.pig2, sharp: 1.3, mist: 1, ...o });
hill(180, 340, 190, hz, 8.7, 0.4, { snow: 0.6 }); hill(850, 360, 240, hz + 4, 12.1, 0.44, { snow: 0.6, sharp: 1.7 }); hill(500, 420, 90, hz + 50, 5.4, 0.5, { sharp: 0.5 });
const N = 300, pts = []; for (let i = 0; i <= N; i++) { const t = i / N, [a, b] = ROUTES[kind](t), w = (k) => (fbm(i * 0.05 + 12.1, k, 3) - 0.5) * 0.42 * (open ? 1 : Math.sin(t * Math.PI)); pts.push([(kind === 'river' ? 545 : 520) + (a + w(3)) * 320, 1110 + (b + w(9)) * (open ? 235 : 185)]); }
const xs = pts.map((q) => q[0]), ys = pts.map((q) => q[1]), w = Math.max(...xs) - Math.min(...xs), h = Math.max(...ys) - Math.min(...ys);
if (open) X.flow(p, pts.map(([x, y], i) => [x, y, 17 * (0.55 + 1.0 * noise(i * 0.045 + 7, 1))]), { flat: 1.35, tone: 1.15 }); else X.lake(p, { route: pts }, (Math.min(...xs) + Math.max(...xs)) / 2, (Math.min(...ys) + Math.max(...ys)) / 2, w, { tilt: h / w, deep: 0.55, tone: 1.05, s: 1.3 });
[[80, 170], [128, 235], [182, 190]].forEach(([x, q]) => p.pine(p.g, x, 1100, q, r, 0.05)); p.press(spec.pig, 1.3, [0, 800, 330, 1120], 0.35);
if (kind === 'bean') Marks.animal(p, 'heron', 640, 1160, 120, -1); if (kind !== 'city' && kind !== 'loop') K.murmur(p, 34, 0.36, 560, { t: 0.5 }, rng(7)); if (kind === 'climb') p.blossom(860, 1190, 210, rng(12), 0.88, Dress.RED); X.pilgrim(p, 880, 1390, 150, -1);
for (let y = 1330; y < H; y++) for (let x = 0; x < W; x++) p.lift(y * W + x, 0.9 * ss(1420, 1560, y + (fbm(x * 0.004, y * 0.012, 3) - 0.5) * 90), paper);
if (theme !== 'light') { const c = theme === 'dark' ? [1.12, 1.1, 1.06] : [1.5, 1.42, 0.92]; for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { p.ink(y * W + x, 0.68 * (0.9 + 0.2 * fbm(x * 0.004, y * 0.012, 3)), c); p.ink(y * W + x, 0.35, P.indigo); } if (theme === 'star') { const q = rng(15); for (let i = 0; i < 300; i++) K.dot(p, q() * W, Math.pow(q(), 1.3) * 760, 0.5 + q() * q() * q() * 2.8, 0.3 + q() * 0.6, [0.93, 0.9, 1]); } }
const v = document.createElement('canvas'); v.width = W; v.height = H; v.getContext('2d').drawImage(p.render(), 0, 0); document.body.append(v);
