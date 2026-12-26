// The product page header: the whole month is one moon, and the walker stands in front of it.
const hz = 742, moon = { x: 1280, y: 462, r: 345, shade: 0.075, halo: 0.75 };
const p = Lake.begin({ hz, moon, sun: (x, y) => mix(-7, -17, ss(-100, W + 100, x + (fbm(x * 0.0016 + 40, y * 0.009, 3) - 0.5) * 900)), reach: 0.98, glow: 0.62, band: 0.86, s: 1.3 });
Lake.stars(p, 460, moon, 5, (x) => x > 300);
const r = rng(4), { pig, pig2 } = p.spec, hill = (cx, w, h, base, seed, tone, o = {}) => p.ridge({ cx, w, h, base, seed, tone, pig, pig2, sharp: 1.4, mist: 1, ...o });
for (const [x, w, h, s] of [[140, 420, 230, 2.1], [690, 330, 130, 5.4], [2420, 420, 210, 8.7], [1870, 330, 120, 11.2]]) hill(x, w, h, hz + 6, s, 0.4, { mist: 1.2 });
hill(350, 340, 520, hz + 14, 8.4, 0.78, { sharp: 1.7 }); hill(40, 300, 330, hz + 16, 21.3, 0.84); hill(610, 240, 210, hz + 14, 33.7, 0.84);
hill(2360, 330, 380, hz + 14, 91.2, 0.78, { sharp: 1.6 }); hill(2130, 280, 250, hz + 14, 103.1, 0.84, { sharp: 1.5 }); hill(2560, 230, 270, hz + 16, 47.3, 0.88);
Lake.night(p, moon, 0.42);
// two spits of land come in from the sides, leaving the moon its road
hill(690, 330, 24, hz + 8, 4, 1.0, { sharp: 0.1, rough: 1.6, mist: 0.6 }); hill(1890, 330, 24, hz + 8, 7, 1.0, { sharp: 0.1, rough: 1.6, mist: 0.6 });
p.blossom(842, hz - 4, 225, rng(12), 0.9, Dress.RED);
for (const [x, h] of [[1748, 118], [1812, 176], [1868, 150], [1950, 128], [2010, 96]]) p.pine(p.g, x, hz - 6, h, r, (r() - 0.5) * 0.4); p.press(lerp(pig, P.sumi, 0.3), 1.6, [1500, 300, 2200, hz + 10], 0.35);
p.birds({ talk: 30, bx: 1790 / W, x: 0 }, { base: 300 + H * 0.18, t: 0.72 }, rng(3));
Lake.mirror(p, hz + 8, H - hz, moon);
Lake.afloat(p, () => hill(1280, 250, 26, 792, 8, 1.05, { sharp: 0.1, rough: 1.8, mist: 0.45, pig2: pig }));
X.pilgrim(p, 1280, 773, 118, 1);
Lake.show(p);
