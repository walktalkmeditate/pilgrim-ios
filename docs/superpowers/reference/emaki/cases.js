// Node: writes fixtures.json from the made-up months. No real walk is read here.
const fs = require('fs'),
  OUT = '../../../../UnitTests/Fixtures/Emaki/',
  vm = require('vm'),
  ctx = vm.createContext({ console, Math, Float32Array });
const load = (f, n) => vm.runInContext(fs.readFileSync(f, 'utf8').replace(new RegExp(`const ${n}\\b`), `var ${n}`), ctx);
load('engine.js', 'Emaki');
load('compose.js', 'Compose');
load('months.js', 'Months');
const { Emaki, Compose, Months } = ctx,
  r3 = (x) => Math.round(x * 1000) / 1000,
  months = {};
for (const [k, m] of Object.entries(Months))
  if (k !== 'again')
    months[k] = {
      id: m.id,
      dayOfYear: m.doy,
      sunElevation: m.sun,
      temperature: m.temp,
      humidity: 60,
      visits: 0,
      returningWalk: null,
      rule: null,
      visitor: null,
      meteors: false,
      supermoon: false,
      winterSolstice: false,
      turningPigment: null,
      element: null,
      sign: null,
      tree: null,
      walks: m.walks.map((w) => ({
        index: w.i,
        km: r3(w.km),
        climb: r3(w.climb),
        sitMinutes: r3(w.sit),
        talkMinutes: r3(w.talk),
        photos: w.photos,
        condition: w.cond,
        windSpeed: w.wind ?? 0,
        sunElevation: m.sun < -6 ? m.sun : 20,
        dwell: w.dwell.map(r3),
        route: w.route.map((p) => p.map(r3)),
        profile: null,
        mark: null,
        seekArrivals: 0,
        honorArrival: !!w.honor,
        waypoints: 0,
      })),
      released: m.released.map((w) => ({ km: r3(w.km), sunElevation: w.sun })),
    };
const cases = [],
  add = (name, scene, month, set = {}, walks = {}) => cases.push({ name, scene, month, set, walks });
const S = Object.keys(months),
  C = [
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
  ];
const rel = Array.from({ length: 12 }, (_, j) => ({ km: 3 + (j % 5), sunElevation: j % 4 ? 20 : -12 })),
  prof = Array.from({ length: 65 }, (_, i) => r3(0.5 + 0.5 * Math.sin((i / 64) * 9) * Math.sin((i / 64) * 3.14)));
for (const k of S) {
  const M = months[k],
    n = M.walks.length,
    put = (o, i, v) => {
      const j = i % n;
      o[j] = { ...o[j], ...v };
      return o;
    };
  add(k, k, k);
  let a = {};
  put(a, 0, { mark: 'transformative' });
  if (n > 1) put(a, 1, { mark: 'extraordinary', talkMinutes: Math.max(M.walks[1].talkMinutes, 14) });
  put(a, n - 1, { waypoints: 5 });
  if (!M.walks[2 % n].photos.length) put(a, 2, { photos: C.slice(0, 2) });
  add(`${k}-red-gold`, k, k, M.released.length ? {} : { released: rel }, a);
  let b = {};
  put(b, 0, { seekArrivals: 1, profile: prof });
  if (n > 1) put(b, 1, { honorArrival: true });
  put(b, 2, { talkMinutes: Math.max(M.walks[2 % n].talkMinutes, 55), sunElevation: -10 });
  put(b, n - 1, { waypoints: 3 });
  if (!M.walks[3 % n].photos.length) put(b, 3, { photos: C });
  add(`${k}-bloom-gate`, k, k, {}, b);
  let c = {};
  put(c, 0, { mark: 'peaceful', sitMinutes: 30 });
  if (n > 2) {
    if (M.walks[1].condition === 'clear') put(c, 1, { condition: 'rain' });
    if (M.walks[2].condition === 'clear') put(c, 2, { condition: 'overcast' });
  }
  add(`${k}-night`, k, k, { sunElevation: -18, sign: 'scorpio', element: 'fire', supermoon: true }, c);
}
for (const v of [1, 3, 7, 12, 42, 77, 108])
  add(`lake-${v}`, 'tree', 'tree', { visits: Math.max(3, v), returningWalk: 0, dayOfYear: 200, sunElevation: 12 });
cases.splice(
  cases.findIndex((c) => c.name === 'lake-1'),
  1,
);
for (const [v, s] of [
  ['owl', 'lanterns'],
  ['hare', 'tree'],
  ['crane', 'still'],
  ['goose', 'river'],
  ['goat', 'range'],
  ['crow', 'flock'],
  ['frog', 'rain'],
  ['fox', 'snow'],
  ['kite', 'reeds'],
  ['dragonfly', 'meadow'],
  ['deer', 'gates'],
  ['turtle', 'lakes'],
])
  add(`visitor-${v}`, s, s, { visitor: v });
add('eclipse-range', 'range', 'range', { rule: 'eclipse' });
add('eclipse-still', 'still', 'still', { rule: 'eclipse' });
add('blue-river', 'river', 'river', { rule: 'blueMoon' });
add('no-walks', 'tree', 'tree', { rule: 'noWalks', walks: [], released: [], sunElevation: -14 });
for (const [t, d, s] of [
  ['pine', 200, 20],
  ['pine', 10, -14],
  ['willow', 150, 12],
  ['ginkgo', 300, 8],
  ['bare', 20, -19],
])
  add(`tree-${t}-${d}`, 'tree', 'tree', { tree: t, dayOfYear: d, sunElevation: s });
add('meteors', 'lanterns', 'lanterns', { meteors: true });
add('released-only', 'range', 'range', { walks: [] });
// The app's own turning colors, on the days they belong to.
for (const [season, scene, set, rgb] of [
  ['spring', 'meadow', { dayOfYear: 79, sunElevation: 20 }, [116, 180, 149]],
  ['summer', 'lakes', { dayOfYear: 172, sunElevation: 30 }, [201, 166, 70]],
  ['fall', 'river', { dayOfYear: 266, sunElevation: 8 }, [139, 68, 85]],
  ['winter', 'snow', { dayOfYear: 355, sunElevation: -14, winterSolstice: true }, [35, 119, 164]],
])
  add(`turning-${season}`, scene, scene, { ...set, turningPigment: Compose.kit.pigment(rgb).map(r3) });
for (const element of ['fire', 'earth', 'air', 'water']) add(`element-${element}`, 'lakes', 'lakes', { element });
const F = { months, cases };
fs.writeFileSync(OUT + 'fixtures.json', JSON.stringify(F));
fs.writeFileSync('fixtures.js', 'const FIX=' + JSON.stringify(F));
// numbers the Swift port must reproduce
const { rng, noise, fbm } = Emaki,
  K = Compose.kit,
  take = (s, n) => {
    const r = rng(s);
    return Array.from({ length: n }, r);
  };
const pts = [
  [0, 0],
  [12.34, 56.78],
  [-3.2, 7.9],
  [255.5, 255.5],
  [1000.25, -40.75],
  [0.9, 1349.1],
];
fs.writeFileSync(
  OUT + 'probes.json',
  JSON.stringify(
    {
      rng: [
        [7, take(7, 4)],
        [7919 * 11, take(7919 * 11, 4)],
        [-52, take(-52, 4)],
      ].map(([seed, values]) => ({ seed, values })),
      noise: pts.map(([x, y]) => ({ x, y, value: noise(x, y) })),
      fbm: pts.map(([x, y], i) => ({ x, y, octaves: 2 + (i % 4), value: fbm(x, y, 2 + (i % 4)) })),
      sky: [-30, -13, -3, 9, 60, 90].map((sun) => ({ sun, ...K.along(K.SKY, sun) })),
      year: [1, 75, 150, 210, 301, 360].map((day) => ({ day, ...K.along(K.YEAR, day) })),
      pigment: C.flat().map((rgb) => ({ rgb, value: K.pigment(rgb) })),
      clean: [
        [1.2, 0.5, 0.3],
        [0.1, 0.7, 0.5],
      ].map((input) => ({ input, value: K.clean(input) })),
    },
    null,
    1,
  ),
);
console.log(cases.length, 'cases', fs.statSync(OUT + 'fixtures.json').size, 'bytes');
