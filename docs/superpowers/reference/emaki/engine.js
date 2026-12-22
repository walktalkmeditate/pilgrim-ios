// Paper, pigment and the brush strokes everything else is made of.
const Emaki = (() => {
  const W = 1000,
    H = 1500;
  const rng = (s) => () => {
    s |= 0;
    s = (s + 0x6d2b79f5) | 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  const clamp = (x, a = 0, b = 1) => (x < a ? a : x > b ? b : x);
  const ss = (a, b, x) => {
    x = clamp((x - a) / (b - a));
    return x * x * (3 - 2 * x);
  };
  const mix = (a, b, t) => a + (b - a) * t;

  const N = 256,
    lat = new Float32Array(N * N);
  {
    const r = rng(7);
    for (let i = 0; i < lat.length; i++) lat[i] = r();
  }
  const noise = (x, y) => {
    const xi = Math.floor(x),
      yi = Math.floor(y);
    let fx = x - xi,
      fy = y - yi;
    fx = fx * fx * (3 - 2 * fx);
    fy = fy * fy * (3 - 2 * fy);
    const a = xi & 255,
      b = (xi + 1) & 255,
      c = (yi & 255) << 8,
      d = ((yi + 1) & 255) << 8;
    return (lat[a + c] * (1 - fx) + lat[b + c] * fx) * (1 - fy) + (lat[a + d] * (1 - fx) + lat[b + d] * fx) * fy;
  };
  const fbm = (x, y, o = 4) => {
    let s = 0,
      a = 0.5,
      n = 0;
    for (let i = 0; i < o; i++) {
      s += a * noise(x, y);
      n += a;
      a *= 0.5;
      x = x * 2.03 + 17.1;
      y = y * 2.01 + 5.3;
    }
    return s / n;
  };

  // Pigments are absorption vectors: colour = paper * exp(-density * pigment)
  const PIG = {
    sumi: [1.0, 0.97, 0.9],
    indigo: [1.35, 0.88, 0.5],
    rust: [0.3, 0.92, 1.35],
    moss: [0.98, 0.58, 1.05],
    rose: [0.1, 0.72, 0.46],
    ochre: [0.16, 0.48, 1.25],
    slate: [1.12, 0.92, 0.7],
    plum: [0.7, 1.05, 0.62],
    mizu: [1.05, 0.42, 0.36],
  };

  const pg = (v) => (typeof v === 'string' ? PIG[v] : v);
  const paper = (() => {
    let g;
    return () => {
      if (g) return g;
      g = new Float32Array(W * H);
      for (let y = 0; y < H; y++)
        for (let x = 0; x < W; x++)
          g[y * W + x] =
            (noise(x * 0.9, y * 0.9) - 0.5) * 0.03 + (fbm(x * 0.012, y * 0.012, 3) - 0.5) * 0.05 + (noise(x * 0.02, y * 0.55) - 0.5) * 0.014;
      const r = rng(99);
      for (let i = 0; i < 520; i++) {
        let x = r() * W,
          y = r() * H,
          a = r() * 6.28,
          s = (r() < 0.5 ? -1 : 1) * (0.012 + r() * 0.022);
        const n = 20 + r() * 90;
        for (let k = 0; k < n; k++) {
          a += (r() - 0.5) * 0.16;
          x += Math.cos(a);
          y += Math.sin(a);
          const q = (y | 0) * W + (x | 0);
          if (x > 0 && x < W && y > 0 && y < H) g[q] += s;
        }
      }
      return g;
    };
  })();

  class Painting {
    constructor(moon) {
      this.m = moon;
      this.buf = new Float32Array(W * H * 3);
      const mk = () => {
        if (typeof OffscreenCanvas !== 'undefined') return new OffscreenCanvas(W, H);
        const c = document.createElement('canvas');
        c.width = W;
        c.height = H;
        return c;
      };
      this.cv = mk();
      this.sc = mk();
      this.g = this.sc.getContext('2d', { willReadFrequently: true });
      this.sky();
    }
    ink(i, d, p) {
      const b = this.buf,
        k = i * 3;
      b[k] *= Math.exp(-d * p[0]);
      b[k + 1] *= Math.exp(-d * p[1]);
      b[k + 2] *= Math.exp(-d * p[2]);
    }
    lift(i, a, c) {
      const b = this.buf,
        k = i * 3;
      b[k] += (c[0] - b[k]) * a;
      b[k + 1] += (c[1] - b[k + 1]) * a;
      b[k + 2] += (c[2] - b[k + 2]) * a;
    }

    sky() {
      const { m } = this,
        sk = m.sky,
        P = pg(sk.pig),
        P2 = pg(sk.low || sk.pig),
        pc = m.paper,
        mo = m.moon;
      for (let y = 0; y < H; y++)
        for (let x = 0; x < W; x++) {
          const i = y * W + x,
            k = i * 3;
          this.buf[k] = pc[0];
          this.buf[k + 1] = pc[1];
          this.buf[k + 2] = pc[2];
          const n = fbm(x * 0.0028, y * 0.0075, 4) - 0.5,
            yy = y / H + n * 0.13;
          let d = sk.d * Math.pow(1 - ss(0, sk.h, yy), 1.35) * (0.86 + 0.28 * noise(x * 0.006, y * 0.05));
          let d2 = (sk.d2 || 0) * Math.exp(-Math.pow((yy - sk.y2) / 0.075, 2));
          const r = Math.hypot(x - mo.x * W, y - mo.y * H),
            R = mo.r * W,
            ed = R + (noise(x * 0.05, y * 0.05) - 0.5) * 1.6;
          const inside = 1 - ss(ed - 1.4, ed + 1.4, r);
          const halo = Math.exp(-Math.max(0, r - R) / (R * 1.1)) * 0.5;
          d *= 1 - halo;
          d2 *= 1 - halo * 0.4;
          if (inside > 0) {
            const mare = ss(0.46, 0.72, fbm(x * 0.017 + 3, y * 0.017 + 9, 4)) * 0.085;
            d = mix(d, 0.015 + mare, inside);
            d2 *= 1 - inside;
            if (mo.pig) this.ink(i, inside * mo.d * (0.85 + 0.3 * noise(x * 0.03, y * 0.03)), pg(mo.pig));
          }
          this.ink(i, d, P);
          if (d2 > 0.002) this.ink(i, d2, P2);
        }
    }

    // One brush ridge: dark crest, washed body with fold marks, foot lost in mist.
    ridge(o) {
      const { cx, w, h, base, seed, tone, pig, pig2 = pig, snow = 0, rough = 1, sharp = 1, prof } = o,
        mist = (o.mist ?? 1) * (this.m.damp || 1),
        pc = this.m.paper;
      const x0 = Math.max(0, (cx - w) | 0),
        x1 = Math.min(W - 1, (cx + w) | 0),
        top = new Float32Array(x1 - x0 + 1);
      for (let x = x0; x <= x1; x++) {
        const u = (x - cx) / w,
          a = Math.abs(u);
        const env = Math.pow(1 - Math.pow(a, 1.25), mix(1.05, 1.9, sharp * 0.5));
        const e = prof ? prof(clamp((u + 1) / 2)) : 1;
        const rn = 1 - Math.abs(2 * fbm((x * 0.0105) / Math.sqrt(w / 300) + seed, seed * 1.7, 5) - 1);
        const fine = (fbm(x * 0.055 + seed * 3, seed, 4) - 0.5) * 0.11 * rough;
        top[x - x0] = h * clamp(env * (mix(0.8, 0.42, sharp * 0.5) + mix(0.24, 0.66, sharp * 0.5) * rn) * e + fine * env, 0, 1.4);
      }
      const foot = base + h * 0.1,
        tail = 26 + h * 0.42;
      for (let x = x0; x <= x1; x++) {
        const hh = top[x - x0],
          yT = base - hh,
          u = Math.abs((x - cx) / w),
          side = 1 - ss(0.7, 1, u);
        const sl = x > x0 + 6 && x < x1 - 6 ? (top[x - x0 + 6] - top[x - x0 - 6]) / 12 : 0;
        const y0 = Math.max(0, Math.floor(yT - 1)),
          y1 = Math.min(H - 1, (foot + tail) | 0),
          wh = foot - yT;
        for (let y = y0; y <= y1; y++) {
          const v = y - yT,
            i = y * W + x,
            f = clamp(v / Math.max(30, h * 1.02));
          const cover = ss(-1, 1.2, v) * side;
          if (cover <= 0) continue;
          const mistN = fbm(x * 0.0045 + seed, y * 0.013, 3);
          const fade = 1 - ss(0.2 + 0.42 * mistN, 0.6 + 0.52 * mistN, f * mist);
          const q = v / wh,
            gone = 1 - ss(0.92, 1 + tail / wh, q + (mistN - 0.5) * 0.5);
          this.lift(i, cover * gone, pc);
          if (q >= 1) continue;
          const sx = x + v * sl * 0.55 + (fbm(x * 0.02, y * 0.012, 2) - 0.5) * 34;
          const fold = 1 - Math.abs(2 * fbm(sx * 0.021 + seed * 5, v * 0.0055 + seed, 4) - 1);
          const cun = ss(0.7, 0.97, fold) * (0.35 + 0.65 * noise(sx * 0.16, v * 0.035));
          const dry = 0.72 + 0.56 * noise(x * 0.33, y * 0.11 + seed);
          const lit = clamp(0.62 + sl * 0.55, 0.22, 1.15);
          let crest = Math.exp(-v / (2.2 + h * 0.01)) * (0.45 + 0.8 * noise(x * 0.035 + seed, 3)),
            body = (0.2 + 0.3 * lit) * Math.exp(-v / (h * 0.55)) + cun * 0.62 * lit;
          if (snow) {
            const line = snow * h * (0.26 + 0.42 * fbm(x * 0.018 + seed, v * 0.012, 3));
            const s = ss(line * 0.72, line * 1.12, v);
            body = body * s + cun * 0.16 * (1 - s) * lit;
            crest *= 0.34;
          }
          const d = tone * (crest * 1.25 + body) * dry * fade * cover * (1 - ss(0.45, 0.97, q + (mistN - 0.5) * 0.35));
          const c = ss(0.12, 0.75, f);
          this.ink(i, d * (1 - c * 0.72), pig);
          this.ink(i, d * c * 1.05, pig2);
        }
      }
      return (x) => (x < x0 || x > x1 ? base : base - top[Math.round(x) - x0]);
    }

    // Stamp whatever was drawn on the scratch canvas as pigment.
    press(pig, strength, bbox, gran = 0.5) {
      const x0 = Math.max(0, bbox[0] | 0),
        y0 = Math.max(0, bbox[1] | 0),
        w = Math.min(W, bbox[2] | 0) - x0,
        h = Math.min(H, bbox[3] | 0) - y0;
      if (w <= 0 || h <= 0) return;
      const a = this.g.getImageData(x0, y0, w, h).data;
      for (let y = 0; y < h; y++)
        for (let x = 0; x < w; x++) {
          const v = a[(y * w + x) * 4 + 3];
          if (!v) continue;
          const X = x + x0,
            Y = y + y0;
          this.ink(Y * W + X, (v / 255) * strength * (1 - gran + 2 * gran * noise(X * 0.4, Y * 0.4)), pig);
        }
      this.g.clearRect(0, 0, W, H);
    }

    pine(g, x, y, h, r, lean) {
      const pts = [];
      let px = x,
        a = lean;
      for (let i = 0; i <= 10; i++) {
        const q = i / 10;
        px += (Math.sin(q * 4 + lean * 20) * 0.035 + a * 0.1) * h * 0.5;
        pts.push([px, y - q * h]);
      }
      g.lineCap = 'round';
      for (let i = 0; i < 10; i++) {
        g.globalAlpha = 0.55 + r() * 0.3;
        g.lineWidth = Math.max(0.6, h * 0.021 * (1 - i / 13));
        g.beginPath();
        g.moveTo(...pts[i]);
        g.lineTo(...pts[i + 1]);
        g.stroke();
      }
      const cl = 9 + ((h / 16) | 0);
      for (let c = 0; c < cl; c++) {
        const q = 0.34 + 0.66 * Math.pow(c / (cl - 1), 0.85),
          p = pts[Math.min(10, (q * 10) | 0)],
          sp = h * 0.24 * (1.12 - q * 0.82),
          dir = c % 2 ? 1 : -1;
        const bx = p[0] + dir * sp * (0.25 + r() * 0.75),
          by = y - q * h + sp * 0.12 * (r() - 0.3);
        g.globalAlpha = 0.4;
        g.lineWidth = Math.max(0.4, h * 0.006);
        g.beginPath();
        g.moveTo(p[0], y - q * h + h * 0.02);
        g.quadraticCurveTo((p[0] + bx) / 2, by + h * 0.02, bx, by);
        g.stroke();
        const n = (26 + h * 0.24) | 0,
          dark = 0.22 + r() * 0.5;
        for (let k = 0; k < n; k++) {
          const ox = (r() + r() - 1) * sp * 0.78,
            oy = (r() + r() - 1) * h * 0.035 - Math.abs(ox) * 0.05,
            an = -1.57 + (ox / sp) * 1.0 + (r() - 0.5) * 0.7,
            L = h * (0.028 + r() * 0.045);
          g.globalAlpha = dark * (0.35 + r() * 0.65);
          g.lineWidth = Math.max(0.35, h * 0.0042 * (0.6 + r()));
          g.beginPath();
          g.moveTo(bx + ox, by + oy);
          g.lineTo(bx + ox + Math.cos(an) * L, by + oy + Math.sin(an) * L);
          g.stroke();
        }
      }
    }
    trunk(g, x, y, h, r, tips, a = -1.57 + (r() - 0.5) * 0.35, d = 0) {
      if (d > 6) {
        tips.push([x, y]);
        return;
      }
      const L = h * (d ? 0.24 : 0.27) * Math.pow(0.8, d) * (0.75 + r() * 0.5),
        X = x + Math.cos(a) * L,
        Y = y + Math.sin(a) * L;
      g.globalAlpha = 0.85;
      g.lineCap = 'round';
      g.lineWidth = Math.max(0.5, h * 0.058 * Math.pow(0.64, d));
      g.beginPath();
      g.moveTo(x, y);
      g.quadraticCurveTo((x + X) / 2 + (r() - 0.5) * L * 0.5, (y + Y) / 2 + (r() - 0.5) * L * 0.2, X, Y);
      g.stroke();
      if (d > 1) tips.push([X, Y]);
      const n = d < 1 ? 3 : r() < 0.25 ? 3 : 2,
        tw = (r() - 0.5) * 0.5;
      for (let i = 0; i < n; i++) {
        let na = a + (i - (n - 1) / 2) * (0.5 + r() * 0.62) + tw;
        na = na * 0.86 + -1.57 * 0.14;
        this.trunk(g, X, Y, h, r, tips, na, d + 1);
      }
    }
    blossom(x, y, h, r, tone, pig) {
      const g = this.g,
        tips = [];
      this.veil(x, y - h * 0.62, h * 0.55, h * 0.42, 0.85);
      this.trunk(g, x, y, h, r, tips);
      const bb = [x - h, y - h * 1.5, x + h, y + 6];
      this.press(PIG.sumi, tone * 1.25, bb);
      for (let pass = 0; pass < 3; pass++) {
        for (const [tx, ty] of tips)
          for (let k = 0; k < [1, 2, 3][pass]; k++) {
            const R = h * [0.06, 0.02, 0.0085][pass] * (0.45 + r() * 0.9),
              sp = h * [0.1, 0.09, 0.13][pass];
            g.globalAlpha = [0.05, 0.16, 0.55][pass];
            g.beginPath();
            g.ellipse(tx + (r() + r() - 1) * sp, ty + (r() + r() - 1) * sp, R, R * 0.8, r() * 3, 0, 7);
            g.fill();
          }
        this.press(pg(pig), [0.75, 0.8, 0.95][pass], bb, 0.35);
      }
      for (let k = 0; k < 26; k++) {
        const R = h * 0.008 * (0.6 + r());
        g.globalAlpha = 0.6;
        g.beginPath();
        g.ellipse(x + (r() + r() - 1) * h * 0.9, y + r() * h * 0.07 - h * 0.01, R * 1.3, R * 0.7, 0, 0, 7);
        g.fill();
      }
      this.press(pg(pig), 0.8, bb, 0.3);
    }

    veil(x0, y0, rx, ry, a) {
      const pc = this.m.paper;
      for (let Y = Math.max(0, (y0 - ry * 2) | 0); Y < Math.min(H, y0 + ry * 2); Y++)
        for (let X = Math.max(0, (x0 - rx * 2) | 0); X < Math.min(W, x0 + rx * 2); X++) {
          const e = Math.pow((X - x0) / rx, 2) + Math.pow((Y - y0) / ry, 2);
          this.lift(Y * W + X, a * Math.exp(-e * 1.5) * (0.6 + 0.8 * noise(X * 0.008, Y * 0.02)), pc);
        }
    }

    birds(w, G, r) {
      const g = this.g,
        n = Math.round(clamp(w.talk / 3, 3, 13)),
        x = (w.bx ?? (w.x < 0.5 ? 0.7 : 0.26)) * W,
        y = G.base - H * mix(0.13, 0.2, G.t),
        S = mix(7, 16, G.t);
      g.lineCap = 'round';
      for (let i = 0; i < n; i++) {
        const q = i - (n - 1) / 2,
          bx = x + q * S * 2.3 + (r() - 0.5) * S,
          by = y + Math.abs(q) * S * 0.75 + (r() - 0.5) * S * 1.2,
          k = S * (0.6 + r() * 0.5),
          up = 0.25 + r() * 0.5;
        for (const d of [-1, 1]) {
          g.globalAlpha = 0.95;
          g.lineWidth = k * 0.13;
          g.beginPath();
          g.moveTo(bx, by);
          g.quadraticCurveTo(bx + d * k * 0.45, by - k * up, bx + d * k, by - k * 0.08);
          g.stroke();
        }
      }
      this.press(PIG.sumi, 0.9 + G.t * 0.5, [x - S * 40, y - S * 4, x + S * 40, y + S * 14]);
    }
    gold(w, G, r) {
      // a walk under the full moon leaves gold leaf in the mist
      const bars = [],
        y = G.base - H * 0.055,
        dir = w.x < 0.5 ? 1 : -1;
      const E = dir > 0 ? W : 0;
      for (const [ln, off, rr, sh] of [
        [0.27, -36, 9, 0],
        [0.52, -6, 12, 0],
        [0.12, -6, 7, 0.58],
        [0.36, 26, 9, 0],
      ])
        bars.push([E - dir * W * (sh + ln / 2) + dir * 20 * (sh ? 0 : 1), y + off, W * ln, rr]);
      const X0 = 0,
        Y0 = Math.max(0, (y - 100) | 0),
        Y1 = Math.min(H, (y + 120) | 0);
      for (let Y = Y0; Y < Y1; Y++)
        for (let X = X0; X < W; X++) {
          let D = 1e9;
          for (const [cx, cy, l, R] of bars) {
            const dx = Math.max(0, Math.abs(X - cx) - l / 2),
              q = Math.hypot(dx, Y - cy) - R;
            const h = clamp(0.5 + (0.5 * (D - q)) / 9);
            D = mix(D, q, h) - 9 * h * (1 - h) * 0.8;
          }
          const speck = noise(X * 0.55, Y * 0.55),
            a = (1 - ss(-1, 1, D + (noise(X * 0.2, Y * 0.2) - 0.5) * 2)) * 0.94,
            dust = D > 0 && D < 46 && speck > 0.885 + D * 0.002 ? 0.75 : 0,
            A = Math.max(a, dust);
          if (A <= 0) continue;
          const cxi = Math.floor((X + 13) / 64),
            cyi = Math.floor((Y + 20) / 64),
            leaf = lat[(cxi * 37 + cyi * 91) & 65535],
            seam = Math.min((X + 13) % 64, (Y + 20) % 64) < 1.2 ? 0.07 : 0;
          const sh = 0.86 + leaf * 0.13 + (fbm(X * 0.02, Y * 0.05, 3) - 0.5) * 0.22 + (noise(X * 0.8, Y * 0.8) - 0.5) * 0.07 + seam;
          this.lift(Y * W + X, A, [0.86 * sh, 0.67 * sh, 0.33 * sh]);
        }
    }
    render(ctx = this.cv.getContext('2d')) {
      const im = ctx.createImageData(W, H),
        d = im.data,
        b = this.buf,
        p = paper();
      for (let i = 0; i < W * H; i++) {
        const x = i % W,
          y = (i / W) | 0,
          vg = 1 - 0.055 * Math.pow(Math.hypot((x - W / 2) / W, (y - H / 2) / H) * 1.45, 3);
        for (let c = 0; c < 3; c++) d[i * 4 + c] = 255 * clamp(b[i * 3 + c] * vg + p[i] * (0.45 + 0.75 * b[i * 3 + c]));
        d[i * 4 + 3] = 255;
      }
      ctx.putImageData(im, 0, 0);
      return this.cv;
    }
  }
  return { W, H, Painting, rng, noise, fbm, PIG, clamp, ss, mix };
})();
