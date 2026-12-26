// The search picture: the app's own still water runs out past the phone, and the horizon lies where the painting's does.
const hz = 904, moon = { x: 906, y: 655, r: 400, shade: 0.075, halo: 0.75 };
const p = Lake.begin({ hz, moon, sun: (x, y) => mix(-8, -17, ss(-100, W + 100, x + (fbm(x * 0.0016 + 40, y * 0.009, 3) - 0.5) * 900)), reach: 0.98, glow: 0.62, band: 0.86, s: 1.3 });
Lake.stars(p, 620, moon, 9, () => true);
const r = rng(6), { pig, pig2 } = p.spec, hill = (cx, w, h, base, seed, tone, o = {}) => p.ridge({ cx, w, h, base, seed, tone, pig, pig2, sharp: 1.4, mist: 1, ...o });
hill(90, 400, 200, hz + 6, 2.1, 0.4, { mist: 1.2 }); hill(2480, 420, 260, hz + 6, 8.7, 0.42, { mist: 1.2 });
hill(20, 330, 480, hz + 16, 8.4, 0.8, { sharp: 1.7 }); hill(330, 240, 210, hz + 14, 33.7, 0.82);
hill(2420, 300, 470, hz + 14, 84.4, 0.78, { sharp: 1.7 });
Lake.night(p, moon, 0.42);
hill(1290, 380, 34, hz + 8, 4, 1.0, { sharp: 0.1, rough: 1.6, mist: 0.6 });
for (const [x, h] of [[1256, 142]]) p.pine(p.g, x, hz - 20, h, r, (r() - 0.5) * 0.4); p.press(lerp(pig, P.sumi, 0.3), 1.6, [900, 300, 1500, hz + 10], 0.35);
hill(390, 300, 24, hz + 8, 9, 1.0, { sharp: 0.1, rough: 1.6, mist: 0.6 }); p.blossom(440, hz - 4, 250, rng(12), 0.9, Dress.RED);
Lake.mirror(p, hz + 4, H - hz, moon);
Lake.afloat(p, () => hill(906, 300, 30, 1140, 8, 1.05, { sharp: 0.1, rough: 1.8, mist: 0.45, pig2: pig }));
X.pilgrim(p, 906, 1118, 180, 1);
Lake.show(p);
