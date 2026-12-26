// The whole month is one moon, and the walker stands in front of it. Four shapes of the same place: the App Store's header,
// Google Play's film, which leaves room for a phone on the right, the tall film with the phone below, and Google Play's banner, which leaves the moon free for the play button.
const PLACES = {
  header: { cx: 1280, hz: 742, my: 462, r: 345, tall: 118, tree: [842, 225], birds: 1790,
    far: [[140, 420, 230, 2.1], [690, 330, 130, 5.4], [2420, 420, 210, 8.7], [1870, 330, 120, 11.2]],
    near: [[350, 340, 520, 14, 8.4, 0.78, 1.7], [40, 300, 330, 16, 21.3, 0.84], [610, 240, 210, 14, 33.7, 0.84], [2360, 330, 380, 14, 91.2, 0.78, 1.6], [2130, 280, 250, 14, 103.1, 0.84, 1.5], [2560, 230, 270, 16, 47.3, 0.88]],
    spits: [690, 1890], pines: [[1748, 118], [1812, 176], [1868, 150], [1950, 128], [2010, 96]] },
  play: { cx: 830, hz: 1010, my: 700, r: 360, tall: 150, tree: [330, 270], birds: 1370,
    far: [[60, 420, 260, 2.1], [420, 330, 130, 5.4], [2420, 420, 240, 8.7], [1420, 330, 120, 11.2]],
    near: [[40, 320, 560, 14, 8.4, 0.78, 1.7], [230, 240, 230, 14, 33.7, 0.84], [2440, 340, 620, 14, 91.2, 0.78, 1.7], [2110, 280, 300, 14, 103.1, 0.84, 1.5], [2610, 230, 330, 16, 47.3, 0.88], [1640, 260, 210, 14, 21.3, 0.84]],
    spits: [200, 1480], pines: [[1330, 120], [1390, 190], [1450, 160], [1530, 130]] },
  tall: { cx: 720, hz: 900, my: 610, r: 335, tall: 140, tree: [228, 235], birds: 1130,
    far: [[90, 360, 260, 2.1], [420, 300, 110, 5.4], [1180, 300, 120, 11.2]],
    near: [[40, 260, 520, 14, 8.4, 0.78, 1.7], [215, 220, 200, 14, 33.7, 0.84], [1410, 270, 470, 14, 91.2, 0.78, 1.7], [1240, 210, 200, 14, 103.1, 0.84, 1.5]],
    spits: [130, 1290], pines: [[1130, 105], [1185, 165], [1240, 140], [1300, 115]] },
  banner: { cx: 1280, hz: 905, my: 612, r: 330, tall: 128, tree: [842, 190], birds: 1870,
    far: [[140, 420, 150, 2.1], [690, 330, 90, 5.4], [2420, 420, 250, 8.7], [1870, 330, 120, 11.2]],
    near: [[300, 340, 190, 14, 8.4, 0.78], [40, 300, 230, 16, 21.3, 0.84], [2330, 340, 560, 14, 91.2, 0.78, 1.7], [2110, 280, 270, 14, 103.1, 0.84, 1.5], [2560, 230, 330, 16, 47.3, 0.88]],
    spits: [690, 1890], pines: [[1748, 118], [1812, 176], [1868, 150], [1950, 128], [2010, 96]] },
}, PLACE = PLACES[window.ART || 'header'], { hz, cx } = PLACE;
const moon = { x: cx, y: PLACE.my, r: PLACE.r, shade: 0.075, halo: 0.75 };
const SUN = (x, y) => mix(-7, -17, ss(-100, W + 100, x + (fbm(x * 0.0016 + 40, y * 0.009, 3) - 0.5) * 900));
const SKY = { hz, moon, sun: SUN, reach: 0.98, glow: 0.62, band: 0.86, s: 1.3 };
// In the order they are painted. The film paints each of these on its own.
const PARTS = {
  stars: (p) => Lake.stars(p, 460, moon, 5, (x) => x > 300),
  hills: (p) => {
    const { pig, pig2 } = p.spec, hill = (cx, w, h, base, seed, tone, o = {}) => p.ridge({ cx, w, h, base, seed, tone, pig, pig2, sharp: 1.4, mist: 1, ...o });
    for (const [x, w, h, s] of PLACE.far) hill(x, w, h, hz + 6, s, 0.4, { mist: 1.2 });
    for (const [x, w, h, low, s, tone, sharp = 1.4] of PLACE.near) hill(x, w, h, hz + low, s, tone, { sharp });
  },
  night: (p) => Lake.night(p, moon, 0.42),
  // two spits of land come in from the sides, leaving the moon its road
  shore: (p) => {
    const r = rng(4), { pig, pig2 } = p.spec, spit = (cx, seed) => p.ridge({ cx, w: 330, h: 24, base: hz + 8, seed, tone: 1, pig, pig2, sharp: 0.1, rough: 1.6, mist: 0.6 });
    spit(PLACE.spits[0], 4); spit(PLACE.spits[1], 7);
    p.blossom(PLACE.tree[0], hz - 4, PLACE.tree[1], rng(12), 0.9, Dress.RED);
    for (const [x, h] of PLACE.pines) p.pine(p.g, x, hz - 6, h, r, (r() - 0.5) * 0.4); p.press(lerp(pig, P.sumi, 0.3), 1.6, [PLACE.pines[0][0] - 248, 300, PLACE.pines.at(-1)[0] + 190, hz + 10], 0.35);
  },
  birds: (p) => p.birds({ talk: 30, bx: PLACE.birds / W, x: 0 }, { base: 300 + H * 0.18, t: 0.72 }, rng(3)),
  mirror: (p) => Lake.mirror(p, hz + 8, H - hz, moon),
  islet: (p) => Lake.afloat(p, () => p.ridge({ cx, w: 250, h: 26, base: hz + 50, seed: 8, tone: 1.05, pig: p.spec.pig, pig2: p.spec.pig, sharp: 0.1, rough: 1.8, mist: 0.45 })),
  walker: (p) => X.pilgrim(p, cx, hz + 31, PLACE.tall, 1),
};
if (!window.FILM) { const p = Lake.begin(SKY); for (const k in PARTS) PARTS[k](p); Lake.show(p); }
