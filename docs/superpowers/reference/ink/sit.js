const { W, H, PIG: P, mix, clamp, ss, noise, fbm, rng, Painting } = Emaki, K = Compose.kit, X = Scenes.kit, lerp = K.lerp;
Painting.prototype.sky = function () { this.buf.fill(this.m.back); };
const LAND = K.along(K.YEAR, 332), CW = 330, CH = 400, make = (back) => { const spec = { ...LAND, id: 11, hz: 0.5, paper: [0.955, 0.943, 0.912], moon: { x: 0, y: 0, r: 0.01 }, damp: 1, back }, p = new Painting(spec); Object.assign(p, { spec, left: true, lean: 0 }); for (let i = 0; i < 9; i++) i < 3 && figure(p, i * CW + CW * 0.48, CH - 24, 300, { sit: [0.4, 0.75, 1][i] }); return p.buf; };
const A = make(1), B = make(0), c = document.createElement('canvas'); c.width = 990; c.height = 1200; const g = c.getContext('2d'), im = g.createImageData(990, 1200);
for (let y = 0; y < 1200; y++) for (let x = 0; x < 990; x++) { const k = (y * W + x) * 3, o = (y * 990 + x) * 4, a = 1 - (A[k] - B[k] + A[k + 1] - B[k + 1] + A[k + 2] - B[k + 2]) / 3; im.data[o + 3] = 255 * clamp(a); for (let j = 0; j < 3; j++) im.data[o + j] = a > 0.004 ? 255 * clamp(B[k + j] / a) : 0; }
g.putImageData(im, 0, 0); document.body.append(c);
