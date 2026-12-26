// The walker again, able to move: q is how far through a step, sit goes from standing (0) to seated (1).
function figure(p, x, y, h, { q = null, sit = 0 } = {}) {
  const g = p.g, b = [x - h, y - h * 1.4, x + h, y + h * 0.3], a = q === null ? 0 : q * 6.2832, s = Math.sin(a), c = q === null ? 0 : Math.cos(a), lift = (v) => Math.max(0, v) * 0.045, dn = 0.31 * sit, pt = (u, v) => [x + u * h, y - v * h];
  const robe = () => { g.beginPath(); g.moveTo(...pt(-0.05, 0.74 - dn)); g.quadraticCurveTo(...pt(-0.24 - 0.015 * s - 0.03 * sit, 0.4 - dn * 0.7), ...pt(-0.21 - 0.02 * s - 0.13 * sit, 0.05 - 0.04 * sit)); if (sit) g.quadraticCurveTo(...pt(0, 0.05 - 0.09 * sit), ...pt(0.17 + 0.17 * sit, 0.05 - 0.04 * sit)); else g.lineTo(...pt(0.17 + 0.012 * s, 0.05)); g.quadraticCurveTo(...pt(0.19 + 0.05 * sit, 0.45 - dn), ...pt(0.08, 0.74 - dn)); g.closePath(); };
  const hat = () => { g.globalAlpha = 1; g.beginPath(); g.moveTo(...pt(-0.31, 0.7 - dn)); g.quadraticCurveTo(...pt(-0.06, 0.86 - dn), ...pt(0.02, 1.02 - dn)); g.quadraticCurveTo(...pt(0.12, 0.86 - dn), ...pt(0.34, 0.72 - dn)); g.quadraticCurveTo(...pt(0.02, 0.63 - dn), ...pt(-0.31, 0.7 - dn)); g.fill(); };
  const F = q === null ? [-0.1, 0] : [-0.03 + 0.1 * s, lift(c)], N = q === null ? [0.11, 0] : [0.04 - 0.1 * s, lift(-c)];
  g.globalAlpha = 1; robe(); g.fill(); X.wipe(p, [0.97, 0.955, 0.92], 0.95, b); robe(); g.lineWidth = Math.max(0.8, h * 0.028); g.stroke();
  if (sit < 0.6) { X.brush(g, [pt(F[0] * 0.5 - 0.03, 0.1), pt(...F)], h * 0.07, h * 0.05); X.brush(g, [pt(N[0] * 0.5 + 0.025, 0.1), pt(...N)], h * 0.07, h * 0.05); }
  if (sit < 0.5) X.brush(g, [pt(0.02, 0.6 - dn), pt(0.15 + 0.02 * s, 0.46 - dn), pt(0.27 + 0.03 * s, 0.5 - dn)], h * 0.045, h * 0.03); else X.brush(g, [pt(0.05, 0.56 - dn), pt(0.13, 0.42 - dn), pt(0.02, 0.36 - dn)], h * 0.042, h * 0.03);
  const fall = ss(0.3, 1, sit); X.brush(g, [pt(mix(0.29 + 0.03 * s, 0.98, fall), mix(0.92, 0.015, fall)), pt(mix(0.25 + (q === null ? 0 : 0.01 + 0.09 * s), 0.42, fall), q === null ? 0 : lift(c) * 0.7)], h * 0.028, h * 0.024);
  p.press(P.sumi, 1.5, b, 0.25); hat(); X.wipe(p, p.spec.paper, 0.95, b); hat(); p.press([0.14, 1.3, 1.45], 1.5, b, 0.15);
}
