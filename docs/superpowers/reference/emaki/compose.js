// Sky and season pigments, and the marks several scenes share.
const Compose = (() => {
  const { W, H, PIG, clamp, ss, mix, noise, fbm, rng, Painting } = Emaki;
  const lerp = (a, b, t) => a.map((x, i) => mix(x, b[i], t));
  const along = (keys, x) => {
    let i = 0;
    while (i < keys.length - 2 && x > keys[i + 1][0]) i++;
    const [a, A] = keys[i],
      [b, B] = keys[i + 1],
      t = clamp((x - a) / (b - a)),
      o = {};
    for (const k in A) o[k] = Array.isArray(A[k]) ? lerp(A[k], B[k], t) : mix(A[k], B[k], t);
    return o;
  };
  const matsu = [1.12, 0.58, 0.86],
    P = PIG;
  // the year grinds the ground pigments
  const W0 = { pig: lerp(P.indigo, P.sumi, 0.15), pig2: P.slate, water: P.indigo, leaf: P.indigo, air: P.plum, high: P.indigo },
    SP = { pig: lerp(P.sumi, P.moss, 0.45), pig2: P.moss, water: P.mizu, leaf: lerp(P.sumi, P.moss, 0.4), air: P.rose, high: P.mizu },
    SU = {
      pig: lerp(matsu, P.sumi, 0.22),
      pig2: lerp(P.mizu, P.moss, 0.5),
      water: lerp(P.mizu, P.indigo, 0.4),
      leaf: lerp(matsu, P.sumi, 0.3),
      air: lerp(P.ochre, P.rust, 0.25),
      high: lerp(P.indigo, P.mizu, 0.45),
    },
    AU = {
      pig: lerp(P.indigo, P.sumi, 0.25),
      pig2: P.rust,
      water: lerp(P.indigo, P.slate, 0.4),
      leaf: lerp(P.sumi, P.rust, 0.3),
      air: lerp(P.rust, P.rose, 0.3),
      high: lerp(P.slate, P.indigo, 0.5),
    };
  const YEAR = [
    [-15, W0],
    [40, W0],
    [105, SP],
    [150, SP],
    [185, SU],
    [235, SU],
    [285, AU],
    [318, AU],
    [350, W0],
    [400, W0],
  ];
  // the sun's true height while walking mixes the sky
  const SKY = [
    [-24, { top: P.indigo, d: 1.95, h: 0.66, low: P.plum, d2: 0.1, dust: 1 }],
    [-13, { top: P.indigo, d: 1.55, h: 0.6, low: P.plum, d2: 0.38, dust: 0.75 }],
    [-6, { top: lerp(P.indigo, P.plum, 0.25), d: 1.02, h: 0.5, low: lerp(P.rose, P.plum, 0.25), d2: 0.52, dust: 0.2 }],
    [-1, { top: P.slate, d: 0.6, h: 0.42, low: lerp(P.rose, P.rust, 0.35), d2: 0.62, dust: 0 }],
    [5, { top: lerp(P.slate, P.mizu, 0.4), d: 0.44, h: 0.38, low: lerp(P.rust, P.ochre, 0.55), d2: 0.56, dust: 0 }],
    [14, { top: lerp(P.mizu, P.indigo, 0.4), d: 0.46, h: 0.38, low: P.ochre, d2: 0.42, dust: 0 }],
    [40, { top: lerp(P.indigo, P.mizu, 0.5), d: 0.62, h: 0.42, low: P.ochre, d2: 0.14, dust: 0 }],
    [80, { top: lerp(P.indigo, P.mizu, 0.4), d: 0.72, h: 0.44, low: P.mizu, d2: 0.1, dust: 0 }],
  ];
  const clean = (a, k = 0.7) => {
    const lo = Math.min(...a) * k,
      b = a.map((x) => x - lo),
      m = Math.max(...b) || 1;
    return b.map((x) => clamp((x / m) * 1.05, 0.04, 1.3));
  };
  const pigment = ([r, g, b]) => {
    const a = [r, g, b].map((c, i) => -Math.log(clamp(c / [245, 238, 226][i], 0.06, 0.97))),
      m = Math.max(...a);
    return clean(
      a.map((x) => x / m),
      0.8,
    );
  };
  const med = (a) => {
    a = [...a].sort((x, y) => x - y);
    return a.length ? a[a.length >> 1] : 0;
  };

  // Time spent sitting stills the water under the hills until it holds them.
  function mirror(p, y0, a, pig) {
    const b = p.buf,
      D = H * mix(0.05, 0.15, a),
      src = b.slice(0, ((y0 + 2) | 0) * W * 3),
      pc = p.spec.paper;
    for (let d = 0; d < D; d++)
      for (let x = 0; x < W; x++) {
        const q = d / D,
          Y = (y0 + d) | 0;
        if (Y >= H) return;
        const rip = (fbm(x * 0.012, Y * 0.3, 2) - 0.5) * (4 + 34 * q),
          sy = clamp((y0 - 3 - d * 1.55 + (noise(x * 0.02, Y * 0.8) - 0.5) * 9) | 0, 0, (y0 - 1) | 0),
          sx = clamp((x + rip) | 0, 0, W - 1),
          k = (sy * W + sx) * 3,
          al = (0.34 + 0.38 * a) * Math.pow(1 - q, 1.2) * ss(0, 0.06, q + 0.02),
          i = (Y * W + x) * 3;
        for (let c = 0; c < 3; c++) b[i + c] = mix(b[i + c], src[k + c] * 0.5 + pc[c] * 0.5 * (b[i + c] / pc[c]), al);
        p.ink(i / 3, 0.1 * al + ss(0.62, 0.78, fbm(x * 0.006, Y * 0.26, 3)) * 0.13 * a * (1 - q), pig);
      }
  }
  function dot(p, x, y, R, a, c) {
    for (let Y = Math.max(0, (y - R - 1) | 0); Y < Math.min(H, y + R + 2); Y++)
      for (let X = Math.max(0, (x - R - 1) | 0); X < Math.min(W, x + R + 2); X++)
        p.lift(Y * W + X, a * (1 - ss(R - 0.8, R + 0.8, Math.hypot(X - x, Y - y))), c);
  }
  function lantern(p, x, y, R) {
    for (let Y = Math.max(0, (y - R * 3) | 0); Y < Math.min(H, y + R * 3); Y++)
      for (let X = Math.max(0, (x - R * 3) | 0); X < Math.min(W, x + R * 3); X++) {
        const d = Math.hypot(X - x, Y - y) / R,
          i = Y * W + X;
        p.lift(i, 0.75 * Math.exp(-d * d * 1.4), [1, 0.9, 0.66]);
        p.ink(i, 0.55 * Math.exp(-d * d * 0.9), P.ochre);
        p.ink(i, 0.28 * Math.exp(-d * d * 5), P.rust);
      }
    dot(p, x, y, Math.max(1, R * 0.1), 0.95, [1, 0.97, 0.84]);
  }
  function stars(p, r, a, mo, meteors) {
    for (let i = 0; i < 230 * a; i++) {
      const x = r() * W,
        y = Math.pow(r(), 1.5) * H * 0.36,
        R = 0.5 + r() * r() * r() * 2.6;
      if (Math.hypot(x - mo.x * W, y - mo.y * H) < mo.r * W * 1.5) continue;
      dot(p, x, y, R, 0.35 + r() * 0.6, [0.99, 0.97, 0.9]);
    }
    if (meteors)
      for (let i = 0; i < 5; i++) {
        const x = r() * W,
          y = r() * H * 0.22,
          L = 60 + r() * 130;
        if (Math.hypot(x - mo.x * W, y - mo.y * H) < mo.r * W * 2) continue;
        for (let k = 0; k < L; k += 0.5)
          dot(p, x - k * 0.86, y + k * 0.5, 0.3 + 1.1 * (1 - k / L) * 0.8, 0.55 * Math.pow(1 - k / L, 1.5), [0.99, 0.97, 0.9]);
      }
  }
  // Released walks have no route or weather left. Each one raises the far mountains a little.
  function range(p, list, r, moonX, sun, hz) {
    const n = list.length,
      f = moonX < 0.5 ? mix(0.6, 0.74, r()) : mix(0.26, 0.4, r()),
      peak = H * clamp(0.05 + n * 0.0062, 0, 0.235) * mix(1, hz / 0.475, 0.5),
      base = H * hz,
      lights = [],
      kmM = Math.max(...list.map((w) => w.km));
    list.forEach((w, j) => {
      const q = (j + 0.5) / n,
        u = (j * 0.618034 + r() * 0.06 + 0.17) % 1,
        x = mix(-0.04, 1.04, u),
        g = Math.exp(-Math.pow((x - f) / 0.27, 2)),
        g2 = 0.46 * Math.exp(-Math.pow((x - (1 - f)) / 0.24, 2)),
        size = 0.55 + (0.45 * w.km) / kmM;
      const h = peak * (0.22 + 0.78 * Math.max(g, g2)) * mix(1.0, 0.36, q) * size * (0.82 + r() * 0.3);
      const top = p.ridge({
        cx: x * W,
        w: W * (0.15 + 0.17 * size) * mix(1.15, 0.85, q),
        h,
        base: base + H * 0.05 * (q - 0.5),
        seed: j * 5.31 + p.spec.id,
        tone: mix(0.3, 0.66, Math.pow(q, 1.3)),
        pig: p.spec.pig,
        pig2: p.spec.pig2,
        sharp: mix(1.5, 0.6, q),
        mist: mix(1.25, 1, q),
      });
      const drift = (r() - 0.5) * 90;
      if (w.sun < -6) lights.push([x * W + drift, base + H * 0.05 * (q - 0.5) - h * 0.1, 6 + 6 * q]);
    });
    for (const [x, y, R] of lights) lantern(p, clamp(x, 14, W - 14), y, R);
  }
  function haze(p, w, y, r) {
    const y0 = y - H * mix(0.03, 0.1, r()),
      x0 = r() * W;
    for (let Y = Math.max(0, (y0 - 60) | 0); Y < Math.min(H, y0 + 60); Y++)
      for (let X = 0; X < W; X++) {
        const q = (Y - y0) / 26 + (fbm(X * 0.006 + w.i, Y * 0.02, 3) - 0.5) * 2,
          e = Math.exp(-Math.pow((X - x0) / (W * 0.42), 2));
        p.lift(Y * W + X, 0.62 * e * Math.exp(-q * q), p.spec.paper);
      }
  }
  // A long talk is a whole flock turning together, one bird a minute or so.
  function murmur(p, mins, x, y, G, r) {
    const g = p.g,
      n = Math.min(260, (mins * 3.2) | 0),
      S = mix(90, 170, G.t),
      tilt = (r() - 0.5) * 0.7,
      c = Math.cos(tilt),
      s = Math.sin(tilt);
    g.lineCap = 'round';
    for (let i = 0; i < n; i++) {
      const a = r() * 6.283,
        q = Math.pow(r(), 0.62),
        wob = 1 + 0.45 * Math.sin(a * 2 + mins) + 0.25 * Math.sin(a * 3),
        X = Math.cos(a) * q * S * wob * 1.25,
        Y = Math.sin(a) * q * S * 0.4 * wob + Math.sin((X / S) * 2.4) * S * 0.22,
        bx = x * W + X * c - Y * s,
        by = y + X * s + Y * c,
        k = mix(2.2, 5, G.t) * (0.6 + r() * 0.7);
      for (const d of [-1, 1]) {
        g.globalAlpha = 0.55 + r() * 0.4;
        g.lineWidth = k * 0.26;
        g.beginPath();
        g.moveTo(bx, by);
        g.quadraticCurveTo(bx + d * k * 0.5, by - k * 0.6, bx + d * k, by - k * 0.05);
        g.stroke();
      }
    }
    p.press(P.sumi, 1.15, [x * W - S * 2.6, y - S * 2, x * W + S * 2.6, y + S * 2]);
  }
  // Photographs come up as wildflowers, in their own colour.
  function flowers(p, L, c1, c2, r, j, n) {
    const g = p.g,
      s = L.G.s,
      at = L.pts[Math.min(160, (((j + 0.5) / n) * 160) | 0)],
      N = Math.max(7, 26 / Math.sqrt(n)) | 0,
      bb = [at[0] - 110 * s, at[1] - 80 * s, at[0] + 110 * s, at[1] + 40 * s],
      F = [];
    for (let i = 0; i < N; i++) {
      const x = at[0] + (r() + r() - 1) * 62 * s,
        y = at[1] + (r() + r() - 1) * 13 * s + 12 * s,
        h = (10 + r() * 22) * s,
        b = (r() - 0.5) * h * 0.5;
      F.push([x + b, y - h]);
      g.globalAlpha = 0.5;
      g.lineWidth = 0.7 * s;
      g.lineCap = 'round';
      g.beginPath();
      g.moveTo(x, y);
      g.quadraticCurveTo(x, y - h * 0.6, x + b, y - h);
      g.stroke();
    }
    p.press(p.spec.leaf, 1.1, bb);
    F.forEach(([x, y], i) => {
      if (c2 && i % 4 === 0) return;
      for (let k = 0; k < 5; k++) {
        const a = k * 1.257 + i;
        g.globalAlpha = 0.62;
        g.beginPath();
        g.ellipse(x + Math.cos(a) * 1.9 * s, y + Math.sin(a) * 1.5 * s, 1.9 * s, 1.4 * s, a, 0, 7);
        g.fill();
      }
    });
    p.press(c1, 1.75, bb, 0.3);
    if (c2) {
      F.forEach(([x, y], i) => {
        if (i % 4) return;
        g.globalAlpha = 0.8;
        g.beginPath();
        g.ellipse(x, y, 2.6 * s, 2.1 * s, 0, 0, 7);
        g.fill();
      });
      p.press(c2, 1.6, bb, 0.3);
    }
  }
  return { kit: { lerp, along, YEAR, SKY, clean, pigment, med, mirror, dot, lantern, stars, range, haze, murmur, flowers, matsu } };
})();
