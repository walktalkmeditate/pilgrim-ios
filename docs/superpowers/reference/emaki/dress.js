// The small things a walk leaves in any scene. Each scene offers places for them; a month fills only the ones it earned.
const Dress = (() => {
  const { W, H, PIG: P, clamp, ss, mix, noise, fbm, rng } = Emaki,
    K = Compose.kit,
    { lerp } = K;
  const RED = [0.1, 0.86, 0.98],
    PINK = [0.05, 0.44, 0.27],
    soft = (v) => v.map((x) => x * 0.72);
  const RAIN = ['rain', 'lightRain', 'heavyRain', 'thunderstorm'];
  // What the month earned. A tree that is the scene itself, or gates in the avenue, are not asked for twice.
  function due(m) {
    const w = m.walks,
      by = (f) => w.filter(f),
      talk = [...w].sort((a, b) => b.talk - a.talk)[0];
    return {
      red: by((x) => x.fav === 'flame')[0],
      bloom: by((x) => x.seek > 0)[0],
      gate: by((x) => x.honor)[0],
      gold: by((x) => x.fav === 'star')[0],
      grove: by((x) => x.fav === 'leaf')[0],
      talk: talk && talk.talk > 2 ? talk : null,
      photos: w.flatMap((x) => x.photos).filter((c) => c.length),
      stones: w.reduce((a, x) => a + (x.stones || 0), 0),
      night: by((x) => x.sun < -6),
      rain: by((x) => RAIN.includes(x.cond))[0],
      dim: by((x) => x.cond === 'overcast')[0],
    };
  }
  const local = (p, n) => rng(p.spec.id * 31 + n);
  // standing stones: one per waypoint, up to seven, smaller toward the edges
  function stones(p, n, x, y, s) {
    const g = p.g,
      r = local(p, 5),
      N = Math.min(7, n),
      bb = [x - 200 * s, y - 80 * s, x + 200 * s, y + 20 * s],
      S = [];
    for (let i = 0; i < N; i++) {
      const o = i - (N - 1) / 2,
        h = (30 - Math.abs(o) * 4 + r() * 12) * s,
        w = h * (0.34 + r() * 0.16),
        X = x + o * 25 * s + (r() - 0.5) * 8 * s,
        Y = y + (r() - 0.5) * 6 * s;
      S.push([X, Y, w, h, (r() - 0.5) * 0.22]);
    }
    const shape = ([X, Y, w, h, t]) => {
      g.beginPath();
      g.moveTo(X - w * 0.5, Y);
      g.quadraticCurveTo(X - w * 0.62 + t * h, Y - h * 0.7, X - w * 0.1 + t * h, Y - h);
      g.quadraticCurveTo(X + w * 0.5 + t * h, Y - h * 0.95, X + w * 0.52, Y);
      g.closePath();
    };
    g.globalAlpha = 1;
    S.forEach((q) => {
      shape(q);
      g.fill();
    });
    Scenes.kit.wipe(p, p.spec.paper, 0.9, bb);
    S.forEach((q) => {
      g.globalAlpha = 0.5;
      shape(q);
      g.fill();
      g.globalAlpha = 1;
      g.lineWidth = 1.4 * s;
      g.stroke();
    });
    p.press(lerp(P.slate, P.sumi, 0.4), 1.05, bb, 0.5);
  }
  function tree(p, x, y, h, pig, n) {
    const r = local(p, n),
      t = p.g;
    p.blossom(x, y, h, r, 0.8, pig);
  }
  function gold(p, y, side) {
    p.gold({ x: side > 0 ? 0.3 : 0.7 }, { base: y + H * 0.055 }, local(p, 9));
  }
  function grove(p, x, y, s) {
    const r = local(p, 11),
      g = p.g;
    for (let i = 0; i < 5; i++)
      p.pine(g, x + (i - 2) * 30 * s, y + (i % 2) * 5 * s, (105 - Math.abs(i - 2) * 18 + r() * 20) * s, r, (r() - 0.5) * 0.3 + (p.lean || 0));
    p.press(p.spec.pig, 1.2, [x - 160 * s, y - 180 * s, x + 160 * s, y + 14 * s], 0.35);
  }
  function birds(p, w, x, y, s) {
    if (w.talk > 30) K.murmur(p, w.talk, x / W, y, { t: s }, local(p, 13));
    else p.birds({ talk: w.talk, bx: x / W, x: 0 }, { base: y + H * mix(0.13, 0.2, s), t: s }, local(p, 13));
  }
  function flowers(p, list, x, y, s) {
    const r = local(p, 17),
      n = Math.min(4, list.length),
      pts = Array.from({ length: 161 }, (_, i) => [x + ((i / 160 - 0.5) * 150 * s * n) / 2, y]);
    for (let j = 0; j < n; j++) K.flowers(p, { pts, G: { s } }, soft(K.pigment(list[j][0])), list[j][1] && soft(K.pigment(list[j][1])), r, j, n);
  }
  // A scene calls this at the moment in its painting when these belong. Places are fractions of the page.
  function put(p, m, at) {
    const d = p.due || (p.due = due(m)),
      xy = (a) => [a[0] * W, a[1] * H];
    if (at.gate && d.gate && !m.avenue) {
      const [x, y] = xy(at.gate);
      Scenes.kit.gateIn(p, x, y, at.gate[2], at.gate[3] || 0.8);
    }
    if (at.grove && d.grove) grove(p, ...xy(at.grove), at.grove[2]);
    if (at.red && d.red) tree(p, ...xy(at.red), at.red[2] * H, RED, 3);
    if (at.bloom && d.bloom) tree(p, ...xy(at.bloom), at.bloom[2] * H, PINK, 4);
    if (at.stones && d.stones) stones(p, d.stones, ...xy(at.stones), at.stones[2]);
    if (at.flowers && d.photos.length) flowers(p, d.photos, ...xy(at.flowers), at.flowers[2]);
    if (at.birds && d.talk) birds(p, d.talk, ...xy(at.birds), at.birds[2]);
    if (at.gold && d.gold) gold(p, at.gold[0] * H, at.gold[1]);
  }
  // Far hills: at least `n` so the page has a horizon, more and taller for each released walk.
  function far(p, m, n, o) {
    const R = m.released.length,
      N = Math.max(n, Math.min(9, R)),
      up = 1 + Math.min(0.9, R * 0.06),
      r = local(p, 23);
    for (let j = 0; j < N; j++) p.ridge(o(j, r, N, up));
  }
  // Weather that is not the scene's own subject stays in the distance.
  function air(p, m, y) {
    const d = p.due || (p.due = due(m)),
      g = p.g,
      r = local(p, 19),
      side = p.left ? 0.74 : 0.26;
    if (d.dim) {
      K.haze(p, { i: 2 }, y * H, r);
      K.haze(p, { i: 5 }, y * H - 30, r);
    }
    if (d.rain) {
      for (let i = 0; i < 190; i++) {
        const x = side * W + (r() + r() - 1) * W * 0.22,
          y0 = H * (y - 0.2) + r() * H * 0.14,
          L = 40 + r() * 70;
        g.globalAlpha = 0.12 + r() * 0.25;
        g.lineWidth = 0.5 + r() * 0.7;
        g.lineCap = 'round';
        g.beginPath();
        g.moveTo(x, y0);
        g.lineTo(x - L * 0.2, y0 + L);
        g.stroke();
      }
      p.press(P.slate, 0.8, [0, 0, W, H]);
    }
    d.night.slice(0, 6).forEach((w, i) => {
      const x = (i * 0.618 + 0.23) % 1;
      K.lantern(p, mix(0.06, 0.94, x) * W, (y + 0.008 + r() * 0.012) * H, 7 + r() * 3);
    });
  }
  // The full moon's sign, as stars. Points are in a unit box.
  const SIGNS = {
    aries: [
      [0.08, 0.62],
      [0.42, 0.38],
      [0.74, 0.3],
      [0.9, 0.42],
    ],
    taurus: [
      [0.05, 0.1],
      [0.34, 0.4],
      [0.48, 0.52],
      [0.42, 0.62],
      [0.58, 0.6],
      [0.7, 0.78],
      [0.16, 0.3],
      [0.95, 0.92],
    ],
    gemini: [
      [0.22, 0.08],
      [0.44, 0.06],
      [0.26, 0.34],
      [0.48, 0.32],
      [0.2, 0.62],
      [0.52, 0.6],
      [0.14, 0.9],
      [0.6, 0.88],
    ],
    cancer: [
      [0.5, 0.1],
      [0.5, 0.42],
      [0.46, 0.56],
      [0.18, 0.86],
      [0.82, 0.8],
    ],
    leo: [
      [0.2, 0.14],
      [0.1, 0.28],
      [0.18, 0.42],
      [0.3, 0.44],
      [0.34, 0.62],
      [0.76, 0.46],
      [0.96, 0.6],
      [0.78, 0.66],
    ],
    virgo: [
      [0.06, 0.34],
      [0.26, 0.4],
      [0.44, 0.36],
      [0.6, 0.22],
      [0.48, 0.58],
      [0.4, 0.88],
      [0.72, 0.6],
      [0.92, 0.72],
    ],
    libra: [
      [0.5, 0.1],
      [0.22, 0.36],
      [0.76, 0.34],
      [0.18, 0.7],
      [0.7, 0.74],
    ],
    scorpio: [
      [0.9, 0.1],
      [0.94, 0.24],
      [0.9, 0.38],
      [0.7, 0.34],
      [0.6, 0.44],
      [0.54, 0.66],
      [0.44, 0.84],
      [0.26, 0.9],
      [0.12, 0.8],
      [0.18, 0.68],
    ],
    sagittarius: [
      [0.3, 0.3],
      [0.48, 0.22],
      [0.62, 0.36],
      [0.44, 0.46],
      [0.66, 0.56],
      [0.46, 0.66],
      [0.8, 0.44],
      [0.24, 0.56],
    ],
    capricorn: [
      [0.06, 0.2],
      [0.16, 0.28],
      [0.46, 0.36],
      [0.92, 0.32],
      [0.74, 0.62],
      [0.52, 0.8],
      [0.3, 0.6],
    ],
    aquarius: [
      [0.06, 0.3],
      [0.26, 0.22],
      [0.42, 0.28],
      [0.5, 0.18],
      [0.58, 0.34],
      [0.72, 0.56],
      [0.64, 0.74],
      [0.84, 0.86],
    ],
    pisces: [
      [0.1, 0.14],
      [0.16, 0.34],
      [0.3, 0.6],
      [0.42, 0.86],
      [0.6, 0.74],
      [0.78, 0.66],
      [0.92, 0.6],
      [0.9, 0.74],
      [0.8, 0.78],
    ],
  };
  function sign(p, m) {
    const S = SIGNS[m.sign];
    if (!S || m.sun > -6) return;
    const d = p.left ? 1 : -1,
      bx = 0.5 + d * 0.19,
      by = Math.min(0.09, p.spec.hz * 0.2),
      s = 0.22;
    for (const [i, [x, y]] of S.entries()) {
      const X = (bx + (x - 0.5) * s * 1.5) * W,
        Y = (by + y * s * 0.62) * H;
      K.dot(p, X, Y, 6, 0.16, [0.8, 0.88, 0.99]);
      K.dot(p, X, Y, 2.1 + (i % 3) * 0.5, 0.95, [0.99, 0.98, 0.93]);
    }
  }
  return { RED, PINK, due, put, far, air, sign, SIGNS };
})();
