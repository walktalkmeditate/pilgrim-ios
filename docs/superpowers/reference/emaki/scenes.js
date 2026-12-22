// Twelve compositions. The scene decides where things sit; the walks decide what they are.
const Scenes = (() => {
  const { W, H, PIG: P, clamp, ss, mix, noise, fbm, rng, Painting } = Emaki,
    K = Compose.kit,
    { lerp } = K;
  const RED = [0.18, 1.35, 1.6],
    TINT = { fire: P.rust, earth: P.ochre, air: P.mizu, water: P.indigo };

  // A stream of chance of its own, so a walk that leaves moves nothing but itself.
  const own = (p, n) => rng(p.spec.id * 31 + n);

  function begin(m, o = {}) {
    if (m.rule === 'eclipse') o = { ...o, sky: 0.1, glow: 0.1, stars: 0 };
    const r = rng(m.id * 7919),
      S = K.along(K.SKY, m.sun),
      G = K.along(K.YEAR, m.doy),
      day = ss(-12, -2, m.sun),
      left = o.left ?? r() < 0.5,
      hz = o.hz;
    const low = m.turning ? K.clean(lerp(lerp(S.low, G.air, 0.5 * day + 0.1), m.turning, 0.65)) : K.clean(lerp(S.low, G.air, 0.5 * day + 0.1)),
      high = lerp(lerp(S.top, G.high, 0.45 * day), P.slate, o.grey || 0),
      mo = o.moon || {};
    const spec = {
      ...G,
      ...o.pigs,
      id: m.id,
      hz,
      near: o.near ?? hz + 0.035,
      paper: lerp([0.945, 0.942, 0.92], [0.965, 0.936, 0.882], clamp((m.temp - 5) / 25)),
      sky: {
        pig: high,
        d: S.d * (o.sky ?? 1) * (m.solstice === 'winter' ? 1.18 : 1),
        h: o.skyH ?? (S.h * hz) / 0.475,
        low,
        d2: S.d2 * (o.glow ?? 1),
        y2: o.y2 ?? hz * 0.5,
      },
      moon: {
        x: mo.x ?? (left ? mix(0.22, 0.34, r()) : mix(0.66, 0.78, r())),
        y: mo.y ?? 0.15,
        r: (mo.r ?? 0.085) * (m.supermoon ? 1.2 : 1),
        pig: m.sun > -8 && !mo.pale ? lerp(low, P.ochre, 0.35) : null,
        d: 0.24,
      },
    };
    if (m.element) for (const k of ['pig', 'pig2', 'leaf']) spec[k] = lerp(spec[k], TINT[m.element], 0.16);
    spec.damp = mix(0.92, 1.12, clamp(((m.humid ?? 60) - 40) / 50));
    const p = new Painting(spec);
    Object.assign(p, { spec, r, left, day, m0: m, lean: m.walks.some((w) => w.cond === 'wind') ? (left ? 0.35 : -0.35) : 0 });
    if (S.dust) K.stars(p, r, S.dust * (o.stars ?? 1), spec.moon, m.meteors);
    if (!o.nosign) Dress.sign(p, m);
    return p;
  }
  const box = (p, y0 = 0, y1 = H) => [0, y0, W, y1];
  // lift whatever is on the scratch canvas toward a colour, instead of inking it
  function wipe(p, col, a, b) {
    const x0 = Math.max(0, b[0] | 0),
      y0 = Math.max(0, b[1] | 0),
      w = Math.min(W, b[2] | 0) - x0,
      h = Math.min(H, b[3] | 0) - y0;
    if (w <= 0 || h <= 0) return;
    const d = p.g.getImageData(x0, y0, w, h).data;
    for (let y = 0; y < h; y++)
      for (let x = 0; x < w; x++) {
        const v = d[(y * w + x) * 4 + 3];
        if (v) p.lift((y + y0) * W + x + x0, (v / 255) * a, col);
      }
    p.g.clearRect(0, 0, W, H);
  }
  // tapered stroke through points
  function brush(g, pts, w0, w1, belly = 0) {
    g.lineCap = 'round';
    for (let i = 0; i < pts.length - 1; i++) {
      const q = i / (pts.length - 1);
      g.lineWidth = Math.max(0.35, mix(w0, w1, q) + belly * Math.sin(q * Math.PI));
      g.beginPath();
      g.moveTo(...pts[i]);
      g.lineTo(...pts[i + 1]);
      g.stroke();
    }
  }
  const curve = (a, b, c, n = 12) =>
    Array.from({ length: n + 1 }, (_, i) => {
      const t = i / n,
        u = 1 - t;
      return [u * u * a[0] + 2 * u * t * b[0] + t * t * c[0], u * u * a[1] + 2 * u * t * b[1] + t * t * c[1]];
    });
  const mist = (p, y, h, a, seed = 0) => {
    const pc = p.spec.paper;
    for (let Y = Math.max(0, (y - h * 2.4) | 0); Y < Math.min(H, y + h * 2.4); Y++)
      for (let X = 0; X < W; X++) {
        const q = (Y - y) / h + (fbm(X * 0.004 + seed, Y * 0.011, 3) - 0.5) * 1.7;
        p.lift(Y * W + X, a * Math.exp(-q * q * 1.5), pc);
      }
  };
  const wash = (p, pig, f) => {
    for (let y = 0; y < H; y++)
      for (let x = 0; x < W; x++) {
        const d = f(x, y);
        if (d > 0.002) p.ink(y * W + x, d, pig);
      }
  };

  function pilgrim(p, x, y, h, dir = 1) {
    p.at = [x, y - h * 0.85, h * 0.5];
    const g = p.g,
      b = [x - h, y - h * 1.4, x + h, y + h * 0.3],
      pt = (a, c) => [x + a * h * dir, y - c * h];
    const robe = () => {
      g.beginPath();
      g.moveTo(...pt(-0.05, 0.74));
      g.quadraticCurveTo(...pt(-0.24, 0.4), ...pt(-0.21, 0.05));
      g.lineTo(...pt(0.17, 0.05));
      g.quadraticCurveTo(...pt(0.19, 0.45), ...pt(0.08, 0.74));
      g.closePath();
    };
    g.globalAlpha = 1;
    robe();
    g.fill();
    wipe(p, [0.97, 0.955, 0.92], 0.95, b);
    robe();
    g.lineWidth = Math.max(0.8, h * 0.028);
    g.stroke();
    brush(g, [pt(-0.08, 0.1), pt(-0.1, 0)], h * 0.07, h * 0.05);
    brush(g, [pt(0.08, 0.1), pt(0.11, 0)], h * 0.07, h * 0.05);
    brush(g, [pt(0.02, 0.6), pt(0.15, 0.46), pt(0.27, 0.5)], h * 0.045, h * 0.03);
    brush(g, [pt(0.29, 0.92), pt(0.25, 0)], h * 0.028, h * 0.024);
    p.press(P.sumi, 1.5, b, 0.25);
    g.globalAlpha = 1;
    g.beginPath();
    g.moveTo(...pt(-0.31, 0.7));
    g.quadraticCurveTo(...pt(-0.06, 0.86), ...pt(0.02, 1.02));
    g.quadraticCurveTo(...pt(0.12, 0.86), ...pt(0.34, 0.72));
    g.quadraticCurveTo(...pt(0.02, 0.63), ...pt(-0.31, 0.7));
    g.fill();
    wipe(p, p.spec.paper, 0.95, b);
    g.globalAlpha = 1;
    g.beginPath();
    g.moveTo(...pt(-0.31, 0.7));
    g.quadraticCurveTo(...pt(-0.06, 0.86), ...pt(0.02, 1.02));
    g.quadraticCurveTo(...pt(0.12, 0.86), ...pt(0.34, 0.72));
    g.quadraticCurveTo(...pt(0.02, 0.63), ...pt(-0.31, 0.7));
    g.fill();
    p.press([0.14, 1.3, 1.45], 1.5, b, 0.15);
  }

  // Water along any line on the page: points are [x, y, half width].
  function flow(p, pts, o = {}) {
    const X0 = 0,
      xs = pts.map((q) => q[1]),
      M = Math.max(...pts.map((q) => q[2])) + 40,
      y0 = Math.max(0, (Math.min(...xs) - 20) | 0),
      y1 = Math.min(H, (Math.max(...xs) + 40) | 0),
      hh = y1 - y0,
      F = new Float32Array(W * hh).fill(1e3),
      Z = new Float32Array(W * hh).fill(1),
      fl = o.flat || 2.3;
    for (let i = 0; i < pts.length - 1; i++) {
      const [ax, ay, aw] = pts[i],
        [bx, by, bw] = pts[i + 1],
        R = Math.max(aw, bw) + 26,
        dx = bx - ax,
        dy = (by - ay) * fl,
        l2 = dx * dx + dy * dy || 1;
      for (let y = Math.max(0, (Math.min(ay, by) - R / fl - y0) | 0); y < Math.min(hh, Math.max(ay, by) + R / fl - y0); y++)
        for (let x = Math.max(0, (Math.min(ax, bx) - R) | 0); x < Math.min(W, Math.max(ax, bx) + R); x++) {
          const px = x - ax,
            py = (y + y0 - ay) * fl,
            u = clamp((px * dx + py * dy) / l2),
            k = mix(aw, bw, u),
            D = Math.hypot(px - u * dx, py - u * dy) - k,
            q = y * W + x;
          if (D < F[q]) {
            F[q] = D;
            Z[q] = clamp(k / 26, 0.25, 2);
          }
        }
    }
    const pc = p.spec.paper,
      wp = o.pig || p.spec.water,
      bk = p.spec.pig,
      T = o.tone ?? 1;
    for (let y = 0; y < hh; y++)
      for (let x = 0; x < W; x++) {
        const q = y * W + x,
          s = Z[q],
          Y = y + y0,
          i = Y * W + x,
          D = F[q] / s + (fbm(x * 0.03, Y * 0.08, 3) - 0.5) * 9;
        if (D > 24) continue;
        const inn = 1 - ss(-1.2, 1.2, D);
        if (inn < 1)
          p.ink(i, (1 - inn) * T * (0.15 * Math.exp(-D / 7) + 0.4 * Math.exp(-D / 1.6) * ss(0.3, 0.75, noise(x * 0.04 + 7, Y * 0.12))), bk);
        if (inn > 0) {
          const deep = ss(0, 16, -D),
            rip = ss(0.57, 0.74, fbm(x * 0.008, Y * 0.16, 3)) * ss(2, 7, -D);
          p.lift(i, inn * 0.86, pc);
          p.ink(i, inn * T * (mix(0.5, 0.24, deep) + rip * 0.26), wp);
        }
      }
  }
  // The walk's own line, turned so it comes toward you.
  function river(p, w, yF, yN, o = {}) {
    let R = w.route;
    const A = R[0],
      B = R.at(-1),
      L = Math.hypot(B[0] - A[0], B[1] - A[1]),
      e = [(B[0] - A[0]) / L, (B[1] - A[1]) / L];
    let Q = [];
    for (let i = 0; i <= 160; i++) {
      const c = R[Math.round((i / 160) * (R.length - 1))],
        d = [c[0] - A[0], c[1] - A[1]];
      Q.push([(d[0] * e[0] + d[1] * e[1]) / L, (d[1] * e[0] - d[0] * e[1]) / L]);
    }
    for (let k = 0; k < 18; k++) Q = Q.map((q, i) => (i && i < 160 ? [0, 1].map((j) => (Q[i - 1][j] + 2 * q[j] + Q[i + 1][j]) / 4) : q));
    const mx = Math.max(...Q.map((q) => Math.abs(q[1]))) || 1;
    return Q.map(([v, l], i) => {
      v = clamp(mix(clamp(v), i / 160, 0.72));
      const z = Math.pow(v, o.pow || 1.9);
      return [
        (o.x0 ?? 0.5) * W * (1 - z) + (o.x1 ?? 0.5) * W * z + (l / mx) * W * (o.sway || 0.3) * 0.9 * Math.pow(v, 0.8),
        mix(yF, yN, z) + (i > 150 ? (i - 150) * 7 : 0),
        mix(o.wF || 3, o.wN || 110, Math.pow(v, 1.7)) * (0.75 + 0.5 * clamp(w.dwell[i], 0.5, 2) * 0.6),
      ];
    });
  }
  // A loop closes on itself, so it holds water.
  function lake(p, w, cx, cy, wide, o = {}) {
    const R = w.route,
      xs = R.map((q) => q[0]),
      ys = R.map((q) => q[1]),
      a = Math.min(...xs),
      b = Math.max(...xs),
      c = Math.min(...ys),
      d = Math.max(...ys),
      tilt = o.tilt || 0.36,
      s = o.s || wide / 420,
      L = R.map(([x, y]) => [cx + ((x - a) / (b - a) - 0.5) * wide, cy + ((y - c) / (d - c) - 0.5) * wide * tilt]);
    const m = 30 * s + 8,
      x0 = Math.max(0, (cx - wide / 2 - m) | 0),
      x1 = Math.min(W, (cx + wide / 2 + m) | 0),
      y0 = Math.max(0, (cy - (wide * tilt) / 2 - m) | 0),
      y1 = Math.min(H, (cy + (wide * tilt) / 2 + m) | 0),
      ww = x1 - x0,
      hh = y1 - y0,
      F = new Float32Array(ww * hh).fill(1e3),
      g = p.g,
      RR = 70 * s + 10;
    for (let i = 0; i < L.length; i++) {
      const [ax, ay] = L[i],
        [bx, by] = L[(i + 1) % L.length],
        dx = bx - ax,
        dy = (by - ay) * 2.3,
        l2 = dx * dx + dy * dy || 1;
      for (let y = Math.max(0, (Math.min(ay, by) - RR / 2.3 - y0) | 0); y < Math.min(hh, Math.max(ay, by) + RR / 2.3 - y0); y++)
        for (let x = Math.max(0, (Math.min(ax, bx) - RR - x0) | 0); x < Math.min(ww, Math.max(ax, bx) + RR - x0); x++) {
          const px = x + x0 - ax,
            py = (y + y0 - ay) * 2.3,
            u = clamp((px * dx + py * dy) / l2),
            D = Math.hypot(px - u * dx, py - u * dy),
            q = y * ww + x;
          if (D < F[q]) F[q] = D;
        }
    }
    g.globalAlpha = 1;
    g.beginPath();
    L.forEach((q, i) => g[i ? 'lineTo' : 'moveTo'](...q));
    g.closePath();
    g.fill();
    const M = g.getImageData(x0, y0, ww, hh).data;
    g.clearRect(0, 0, W, H);
    const pc = o.under || p.spec.paper,
      wp = o.pig || p.spec.water,
      T = o.tone ?? 1,
      N = o.deep ?? 0.5;
    for (let y = 0; y < hh; y++)
      for (let x = 0; x < ww; x++) {
        const q = y * ww + x,
          X = x + x0,
          Y = y + y0,
          i = Y * W + X,
          D = ((M[q * 4 + 3] > 127 ? -1 : 1) * F[q]) / s + (fbm(X * 0.03, Y * 0.08, 3) - 0.5) * 9;
        if (D > 22) continue;
        const inn = 1 - ss(-1.2, 1.2, D);
        if (inn < 1)
          p.ink(i, (1 - inn) * T * (0.16 * Math.exp(-D / 7) + 0.42 * Math.exp(-D / 1.6) * ss(0.3, 0.75, noise(X * 0.04 + 7, Y * 0.12))), p.spec.pig);
        if (inn > 0) {
          const near = Math.exp(D / 15),
            dn = clamp(y / hh),
            rip = ss(0.58, 0.76, fbm(X * 0.007, Y * 0.15, 3)) * ss(4, 16, -D);
          p.lift(i, inn * 0.9, pc);
          p.ink(i, inn * T * (0.4 * near + mix(0.12, 0.34, dn) * N * 1.6 + rip * 0.2 * (0.5 + N)), wp);
        }
      }
    return {
      L,
      cx,
      cy,
      wide,
      tilt,
      s,
      inside: (x, y) => {
        const q = ((y | 0) - y0) * ww + (x | 0) - x0;
        return x > x0 && x < x1 && y > y0 && y < y1 && M[q * 4 + 3] > 127 && F[q] > 9 * s;
      },
    };
  }
  // a low island with pines
  function islet(p, x, y, s, r, n = 2, lean = 0) {
    const w = 74 * s;
    p.ridge({
      cx: x,
      w,
      h: 15 * s,
      base: y + 6 * s,
      seed: x * 0.01 + y * 0.007,
      tone: 0.85,
      pig: p.spec.pig,
      pig2: p.spec.pig2,
      sharp: 0.1,
      rough: 2,
      mist: 0.8,
    });
    for (let i = 0; i < n; i++)
      p.pine(
        p.g,
        x + (i - (n - 1) / 2) * 34 * s + (r() - 0.5) * 12 * s,
        y - 5 * s,
        (100 + r() * 70) * s * (i === n >> 1 ? 1.15 : 0.8),
        r,
        (r() - 0.5) * 0.5 + lean,
      );
    p.press(p.spec.pig, 1.25, [x - w * 2, y - 240 * s, x + w * 2, y + 20 * s], 0.35);
  }
  const veiled = (p, c, f) => {
    const was = p.m.paper;
    p.m.paper = c;
    f();
    p.m.paper = was;
  };
  const home = (m) => m.visits >= 3 && m.walks.find((w) => w.i === m.home);
  // walks take turns left and right down the page
  const turns = (p, n, y0, y1) =>
    Array.from({ length: n }, (_, i) => ({
      side: (i % 2 === 0) === p.left ? 1 : -1,
      q: (i + 0.5) / n,
      y: mix(y0, y1, Math.pow((i + 0.5) / n, 1.15)),
    }));

  function gateIn(p, x, y, h, tone) {
    const g = p.g,
      bb = [x - h, y - h * 1.2, x + h, y + 6],
      L = (a, b, c, d, w) => {
        g.lineWidth = w * h;
        g.beginPath();
        g.moveTo(x + a * h, y + b * h);
        g.lineTo(x + c * h, y + d * h);
        g.stroke();
      },
      roof = (o, w) => {
        g.lineWidth = w * h;
        g.beginPath();
        g.moveTo(x - 0.58 * h, y - (1.02 + o) * h);
        g.quadraticCurveTo(x, y - (0.9 + o) * h, x + 0.58 * h, y - (1.02 + o) * h);
        g.stroke();
      };
    const body = () => {
      g.globalAlpha = 1;
      g.lineCap = 'butt';
      L(-0.36, 0, -0.31, -0.93, 0.07);
      L(0.36, 0, 0.31, -0.93, 0.07);
      L(-0.43, -0.7, 0.43, -0.7, 0.055);
      L(0, -0.7, 0, -0.9, 0.05);
      roof(0, 0.085);
    };
    body();
    wipe(p, p.spec.paper, 0.97, bb);
    body();
    p.press([0.16, 1.22, 1.5], tone * 1.35, bb, 0.22);
    g.globalAlpha = 1;
    roof(0.045, 0.034);
    L(-0.364, 0.004, -0.359, -0.075, 0.082);
    L(0.364, 0.004, 0.359, -0.075, 0.082);
    p.press(P.sumi, tone * 1.4, bb, 0.2);
    g.globalAlpha = 0.5;
    L(-0.335, 0, -0.288, -0.9, 0.012);
    L(0.385, 0, 0.334, -0.9, 0.012);
    p.press(P.sumi, tone * 0.6, bb, 0.3);
  }
  function upright(g, x, y, h, r, tips) {
    // ginkgo: a tall flame of a tree
    g.globalAlpha = 1;
    const top = y - h * 1.12,
      sp = curve([x, y], [x + 14, y - h * 0.5], [x + (r() - 0.5) * 40, top], 24);
    brush(g, sp, h * 0.06, 2);
    for (let i = 0; i < 17; i++) {
      const q = 0.24 + (0.72 * i) / 17 + (r() - 0.5) * 0.04,
        a = sp[clamp((q * 24) | 0, 0, 24)],
        d = i % 2 ? 1 : -1,
        L = h * 0.33 * Math.pow(Math.sin(Math.PI * clamp(0.2 + q * 0.74)), 0.8) * (0.55 + r() * 0.6),
        b = [a[0] + d * L, a[1] - L * (0.75 + r() * 0.6)],
        c = curve(a, [a[0] + d * L * (0.35 + r() * 0.3), a[1] - L * r() * 0.3], b);
      brush(g, c, h * 0.019 * (1.2 - q), 1);
      for (let z = 4; z < 11; z += 3) {
        const e = [c[z][0] + d * L * (0.1 + r() * 0.25), c[z][1] - L * (0.25 + r() * 0.3)];
        brush(g, curve(c[z], [mix(c[z][0], e[0], 0.6), c[z][1]], e, 5), h * 0.007, 0.8);
        for (let k = 0; k < 7; k++) tips.push([e[0] + (r() - 0.5) * h * 0.09, e[1] + (r() - 0.5) * h * 0.09]);
      }
      for (let k = 2; k < 13; k++) for (let z = 0; z < 2; z++) tips.push([c[k][0] + (r() - 0.5) * h * 0.11, c[k][1] + (r() - 0.5) * h * 0.11]);
    }
  }
  function greatPine(p, x, y, h, D, r, cold) {
    // an old pine, leaning out, foliage in level clouds
    const g = p.g,
      P0 = [x, y],
      sp = [
        ...curve(P0, [x - D * h * 0.02, y - h * 0.26], [x + D * h * 0.17, y - h * 0.44], 14),
        ...curve([x + D * h * 0.17, y - h * 0.44], [x + D * h * 0.36, y - h * 0.64], [x + D * h * 0.1, y - h * 0.88], 14).slice(1),
      ],
      pads = [];
    g.globalAlpha = 1;
    brush(g, sp, h * 0.088, h * 0.018);
    for (let i = 0; i < 6; i++) brush(g, curve([x, y - h * 0.06], [x + (i - 2.5) * 16, y - 2], [x + (i - 2.5) * 42, y + 10 + r() * 6]), h * 0.028, 2);
    [
      [8, D * 0.4, -0.05, 0.19],
      [12, -D * 0.36, -0.09, 0.2],
      [15, D * 0.3, -0.1, 0.16],
      [18, -D * 0.3, -0.07, 0.17],
      [21, D * 0.2, -0.1, 0.15],
      [24, -D * 0.17, -0.09, 0.15],
      [28, 0, -0.03, 0.16],
    ].forEach(([k, dx, dy, w]) => {
      const a = sp[Math.min(k, sp.length - 1)],
        b = [a[0] + dx * h * (0.85 + r() * 0.3), a[1] + dy * h];
      brush(g, curve(a, [(a[0] + b[0]) / 2, a[1] + (r() - 0.3) * h * 0.05], b), h * 0.026, h * 0.008);
      pads.push([b[0], b[1], w * h * (0.85 + r() * 0.3)]);
      if (Math.abs(dx) > 0.25) {
        const m = [mix(a[0], b[0], 0.5), mix(a[1], b[1], 0.5) - h * 0.05];
        pads.push([...m, w * h * 0.62]);
      }
    });
    p.press(lerp(P.sumi, P.rust, 0.22), 1.15, box(p), 0.28);
    for (let k = 0; k < 130; k++) {
      const a = sp[(r() * 20) | 0];
      g.globalAlpha = 0.5;
      g.beginPath();
      g.ellipse(a[0] + (r() - 0.5) * h * 0.05, a[1], h * 0.009, h * 0.013, 0.4, 0, 5);
      g.lineWidth = 1.2;
      g.stroke();
    }
    p.press(P.sumi, 0.8, box(p));
    pads.sort((a, b) => a[1] - b[1]);
    for (const [px, py, w] of pads) {
      const bb = [px - w * 1.5, py - w, px + w * 1.5, py + w];
      for (let k = 0; k < 26; k++) {
        const o = r() * 2 - 1;
        g.globalAlpha = 0.5;
        g.beginPath();
        g.ellipse(px + o * w * 0.85, py - (1 - o * o) * w * 0.22 * r(), w * 0.24, w * 0.11, 0, 0, 7);
        g.fill();
      }
      wipe(p, p.spec.paper, 0.75, bb);
      for (let k = 0; k < 22; k++) {
        const o = r() * 2 - 1;
        g.globalAlpha = 0.13;
        g.beginPath();
        g.ellipse(px + o * w * 0.85, py - (1 - o * o) * w * 0.2 * r(), w * 0.24, w * 0.11, 0, 0, 7);
        g.fill();
      }
      p.press(lerp(K.matsu, p.spec.pig, cold ? 0.5 : 0.15), 0.9, bb, 0.4);
      for (let k = 0; k < 330; k++) {
        const o = (r() + r() - 1) * 1.02,
          X = px + o * w,
          Y = py + (r() - 0.5) * w * 0.1 - (1 - o * o) * w * 0.26 * r(),
          a = -1.57 + o * 0.95 + (r() - 0.5) * 0.6,
          L = w * (0.09 + r() * 0.1);
        g.globalAlpha = 0.35 + r() * 0.55;
        brush(
          g,
          [
            [X, Y],
            [X + Math.cos(a) * L, Y + Math.sin(a) * L],
          ],
          1.7,
          0.7,
        );
      }
      p.press(lerp(K.matsu, P.sumi, 0.35), 1.2, bb);
      if (cold) {
        for (let k = 0; k < 16; k++) {
          const o = r() * 2 - 1;
          g.globalAlpha = 0.9;
          g.beginPath();
          g.ellipse(px + o * w * 0.8, py - (1 - o * o) * w * 0.3 - w * 0.05, w * 0.17, w * 0.035, 0, 0, 7);
          g.fill();
        }
        wipe(p, [0.985, 0.985, 0.975], 0.95, bb);
      }
    }
  }
  function greatWillow(p, x, y, h, D, r) {
    const g = p.g,
      sp = curve([x, y], [x - D * h * 0.05, y - h * 0.4], [x + D * h * 0.13, y - h * 0.72], 16),
      limbs = [];
    g.globalAlpha = 1;
    brush(g, sp, h * 0.08, h * 0.026);
    for (let i = 0; i < 6; i++) brush(g, curve([x, y - h * 0.06], [x + (i - 2.5) * 15, y - 2], [x + (i - 2.5) * 38, y + 9 + r() * 6]), h * 0.026, 2);
    for (let i = 0; i < 15; i++) {
      const u = r(),
        a = sp[8 + ((r() * 8) | 0)],
        q = clamp(((i + 0.5) / 15) * 2 - 1 + (r() - 0.5) * 0.14, -1, 1),
        top = y - h * (1.0 - q * q * 0.22 + (r() - 0.5) * 0.1),
        b = [a[0] + q * h * (0.36 + r() * 0.12), top + h * 0.1 * Math.abs(q)],
        c = curve(a, [mix(a[0], b[0], 0.55 + u * 0.2), top - h * 0.03], b, 14);
      if (i % 2 === 0) brush(g, c, h * 0.017, 1);
      limbs.push(c);
    }
    p.press(P.sumi, 1.1, box(p), 0.25);
    for (const [n, al, st] of [
      [420, 0.5, 0.55],
      [330, 0.75, 1.0],
    ]) {
      for (let k = 0; k < n; k++) {
        const c = limbs[(r() * 15) | 0],
          a = c[5 + ((r() * 10) | 0)],
          L = h * (0.3 + r() * 0.42),
          sw = (r() - 0.5) * h * 0.05 + D * h * 0.035,
          e = Math.min(y - 14, a[1] + L),
          q = curve([a[0], a[1]], [a[0] + (r() - 0.5) * h * 0.05, a[1] - h * 0.015], [a[0] + sw * 0.4, mix(a[1], e, 0.35)], 5).concat(
            curve([a[0] + sw * 0.4, mix(a[1], e, 0.35)], [a[0] + sw * 0.7, mix(a[1], e, 0.7)], [a[0] + sw * 1.6, e], 6),
          );
        a[1] += 0;
        g.globalAlpha = al * (0.5 + r() * 0.5);
        brush(g, q, 1.3, 0.6);
        for (let j = 3; j < 13; j++) {
          const z = q[Math.min(j, q.length - 1)];
          for (const d of [-1, 1]) {
            const l = h * 0.02 * (0.6 + r() * 0.6);
            brush(
              g,
              [
                [z[0], z[1]],
                [z[0] + d * l * 0.5, z[1] + l],
              ],
              2.6,
              0.5,
            );
          }
        }
      }
      p.press(lerp(K.matsu, P.ochre, st > 0.8 ? 0.22 : 0.5), st, box(p), 0.35);
    }
  }
  const S = {
    range(m) {
      const p = begin(m, { hz: 0.36, skyH: 0.34, moon: { y: 0.125, r: 0.062 }, y2: 0.22 }),
        { r } = p,
        all = [...m.walks.map((w) => ({ ...w, full: 1 })), ...m.released.map((w) => ({ ...w, climb: 60 }))],
        hi = Math.max(...all.map((w) => w.climb));
      const tiers = 5 + ((r() * 3) | 0),
        per = Math.ceil(all.length / tiers),
        by = [...all].sort((a, b) => a.climb - b.climb);
      const peak = clamp((p.left ? 0.7 : 0.3) + (r() - 0.5) * 0.34, 0.16, 0.84),
        sw = 0.15 + r() * 0.17,
        tall = 0.85 + r() * 0.4;
      for (let t = 0; t < tiers; t++) {
        const q = t / (tiers - 1),
          base = H * mix(0.4, 0.87, Math.pow(q, 1.05)),
          n = Math.min(per, 5),
          f = clamp(peak + (t ? (t % 2 ? -1 : 0.75) * sw * (1 + r() * 0.7) : 0) * (peak > 0.5 ? 1 : -1), 0.12, 0.88),
          big = by.pop() || all[t % all.length];
        for (let j = 0; j < n; j++) {
          const main = j === n - 1,
            w = main ? big : by.shift() || big,
            x = main ? f : clamp(f + (j % 2 ? 1 : -1) * (0.16 + 0.13 * j) + (r() - 0.5) * 0.08, -0.05, 1.05),
            h = H * (main ? (t ? 1 : tall) * mix(0.225, 0.17, q) * (0.72 + (0.28 * w.climb) / hi) : mix(0.105, 0.085, q) * (0.7 + r() * 0.5));
          p.ridge({
            cx: x * W,
            w: W * (main ? mix(0.3, 0.42, q) : mix(0.2, 0.3, q)),
            h,
            base: base + (main ? 0 : 16),
            seed: m.id + t * 7.3 + j * 3.1,
            tone: mix(0.34, 0.98, Math.pow(q, 1.2)) * (main ? 1 : 0.8),
            pig: p.spec.pig,
            pig2: p.spec.pig2,
            sharp: main ? 1.75 : 1.1,
            mist: 1.05,
            prof:
              main && w.prof
                ? (u) => {
                    const z = u * 64,
                      i = Math.min(63, z | 0);
                    return 0.55 + 0.45 * mix(w.prof[i], w.prof[i + 1], z - i);
                  }
                : undefined,
            snow: m.walks.some((w) => w.cond === 'snow') ? 0.8 : 0,
          });
        }
        if (t < tiers - 1) mist(p, base + 12, 22 + 14 * q, 0.62, t * 3);
      }
      const d_ = p.left ? 1 : -1,
        u_ = (v) => 0.5 + d_ * v;
      Dress.air(p, m, 0.4);
      Dress.put(p, m, {
        birds: [u_(-0.22), 0.235, 0.15],
        gold: [0.565, d_],
        bloom: [u_(0.36), 0.905, 0.085],
        red: [u_(-0.38), 0.925, 0.105],
        grove: [u_(0.36), 0.8, 0.62],
        gate: [u_(0.02), 0.868, 58],
      });
      const w = m.walks.at(-1);
      if (home(m)) {
        const cx = W * (p.left ? 0.58 : 0.42);
        Marks.returning(p, home(m), cx, H * 0.945, W * 0.5, m.visits, { tilt: 0.19 });
        pilgrim(p, W * (p.left ? 0.2 : 0.8), H * 0.945, 50, p.left ? 1 : -1);
        return p;
      }
      if (!w) {
        p.at = [-1e4, 0, 1];
        return p;
      }
      const pts = river(p, w, H * 0.885, H * 1.02, { x0: p.left ? 0.36 : 0.64, x1: p.left ? 0.62 : 0.38, sway: 0.16, wF: 1, wN: 48, pow: 1.2 });
      flow(p, pts);
      const e = pts[70];
      Dress.put(p, m, { stones: [u_(-0.19), 0.965, 0.8], flowers: [u_(0.2), 0.965, 0.9] });
      pilgrim(p, e[0] + (p.left ? -70 : 70), e[1] + 8, 46, p.left ? 1 : -1);
      return p;
    },
    lakes(m) {
      const p = begin(m, { hz: 0.3, moon: { y: 0.105, r: 0.06 }, skyH: 0.3 }),
        { r } = p,
        n = m.walks.length;
      const d_ = p.left ? 1 : -1,
        u_ = (v) => 0.5 + d_ * v;
      Dress.far(p, m, 5, (j, r, N, up) => ({
        cx: W * (0.08 + (0.88 * j) / (N - 1) + r() * 0.08),
        w: W * 0.26,
        h: H * mix(0.035, 0.085, r()) * up,
        base: H * (0.315 + (0.032 * j) / (N - 1)),
        seed: m.id + j * 4.4,
        tone: 0.34 + (0.2 * j) / (N - 1),
        pig: p.spec.pig,
        pig2: p.spec.pig2,
        sharp: 0.7,
      }));
      const sat = m.walks.reduce((a, w) => a + w.sit, 0);
      if (sat > 8) K.mirror(p, H * 0.352, clamp(sat / 60) * 0.4, p.spec.water);
      Dress.air(p, m, 0.33);
      Dress.put(p, m, { birds: [u_(-0.2), 0.205, 0.18], gold: [0.262, d_] });
      const ph = r(),
        lo = clamp((7 - n) / 14, 0, 0.3);
      let at;
      m.walks.forEach((w, i) => {
        const r = own(p, 100 + i),
          q = clamp(mix(lo, 1, i / Math.max(1, n - 1)) - (n > 1 ? r() * 0.05 : -0.55)),
          z = Math.pow(q, 1.25),
          wide = W * mix(0.3, 0.86, z) * mix(0.85, 1.1, clamp(w.km / 7)),
          u = (i * 0.618 + ph) % 1,
          side = u > 0.5 ? 1 : -1,
          cx = W * mix(mix(0.14, 0.24, z), mix(0.86, 0.76, z), u),
          cy = H * mix(0.38, 0.9, Math.pow(q, 1.12)),
          back = home(m) === w,
          L = back
            ? Marks.returning(p, w, cx, cy, wide, m.visits, { tilt: mix(0.24, 0.34, z) })
            : lake(p, w, cx, cy, wide, { tilt: mix(0.2, 0.3, z), deep: 0.55 });
        if (!back || m.visits < 7)
          veiled(
            p,
            p.spec.water.map((v, c) => p.spec.paper[c] * Math.exp(-v * 0.26)),
            () => {
              const X = cx + side * wide * 0.1 * (r() - 0.3),
                Y = cy - wide * L.tilt * 0.02,
                k = mix(0.42, 1.35, z),
                kind = w.fav === 'flame' ? Dress.RED : w.seek ? Dress.PINK : null;
              if (kind) {
                islet(p, X, Y, k, r, 0);
                p.m.paper = p.spec.paper;
                p.blossom(X, Y - 5 * k, 150 * k, r, 0.8, kind);
              } else if (w.honor) {
                islet(p, X, Y, k, r, 0);
                gateIn(p, X, Y - 2 * k, 78 * k, 0.85);
              } else islet(p, X, Y, k, r, w.fav === 'leaf' ? 5 : 1 + ((i * 7) % 3 > 0) + (i % 4 === 3), p.lean);
            },
          );
        at = [cx - side * wide * 0.53, cy + wide * L.tilt * 0.12, side];
      });
      const ax = clamp(at[0], 60, W - 60);
      Dress.put(p, m, {
        stones: [clamp(ax / W + at[2] * 0.1, 0.1, 0.9), at[1] / H + 0.022, 0.8],
        flowers: [clamp(ax / W + at[2] * 0.02, 0.1, 0.9), at[1] / H + 0.035, 1.0],
      });
      pilgrim(p, ax, at[1], 58, at[2]);
      return p;
    },
    river(m) {
      const p = begin(m, { hz: 0.33, moon: { y: 0.13, r: 0.07 }, skyH: 0.34, glow: 1.1 }),
        { r } = p;
      const d_ = p.left ? 1 : -1,
        u_ = (v) => 0.5 + d_ * v;
      K.range(p, m.released, own(p, 23), p.spec.moon.x, m.sun, 0.345);
      Dress.air(p, m, 0.36);
      Dress.put(p, m, { birds: [u_(-0.18), 0.235, 0.15] });
      const w = [...m.walks].sort((a, b) => b.km - a.km)[0],
        pts = river(p, w, H * 0.375, H * 1.04, {
          x0: 0.5 + (p.left ? 1 : -1) * r() * 0.3,
          x1: 0.5 + (r() - 0.5) * 0.44,
          sway: 0.18 + r() * 0.16,
          wN: 70 + r() * 55,
          pow: 1.45 + r() * 0.3,
        }),
        at = (y) => pts.reduce((a, b) => (Math.abs(b[1] - y) < Math.abs(a[1] - y) ? b : a));
      flow(p, pts);
      const N = 8 + ((r() * 4) | 0),
        beat = (r() * 3) | 0;
      for (let j = 0; j < N; j++) {
        const q = j / (N - 1),
          y = H * mix(0.395, 0.9, Math.pow(q, 1.3)),
          e = at(y),
          side = e[0] > W * 0.5 ? -1 : 1,
          wd = W * mix(0.22, 0.4, q),
          flip = (j + beat) % 3 === 2 ? -side : side,
          cx = e[0] + flip * (e[2] * 0.8 + wd * 0.9);
        p.ridge({
          cx,
          w: wd,
          h: H * mix(0.04, 0.135, q) * (0.8 + r() * 0.4),
          base: y,
          seed: m.id + j * 5.7,
          tone: mix(0.42, 0.92, q),
          pig: p.spec.pig,
          pig2: p.spec.pig2,
          sharp: mix(0.9, 0.5, q),
          mist: 0.95,
        });
        if (j % 3 === 1) {
          const k = mix(0.45, 1.2, q);
          for (let i = 0; i < 3; i++)
            p.pine(p.g, e[0] - flip * (e[2] + (40 + i * 34) * k), y + i * 4, 125 * k * (0.7 + r() * 0.5), r, (r() - 0.5) * 0.5);
          p.press(p.spec.pig, 1.2, box(p), 0.35);
        }
      }
      const e = at(H * 0.935),
        sd = e[0] > W * 0.5 ? -1 : 1,
        bk = (y, s, g) => {
          const q = at(H * y);
          return clamp((q[0] + s * (q[2] + g)) / W, 0.07, 0.93);
        };
      Dress.put(p, m, {
        gold: [0.52, d_],
        bloom: [bk(0.6, -sd, 90), 0.61, 0.085],
        red: [bk(0.735, sd, 110), 0.745, 0.105],
        grove: [bk(0.5, sd, 110), 0.5, 0.55],
        gate: [bk(0.845, -sd, 85), 0.85, 105],
        stones: [bk(0.945, -sd, 90), 0.965, 1],
        flowers: [bk(0.91, sd, 120), 0.975, 1.1],
      });
      pilgrim(p, clamp(e[0] + sd * (e[2] + 70), 60, W - 60), H * 0.945, 62, -sd);
      return p;
    },
    lanterns(m) {
      const NIGHT = [0.4, 0.5, 0.68],
        p = begin(m, { hz: 0.56, skyH: 0.92, sky: 0.92, moon: { y: 0.13, r: 0.056 }, glow: 0.8, y2: 0.5, near: 0.6 }),
        { r } = p;
      veiled(p, NIGHT, () => K.range(p, m.released, own(p, 23), p.spec.moon.x, 20, 0.545));
      p.m.paper = NIGHT;
      p.ridge({
        cx: W * (p.left ? 0.92 : 0.08),
        w: W * 0.62,
        h: H * 0.17,
        base: H * 0.6,
        seed: m.id,
        tone: 1.1,
        pig: P.indigo,
        pig2: P.indigo,
        sharp: 0.6,
        mist: 0.7,
      });
      p.ridge({
        cx: W * (p.left ? 0.1 : 0.9),
        w: W * 0.46,
        h: H * 0.09,
        base: H * 0.605,
        seed: m.id + 5,
        tone: 1.2,
        pig: P.indigo,
        pig2: P.indigo,
        sharp: 0.4,
        mist: 0.7,
      });
      const y0 = H * 0.606;
      for (let i = (y0 * W) | 0; i < W * H; i++) p.lift(i, ss(0, 10, i / W - y0), [0.8, 0.84, 0.88]);
      wash(p, P.indigo, (x, y) =>
        y < y0
          ? 0
          : (0.85 + (0.55 * (y - y0)) / (H - y0)) * (0.88 + 0.24 * noise(x * 0.006, y * 0.07)) * ss(0, 14, y - y0) +
            ss(0.6, 0.78, fbm(x * 0.005, y * 0.15, 3)) * 0.22 * ss(0, 60, y - y0),
      );
      const dd = p.left ? 1 : -1,
        uu = (v) => 0.5 + dd * v;
      p.m.paper = p.spec.paper = NIGHT;
      Dress.put(p, m, { gate: [uu(-0.27), 0.668, 92, 1.0], gold: [0.535, -dd], birds: [uu(-0.02), 0.33, 0.2] });
      const L = m.walks.map((w, i) => {
        const q = (i + 0.5) / m.walks.length,
          a = i * 2.399,
          z = Math.pow(q, 1.25),
          r = own(p, 200 + i);
        return [
          clamp(0.5 + Math.cos(a) * mix(0.4, 0.34, z) * Math.sqrt(0.35 + 0.65 * r()), 0.07, 0.93) * W,
          mix(H * 0.632, H * 0.93, z),
          mix(7, 34, z),
          r,
        ];
      });
      for (const [x, y, R, r] of L) {
        // paper lanterns set on the water
        for (let k = 0; k < 9; k++) {
          const Y = y + R * (1.5 + k * 1.05),
            a = 0.62 * Math.pow(1 - k / 9, 1.3),
            ww = R * (0.8 + r() * 0.8) * (1 + k * 0.1);
          for (let yy = Y | 0; yy < Math.min(H, Y + R * 0.42); yy++)
            for (let xx = Math.max(0, (x - ww) | 0); xx < Math.min(W, x + ww); xx++)
              p.lift(yy * W + xx, a * (1 - ss(0.5, 1, Math.abs(xx - x) / ww)) * Math.sin(Math.PI * clamp((yy - Y) / (R * 0.42))), [1, 0.76, 0.4]);
        }
        K.lantern(p, x, y, R * 2.1);
        const g = p.g;
        g.globalAlpha = 1;
        g.beginPath();
        g.roundRect(x - R * 0.52, y - R * 0.78, R * 1.04, R * 1.5, R * 0.16);
        g.fill();
        wipe(p, [1, 0.87, 0.58], 0.96, [x - R * 2, y - R * 2, x + R * 2, y + R * 2]);
        g.globalAlpha = 1;
        g.fillRect(x - R * 0.58, y - R * 0.86, R * 1.16, R * 0.1);
        g.fillRect(x - R * 0.66, y + R * 0.72, R * 1.32, R * 0.13);
        g.globalAlpha = 0.35;
        g.fillRect(x - R * 0.02, y - R * 0.78, R * 0.05, R * 1.5);
        p.press(P.sumi, 1.4, [x - R * 2, y - R * 2, x + R * 2, y + R * 2]);
      }
      const px = W * (p.left ? 0.8 : 0.2);
      p.ridge({ cx: px, w: W * 0.34, h: 34, base: H * 0.99, seed: 3, tone: 1.5, pig: P.sumi, pig2: P.sumi, sharp: 0.1, mist: 0.3 });
      const d_ = p.left ? 1 : -1,
        u_ = (v) => 0.5 + d_ * v;
      p.m.paper = p.spec.paper = [0.62, 0.68, 0.8];
      Dress.put(p, m, {
        bloom: [px / W + d_ * 0.13, 0.975, 0.115],
        red: [px / W + d_ * 0.13, 0.975, 0.115],
        grove: [px / W + d_ * 0.14, 0.975, 0.8],
        stones: [px / W - d_ * 0.12, 0.985, 0.9],
        flowers: [px / W + d_ * 0.06, 0.985, 1.1],
      });
      p.m.paper = p.spec.paper = [0.945, 0.942, 0.92];
      pilgrim(p, px, H * 0.972, 74, p.left ? -1 : 1);
      return p;
    },
    tree(m) {
      const p = begin(m, { hz: 0.62, skyH: 0.5, sky: 0.75, moon: { y: 0.235, r: 0.15 }, near: 0.74 }),
        { r } = p,
        x = W * (p.left ? 0.62 : 0.38),
        y = H * 0.765,
        h = H * 0.5,
        g = p.g,
        tips = [],
        earned = Dress.due(m),
        cold = (m.doy < 60 || m.doy > 335) && !earned.red && !earned.bloom,
        pig0 = earned.red ? Dress.RED : earned.bloom ? P.rose : m.doy > 255 && !cold ? P.rust : m.doy < 135 && !cold ? P.rose : p.spec.leaf;
      const d_ = p.left ? 1 : -1,
        u_ = (v) => 0.5 + d_ * v;
      if (m.released.length)
        Dress.far(p, m, 3, (j, r, N, up) => ({
          cx: W * (0.04 + 0.92 * ((j * 0.618 + 0.2) % 1)),
          w: W * 0.3,
          h: H * mix(0.045, 0.085, r()) * up,
          base: H * (0.655 + (0.01 * j) / N),
          seed: m.id + j * 4.7,
          tone: 0.3,
          pig: p.spec.pig,
          pig2: p.spec.pig2,
          sharp: 0.8,
        }));
      Dress.air(p, m, 0.655);
      Dress.put(p, m, { gold: [0.625, -d_] });
      const w = m.walks[0];
      if (home(m)) Marks.returning(p, home(m), W * (p.left ? 0.36 : 0.64), H * 0.9, W * 0.58, m.visits, { tilt: 0.27 });
      else if (w) lake(p, w, W * (p.left ? 0.34 : 0.66), H * 0.895, W * 0.5, { tilt: 0.26, deep: 0.35 });
      const D0 = p.left ? -1 : 1,
        roll = r(),
        kind = cold
          ? roll < 0.5
            ? 'bare'
            : 'pine'
          : m.doy < 135
            ? roll < 0.65
              ? 'broad'
              : 'willow'
            : m.doy <= 255
              ? roll < 0.34
                ? 'broad'
                : roll < 0.67
                  ? 'pine'
                  : 'willow'
              : roll < 0.5
                ? 'broad'
                : 'ginkgo',
        K2 = m.tree || (Dress.due(m).red || Dress.due(m).bloom ? 'broad' : Dress.due(m).grove ? 'pine' : kind);
      const roots = () => {
        for (let i = 0; i < 7; i++) brush(g, curve([x, y - h * 0.05], [x + (i - 3) * 13, y - 2], [x + (i - 3) * 34, y + 9 + r() * 6]), h * 0.022, 2);
      };
      if (K2 === 'pine') greatPine(p, x, y, h, D0, r, cold);
      else if (K2 === 'willow') greatWillow(p, x, y, h, D0, r);
      else {
        const pig = K2 === 'ginkgo' ? lerp(P.ochre, P.rust, 0.12) : pig0;
        if (K2 === 'ginkgo') upright(g, x, y, h, r, tips);
        else p.trunk(g, x, y, h * (0.92 + r() * 0.12), r, tips, -1.57 + D0 * (0.08 + r() * 0.22));
        roots();
        p.press(P.sumi, cold ? 1.2 : 1.05, box(p), 0.2);
        if (!cold) {
          const D = [
            [1, 0.085, 0.07, 0.045, 0.45],
            [2, 0.026, 0.08, 0.11, 0.55],
            [5, 0.008, 0.095, 0.55, 0.62],
          ];
          for (const [n, R, sp, a, st] of D) {
            for (const [tx, ty] of tips)
              for (let k = 0; k < n; k++) {
                const q = h * R * (0.45 + r() * 0.9);
                g.globalAlpha = a;
                g.beginPath();
                g.ellipse(tx + (r() + r() - 1) * h * sp, ty + (r() + r() - 1) * h * sp, q, q * 0.8, r() * 3, 0, 7);
                g.fill();
              }
            p.press(pig, st, box(p), 0.35);
            if (n === 2) {
              for (const [tx, ty] of tips)
                for (let k = 0; k < 3; k++) {
                  const q = h * 0.013 * (0.5 + r());
                  g.globalAlpha = 0.55;
                  g.beginPath();
                  g.ellipse(tx + (r() + r() - 1) * h * 0.085, ty + (r() + r() - 1) * h * 0.075 - h * 0.01, q, q * 0.8, r() * 3, 0, 7);
                  g.fill();
                }
              wipe(
                p,
                lerp(
                  p.spec.paper,
                  pig.map((v) => Math.exp(-v * 0.3)),
                  0.75,
                ),
                0.85,
                box(p),
              );
            }
          }
        }
      }
      p.ridge({
        cx: x,
        w: W * 0.44,
        h: 24,
        base: y + 22,
        seed: m.id + 2,
        tone: 0.85,
        pig: p.spec.pig,
        pig2: p.spec.pig2,
        sharp: 0.1,
        rough: 2,
        mist: 0.8,
      });
      const pig = K2 === 'ginkgo' ? lerp(P.ochre, P.rust, 0.12) : pig0;
      if (K2 === 'broad' || K2 === 'ginkgo') {
        for (let k = 0; k < 130; k++) {
          const q = r(),
            R = 2 + r() * 3.4,
            fall = r() < 0.3;
          g.globalAlpha = 0.65;
          g.beginPath();
          g.ellipse(x + (r() + r() - 1) * W * 0.46, fall ? y - r() * h * 0.5 : y + 10 + q * 60, R * 1.25, R * 0.7, r() * 3, 0, 7);
          g.fill();
        }
        p.press(pig, 0.9, box(p));
      }
      Dress.put(p, m, {
        gate: [u_(-0.36), 0.778, 92],
        stones: [u_(-0.24), 0.8, 0.9],
        flowers: [u_(-0.14), 0.815, 1.0],
        birds: [u_(-0.3), 0.43, 0.3],
      });
      pilgrim(p, x + (p.left ? -1 : 1) * 118, y + 22, 62, p.left ? 1 : -1);
      return p;
    },
    still(m) {
      const p = begin(m, { hz: 0.5, moon: { y: 0.235, r: 0.105 }, skyH: 0.46, y2: 0.4, glow: 0.62 }),
        { r } = p;
      K.range(p, m.released, own(p, 23), p.spec.moon.x, 20, 0.485);
      const g = p.g,
        sx = p.left ? 0.8 : 0.2;
      p.ridge({
        cx: sx * W,
        w: W * 0.4,
        h: H * 0.028,
        base: H * 0.505,
        seed: 4,
        tone: 0.85,
        pig: p.spec.pig,
        pig2: p.spec.pig2,
        sharp: 0.1,
        mist: 0.6,
      });
      for (let i = 0; i < 4; i++)
        p.pine(g, W * (sx + (i - 1.5) * 0.07 * (p.left ? -1 : 1)), H * 0.493, H * (0.115 - 0.017 * i + r() * 0.02), r, (r() - 0.5) * 0.5);
      p.press(p.spec.pig, 1.15, box(p));
      const d_ = p.left ? 1 : -1,
        u_ = (v) => 0.5 + d_ * v;
      Dress.air(p, m, 0.485);
      Dress.put(p, m, {
        gold: [0.418, -d_],
        birds: [u_(-0.05), 0.345, 0.2],
        bloom: [u_(0.1), 0.5, 0.075],
        red: [u_(0.02), 0.5, 0.085],
        gate: [u_(-0.12), 0.505, 74],
        grove: [u_(0.4), 0.497, 0.7],
      });
      const y0 = (H * 0.507) | 0,
        b = p.buf,
        src = b.slice(0, (y0 + 1) * W * 3),
        sat = clamp(m.walks.reduce((a, w) => a + w.sit, 0) / 120),
        pc = p.spec.paper; // the longer you sat, the clearer it holds
      for (let y = y0; y < H; y++)
        for (let x = 0; x < W; x++) {
          const d = y - y0,
            q = d / (H - y0),
            rp = (fbm(x * 0.01, y * 0.22, 2) - 0.5) * (2 + 60 * q) * mix(1.6, 0.55, sat),
            sy = clamp((y0 - 1 - d * 0.985 + (noise(x * 0.015, y * 0.6) - 0.5) * (2 + 14 * q)) | 0, 0, y0 - 1),
            sX = clamp((x + rp) | 0, 0, W - 1),
            k = (sy * W + sX) * 3,
            i = (y * W + x) * 3,
            a = mix(0.88, 0.42, q);
          for (let c = 0; c < 3; c++) b[i + c] = mix(pc[c], src[k + c], a);
          p.ink(i / 3, 0.07 + 0.1 * q + ss(0.64, 0.8, fbm(x * 0.004, y * 0.2, 3)) * 0.15 * ss(0.02, 0.3, q), p.spec.water);
        }
      p.refl = y0 + (y0 - p.spec.moon.y * H) / 0.985;
      mist(p, y0 + 1, 9, 0.55, 2);
      const rocks = m.id;
      p.m.paper = [0.8, 0.84, 0.87];
      for (let i = 0; i < 3; i++)
        p.ridge({
          cx: W * ((p.left ? 0.2 : 0.8) + (i - 1) * 0.055),
          w: 34 + 16 * (i === 1),
          h: 20 + 18 * (i === 1),
          base: H * (0.815 + 0.012 * i),
          seed: i * 3 + rocks,
          tone: 1.05,
          pig: p.spec.pig,
          pig2: p.spec.pig,
          sharp: 0.2,
          mist: 0.35,
        });
      p.ridge({
        cx: W * (p.left ? 0.74 : 0.26),
        w: W * 0.3,
        h: 22,
        base: H * 0.905,
        seed: 8,
        tone: 0.95,
        pig: p.spec.pig,
        pig2: p.spec.pig2,
        sharp: 0.1,
        mist: 0.5,
        rough: 2,
      });
      p.m.paper = pc;
      Dress.put(p, m, { stones: [u_(0.27), 0.902, 0.9], flowers: [u_(0.2), 0.905, 1.0] });
      pilgrim(p, W * (p.left ? 0.66 : 0.34), H * 0.893, 64, p.left ? -1 : 1);
      return p;
    },
    reeds(m) {
      const p = begin(m, { hz: 0.64, moon: { y: 0.27, r: 0.15 }, skyH: 0.58, y2: 0.56, glow: 1.2 }),
        { r, left } = p,
        dir = left ? 1 : -1,
        g = p.g,
        wind = clamp(K.med(m.walks.map((w) => w.wind)) / 12, 0.3, 1);
      const d_ = p.left ? 1 : -1,
        u_ = (v) => 0.5 + d_ * v;
      Dress.far(p, m, 4, (j, r, N, up) => ({
        cx: W * (0.1 + (0.84 * j) / (N - 1)),
        w: W * 0.3,
        h: H * mix(0.025, 0.055, r()) * up,
        base: H * 0.655,
        seed: j * 3.3 + 1,
        tone: 0.3,
        pig: p.spec.pig,
        pig2: p.spec.pig2,
        sharp: 0.5,
      }));
      Dress.air(p, m, 0.655);
      Dress.put(p, m, {
        gold: [0.585, -d_],
        birds: [u_(0.24), 0.36, 0.35],
        bloom: [u_(0.2), 0.69, 0.1],
        red: [u_(0.37), 0.695, 0.125],
        gate: [u_(0.05), 0.715, 84],
        grove: [u_(0.33), 0.668, 0.8],
      });
      const pts = river(p, m.walks[0], H * 0.67, H * 0.99, { sway: 0.3, wN: 70, x0: 0.5, x1: left ? 0.7 : 0.3 });
      flow(p, pts, { tone: 0.9 });
      for (let L = 0; L < 3; L++) {
        const n = [80, 46, 26][L],
          T = [0.42, 0.78, 1.25][L],
          hh = [0.2, 0.36, 0.62][L],
          y = H * [0.8, 0.93, 1.04][L],
          pl = [];
        for (let i = 0; i < n; i++) {
          let u = r();
          if (L) u = left ? 1 - Math.pow(u, 1.0 + L * 0.55) * (L === 2 ? 0.92 : 1) : Math.pow(u, 1.0 + L * 0.55) * (L === 2 ? 0.92 : 1);
          u = L === 2 ? (left ? 1 - u : u) * 0.98 - 0.03 : u;
          const h = H * hh * (0.55 + r() * 0.55) * (L === 2 ? mix(1, 0.5, left ? clamp(u) : 1 - clamp(u)) : 1),
            x = u * W,
            bend = h * mix(0.22, 0.62, wind) * (0.75 + r() * 0.5) * dir,
            P0 = [x, y],
            P2 = [x + bend, y - h],
            st = curve(P0, [x + bend * 0.12, y - h * 0.62], P2, 16);
          g.globalAlpha = 1;
          brush(g, st, [1.6, 3, 5.6][L], [0.6, 1, 1.6][L]);
          const lv = 2 + ((r() * 3) | 0);
          for (let k = 0; k < lv; k++) {
            const a = st[3 + ((r() * 9) | 0)],
              len = h * (0.2 + r() * 0.2);
            brush(
              g,
              curve(a, [a[0] + dir * len * 0.45, a[1] - len * 0.42], [a[0] + dir * len * (1 + wind * 0.2), a[1] + len * (0.02 + r() * 0.22)]),
              [1, 2, 3][L],
              0.3,
              [1.6, 4, 8][L],
            );
          }
          pl.push([P2, h, st[14]]);
        }
        p.press(L === 0 ? p.spec.pig2 : lerp(p.spec.leaf, p.spec.pig, 0.4), T, box(p));
        for (const [[x2, y2], h] of pl) {
          const len = h * 0.19;
          for (let k = 0; k < [16, 34, 80][L]; k++) {
            const q = r(),
              sx = x2 + dir * len * q * 0.75 - dir * len * 0.25,
              sy = y2 - len * 0.12 * Math.sin(q * 3) + q * q * len * 0.3,
              l2 = len * (0.18 + r() * 0.24);
            g.globalAlpha = 0.3 + r() * 0.4;
            brush(g, curve([sx, sy], [sx + dir * l2 * 0.6, sy - l2 * 0.1], [sx + dir * l2, sy + l2 * (0.1 + r() * 0.45)], 4), [0.7, 1.1, 2][L], 0.3);
          }
        }
        p.press(lerp(P.rust, P.ochre, 0.35), [0.55, 0.95, 1.35][L], box(p));
      }
      Dress.put(p, m, { stones: [u_(0.25), 0.838, 0.9], flowers: [u_(0.39), 0.85, 1.1] });
      pilgrim(p, W * (left ? 0.84 : 0.16), H * 0.815, 66, -dir);
      for (let i = 0; i < 90; i++) {
        const x = r() * W,
          y = H * (0.3 + r() * 0.42),
          l = 5 + r() * 12;
        g.globalAlpha = 0.5;
        brush(
          g,
          [
            [x, y],
            [x + dir * l, y - l * 0.25],
          ],
          1.4,
          0.4,
        );
      }
      p.press(P.rust, 0.7, box(p));
      return p;
    },
    rain(m) {
      const p = begin(m, {
          hz: 0.44,
          grey: 0.75,
          sky: 1.25,
          glow: 0.35,
          skyH: 0.36,
          moon: { y: 0.16, r: 0.052 },
          pigs: { pig: lerp(P.indigo, P.sumi, 0.35), pig2: P.slate, water: lerp(P.indigo, P.slate, 0.3) },
        }),
        { r, left } = p,
        g = p.g,
        d = left ? 1 : -1;
      wash(p, P.sumi, (x, y) => 0.85 * Math.pow(1 - ss(0, 0.2, y / H + (fbm(x * 0.004, y * 0.012, 3) - 0.5) * 0.16), 1.2));
      K.range(p, m.released, own(p, 23), p.spec.moon.x, 20, 0.43);
      for (let i = 0; i < 26; i++) {
        const x = r() * W,
          h = H * (0.035 + r() * 0.045);
        p.pine(g, x, H * 0.462, h, r, 0);
      }
      p.press(P.slate, 0.62, box(p));
      p.ridge({ cx: W * 0.5, w: W * 0.8, h: 14, base: H * 0.47, seed: 2, tone: 0.5, pig: P.slate, pig2: P.slate, sharp: 0.1, mist: 0.5 });
      const y0 = H * 0.475;
      wash(p, p.spec.water, (x, y) =>
        y < y0 ? 0 : ss(0, 16, y - y0) * (0.34 + (0.3 * (y - y0)) / (H - y0) + ss(0.55, 0.75, fbm(x * 0.006, y * 0.11, 3)) * 0.22),
      );
      const d_ = p.left ? 1 : -1,
        u_ = (v) => 0.5 + d_ * v;
      Dress.air(p, { ...m, walks: m.walks.filter((w) => w.cond !== 'rain') }, 0.45);
      p.due = Dress.due(m);
      Dress.put(p, m, {
        gold: [0.375, d_],
        birds: [u_(0.12), 0.3, 0.2],
        bloom: [u_(-0.3), 0.474, 0.07],
        red: [u_(-0.16), 0.474, 0.078],
        gate: [u_(0.28), 0.512, 82],
        grove: [u_(0.1), 0.47, 0.6],
      });
      const yb = H * (0.68 + r() * 0.06),
        xa = -40 - r() * 260 * (left ? 1 : 0),
        xb = W + 40 + r() * 260 * (left ? 0 : 1),
        rise = H * (0.075 + r() * 0.065),
        deck = (x) => yb - rise * Math.sin(Math.PI * clamp((x - xa) / (xb - xa))) + (x - W / 2) * 0.055 * d,
        B = [];
      for (let x = xa; x <= xb; x += 12) B.push(x);
      g.globalAlpha = 1;
      for (let k = 0; k < 6; k++) {
        const x = mix(xa, xb, (k + 0.5) / 6);
        for (const o of [-1, 1]) {
          g.lineWidth = 12;
          g.lineCap = 'butt';
          g.beginPath();
          g.moveTo(x + o * 17, deck(x));
          g.lineTo(x + o * 25, yb + 108);
          g.stroke();
        }
        g.lineWidth = 8;
        g.beginPath();
        g.moveTo(x - 34, yb + 20);
        g.lineTo(x + 34, yb + 14);
        g.stroke();
      }
      p.press(lerp(P.sumi, P.rust, 0.25), 1.15, box(p));
      for (let k = 0; k < 6; k++) {
        const x = mix(xa, xb, (k + 0.5) / 6);
        for (let j = 0; j < 8; j++) {
          const yy = yb + 116 + j * 15;
          g.globalAlpha = 0.5 * (1 - j / 8);
          g.lineWidth = 6;
          g.beginPath();
          g.moveTo(x - 32 + r() * 10, yy);
          g.lineTo(x + 30 - r() * 10, yy);
          g.stroke();
        }
      }
      p.press(P.sumi, 0.7, box(p));
      const band = (o, th, a) => {
        g.globalAlpha = a;
        g.beginPath();
        B.forEach((x, i) => g[i ? 'lineTo' : 'moveTo'](x, deck(x) + o));
        [...B].reverse().forEach((x) => g.lineTo(x, deck(x) + o + th));
        g.fill();
      };
      band(-6, 34, 1);
      wipe(p, [0.86, 0.78, 0.66], 0.92, box(p));
      band(-6, 34, 0.42);
      p.press(lerp(P.ochre, P.rust, 0.45), 0.9, box(p));
      band(22, 9, 1);
      band(-6, 4, 1);
      p.press(P.sumi, 1.3, box(p));
      pilgrim(p, W * (left ? 0.6 : 0.4), deck(W * (left ? 0.6 : 0.4)) - 2, 96, -d);
      band(-44, 7, 1);
      for (let x = xa; x < xb; x += 74) {
        g.globalAlpha = 1;
        g.fillRect(x, deck(x) - 52, 8, 52);
      }
      p.press(lerp(P.sumi, P.rust, 0.3), 1.2, box(p));
      if (Dress.due(m).stones || Dress.due(m).photos.length) {
        p.ridge({
          cx: W * u_(-0.36),
          w: W * 0.3,
          h: 38,
          base: H * 0.985,
          seed: 7,
          tone: 1.1,
          pig: p.spec.pig,
          pig2: p.spec.pig,
          sharp: 0.1,
          mist: 0.3,
        });
        Dress.put(p, m, { stones: [u_(-0.38), 0.968, 1], flowers: [u_(-0.27), 0.975, 1.1] });
      }
      const w = clamp(m.walks.length / 6, 0.4, 1);
      for (const [n, a, sl, pg] of [
        [330, 0.62, 0.2, P.sumi],
        [230, 0.5, 0.27, P.slate],
      ]) {
        for (let i = 0; i < n * w; i++) {
          const x = r() * W * 1.3 - W * 0.15,
            y = r() * H * 1.1 - 120,
            L = 150 + r() * 280;
          g.globalAlpha = 0.22 + r() * 0.4;
          g.lineCap = 'round';
          g.lineWidth = 0.7 + r() * 0.9;
          g.beginPath();
          g.moveTo(x, y);
          g.lineTo(x - d * L * sl, y + L);
          g.stroke();
        }
        p.press(pg, a, box(p));
      }
      return p;
    },
    snow(m) {
      const p = begin(m, { hz: 0.46, grey: 0.7, sky: 1.5, skyH: 0.95, moon: { y: 0.17, r: 0.074, pale: 1 }, glow: 0.35, stars: 0 }),
        { r, left } = p,
        g = p.g,
        wh = [0.975, 0.978, 0.972];
      wash(p, P.slate, (x, y) => 0.3 * (0.8 + 0.4 * fbm(x * 0.004, y * 0.01, 3)));
      const far = own(p, 23);
      m.released.forEach((w, j) => {
        const x = ((j * 0.618 + 0.2) % 1) * W;
        p.ridge({
          cx: x,
          w: W * 0.3,
          h: H * (0.06 + 0.06 * far()),
          base: H * 0.475,
          seed: j * 4.1 + 1,
          tone: 0.62,
          pig: P.slate,
          pig2: P.slate,
          sharp: 1.2,
          snow: 1.1,
        });
      });
      const N = 5,
        edges = [];
      for (let k = 0; k < N; k++) {
        const q = k / (N - 1),
          yb = H * mix(0.475, 0.86, Math.pow(q, 1.15)),
          A = H * mix(0.012, 0.045, q),
          f = r() * 9,
          top = (x) => yb + Math.sin((x / W) * 4.2 + f) * A + (fbm(x * 0.004 + f, k, 3) - 0.5) * A * 2;
        edges.push(top);
        for (let x = 0; x < W; x++) {
          const T = top(x),
            sl = (top(x + 70) - top(x - 70)) / 140;
          for (let y = Math.max(0, T | 0); y < H; y++) {
            const v = y - T,
              c = ss(-0.5, 1.5, v),
              i = y * W + x;
            p.lift(i, c * 0.97, wh);
            p.ink(
              i,
              c *
                ((0.05 + 0.3 * clamp(sl * (left ? 1.6 : -1.6) + 0.25)) * Math.exp(-v / (50 + 90 * q)) +
                  0.035 +
                  0.05 * ss(0.5, 0.8, fbm(x * 0.006, y * 0.02, 3))),
              lerp(P.indigo, P.slate, 0.4),
            );
          }
        }
        const nT = [9, 6, 3, 1, 0][k];
        for (let i = 0; i < nT; i++) {
          const cl = (left ? 0.74 : 0.26) + (i / Math.max(1, nT) - 0.5) * mix(1.1, 0.3, q),
            x = clamp(cl + (r() - 0.5) * 0.1, 0.05, 0.95) * W,
            h = H * mix(0.055, 0.25, q) * (0.75 + r() * 0.4),
            y = top(x) + 4;
          const s0 = r;
          p.pine(g, x, y, h, r, (r() - 0.5) * 0.3);
          p.press(lerp(P.sumi, P.indigo, 0.4), mix(0.75, 1.35, q), [x - h, y - h * 1.3, x + h, y + 8]);
          for (let c = 0; c < 11; c++) {
            const z = 0.36 + (0.62 * c) / 10,
              sp = h * 0.22 * (1.12 - z * 0.85),
              n = 5;
            for (let j = 0; j < n; j++) {
              g.globalAlpha = 0.9;
              g.beginPath();
              g.ellipse(
                x + (r() * 2 - 1) * sp * 1.1,
                y - z * h - h * 0.018 + (r() - 0.5) * h * 0.02,
                sp * (0.16 + r() * 0.2),
                h * 0.01 * (0.7 + r()),
                (r() - 0.5) * 0.3,
                0,
                7,
              );
              g.fill();
            }
          }
          wipe(p, wh, 0.95, [x - h, y - h * 1.3, x + h, y + 8]);
        }
      }
      const d_ = p.left ? 1 : -1,
        u_ = (v) => 0.5 + d_ * v;
      Dress.air(p, m, 0.465);
      Dress.put(p, m, {
        gold: [0.415, -d_],
        birds: [u_(-0.1), 0.3, 0.2],
        bloom: [u_(0.33), 0.775, 0.13],
        red: [u_(-0.33), 0.845, 0.155],
        gate: [u_(-0.28), 0.64, 92],
        grove: [u_(-0.36), 0.585, 0.8],
        stones: [u_(0.2), 0.905, 1],
      });
      const pts = river(p, m.walks[0], H * 0.6, H * 0.985, { x0: left ? 0.4 : 0.6, x1: left ? 0.56 : 0.44, sway: 0.2, pow: 1.4 });
      for (let i = 8, sd = 1; i < 158; i += Math.max(2, 7 - i / 26) | 0, sd = -sd) {
        const [x, y] = pts[i],
          s = mix(0.18, 1, i / 160);
        if (i < 14 || y > H * 0.955) continue;
        g.globalAlpha = 0.8;
        g.beginPath();
        g.ellipse(x + sd * 9 * s, y, 8 * s, 4.4 * s, 0, 0, 7);
        g.fill();
      }
      p.press(lerp(P.indigo, P.slate, 0.5), 0.62, box(p));
      pilgrim(p, pts[13][0], pts[13][1] + 2, 44, left ? 1 : -1);
      for (let i = 0; i < 900; i++) K.dot(p, r() * W, r() * H * 0.97, 0.6 + Math.pow(r(), 5) * 6, 0.55 + r() * 0.4, [0.99, 0.99, 0.985]);
      return p;
    },
    meadow(m) {
      const p = begin(m, { hz: 0.33, moon: { y: 0.125, r: 0.064 }, skyH: 0.33 }),
        { r, left } = p,
        g = p.g,
        pal = m.walks
          .flatMap((w) => w.photos)
          .map((c) => {
            const key = [...c[0], ...c[1]].reduce((a, v) => (a * 31 + Math.round(v)) % 1000003, 0),
              r = rng(key);
            return { c1: lerp(K.pigment(c[0]), P.slate, 0.16), c2: K.pigment(c[1]), pale: c[0].reduce((a, b) => a + b) > 600, key, kind: (r() * 3) | 0, at: [r() * 200, r() * 200] };
          });
      // Each bloom drifts through the meadow on its own, and a flower takes the color of the strongest one there.
      const strongest = (x, y, L) => {
        let best = -1,
          top = -1;
        pal.forEach(({ at }, j) => {
          const v = noise(x * 0.006 + L * 3 + at[0], y * 0.004 + at[1]);
          if (v > top) (top = v), (best = j);
        });
        return best;
      };
      const d_ = p.left ? 1 : -1,
        u_ = (v) => 0.5 + d_ * v;
      Dress.far(p, m, 5, (j, r, N, up) => ({
        cx: W * (0.05 + (0.96 * j) / (N - 1)),
        w: W * 0.28,
        h: H * mix(0.03, 0.07, r()) * up,
        base: H * 0.345,
        seed: j * 3.7,
        tone: 0.36,
        pig: p.spec.pig,
        pig2: p.spec.pig2,
        sharp: 0.6,
      }));
      wash(p, p.spec.leaf, (x, y) =>
        y < H * 0.35 ? 0 : ss(H * 0.35, H * 0.42, y) * (0.1 + 0.3 * ss(0.35, 1, y / H)) * (0.6 + 0.8 * fbm(x * 0.005, y * 0.012, 4)),
      );
      const pts = river(p, m.walks.at(-1), H * 0.355, H * 0.72, { x0: left ? 0.6 : 0.4, x1: left ? 0.32 : 0.68, sway: 0.18, wN: 34 });
      flow(p, pts);
      const by = pts.reduce((a, b) => (Math.abs(b[1] - H * 0.445) < Math.abs(a[1] - H * 0.445) ? b : a));
      Dress.air(p, m, 0.345);
      Dress.put(p, m, {
        gold: [0.278, -d_],
        birds: [u_(-0.05), 0.225, 0.16],
        bloom: [u_(-0.2), 0.412, 0.075],
        red: [u_(-0.36), 0.425, 0.095],
        gate: [u_(0.33), 0.408, 66],
        grove: [u_(0.38), 0.385, 0.55],
        stones: [u_(0.26), 0.44, 0.7],
      });
      pilgrim(p, by[0] + (left ? 62 : -62), H * 0.447, 46, left ? -1 : 1);
      const bloom = (x, y, R, a, kind) => {
        const r = rng((x * 131 + y * 17) | 0);
        const n = kind === 0 ? 5 : kind === 1 ? 13 : 6,
          sq = 0.55 + 0.35 * r();
        for (let k = 0; k < n; k++) {
          const t = a + (k * 6.283) / n + (r() - 0.5) * 0.2,
            d = R * (kind === 1 ? 0.62 : 0.48);
          g.beginPath();
          g.ellipse(
            x + Math.cos(t) * d,
            y + Math.sin(t) * d * sq,
            R * (kind === 1 ? 0.42 : 0.5),
            R * (kind === 1 ? 0.13 : 0.36),
            Math.atan2(Math.sin(t) * sq, Math.cos(t)),
            0,
            7,
          );
          g.fill();
        }
        return sq;
      };
      for (let L = 0; L < 5; L++) {
        const q = L / 4,
          n = [260, 170, 90, 40, 17][L],
          y0 = [0.4, 0.5, 0.62, 0.8, 1.0][L],
          y1 = [0.5, 0.64, 0.82, 1.0, 1.16][L],
          F = [];
        for (let i = 0; i < n; i++) {
          const x = r() * W,
            y = H * mix(y0, y1, r()),
            h = H * mix(0.012, 0.34, Math.pow(q, 1.5)) * (0.65 + r() * 0.6),
            b = (r() - 0.5) * h * 0.28,
            R = mix(3, 52, Math.pow(q, 1.6)) * (0.65 + r() * 0.6);
          g.globalAlpha = 0.9;
          brush(g, curve([x, y], [x - b * 0.3, y - h * 0.6], [x + b, y - h]), mix(0.6, 4, q), mix(0.4, 2, q));
          if (L > 1)
            for (let k = 0; k < 2; k++) {
              const z = 0.2 + r() * 0.4,
                d = r() < 0.5 ? -1 : 1,
                l = h * 0.26;
              brush(g, curve([x, y - h * z], [x + d * l * 0.4, y - h * z - l * 0.7], [x + d * l * 0.8, y - h * z - l * 0.6]), 1, 0.4, mix(2, 11, q));
            }
          F.push([x + b, y - h, R, r() * 6, strongest(x, y, L)]);
        }
        for (let i = 0; i < n * 2.2; i++) {
          const x = r() * W,
            y = H * mix(y0, y1, r()),
            h = H * mix(0.012, 0.2, Math.pow(q, 1.4)) * (0.5 + r() * 0.7);
          g.globalAlpha = 0.55;
          brush(g, curve([x, y], [x, y - h * 0.6], [x + (r() - 0.5) * h * 0.6, y - h]), mix(0.7, 4, q), 0.3);
        }
        p.press(p.spec.leaf, mix(0.55, 1.05, q), box(p));
        pal.forEach(({ c1, c2, pale, key, kind }, j) => {
          const mine = F.filter((f) => f[4] === j),
            r = own(p, key + L);
          if (!mine.length) return;
          const st = [];
          for (const [x, y, R, a] of mine) {
            g.globalAlpha = 1;
            st.push([x, y, R, a, 0]);
            bloom(x, y, R, a, kind);
          }
          wipe(p, p.spec.paper, 0.9, box(p));
          for (const [x, y, R, a] of mine) {
            g.globalAlpha = 0.34;
            bloom(x, y, R * 1.02, a, kind);
            g.globalAlpha = 0.26;
            bloom(x, y, R * 0.72, a + 0.3, kind);
          }
          p.press(c1, pale ? 0.55 : 0.95, box(p), 0.3);
          for (const [x, y, R] of mine) {
            g.globalAlpha = 0.9;
            for (let k = 0; k < (L > 2 ? 14 : 2); k++) {
              g.beginPath();
              g.arc(x + (r() + r() - 1) * R * 0.24, y + (r() + r() - 1) * R * 0.18, Math.max(0.7, R * 0.055), 0, 7);
              g.fill();
            }
          }
          p.press(c2, 1.5, box(p), 0.2);
        });
      }
      return p;
    },
    gates(m) {
      const p = begin(m, { hz: 0.47, moon: { x: 0.5, y: 0.19, r: 0.072 }, skyH: 0.5, sky: 0.7 }),
        { left } = p,
        g = p.g,
        n = clamp(m.walks.length, 3, 12),
        D = left ? 1 : -1,
        vy = H * 0.5;
      let r = p.r;
      m.avenue = 1;
      const d_ = p.left ? 1 : -1,
        u_ = (v) => 0.5 + d_ * v;
      if (m.released.length) K.range(p, m.released, own(p, 23), p.spec.moon.x, 20, 0.495);
      Dress.air(p, m, 0.49);
      Dress.put(p, m, { birds: [0.5, 0.315, 0.1], gold: [0.445, d_] });
      const at = (z) => ({ s: 1 / (1 + z * 0.62), x: W * (0.5 + D * 0.045 * Math.sin(z * 0.55)), y: vy + (H * 0.43) / (1 + z * 0.62) });
      const cedar = (x, y, h, wd, dark) => {
        const bb = [x - h * 0.5, 0, x + h * 0.5, y + wd];
        g.globalAlpha = 1;
        brush(
          g,
          [
            [x, y],
            [x + wd * 0.05, y - h * 0.5],
            [x, y - h * 0.9],
          ],
          wd * 0.72,
          1,
        );
        for (let k = 0; k < 5; k++)
          brush(
            g,
            curve([x + (k - 2) * wd * 0.11, y - wd * 0.3], [x + (k - 2) * wd * 0.24, y], [x + (k - 2) * wd * 0.46, y + wd * 0.12]),
            wd * 0.18,
            1,
          );
        wipe(p, p.spec.paper, 0.8, bb);
        g.globalAlpha = 0.8;
        brush(
          g,
          [
            [x, y],
            [x + wd * 0.05, y - h * 0.5],
            [x, y - h * 0.9],
          ],
          wd * 0.72,
          1,
        );
        for (let k = 0; k < 5; k++)
          brush(
            g,
            curve([x + (k - 2) * wd * 0.11, y - wd * 0.3], [x + (k - 2) * wd * 0.24, y], [x + (k - 2) * wd * 0.46, y + wd * 0.12]),
            wd * 0.18,
            1,
          );
        g.globalAlpha = 1;
        for (let k = 0; k < 9; k++) {
          const o = (k / 8 - 0.5) * wd * 0.6;
          brush(
            g,
            [
              [x + o, y - r() * wd],
              [x + o * 0.8 + r() * 3, y - h * 0.4],
            ],
            0.8 + wd * 0.025,
            0.5,
          );
        }
        p.press(lerp(P.sumi, P.rust, 0.42), dark * 0.85, bb, 0.25);
        const T = 15,
          side = (d) => {
            const o = [];
            for (let c = 0; c <= T; c++) {
              const z = 1 - (c / T) * 0.7,
                sp = h * 0.155 * Math.pow(c / T, 0.72) * (0.82 + r() * 0.36) * (1 - 0.82 * ss(0.8, 1, c / T)),
                Y = y - h * z;
              o.push([x + d * sp, Y + h * 0.03], [x + d * sp * 0.62, Y + h * 0.034]);
            }
            return o;
          },
          a = side(-1),
          b = side(1);
        for (const [al, m] of [
          [1, 'w'],
          [0.62, 'i'],
        ]) {
          g.globalAlpha = al;
          g.beginPath();
          g.moveTo(x, y - h * 1.01);
          a.forEach((q) => g.lineTo(...q));
          [...b].reverse().forEach((q) => g.lineTo(...q));
          g.closePath();
          g.fill();
          m === 'w' ? wipe(p, p.spec.paper, 0.85, bb) : p.press(lerp(K.matsu, P.sumi, 0.3), dark * 0.85, bb, 0.45);
        }
        for (let c = 0; c < T * 2; c++) {
          const z = 1 - ((c + r()) / (T * 2)) * 0.7,
            Y = y - h * z;
          if (Y < -40) continue;
          const u = (1 - z) / 0.7,
            sp = h * 0.165 * Math.pow(u, 0.72) * (1 - 0.7 * ss(0.82, 1, u));
          for (let k = 0; k < 13; k++) {
            const o = r() * 2 - 1,
              X = x + o * sp,
              L = h * (0.016 + r() * 0.026),
              dy = Math.abs(o) * sp * 0.22;
            g.globalAlpha = 0.35 + r() * 0.5;
            brush(g, curve([X - o * L, Y + dy], [X, Y + dy + L * 0.15], [X + o * L, Y + dy + L * 0.75], 3), Math.max(0.8, h * 0.0052), 0.5);
          }
        }
        p.press(lerp(K.matsu, P.sumi, 0.42), dark, bb, 0.35);
      };
      for (let i = n - 1; i >= 0; i--) {
        r = own(p, 100 + i);
        const a = at(i + 0.35),
          b = at(i),
          q = 1 - i / n;
        for (const sd of [-1, 1])
          for (const o of [1.02, 1.55]) {
            const x = a.x + sd * a.s * W * o * 0.5;
            if (x < -160 || x > W + 160) continue;
            cedar(x + (r() - 0.5) * 40 * a.s, a.y + 4, H * 1.1 * a.s * (0.85 + r() * 0.3), 86 * a.s, mix(0.4, 1.05, q));
          }
        g.globalAlpha = 1;
        const c = at(Math.max(-0.6, i - 1));
        g.beginPath();
        g.moveTo(b.x - b.s * W * 0.19, b.y);
        g.lineTo(b.x + b.s * W * 0.19, b.y);
        g.lineTo(c.x + c.s * W * 0.19, c.y);
        g.lineTo(c.x - c.s * W * 0.19, c.y);
        g.fill();
        wipe(p, p.spec.paper, 0.75, box(p));
        for (let k = 0; k < 5; k++) {
          const e = at(i - k / 5);
          g.globalAlpha = 0.35 + r() * 0.3;
          brush(
            g,
            [
              [e.x - e.s * W * 0.185, e.y + r() * 3],
              [e.x + r() * 20, e.y + 2],
              [e.x + e.s * W * 0.185, e.y + r() * 3],
            ],
            2.6 * e.s + 0.5,
            1.4 * e.s + 0.3,
          );
        }
        p.press(P.sumi, 0.75, box(p));
        gateIn(p, b.x, b.y, H * 0.485 * b.s, mix(0.5, 0.92, q));
        if (i > 0) mist(p, b.y - 10, H * 0.055 * b.s + 12, 0.4, i * 3);
        if (i === 1) {
          const e = at(0.45);
          Dress.put(p, m, {
            red: [u_(0.33), 0.955, 0.15],
            bloom: [u_(-0.33), 0.955, 0.15],
            stones: [u_(0.2), 0.935, 0.95],
            flowers: [u_(-0.21), 0.955, 1.1],
          });
          pilgrim(p, e.x + D * 34, e.y, 92, -D);
        }
      }
      return p;
    },
    flock(m) {
      const p = begin(m, { hz: 0.82, skyH: 0.8, moon: { y: 0.3, r: 0.095, x: m.id % 2 ? 0.68 : 0.3 }, y2: 0.7, glow: 1.25, near: 0.85 }),
        g = p.g,
        left = p.spec.moon.x < 0.5,
        D = left ? 1 : -1,
        mins = m.walks.reduce((a, w) => a + w.talk, 0),
        n = Math.min(3200, (mins * 8) | 0);
      let r = own(p, 29);
      const jit = (x, y, k = 0.1) => [clamp((left ? x : 1 - x) + (r() - 0.5) * k * 1.6, 0.06, 0.94), y + (r() - 0.5) * k],
        S = [
          [jit(0.92, 0.13), jit(0.55, 0.2), jit(0.7, 0.4), jit(0.36, 0.55), jit(0.16, 0.62)],
          [jit(0.6, 0.1), jit(0.88, 0.22), jit(0.62, 0.36), jit(0.78, 0.52), jit(0.42, 0.64)],
          [jit(0.2, 0.6), jit(0.46, 0.66), jit(0.84, 0.52), jit(0.8, 0.28), jit(0.52, 0.13)],
        ][(r() * 3) | 0],
        pos = (t) => {
          const u = t * 4,
            i = Math.min(3, u | 0),
            f = u - i,
            c = (k) => S[clamp(k, 0, 4)],
            h = (j) => {
              const a = c(i - 1)[j],
                b = c(i)[j],
                d = c(i + 1)[j],
                e = c(i + 2)[j];
              return 0.5 * (2 * b + (d - a) * f + (2 * a - 5 * b + 4 * d - e) * f * f + (3 * b - a - 3 * d + e) * f * f * f);
            };
          return [h(0) * W, h(1) * H];
        };
      for (let i = 0; i < n; i++) {
        const t = r(),
          [x, y] = pos(t),
          [x2, y2] = pos(Math.min(1, t + 0.02)),
          a = Math.atan2(y2 - y, x2 - x),
          wd = 26 + 110 * Math.pow(Math.sin(Math.PI * clamp(t * 1.04)), 1.3) * (0.55 + 0.9 * noise(t * 7 + m.id, 2)),
          o = ((r() + r() + r() - 1.5) / 1.5) * wd * 1.35,
          al = (r() - 0.5) * 60,
          X = x - Math.sin(a) * o + Math.cos(a) * al,
          Y = y + Math.cos(a) * o * 0.8 + Math.sin(a) * al,
          k = (2.6 + 3.6 * r()) * mix(0.75, 1.35, t);
        g.lineCap = 'round';
        const tilt = a * 0.25;
        for (const d of [-1, 1]) {
          g.globalAlpha = 0.65 + r() * 0.35;
          g.lineWidth = k * 0.3;
          g.beginPath();
          g.moveTo(X, Y);
          g.quadraticCurveTo(X + d * k * 0.5, Y - k * 0.65, X + d * k * Math.cos(tilt), Y - k * 0.05 + d * k * Math.sin(tilt));
          g.stroke();
        }
      }
      p.press(P.sumi, 1.2, box(p));
      r = p.r;
      const u_ = (v) => 0.5 + D * v;
      Dress.far(p, m, 5, (j, r, N, up) => ({
        cx: W * (0.02 + j / (N - 1)),
        w: W * 0.28,
        h: H * mix(0.02, 0.05, r()) * up,
        base: H * (0.825 + (0.016 * j) / (N - 1)),
        seed: j * 5.1,
        tone: 0.5,
        pig: p.spec.pig,
        pig2: p.spec.pig2,
        sharp: 0.5,
      }));
      Dress.air(p, m, 0.825);
      Dress.put(p, m, {
        gold: [0.775, -D],
        bloom: [u_(-0.38), 0.868, 0.07],
        red: [u_(-0.24), 0.866, 0.08],
        gate: [u_(0.02), 0.872, 66],
        grove: [u_(-0.42), 0.862, 0.55],
      });
      if (home(m)) Marks.returning(p, home(m), W * (left ? 0.36 : 0.64), H * 0.925, W * 0.5, m.visits, { tilt: 0.17 });
      else if (m.walks[0]) flow(p, river(p, m.walks[0], H * 0.845, H * 1.01, { sway: 0.26, wN: 60, pow: 1.4 }));
      const sx = left ? 0.82 : 0.18;
      p.ridge({ cx: sx * W, w: W * 0.36, h: 26, base: H * 0.915, seed: 6, tone: 0.95, pig: p.spec.pig, pig2: p.spec.pig2, sharp: 0.1, mist: 0.6 });
      for (let i = 0; i < 3; i++) p.pine(g, W * (sx + (i - 1) * 0.075), H * 0.902, H * (0.1 + r() * 0.035), r, (r() - 0.5) * 0.6);
      p.press(p.spec.pig, 1.3, box(p));
      Dress.put(p, m, { stones: [sx + D * 0.1, 0.925, 0.8], flowers: [sx - D * 0.1, 0.93, 0.9] });
      pilgrim(p, W * (sx - D * 0.2), H * 0.912, 52, -D);
      return p;
    },
  };
  const NAMES = {
    range: 'High range',
    lakes: 'Lake country',
    river: 'River valley',
    lanterns: 'Night of lanterns',
    tree: 'One great tree',
    still: 'Still water',
    reeds: 'Reeds in wind',
    rain: 'Bridge in rain',
    snow: 'Snowfield',
    meadow: 'Flower meadow',
    gates: 'Avenue of gates',
    flock: 'The great flock',
  };
  function finish(p, m) {
    const b = p.buf,
      pc = p.spec.paper,
      mo = p.spec.moon,
      R = mo.r * W,
      ry = p.refl;
    if (m.rule === 'blue')
      for (let i = 0; i < W * H; i++) {
        const k = i * 3,
          d = -Math.log(clamp((b[k] / pc[0]) * 0.36 + (b[k + 1] / pc[1]) * 0.44 + (b[k + 2] / pc[2]) * 0.2, 0.03, 1)),
          hat = ss(0.26, 0.42, b[k] - b[k + 1]) * ss(0.26, 0.42, b[k] - b[k + 2]);
        const c = [pc[0] * Math.exp(-d * 1.75), pc[1] * Math.exp(-d * 1.02), pc[2] * Math.exp(-d * 0.42)];
        if (hat && Math.hypot((i % W) - p.at[0], ((i / W) | 0) - p.at[1]) < p.at[2] * 1.2) continue;
        b[k] = c[0];
        b[k + 1] = c[1];
        b[k + 2] = c[2];
      }
    if (m.rule === 'eclipse')
      for (let y = 0; y < H; y++)
        for (let x = 0; x < W; x++) {
          const k = (y * W + x) * 3,
            T = (b[k] / pc[0]) * 0.36 + (b[k + 1] / pc[1]) * 0.44 + (b[k + 2] / pc[2]) * 0.2,
            near = Math.hypot(x - p.at[0], y - p.at[1]) < p.at[2] * 1.2,
            hat = near ? ss(0.26, 0.42, b[k] - b[k + 1]) : 0;
          if (hat > 0.5) continue;
          const d = Math.pow(clamp(1 - T), 0.85) * 1.18,
            lf = lf2(x, y),
            g = clamp(d * (0.78 + 0.44 * noise(x * 0.5, y * 0.5))),
            dist = Math.hypot(x - mo.x * W, y - mo.y * H),
            ins = 1 - ss(R - 1.4, R + 1.4, dist),
            mare = ss(0.46, 0.72, fbm(x * 0.017 + 3, y * 0.017 + 9, 4)),
            sh = ss(-R * 0.9, R * 0.9, (x - mo.x * W) * 0.7 + (y - mo.y * H) * 0.7),
            cu = [0.8 - 0.42 * sh - mare * 0.1, 0.36 - 0.22 * sh - mare * 0.06, 0.2 - 0.12 * sh - mare * 0.03],
            halo = 0.1 * Math.exp(-Math.max(0, dist - R) / (R * 0.9)) * (1 - ins);
          if (ry) {
            const e = Math.hypot(x + (fbm(x * 0.01, y * 0.22, 2) - 0.5) * 40 - mo.x * W, y - ry);
            if (e < R + 2 && g < 0.5) {
              const a = (1 - ss(R - 2, R + 2, e)) * 0.55;
              for (let c = 0; c < 3; c++) b[k + c] = mix([0.052, 0.05, 0.058][c], [0.74, 0.31, 0.17][c], a) + g * 0.5 * [0.9, 0.7, 0.36][c];
              continue;
            }
          }
          const blk = [0.052, 0.05, 0.058],
            gold = [0.9 * lf, 0.7 * lf, 0.36 * lf];
          for (let c = 0; c < 3; c++) {
            let v = mix(blk[c] + halo * [1, 0.42, 0.2][c], gold[c], g);
            b[k + c] = ins && T > 0.3 && g < 0.55 ? mix(v, cu[c], ins) : v;
          }
        }
    return p;
  }
  const PERCH = {
    range: (d) => [0.5 + d * 0.24, 0.955],
    lakes: (d) => [0.5 - d * 0.06, 0.985],
    river: (d, p) => [p.at[0] / W + (p.at[0] < W / 2 ? 0.58 : -0.58), 0.965],
    lanterns: (d, p) => [p.at[0] / W + (p.at[0] < W / 2 ? -0.1 : 0.1), 0.985],
    tree: (d) => [0.5 + d * 0.29, 0.782],
    still: (d) => [0.5 + d * 0.34, 0.902],
    reeds: (d) => [0.5 + d * 0.2, 0.955],
    rain: (d) => [0.5 + d * 0.33, 0.966],
    snow: (d) => [0.5 - d * 0.22, 0.885],
    meadow: (d) => [0.5 - d * 0.3, 0.445],
    gates: (d) => [0.5 - d * 0.13, 0.955],
    flock: (d, p) => [p.at[0] / W + (p.at[0] < W / 2 ? -0.1 : 0.1), 0.916],
  };
  const perch = (k, p) => {
    const d = p.left ? 1 : -1,
      [x, y] = PERCH[k](d, p);
    if (k === 'rain')
      p.ridge({ cx: x * W, w: W * 0.3, h: 40, base: H * 0.985, seed: 5, tone: 1.2, pig: p.spec.pig, pig2: p.spec.pig, sharp: 0.1, mist: 0.3 });
    return [clamp(x, 0.1, 0.9) * W, y * H];
  };
  const lf2 = (x, y) => 0.88 + 0.16 * noise(x * 0.03, y * 0.06) + 0.06 * noise(x * 0.7, y * 0.7);
  const bare = (m) => {
    const p = begin(m, { hz: 0.62, skyH: 0.56, moon: { x: m.id % 2 ? 0.64 : 0.36, y: 0.3, r: 0.135 }, y2: 0.5 });
    p.at = [-1e4, 0, 1];
    return p;
  };
  return {
    perch,
    paint: (k, m) => {
      const p = m.rule === 'none' ? bare(m) : S[k](m);
      if (m.visitor) Marks.visit(p, m.visitor, k);
      return m.rule && m.rule !== 'none' ? finish(p, m) : p;
    },
    NAMES,
    kit: { lake, islet, veiled, gateIn, begin, wipe, brush, curve, mist, wash, pilgrim, flow, river, box, RED },
  };
})();
