// One landscape under the whole row. Page = 1000 wide; everything is placed in pages so it can go on past the third.
const { W, H, PIG: P, mix, clamp, ss, noise, fbm, rng, Painting } = Emaki, K = Compose.kit, X = Scenes.kit, lerp = K.lerp;
const LAND = { ...K.along(K.YEAR, 305) };
// the day, by page: [page, sun height]
const DAY = [[0, -2], [1, 5], [2, 13], [3, 30], [3.6, 40], [4.2, 22], [4.8, 7], [5.35, 0.5], [5.75, -2.2], [6.2, -7.5], [6.6, -12], [7.2, -16], [8, -20]];
const sun = (u) => { let i = 0; while (i < DAY.length - 2 && u > DAY[i + 1][0]) i++; const [a, A] = DAY[i], [b, B] = DAY[i + 1]; return mix(A, B, clamp((u - a) / (b - a))); };
const MOONS = [{ x: 96, y: 610, r: 80, tint: 0.16 }, { x: 6906, y: 650, r: 88, tint: 0 }];
Painting.prototype.sky = function () {
  const pc = this.m.paper;
  const HOURS = Array.from({ length: 900 }, (_, j) => { const h = j / 10 - 30, night = 1 - ss(-9, -3, h), S = K.along(K.SKY, h);
    return { S, night, reach: mix(0.36, 0.56, night), top: lerp(S.top, LAND.high, 0.35 * (1 - night)), low: K.clean(lerp(S.low, LAND.air, 0.35)) }; });
  for (let x = 0; x < W; x++) {
    const MOON = MOONS[x < 4000 ? 0 : 1];
    for (let y = 0; y < H; y++) {
      const drift = x < 5000 ? 0 : ss(5000, 5500, x) * (fbm(x * 0.0016 + 40, y * 0.009, 3) - 0.5) * 0.75;
      const { S, night, reach, top, low } = HOURS[clamp(Math.round((sun(x / 1000 + drift) + 30) * 10), 0, 899)];

      const i = y * W + x, k = i * 3; this.buf[k] = pc[0]; this.buf[k + 1] = pc[1]; this.buf[k + 2] = pc[2];
      const n = fbm(x * 0.0022, y * 0.006, 4) - 0.5, yy = y / H + n * 0.12;
      let d = S.d * 0.95 * Math.pow(1 - ss(0, reach, yy), 1.25) * (0.86 + 0.28 * noise(x * 0.005, y * 0.045));
      let d2 = S.d2 * 0.95 * Math.exp(-Math.pow((yy - 0.3) / 0.075, 2));
      const r = Math.hypot(x - MOON.x, y - MOON.y), e = MOON.r + (noise(x * 0.05, y * 0.05) - 0.5) * 1.6, inside = 1 - ss(e - 1.4, e + 1.4, r), halo = Math.exp(-Math.max(0, r - MOON.r) / (MOON.r * 1.1)) * 0.5;
      d *= 1 - halo; d2 *= 1 - halo * 0.4;
      if (inside > 0) { d = mix(d, 0.015 + ss(0.46, 0.72, fbm(x * 0.017 + 3, y * 0.017 + 9, 4)) * 0.1, inside); d2 *= 1 - inside; this.ink(i, inside * MOON.tint, P.ochre); }
      this.ink(i, d, top); if (d2 > 0.002) this.ink(i, d2, low);
    }
  }
};
const spec = { ...LAND, id: 11, hz: 0.6, paper: [0.955, 0.94, 0.905], moon: { x: 0, y: 0, r: 0.01 }, damp: 1 };
const p = new Painting(spec); Object.assign(p, { spec, left: true, lean: 0 });
const pig = spec.pig, pig2 = spec.pig2, r = rng(4);
const hill = (cx, w, h, base, seed, tone, o = {}) => p.ridge({ cx, w, h, base, seed, tone, pig, pig2, sharp: 1.2, mist: 1, ...o });

for (let j = 0; j < 37; j++) hill(j * 225 - 40 + r() * 80, 260 + r() * 120, 150 + r() * 170, 1130 + r() * 40, j * 3.1 + 2, 0.3, { sharp: 1.3, mist: 1.2 });
// the high places stand between the phones, across the joins
hill(985, 520, 720, 1440, 8.4, 0.6, { sharp: 1.7 });
hill(20, 420, 420, 1400, 21.3, 0.55);
hill(2060, 460, 520, 1430, 33.7, 0.58, { sharp: 1.5 });
hill(3060, 430, 430, 1420, 44.1, 0.55); hill(3960, 480, 470, 1430, 47.3, 0.55, { sharp: 1.4 }); hill(5010, 540, 640, 1440, 84.4, 0.58, { sharp: 1.6 }); hill(6000, 480, 520, 1430, 91.2, 0.6, { sharp: 1.6 }); hill(6990, 560, 600, 1440, 96.6, 0.6, { sharp: 1.7 }); hill(7960, 480, 440, 1430, 103.1, 0.6);
hill(560, 380, 260, 1470, 5.2, 0.66); hill(1500, 420, 300, 1480, 13.9, 0.68); hill(2560, 420, 280, 1480, 17.7, 0.66); hill(3500, 460, 220, 1480, 18.9, 0.6); hill(4500, 440, 290, 1480, 23.3, 0.66); hill(5500, 430, 280, 1480, 27.1, 0.68); hill(6480, 430, 290, 1480, 29.6, 0.7); hill(7480, 430, 270, 1480, 31.8, 0.7);
for (const [x, w, h, b, s] of [[150, 360, 200, 1660, 51], [860, 330, 250, 1680, 52.5], [1190, 330, 190, 1700, 57], [1830, 380, 210, 1680, 58.2], [2230, 330, 170, 1700, 61], [2880, 400, 200, 1670, 63.4], [4180, 380, 210, 1690, 66.1], [4790, 380, 230, 1690, 68.8], [5230, 370, 200, 1690, 70.3], [5830, 390, 220, 1690, 74.9], [6200, 340, 190, 1700, 77.7], [6830, 390, 210, 1690, 79.2], [7180, 360, 220, 1700, 81.5], [7860, 420, 220, 1690, 83.8]]) hill(x, w, h, b, s, 0.9, { sharp: 0.8 });
X.mist(p, 1760, 60, 0.7, 3);

// one line walked through every page
const pts = []; for (let i = 0; i <= 1080; i++) { const x = -30 + (i / 1080) * (W + 60); pts.push([x, 2040 + 40 * Math.sin(x / 245 + 0.6) + 26 * Math.sin(x / 97), 11 + 4 * noise(x * 0.01, 4)]); }
X.flow(p, pts, { pig: lerp(P.ochre, P.slate, 0.55), tone: 1.0 });
const at = (x) => pts.reduce((a, q) => (Math.abs(q[0] - x) < Math.abs(a[0] - x) ? q : a))[1];

const grove = (x, y, s, n = 5) => { for (let i = 0; i < n; i++) p.pine(p.g, x + (i - (n - 1) / 2) * 44 * s, y + (i % 2) * 9 * s, (190 - Math.abs(i - (n - 1) / 2) * 34 + r() * 40) * s, r, (r() - 0.5) * 0.3); p.press(pig, 1.3, [x - 300 * s, y - 330 * s, x + 300 * s, y + 24 * s], 0.35); };
hill(985, 260, 46, 1846, 71, 1.0, { sharp: 0.1, rough: 2, mist: 0.6 }); grove(980, 1832, 1.25);
hill(2010, 270, 46, 1852, 73, 1.0, { sharp: 0.1, rough: 2, mist: 0.6 }); p.blossom(2010, 1836, 330, rng(12), 0.85, Dress.RED);
// stillness gathers into a lake
const shore = []; for (let i = 0; i < 200; i++) { const a = (i / 200) * 6.283, k = 1 + 0.1 * Math.sin(a * 3 + 1) + 0.05 * Math.sin(a * 5); shore.push([Math.cos(a) * k, Math.sin(a) * k]); }
X.lake(p, { route: shore }, 3500, 1800, 1230, { tilt: 0.19, deep: 0.5, tone: 0.95, s: 1.5 });
X.islet(p, 3085, 1800, 1.25, rng(21), 2); Marks.animal(p, 'heron', 3905, 1838, 150, -1);
hill(4010, 270, 46, 1852, 75, 1.0, { sharp: 0.1, rough: 2, mist: 0.6 }); p.blossom(4040, 1836, 330, rng(31), 0.8, lerp(P.ochre, P.rust, 0.22));
hill(5000, 300, 40, 1868, 78, 1.0, { sharp: 0.1, rough: 2, mist: 0.6 }); X.gateIn(p, 5000, 1866, 400, 0.85);
hill(5990, 270, 46, 1850, 81, 1.0, { sharp: 0.1, rough: 2, mist: 0.6 }); grove(5990, 1836, 1.2);
// the hare of the moon, under it
hill(6920, 230, 40, 1868, 86, 1.0, { sharp: 0.1, rough: 2, mist: 0.6 }); hill(7950, 270, 46, 1850, 88, 1.0, { sharp: 0.1, rough: 2, mist: 0.6 }); grove(7935, 1836, 1.1, 4);
// night settles on the ground as well
for (let x = 5300; x < W; x++) for (let y = 0; y < H; y++) { const n = ss(5350, 6900, x + (noise(x * 0.004, y * 0.004) - 0.5) * 500) * ss(700, 1300, y); if (n > 0) p.ink(y * W + x, 0.36 * n * (0.85 + 0.3 * fbm(x * 0.004, y * 0.012, 3)), P.indigo); }
Marks.animal(p, 'hare', 6905, 1858, 110, 1);
{ const q = rng(55); for (let i = 0; i < 620; i++) { const x = 6000 + Math.pow(q(), 0.8) * 2000, y = Math.pow(q(), 1.4) * 900, R = 0.7 + Math.pow(q(), 3) * 2.8, a = 0.35 + q() * 0.6; if (q() > ss(6050, 6900, x) || Math.hypot(x - 6906, y - 650) < 130 || (y > 95 && y < 440 && Math.abs((x % 1000) - 500) < 430)) continue; K.dot(p, x, y, R, a, [0.99, 0.97, 0.9]); }
  for (const [x, y] of [[7130, 560], [7925, 620], [7890, 760]]) for (let k = 0; k < 130; k += 0.5) K.dot(p, x - k * 0.86, y + k * 0.5, 0.3 + 1.0 * (1 - k / 130), 0.5 * Math.pow(1 - k / 130, 1.5), [0.99, 0.97, 0.9]); }
{ const q = rng(8); for (let i = 0; i < 17; i++) { const x = 6040 + i * 118 + q() * 50; K.lantern(p, x, 1700 + q() * 34, 13 + q() * 7); } }
// talking becomes a flock
for (const [x, y, t, m] of [[2935, 640, 1, 62], [2850, 860, 0.35, 26], [3085, 500, 0.8, 50]]) K.murmur(p, m, x / W, y, { t }, rng(x));
for (const x of [3360, 4640, 5230, 6420, 7560]) X.pilgrim(p, x, at(x) - 4, 150, 1);
[7000, 7330, 7700].forEach((x) => K.lantern(p, x, at(x) - 34, 24));
Marks.animal(p, 'deer', 4290, at(4290) + 2, 128, 1);
X.pilgrim(p, 330, at(330) - 4, 150, 1); X.pilgrim(p, 1610, at(1610) - 4, 150, 1); X.pilgrim(p, 2605, at(2605) - 4, 150, 1);
const v = document.createElement('canvas'); v.width = W; v.height = H; v.getContext('2d').drawImage(p.render(), 0, 0); document.body.append(v);
