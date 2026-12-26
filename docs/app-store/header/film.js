// Takes the header apart for the film. Every brush stroke changes what is under it by a multiply and an add, so painting a part
// on two flat grounds gives both, and the part can then be laid over anything.
const send = (name, a) => fetch('/save/' + name, { method: 'POST', body: a });
const plate = (paint, box = [0, 0, W, H]) => {
  const on = (v) => { const p = blank(); p.buf.fill(v); paint(p); return p.buf; }, A = on(0.2), B = on(0.8), [x0, y0, x1, y1] = box, w = x1 - x0, out = new Float32Array(w * (y1 - y0) * 6);
  for (let y = y0; y < y1; y++) for (let x = x0; x < x1; x++) for (let c = 0; c < 3; c++) { const i = (y * W + x) * 3 + c, o = ((y - y0) * w + x - x0) * 6 + c, t = (B[i] - A[i]) / 0.6; out[o] = t; out[o + 3] = A[i] - 0.2 * t; }
  return out;
};
const field = (f, y0 = 0, y1 = H, x0 = 0, x1 = W) => { const a = new Float32Array((x1 - x0) * (y1 - y0)); let i = 0; for (let y = y0; y < y1; y++) for (let x = x0; x < x1; x++) a[i++] = f(x, y); return a; };
const full = Lake.begin(SKY), blank = () => { const p = Object.create(Painting.prototype); return Object.assign(p, full, { buf: new Float32Array(W * H * 3), m: { ...full.m } }); };

// one stroke of the brush for the walker to follow, before there is any land
const road = (p) => { const g = p.g; g.globalAlpha = 0.9; const pts = []; for (let i = 0; i <= 400; i++) { const x = cx - 780 + i * 4; pts.push([x, ROAD(x) + 1.5 + 2 * (noise(x * 0.012, 3) - 0.5)]); } for (let i = 0; i < 400; i++) { g.lineWidth = 2.2 + 4.2 * fbm(pts[i][0] * 0.011, 9, 3); g.beginPath(); g.moveTo(...pts[i]); g.lineTo(...pts[i + 1]); g.stroke(); } p.press(lerp(pig0, P.sumi, 0.3), 1.35, ROADBOX, 0.45); };
const pig0 = full.spec.pig, ROAD = (x) => hz + 48 - 17 * Math.max(0, 1 - Math.pow((x - cx) / 250, 2)), ROADBOX = [Math.max(0, cx - 880), hz - 42, Math.min(W, cx + 920), hz + 118];

window.onunhandledrejection = (e) => send('failed', String(e.reason && e.reason.stack));
(async () => {
  const y0 = hz + 8, size = PLACE.tall / 118, WALK = [cx - Math.round(150 * size), hz + 31 - Math.round(173 * size), cx + Math.round(150 * size), hz + 31 + Math.round(47 * size)], HS = Array.from({ length: 600 }, (_, j) => { const S = K.along(K.SKY, j / 20 - 28), day = ss(-12, -2, j / 20 - 28); return { S, top: lerp(S.top, LAND.high, 0.45 * day), low: K.clean(lerp(S.low, LAND.air, 0.5 * day + 0.1)) }; });
  // the sky without its moon, as two washes: the dark from above, the glow over the water
  const dark = new Float32Array(W * y0 * 3), glow = new Float32Array(W * y0 * 3), top = new Float32Array(W * y0 * 3);
  for (let y = 0; y < y0; y++) for (let x = 0; x < W; x++) {
    const i = (y * W + x) * 3, { S, top: T, low } = HS[clamp(Math.round((SUN(x, y) + 28) * 20), 0, 599)], n = fbm(x * 0.0024 / 1.3, y * 0.0075 / 1.3, 4) - 0.5, yy = y / hz + n * 0.24;
    const d = S.d * Math.pow(1 - ss(0, SKY.reach, yy), 1.35) * (0.86 + 0.28 * noise(x * 0.005 / 1.3, y * 0.05 / 1.3)), d2 = S.d2 * SKY.glow * Math.exp(-Math.pow((yy - SKY.band) / 0.17, 2));
    for (let c = 0; c < 3; c++) { dark[i + c] = d * T[c]; glow[i + c] = d2 * low[c]; top[i + c] = T[c]; }
  }
  await send('dark', dark); await send('glow', glow); await send('top', top);
  const R = moon.r + 12, q = 300 / Math.max(300, moon.r * 2.4), M = [moon.y - R, moon.y + R, moon.x - R, moon.x + R];
  await send('disc', field((x, y) => { const e = moon.r + (noise(x * 0.05, y * 0.05) - 0.5) * 1.6; return 1 - ss(e - 1.4, e + 1.4, Math.hypot(x - moon.x, y - moon.y)); }, ...M));
  await send('mare', field((x, y) => 0.015 + ss(0.46, 0.72, fbm(x * 0.017 * q + 3, y * 0.017 * q + 9, 4)) * moon.shade, ...M));
  for (const k of ['stars', 'hills', 'night', 'shore']) await send(k, plate(PARTS[k], [0, 0, W, y0]));
  await send('mist', plate((p) => Lake.mist(p, y0, moon)));
  await send('islet', plate(PARTS.islet, [cx - 300, hz - 22, cx + 300, hz + 118])); await send('road', plate(road, ROADBOX));
  for (let i = 0; i < 20; i++) await send('walk' + i, plate((p) => figure(p, cx, hz + 31, PLACE.tall, { q: i / 20 }), WALK)); for (let i = 0; i <= 24; i++) await send('sit' + i, plate((p) => figure(p, cx, hz + 31, PLACE.tall, { sit: i / 24 }), WALK));
  // what the water does, twice each, so the film can turn from one to the other and back
  for (const [k, s] of [['a', 0], ['b', 91.7]]) {
    await send('sway-' + k, field((x, y) => fbm(x * 0.01 + s, y * 0.22 + s, 2) - 0.5, y0)); await send('chop-' + k, field((x, y) => noise(x * 0.015 + s, y * 0.6 + s) - 0.5, y0)); await send('streak-' + k, field((x, y) => fbm(x * 0.004 + s, y * 0.2 + s, 3), y0));
  }
  await send('soak', field((x, y) => fbm(x * 0.0045 + 7, y * 0.007 + 3, 5))); await send('grain', Emaki.paper()); await send('water', new Float32Array(LAND.water)); await send('still', full0());
  await send('done', new Uint8Array(1));
})();
function full0() { const p = Lake.begin(SKY); for (const k in PARTS) if (k !== 'birds') PARTS[k](p); return p.buf; }
