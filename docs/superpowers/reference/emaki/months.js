// Made-up walks only. One month per scene.
const Months = (() => {
  const { rng, mix } = Emaki;
  const path = (r, wig = 1) => {
    let x = 0,
      y = 0,
      a = 1.2,
      v = 0;
    const o = [[0, 0]];
    for (let i = 0; i < 180; i++) {
      v = v * 0.93 + (r() - 0.5) * 0.16 * wig;
      a += v;
      a += (1.4 - a) * 0.03;
      x += Math.cos(a);
      y += Math.sin(a);
      o.push([x, y]);
    }
    return o;
  };
  const loop = (r) => {
    const h = [2, 3, 4, 5].map((k) => [k, ((r() - 0.5) * 0.62) / k, r() * 6.3]),
      sq = mix(0.6, 1, r()),
      o = [];
    for (let i = 0; i <= 180; i++) {
      const a = (i / 180) * 6.283 * 0.99,
        q = 1 + h.reduce((s, [k, m, f]) => s + m * Math.cos(k * a + f), 0);
      o.push([Math.cos(a) * q, Math.sin(a) * q * sq]);
    }
    return o;
  };
  const walk = (r, i, n, o = {}) => ({
    i,
    day: (29 * (i + 0.5)) / n,
    km: 2 + r() * 5,
    climb: r() * 40,
    sit: 0,
    talk: 0,
    photos: [],
    cond: 'clear',
    temp: 15,
    dwell: Array.from({ length: 161 }, () => 0.7 + r() * 0.7),
    route: o.loop ? loop(r) : path(r, o.wig),
    ...o,
  });
  let mk;
  const mk0 = (id, doy, sun, n, f, extra = {}) => {
    const r = rng(id * 101);
    return { id, doy, sun, walks: Array.from({ length: n }, (_, i) => walk(r, i, n, f(i, r))), released: [], ...extra };
  };
  const rel = (id, n) => {
    const r = rng(id);
    return Array.from({ length: n }, () => ({ km: 2 + r() * 9, sun: r() < 0.15 ? -12 : 20 }));
  };
  const all = (k) =>
    ((mk = (id, ...a) => mk0(id + k, ...a)), 0) || {
      range: mk(11, 300, 9, 5, (i, r) => ({ climb: 200 + r() * 700, km: 6 + r() * 9 }), { released: rel(5, 24), temp: 9 }),
      lakes: mk(12, 165, 32, 7, (i) => ({ loop: true }), { temp: 21 }),
      river: mk(13, 122, 9, 4, (i, r) => ({ km: 14 + r() * 9, wig: 2.4 }), { temp: 14, released: rel(8, 6) }),
      lanterns: mk(14, 332, -21, 11, (i) => ({}), { temp: 5, released: rel(9, 9) }),
      tree: mk(15, 100, 4, 1, (i) => ({ loop: true, km: 3 }), { temp: 12 }),
      still: mk(16, 24, -2, 5, (i, r) => ({ loop: i % 2 === 0, sit: 25 + r() * 20 }), { temp: 4, released: rel(3, 8) }),
      reeds: mk(17, 288, 6, 6, (i) => ({ cond: 'wind', wind: 9 }), { temp: 13 }),
      rain: mk(18, 172, 18, 6, (i) => ({ cond: 'rain' }), { temp: 17, released: rel(4, 7) }),
      snow: mk(19, 8, -3, 5, (i) => ({ cond: 'snow' }), { temp: -3, released: rel(6, 6) }),
      meadow: mk(
        20,
        192,
        44,
        6,
        (i, r) => ({
          photos: [
            [
              [214, 78, 62],
              [240, 190, 70],
            ],
            [
              [92, 104, 186],
              [236, 226, 210],
            ],
            [
              [232, 168, 60],
              [150, 60, 40],
            ],
            [
              [196, 92, 148],
              [244, 214, 120],
            ],
            [
              [238, 232, 214],
              [230, 180, 60],
            ],
            [
              [120, 84, 160],
              [240, 200, 90],
            ],
          ].slice(i, i + 1),
        }),
        { temp: 25 },
      ),
      gates: mk(21, 215, 14, 7, (i) => ({ honor: true }), { temp: 19 }),
      flock: mk(22, 262, 0, 5, (i, r) => ({ talk: 40 + r() * 60 }), { temp: 16 }),
    };
  return Object.assign(all(0), { again: all });
})();
