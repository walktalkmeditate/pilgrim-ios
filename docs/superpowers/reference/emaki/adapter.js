// Fixtures use the names the app uses. The brush code keeps the study's short ones.
const Fixture = (() => {
  const RULE = { eclipse: 'eclipse', blueMoon: 'blue', noWalks: 'none' };
  const MARK = { transformative: 'flame', peaceful: 'leaf', extraordinary: 'star' };
  const walk = (w) => ({
    i: w.index,
    km: w.km,
    climb: w.climb,
    sit: w.sitMinutes,
    talk: w.talkMinutes,
    photos: w.photos,
    cond: w.condition,
    wind: w.windSpeed,
    sun: w.sunElevation,
    dwell: w.dwell,
    route: w.route,
    prof: w.profile,
    fav: MARK[w.mark],
    seek: w.seekArrivals,
    honor: w.honorArrival,
    stones: w.waypoints,
  });
  const month = (m) => ({
    id: m.id,
    doy: m.dayOfYear,
    sun: m.sunElevation,
    temp: m.temperature,
    humid: m.humidity,
    rule: RULE[m.rule],
    visitor: m.visitor,
    visits: m.visits,
    home: m.returningWalk,
    meteors: m.meteors,
    supermoon: m.supermoon,
    solstice: m.winterSolstice ? 'winter' : null,
    turning: m.turningPigment,
    element: m.element,
    sign: m.sign,
    tree: m.tree,
    walks: m.walks.map(walk),
    released: m.released.map((r) => ({ km: r.km, sun: r.sunElevation })),
  });
  // A case is a named month with some values changed, so 60 cases do not repeat 60 routes.
  const resolve = (F, c) => {
    const m = { ...JSON.parse(JSON.stringify(F.months[c.month])), ...c.set };
    for (const [i, v] of Object.entries(c.walks || {})) Object.assign(m.walks[i], v);
    return m;
  };
  return { month, resolve };
})();
