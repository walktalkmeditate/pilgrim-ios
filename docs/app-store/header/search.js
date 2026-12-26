// The search picture: one walk from dawn to moonlight, with the same traveler three times, the way a picture scroll tells it.
const hz = 960, moon = { x: 1838, y: 700, r: 262, shade: 0.085, halo: 0.8 };
const SUN = (x, y) => { const u = x + (fbm(x * 0.0016 + 40, y * 0.009, 3) - 0.5) * 420; return u < 900 ? mix(7, 15, ss(-200, 800, u)) : mix(15, -18, ss(900, 2050, u)); };
const p = Lake.begin({ hz, moon, sun: SUN, reach: 0.8, glow: 0.5, band: 0.86, s: 1.3 });
Lake.stars(p, 520, moon, 9, (x) => x > 1700 + 300 * noise(x, 3));
const { pig, pig2 } = p.spec, r = rng(6), hill = (cx, w, h, base, seed, tone, o = {}) => p.ridge({ cx, w, h, base, seed, tone, pig, pig2, sharp: 1.4, mist: 1, ...o });
// a climb, for the walking
for (const [x, w, h, s] of [[260, 460, 260, 2.1], [800, 420, 74, 5.4], [1290, 420, 84, 11.2], [2460, 460, 280, 8.7]]) hill(x, w, h, hz + 6, s, 0.36, { mist: 1.2 });
hill(270, 360, 560, hz + 16, 8.4, 0.74, { sharp: 1.7 }); hill(20, 300, 360, hz + 18, 21.3, 0.78); hill(520, 220, 150, hz + 16, 33.7, 0.7);
hill(2470, 300, 430, hz + 16, 84.4, 0.8, { sharp: 1.7 }); hill(2250, 230, 190, hz + 14, 47.3, 0.82);
for (let y = 0; y < H; y++) for (let x = 1300; x < W; x++) { const n = ss(1450, 2350, x + (noise(x * 0.004, y * 0.004) - 0.5) * 300) * ss(330, 720, Math.hypot(x - moon.x, y - moon.y)); if (n > 0) p.ink(y * W + x, 0.5 * n * (0.85 + 0.3 * fbm(x * 0.004, y * 0.012, 3)), P.indigo); }
Lake.mirror(p, hz + 6, H - hz, { x: 1500 });
// the near bank carries the path, and lets the lake through where the traveler sits
const bank = (cx, w, h, base, seed) => p.ridge({ cx, w, h, base, seed, tone: 0.95, pig, pig2, sharp: 0.1, rough: 1.4, mist: 0.5 });
bank(560, 900, 60, 1206, 8); bank(1260, 640, 40, 1200, 19); Lake.afloat(p, () => p.ridge({ cx: 1800, w: 330, h: 30, base: 1196, seed: 27, tone: 1.05, pig, pig2: pig, sharp: 0.1, rough: 1.8, mist: 0.45 }));
figure(p, 706, 1160, 205, { q: 0.22 }); figure(p, 1236, 1168, 205, { q: 0.75 }); figure(p, 1800, 1172, 215, { sit: 1 });
// what they say goes up as birds
{ const g = p.g, q = rng(31), A = [1296, 1008], B = [1430, 640], C = [1640, 300]; g.lineCap = 'round';
  for (let i = 0; i < 44; i++) { const u = Math.pow((i + 0.4) / 44, 0.8), v = 1 - u, w = 12 + 95 * u, x = v * v * A[0] + 2 * u * v * B[0] + u * u * C[0] + (q() + q() - 1) * w, y = v * v * A[1] + 2 * u * v * B[1] + u * u * C[1] + (q() + q() - 1) * w * 0.8, S = (8 + 13 * u) * (0.8 + q() * 0.5), up = 0.2 + q() * 0.6;
    for (const d of [-1, 1]) { g.globalAlpha = 0.95; g.lineWidth = Math.max(1.2, S * 0.15); g.beginPath(); g.moveTo(x, y); g.quadraticCurveTo(x + d * S * 0.45, y - S * up, x + d * S, y - S * 0.08); g.stroke(); } }
  p.press(P.sumi, 1.4, [1100, 300, 2100, 1100]); }
Lake.show(p);
