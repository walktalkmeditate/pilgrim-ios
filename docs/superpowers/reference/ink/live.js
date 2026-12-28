// What moves on the three screens. All places are on a page 1000 wide, like the paintings.
window.Live = (() => {
  const clamp = (x, a = 0, b = 1) => Math.max(a, Math.min(b, x)), mix = (a, b, t) => a + (b - a) * t, ss = (a, b, x) => { x = clamp((x - a) / (b - a)); return x * x * (3 - 2 * x); };
  // the brush's own noise, so light runs exactly where the water was painted
  const rng = (s) => () => { s |= 0; s = (s + 0x6d2b79f5) | 0; let t = Math.imul(s ^ (s >>> 15), 1 | s); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
  const lat = new Float32Array(65536); { const r = rng(7); for (let i = 0; i < lat.length; i++) lat[i] = r(); }
  const noise = (x, y) => { const xi = Math.floor(x), yi = Math.floor(y); let fx = x - xi, fy = y - yi; fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy); const a = xi & 255, b = (xi + 1) & 255, c = (yi & 255) << 8, d = ((yi + 1) & 255) << 8; return (lat[a + c] * (1 - fx) + lat[b + c] * fx) * (1 - fy) + (lat[a + d] * (1 - fx) + lat[b + d] * fx) * fy; };
  const fbm = (x, y, o) => { let s = 0, a = 0.5, n = 0; for (let i = 0; i < o; i++) { s += a * noise(x, y); n += a; a *= 0.5; x = x * 2.03 + 17.1; y = y * 2.01 + 5.3; } return s / n; };
  const S = Math.sin, C = Math.cos, CITY = [[-1, 0.6], [-1, -0.1], [-0.4, -0.15], [-0.35, -0.75], [0.5, -0.7], [0.52, -0.1], [1, -0.05], [0.96, 0.6], [0.1, 0.65], [-0.6, 0.62]];
  const R = {
    loop: (t) => [C(t * 6.1 + 0.5) * (1 + 0.16 * S(t * 19)), S(t * 6.1 + 0.5) * (0.72 + 0.12 * C(t * 13))], bean: (t) => [C(t * 6.2 + 2) * (1 + 0.1 * S(t * 25)), S(t * 6.2 + 2) * 0.8 + 0.4 * C(t * 12.4)],
    river: (t) => [mix(-1.1, 1.1, t), 0.36 * S(t * 7) + 0.2 * S(t * 15 + 1)], climb: (t) => [mix(-0.9, 0.8, t) + 0.18 * S(t * 24), mix(0.8, -0.8, t) + 0.12 * C(t * 17)],
    city: (t) => { const k = t * 9, i = Math.min(8, k | 0), u = k - i; return [mix(CITY[i][0], CITY[i + 1][0], u), mix(CITY[i][1], CITY[i + 1][1], u)]; }, eight: (t) => [S(t * 6.2) * 1.05, S(t * 12.4) * 0.52 + 0.12 * S(t * 5)] };
  const OPEN = ['river', 'climb', 'eight'];
  function route(kind, cx, cy, sx, sy, seed, step, N) { const o = OPEN.includes(kind), out = []; for (let i = 0; i <= N; i++) { const [a, b] = R[kind](i / N), w = (k) => (fbm(i * step + seed, k, 3) - 0.5) * 0.42 * (o ? 1 : S((i / N) * Math.PI)); out.push([cx + (a + w(3)) * sx, cy + (b + w(9)) * sy]); } return out; }
  const still = matchMedia('(prefers-reduced-motion: reduce)');
  const walker = new Image(); let tints = {};
  const TINT = { 'dusk-light': 'rgba(60,70,120,.14)', 'night-light': 'rgba(40,70,120,.2)', 'night-dark': 'rgba(18,34,58,.44)', dark: 'rgba(30,32,36,.5)', star: 'rgba(20,22,72,.52)' };
  const figure = (h, t) => { const k = TINT[`${h}-${t}`] ? `${h}-${t}` : t; if (!TINT[k]) return walker; if (!tints[k]) { const c = document.createElement('canvas'); c.width = walker.naturalWidth; c.height = walker.naturalHeight; const g = c.getContext('2d'); g.drawImage(walker, 0, 0); g.globalCompositeOperation = 'source-atop'; g.fillStyle = TINT[k]; g.fillRect(0, 0, c.width, c.height); tints[k] = c; } return tints[k]; };
  function stand(g, img, f, x, y, h, breath = 0) { const cw = img.width / 3, ch = img.height / 3, k = h / 300, sx = (f % 3) * cw, sy = ((f / 3) | 0) * ch; g.drawImage(img, sx, sy, cw, ch, x - 330 * 0.48 * k, y - 376 * k * (1 + breath), 330 * k, 400 * k * (1 + breath)); }
  const glow = (g, x, y, r, a) => { const q = g.createRadialGradient(x, y, 0, x, y, r); q.addColorStop(0, `rgba(255,206,116,${a})`); q.addColorStop(0.35, `rgba(246,170,64,${a * 0.45})`); q.addColorStop(1, 'rgba(246,170,64,0)'); g.fillStyle = q; g.fillRect(x - r, y - r, r * 2, r * 2); };
  const flicker = (t) => 0.5 + 0.22 * S(t * 2.1) + 0.14 * S(t * 3.7 + 1) + 0.08 * S(t * 6.1);
  const bird = (g, x, y, k, f) => { g.beginPath(); g.moveTo(x - k, y - k * 0.05 - f * k * 0.5); g.quadraticCurveTo(x - k * 0.45, y - k * 0.5 * (0.4 + f), x, y); g.quadraticCurveTo(x + k * 0.45, y - k * 0.5 * (0.4 + f), x + k, y - k * 0.05 - f * k * 0.5); g.stroke(); };
  function snow(g, t, y0, y1, n, a, ph = 0) { for (let i = 0; i < n; i++) { const q = lat[i * 7 + 11], s = lat[i * 13 + 5], v = 16 + 20 * s, H = y1 - y0, y = y0 + ((q * H * 7 + t * v + ph) % H), x = ((lat[i * 17 + 3] * 1000 + 26 * S(t * 0.32 + i) + t * 5 * s) % 1000), e = ss(0, 0.08, (y - y0) / H) * (1 - ss(0.86, 1, (y - y0) / H)); g.fillStyle = `rgba(255,255,255,${a * e * (0.5 + 0.5 * s)})`; g.beginPath(); g.arc(x, y, 1.8 + 3 * s, 0, 7); g.fill(); } }
  function leaves(g, t, x, y, col, n = 6) { for (let i = 0; i < n; i++) { const p = ((t * (0.045 + 0.02 * lat[i + 40]) + lat[i * 9 + 2]) % 1), a = Math.min(1, p * 6) * (1 - ss(0.75, 1, p)); g.save(); g.translate(x + (lat[i * 5] - 0.5) * 190 + 26 * S(p * 9 + i), y + p * 170); g.rotate(S(p * 8 + i) * 1.1); g.globalAlpha = a * 0.85; g.fillStyle = col; g.beginPath(); g.ellipse(0, 0, 5, 2.8, 0, 0, 7); g.fill(); g.restore(); } }
  const glints = (g, t, x, y, w, h, n, a) => { g.lineCap = 'round'; for (let i = 0; i < n; i++) { const c = t * 0.16 + lat[i * 3 + 7] * 9, k = Math.floor(c), u = c - k, al = S(u * Math.PI) ** 2 * a, X = x + (lat[(k * 31 + i * 7) & 65535] - 0.5) * w + u * 10, Y = y + (lat[(k * 17 + i * 5) & 65535] - 0.5) * h, L = w * (0.1 + 0.16 * lat[(k + i * 3) & 65535]); g.strokeStyle = `rgba(255,255,255,${al})`; g.lineWidth = Math.max(2, w * 0.012); g.beginPath(); g.moveTo(X - L / 2, Y); g.lineTo(X + L / 2, Y); g.stroke(); } };
  const current = (g, t, pts, w, a) => { g.lineCap = 'round'; for (let k = 0; k < 3; k++) { const u = (t * 0.055 + k / 3) % 1, i = Math.floor(u * (pts.length - 16)); for (let j = 0; j < 14; j++) { g.strokeStyle = `rgba(255,255,255,${a * S((j / 14) * Math.PI) * S(u * Math.PI)})`; g.lineWidth = w; g.beginPath(); g.moveTo(...pts[i + j]); g.lineTo(...pts[i + j + 1]); g.stroke(); } } };
  function fit(c) { const w = Math.round(c.clientWidth * Math.min(2, devicePixelRatio || 1)), h = Math.round(c.clientHeight * Math.min(2, devicePixelRatio || 1)); if (c.width !== w || c.height !== h) { c.width = w; c.height = h; } const g = c.getContext('2d'); g.setTransform(1, 0, 0, 1, 0, 0); g.clearRect(0, 0, w, h); g.scale(w / 1000, w / 1000); return g; }

  // --- Path
  const trail = (mode) => { const far = mode === 'seek' ? 0.2 : 0, p = []; for (let i = 0; i <= 200; i++) { const v = far + (1 - far) * (i / 200), z = Math.pow(v, 1.75); p.push([mix(470, 520, z) + S(v * 6.6 + 0.4) * mix(26, 150, v), mix(1268, 2260, z)]); } return p; };
  const near = (p, y) => p.reduce((a, q) => (Math.abs(q[1] - y) < Math.abs(a[1] - y) ? q : a))[0];
  let went = null;
  function around(g, s, t) { const night = s.h === 'night', dim = s.theme !== 'light';
    snow(g, t, 120, 1240, 34, night || dim ? 0.5 : 0.85);
    g.strokeStyle = dim ? 'rgba(20,26,36,.75)' : night ? 'rgba(30,36,56,.7)' : 'rgba(44,44,52,.75)'; g.lineWidth = 1.7; g.lineCap = 'round'; const X = ((t * 11 + 200) % 1300) - 150; for (let i = 0; i < 7; i++) { const q = i - 3; bird(g, X + q * 23 + 6 * S(t * 0.4 + i), 905 + Math.abs(q) * 7 + 5 * S(t * 0.5 + i * 2) + 26 * S(X / 260), 11, Math.max(0, S(t * 5.2 + i * 1.3)) * ss(0.1, 0.5, S(t * 0.45 + i * 0.4))); }
    glints(g, t, 700, 1337, 260, 26, 4, dim || night ? 0.25 : 0.7); glow(g, 404, 1262, 46, 0.55 * flicker(t));
    glow(g, 828, 1322, 30, 0.75 * (0.75 + 0.25 * S(t * 0.9)));
  }
  function path(c, s, t) { const g = fit(c), p = trail(s.m), night = s.h === 'night'; around(g, s, t);
    if (!walker.complete || !walker.naturalWidth) return;
    let y = 1604, h = 165, f = 0, b = 0.006 * S(t * 1.1); if (went !== null) { const u = clamp((t - went) / 4.2); y = mix(1604, s.m === 'seek' ? 1400 : 1330, u); h = 165 * Math.pow((y - 1190) / (1604 - 1190), 0.95); f = 1 + (Math.floor((t - went) * 7) % 8); b = 0; }
    g.globalAlpha = went !== null && s.m === 'seek' ? 1 - ss(1.4, 3.4, t - went) : 1; if (night || s.h === 'dusk') glow(g, near(p, y) + h * 0.28, y - h * 0.39, h * 0.52, 0.5 + 0.25 * flicker(t)); stand(g, figure(s.h, s.theme), f, near(p, y), y, h, b); if (night || s.h === 'dusk') glow(g, near(p, y) + h * 0.28, y - h * 0.39, h * 0.2, 0.8); g.globalAlpha = 1;
  }
  // --- Journal
  const PASS = [[1900, 742], [3800, 262]], jx = (y) => { let x = 500 + 92 * S(y / 170 + 0.7) + 60 * S(y / 97 + 2) + 22 * S(y / 41); for (const [m, at] of PASS) x = mix(x, at + 34 * S(y / 74), Math.exp(-Math.pow((y - m - 240) / 250, 4))); return x; };
  let was = 884, down = 1;
  // They keep to the middle of the screen, and walk as the land goes by.
  function along(g, s, t, top, vh) { if (!walker.complete || !walker.naturalWidth) return; const y = clamp(top + vh * 0.4, 884, 5560), go = Math.abs(y - was) > 0.4; if (go) down = Math.sign(y - was); const slope = (jx(y + 8) - jx(y - 8)) * down, flip = slope < 0 ? -1 : 1; was = y; g.save(); g.translate(jx(y), 0); g.scale(flip, 1); stand(g, figure('dawn', s.theme), go ? 1 + (Math.floor(y / 15) % 8) : 0, 0, y, 118, go ? 0 : 0.006 * S(t * 1.1)); g.restore(); }
  let water = null, paint = null;
  function journal(c, s, t, W, top, art) { const g = fit(c), vh = (c.clientHeight / c.clientWidth) * 1000; land(g, s, t, W, top, vh, art); along(g, s, t, top, vh); }
  function land(g, s, t, W, top, vh, art) { const see = (y, m = 200) => y > top - m && y < top + vh + m, dim = s.theme !== 'light', k = dim ? 0.3 : 0.7; g.translate(0, -top);
    water ||= W.map((w, i) => route(w[2], w[1] < 0 ? 235 : 765, w[0], 122, 122 * 0.8, i * 3.7 + 1, 0.055, 260));
    if (paint !== null) { const u = t - paint, pts = water[0]; if (art.k.complete && art.k.naturalWidth && u < 4.4) { g.drawImage(art.k, 0, 860, 500, 300); if (art.j.complete && u > 0.5) { const d = clamp((u - 0.5) / 2.5), n = Math.ceil(d * 260), r = 20 + 90 * ss(2.8, 4.2, u); g.save(); g.beginPath(); for (let i = 0; i <= n; i += 2) { g.moveTo(pts[i][0] + r, pts[i][1]); g.arc(pts[i][0], pts[i][1], r, 0, 7); } g.clip(); const q = art.j.naturalWidth / 1000; g.drawImage(art.j, 0, 860 * q, 500 * q, 300 * q, 0, 860, 500, 300); g.restore(); if (d < 1) { g.fillStyle = dim ? 'rgba(230,238,246,.9)' : 'rgba(50,84,126,.55)'; g.beginPath(); g.arc(...pts[n], 9, 0, 7); g.fill(); } } } else if (u >= 4.4) paint = null; }
    W.forEach((w, i) => { if (!see(w[0]) || (i === 0 && paint !== null && art)) return; const cx = w[1] < 0 ? 235 : 765; if (OPEN.includes(w[2])) current(g, t + i * 3, water[i], 4.5, k); else glints(g, t + i * 5, cx + (w[2] === 'bean' ? -6 : 0), w[0] + (w[2] === 'city' ? 32 : 0), 125, w[2] === 'city' ? 46 : 62, 4, k); });
    if (!art) snow(g, t, 660, 1840, 34, dim ? 0.45 : 0.8); else if (see(700, 1300)) snow(g, t, 60, 1840, 46, dim ? 0.45 : 0.8); if (see(1555)) glow(g, 850, 1555, 64, 0.55 * flicker(t));
    if (see(2983, 300)) { g.strokeStyle = dim ? 'rgba(16,20,30,.8)' : 'rgba(44,44,52,.8)'; g.lineWidth = 1.5; for (let i = 0; i < 110; i++) { const a = lat[i * 3] * 6.283 + t * (0.1 + 0.05 * lat[i]), q = Math.pow(lat[i * 5 + 1], 0.6), turn = S(t * 0.13) * 0.5, x = C(a) * q * 150 * (1 + 0.35 * S(a * 2 + t * 0.2)), y = S(a) * q * 44 + S(x / 60 + t * 0.35) * 18; bird(g, 800 + x * C(turn) - y * S(turn), 2983 + x * S(turn) * 0.5 + y, 4 + 2.4 * lat[i + 9], Math.max(0, S(t * 6 + i))); } }
    if (see(2750, 300)) leaves(g, t, 120, 2720, dim ? '#7c2320' : '#c9372c'); if (see(4860, 300)) leaves(g, t + 9, 120, 4860, dim ? '#7d4263' : '#d984a8'); if (see(5380, 300)) leaves(g, t + 20, 120, 5350, dim ? '#7c2320' : '#c9372c');
    if (see(4690)) for (let i = 0; i < 2; i++) { const ph = i * 2.6, x = 640 + S(t * 0.4 + ph) * 60 + S(t * 2.3 + ph) * 7, y = 4640 + C(t * 0.7 + ph) * 26 + i * 34; g.save(); g.translate(x, y); g.rotate(S(t * 0.9 + ph) * 0.22); g.strokeStyle = dim ? '#8a3b30' : '#b8452f'; g.lineWidth = 3; g.beginPath(); g.moveTo(-13, 0); g.lineTo(11, 0); g.stroke(); g.strokeStyle = dim ? 'rgba(210,220,235,.4)' : 'rgba(90,105,130,.5)'; g.lineWidth = 2; for (const d of [-1, 1]) { g.beginPath(); g.moveTo(6, 0); g.lineTo(1 + 2 * S(t * 30), d * 12); g.moveTo(3, 0); g.lineTo(-5, d * 11); g.stroke(); } g.restore(); }
  }
  // --- Path and Journal as one place. `scroll` is how far down the land you are; the first screen is Path.
  const D = 1516, HOME = 1604, STEP = 2173, sit = new Image();
  const ox = (y) => { if (y >= 2160) return jx(y - D); const v = Math.pow(clamp((y - 1268) / 992), 1 / 1.75), p = mix(470, 520, Math.pow(v, 1.75)) + S(v * 6.6 + 0.4) * mix(26, 150, v); return mix(p, jx(y - D), ss(1660, 2160, y)); };
  // They set off slowly and reach the middle of the screen just as the Journal does, so nothing changes speed.
  const stands = (s, vh) => { const u = clamp(s / STEP), end = STEP + vh * 0.41; return s >= STEP ? s + vh * 0.41 : HOME + (end - HOME) * Math.pow(u, STEP / (end - HOME)); };
  let at = HOME, way = 1, pace = 0, lastT = 0, idle = 0;
  function world(c, s, t, W, scroll) { const g = fit(c), vh = (c.clientHeight / c.clientWidth) * 1000, dt = Math.min(0.1, t - lastT); lastT = t;
    if (scroll < 1500) { g.save(); g.translate(0, -scroll); around(g, s, t); g.restore(); }
    if (scroll > 600) { g.save(); land(g, s, t, W, scroll - D, vh, null); g.restore(); }
    if (!walker.complete || !walker.naturalWidth) return;
    const y = Math.min(stands(scroll, vh), D + 5560), dy = y - at, u = clamp(scroll / STEP), h = mix(165, 118, u); at = y;
    if (Math.abs(dy) > 0.3) { way = Math.sign(dy); pace += Math.min(Math.abs(dy) / 15, dt * 11); idle = 0; } else idle += dt;
    const slope = (ox(y + 8) - ox(y - 8)) * way, dark = s.h === 'night' || s.h === 'dusk', rest = idle > 4 && scroll > STEP * 0.9 && sit.naturalWidth;
    g.save(); g.translate(ox(y), y - scroll); if (dark && u < 1) glow(g, h * 0.28, -h * 0.39, h * 0.5, (0.5 + 0.25 * flicker(t)) * (1 - u)); g.scale(idle < 0.3 && slope < 0 && Math.abs(dy) > 0.3 ? -1 : 1, 1);
    if (rest) { const f = Math.min(2, ((idle - 4) / 0.22) | 0), cw = sit.width / 3, k = h / 300; g.globalAlpha = 1; g.drawImage(sit, f * cw, 0, cw, sit.height, -330 * 0.48 * k, -376 * k, 330 * k, 400 * k); if (s.theme !== 'light') { g.globalAlpha = 1; } }
    else stand(g, figure(u < 0.5 ? s.h : 'dawn', s.theme), idle < 0.12 ? 1 + (Math.floor(pace) % 8) : 0, 0, 0, h, idle > 0.3 ? 0.006 * S(t * 1.1) : 0);
    g.restore(); }
  // --- One walk, opened
  const big = {}; function opened(c, s, t, kind) { const g = fit(c), dim = s.theme !== 'light', o = OPEN.includes(kind); big[kind] ||= route(kind, kind === 'river' ? 545 : 520, 1110, 320, o ? 235 : 185, 12.1, 0.05, 300); if (o) current(g, t, big[kind], 8, dim ? 0.3 : 0.75); else glints(g, t, kind === 'bean' ? 440 : 500, kind === 'city' ? 1165 : 1110, 380, kind === 'city' ? 90 : 120, 6, dim ? 0.28 : 0.7);
    if (kind === 'bean') for (let i = 0; i < 2; i++) { const u = (t * 0.17 + i * 0.5) % 1; g.strokeStyle = `rgba(255,255,255,${0.6 * (1 - u) * ss(0, 0.1, u)})`; g.lineWidth = 2.4; g.beginPath(); g.ellipse(646, 1158, 16 + 80 * u, 5 + 20 * u, 0, 0, 7); g.stroke(); } snow(g, t, 60, 860, 22, dim ? 0.4 : 0.8); }
  return { still, walker, sit, world, STEP, D, path, journal, opened, go: (t) => { went = t; }, back: () => { went = null; }, going: () => went, ink: (t) => { paint = t; }, inking: () => paint };
})();
