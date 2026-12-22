// Things that come only sometimes: what grows on a returning lake, and who visits.
const Marks = (() => {
  const { W, H, PIG: P, clamp, ss, mix, noise, fbm, rng } = Emaki,
    { lerp, dot, matsu } = Compose.kit,
    X = Scenes.kit,
    { wipe, brush, curve } = X;
  // press with pooling, so a flat silhouette reads as one loaded brush
  function pool(p, pig, a, b) {
    const x0 = Math.max(0, b[0] | 0),
      y0 = Math.max(0, b[1] | 0),
      w = Math.min(W, b[2] | 0) - x0,
      h = Math.min(H, b[3] | 0) - y0;
    if (w <= 0 || h <= 0) return;
    const s = 110 / (b[3] - b[1]),
      d = p.g.getImageData(x0, y0, w, h).data;
    for (let y = 0; y < h; y++)
      for (let x = 0; x < w; x++) {
        const v = d[(y * w + x) * 4 + 3];
        if (v)
          p.ink(
            (y + y0) * W + x + x0,
            (v / 255) * a * (0.55 + 0.95 * fbm(x * 0.07 * s * 1.4 + 3, y * 0.1 * s * 1.4, 3)) * (0.86 + 0.28 * noise((x + x0) * 0.4, (y + y0) * 0.4)),
            pig,
          );
      }
    p.g.clearRect(0, 0, W, H);
  }
  // shapes live in a 100-unit box, feet on 100, facing right
  const INK = P.sumi,
    RUST = lerp(P.rust, P.ochre, 0.45),
    FAWN = lerp(P.rust, P.sumi, 0.35),
    RED = [0.14, 1.3, 1.45],
    GREEN = lerp(P.moss, P.sumi, 0.25);
  const V = {
    owl: [
      ['f', 'M50 14C31 14 24 30 25 50C26 74 38 90 50 92C62 90 74 74 75 50C76 30 69 14 50 14ZM30 26L44 14L24 4ZM70 26L76 4L56 14Z', FAWN, 1.0],
      ['f', 'M27 44C24 62 32 82 42 88C36 74 33 58 34 46ZM73 44C76 62 68 82 58 88C64 74 67 58 66 46Z', INK, 0.9],
      ['w', 'M40 24A11 11 0 1 0 40.1 24ZM60 24A11 11 0 1 0 60.1 24Z', 0.92],
      ['f', 'M40 24A11 11 0 1 0 40.1 24ZM60 24A11 11 0 1 0 60.1 24Z', P.ochre, 0.8],
      ['f', 'M41 29.5A5.5 5.5 0 1 0 41.1 29.5ZM59 29.5A5.5 5.5 0 1 0 59.1 29.5ZM50 40L46 45L50 53L54 45Z', INK, 2.4],
      ['s', 'M43 60l0 5M50 62l0 5M57 60l0 5M46 71l0 5M54 71l0 5M50 80l0 4', 2, INK, 1.4],
      ['s', 'M43 90l-2 6M57 90l2 6', 4, INK, 1.6],
      ['f', 'M27 96C38 92 62 92 73 96L70 122L78 128L22 128L30 122Z', INK, 1.15],
    ],
    hare: [
      [
        'f',
        'M20 95C6 82 10 58 30 52C44 48 56 51 62 45C64 38 70 34 77 36C87 39 93 47 90 52C87 57 79 57 75 58C78 70 74 82 76 91L84 95L66 96L62 82C58 90 52 93 46 95ZM72 38C62 30 54 16 56 2C66 8 76 24 77 37ZM77 37C73 26 72 12 78 0C85 12 86 27 82 38Z',
        FAWN,
        0.95,
      ],
      ['w', 'M13 76A7 7 0 1 0 13.1 76ZM46 94C40 82 42 70 50 64C46 74 47 86 54 93Z', 0.55],
      ['s', 'M24 94C20 78 30 66 42 68M60 11C66 18 71 28 73 35', 1.5, INK, 1.1],
      ['f', 'M80 42.5A2.6 2.6 0 1 0 80.1 42.5Z', INK, 3],
    ],
    crane: [
      ['s', 'M46 60L43 80L45 100M54 60L57 80L55 100M45 100l8 0M55 100l8 0', 1.7, INK, 2],
      ['w', 'M24 52C32 36 56 32 70 42C68 58 48 66 24 52Z', 0.97],
      ['l', 'M24 52C32 36 56 32 70 42C68 58 48 66 24 52Z', 1.2, INK, 1.2],
      ['f', 'M36 50C24 46 12 54 6 74C16 66 20 66 18 76C26 66 30 66 30 72C36 62 44 58 46 54Z', INK, 2.2],
      ['s', 'M66 44C84 36 64 24 73 11', 5.2, INK, 2],
      ['w', 'M73 6A5 5 0 1 0 73.1 6Z', 0.95],
      ['l', 'M73 6A5 5 0 1 0 73.1 6Z', 0.9, INK, 1.2],
      ['s', 'M77 11L95 15', 2, INK, 1.7],
      ['f', 'M68 8C70 2 77 2 78 7Z', RED, 1.8],
    ],
    heron: [
      ['s', 'M48 62L46 82L47 100M55 62L58 82L56 100', 1.7, INK, 1.9],
      ['f', 'M8 66C26 40 50 36 66 44C70 56 54 66 36 64C26 63 16 66 8 66Z', lerp(P.slate, P.indigo, 0.4), 0.95],
      ['s', 'M64 47C82 42 60 28 72 14', 5, lerp(P.slate, P.indigo, 0.3), 0.9],
      ['f', 'M66 13C69 7 78 7 82 12L100 17L80 18C74 20 68 18 66 13Z', INK, 1.5],
      ['s', 'M68 12C60 10 54 12 46 18', 1.5, INK, 1.8],
      ['s', 'M14 65C28 56 44 54 60 58', 1.4, INK, 1.1],
    ],
    goose: [
      ['f', 'M8 58C24 48 50 46 70 52C80 50 85 42 91 38C96 36 98 39 98 41L106 43L97 45C91 53 78 62 66 63C46 66 24 64 8 58Z', FAWN, 0.9],
      ['f', 'M36 54C30 34 18 18 2 10C10 10 14 11 20 14C16 9 16 8 18 6C36 14 54 32 60 53Z', INK, 1.25],
      ['f', 'M50 52C54 34 62 18 78 4C76 14 76 14 80 14C74 28 68 40 66 53Z', INK, 0.75],
      ['f', 'M76 50C82 48 86 42 91 38C96 36 98 39 98 41L106 43L97 45C92 52 86 57 80 59Z', INK, 1.5],
      ['f', 'M8 58L0 53L4 60L0 64Z', INK, 1.2],
    ],
    goat: [
      [
        'f',
        'M20 48C26 36 46 38 62 38C68 34 72 26 78 24C84 22 90 28 97 36C96 41 90 42 84 41C82 52 78 60 72 64L72 78L74 94L67 94L65 78L62 68C52 72 42 72 36 68L34 80L36 94L29 94L27 80L25 66C19 62 17 54 20 48Z',
        P.slate,
        0.42,
      ],
      [
        'l',
        'M20 48C26 36 46 38 62 38C68 34 72 26 78 24C84 22 90 28 97 36C96 41 90 42 84 41C82 52 78 60 72 64L72 78L74 94L67 94L65 78L62 68C52 72 42 72 36 68L34 80L36 94L29 94L27 80L25 66C19 62 17 54 20 48Z',
        1.5,
        INK,
        1.5,
      ],
      ['s', 'M58 70L58 94M42 71L43 94', 4, INK, 0.8],
      ['s', 'M79 24C77 8 62 -2 50 8M82 24C82 6 70 -4 60 -3', 3.6, INK, 1.9],
      ['s', 'M88 42C89 50 87 54 85 58M86 43C86 49 84 52 82 55', 1.7, INK, 1.4],
      ['f', 'M85 30A2 2 0 1 0 85.1 30Z', INK, 3],
      ['f', 'M4 100L14 93L82 93L98 100Z', INK, 1.1],
      ['s', 'M20 48C14 46 14 42 16 40', 3, INK, 1.3],
    ],
    crow: [
      ['f', 'M4 74L34 54C42 36 56 28 68 28C74 21 85 22 87 30L100 37L87 39C87 56 74 72 56 73C44 75 30 72 6 82Z', INK, 2.3],
      ['w', 'M79 28.5A1.9 1.9 0 1 0 79.1 28.5Z', 0.9],
      ['s', 'M20 72C34 68 48 60 58 46M26 74C40 72 54 66 64 54', 1, P.indigo, 0.1],
      ['s', 'M54 73L52 92M62 72L62 92M46 92L68 93', 2.4, INK, 2],
    ],
    frog: [
      [
        'f',
        'M12 90C8 72 26 60 42 50C52 38 60 33 68 33C70 23 82 23 84 33C94 38 97 47 90 53C82 59 77 63 77 72L82 88L92 94L70 94L66 78C62 88 52 90 44 90L58 95L14 95Z',
        GREEN,
        1.0,
      ],
      ['s', 'M20 88C20 74 34 66 48 70C56 74 54 84 44 90M72 50C80 52 88 50 93 46', 2, INK, 1.3],
      ['w', 'M77 26A4.6 4.6 0 1 0 77.1 26Z', 0.85],
      ['f', 'M78 28A2.8 2.8 0 1 0 78.1 28Z', INK, 3],
      ['f', 'M30 66A3 2.4 0 1 0 30.1 66ZM42 58A3 2.4 0 1 0 42.1 58ZM54 50A2.6 2 0 1 0 54.1 50Z', INK, 0.9],
    ],
    fox: [
      ['f', 'M36 96C14 100 0 84 6 60C14 74 30 70 44 80Z', RUST, 1.35],
      [
        'f',
        'M36 95C28 78 38 60 50 50C54 42 52 34 55 28L53 8L64 19L75 9L77 25C82 30 90 36 98 42C93 48 84 48 77 48C78 60 75 78 77 95L68 95L65 78L58 95Z',
        RUST,
        1.35,
      ],
      ['w', 'M6 60C4 68 5 74 8 79C12 77 14 74 14 70ZM98 42C92 40 84 42 77 48C84 48 93 48 98 42ZM66 50C62 60 64 70 66 78C70 70 74 60 74 50Z', 0.85],
      [
        'f',
        'M53 8L58 14L56 22ZM75 9L70 14L75 20ZM68 88L77 88L77 95L68 95ZM55 88L61 88L58 95L50 95ZM96 40A2.4 2.4 0 1 0 96.1 40ZM75 31A2.3 2.3 0 1 0 75.1 31Z',
        INK,
        2.2,
      ],
    ],
    kite: [
      [
        'f',
        'M50 38C36 30 18 28 0 42L10 43L3 50L14 48L11 56L20 53C30 50 40 51 45 56L43 74L32 94L50 84L68 94L57 74L55 56C60 51 70 50 80 53L89 56L86 48L97 50L90 43L100 42C82 28 64 30 50 38Z',
        FAWN,
        1.35,
      ],
      ['f', 'M0 42L10 43L3 50L14 48L11 56L20 53L26 44C18 40 8 40 0 42ZM100 42L90 43L97 50L86 48L89 56L80 53L74 44C82 40 92 40 100 42Z', INK, 1.4],
      ['f', 'M50 28C45 28 44 36 46 42L54 42C56 36 55 28 50 28ZM50 25L48 30L52 30Z', INK, 1.2],
      ['w', 'M27 43C30 41 35 42 37 45L30 49ZM73 43C70 41 65 42 63 45L70 49Z', 0.5],
      ['s', 'M38 90L46 76M62 90L54 76M50 84L50 72', 1.1, INK, 1.2],
    ],
    dragonfly: [
      ['w', 'M52 36C34 14 14 6 4 12C2 22 26 34 50 40ZM56 36C66 12 84 0 95 4C98 16 78 32 58 40Z', 0.55],
      [
        'f',
        'M52 36C34 14 14 6 4 12C2 22 26 34 50 40ZM56 36C66 12 84 0 95 4C98 16 78 32 58 40ZM50 42C30 38 10 42 4 52C12 60 34 54 52 46ZM58 42C76 34 94 36 99 45C94 54 74 54 58 47Z',
        P.slate,
        0.24,
      ],
      [
        'l',
        'M52 36C34 14 14 6 4 12C2 22 26 34 50 40ZM56 36C66 12 84 0 95 4C98 16 78 32 58 40ZM50 42C30 38 10 42 4 52C12 60 34 54 52 46ZM58 42C76 34 94 36 99 45C94 54 74 54 58 47Z',
        0.9,
        INK,
        1.2,
      ],
      ['s', 'M52 38C38 26 22 16 8 14M57 38C68 22 82 10 93 8M51 44C36 44 20 48 8 52M58 44C72 42 86 42 96 46', 0.6, INK, 0.9],
      ['s', 'M54 46C52 62 46 80 38 99', 4.2, RED, 1.35],
      ['s', 'M55 32L54 48', 9, RED, 1.35],
      ['f', 'M52 23A6 5 0 1 0 52.1 23ZM60 23A6 5 0 1 0 60.1 23Z', RED, 1.9],
    ],
    deer: [
      [
        'f',
        'M18 50C24 41 46 44 58 43C65 38 67 30 68 22L60 15L71 17C78 15 88 22 96 28C94 33 86 33 80 31C80 44 78 54 71 61L70 78L72 98L67 98L65 78L63 65C52 67 44 66 37 63L32 78L33 98L28 98L27 78L25 63C18 60 15 55 18 50Z',
        FAWN,
        1.0,
      ],
      ['s', 'M58 65L57 98M41 65L43 98', 3, FAWN, 1.3],
      ['s', 'M72 17C66 6 60 2 62 -12M66 5L54 -2M75 16C76 4 82 0 80 -14M77 4L89 -4', 2.2, INK, 1.8],
      ['w', 'M17 50C12 50 11 56 14 60C18 58 20 55 20 52Z', 0.85],
      [
        'w',
        'M28 50A1.8 1.8 0 1 0 28.1 50ZM36 54A1.8 1.8 0 1 0 36.1 54ZM43 49A1.8 1.8 0 1 0 43.1 49ZM50 54A1.8 1.8 0 1 0 50.1 54ZM30 57A1.6 1.6 0 1 0 30.1 57ZM57 49A1.7 1.7 0 1 0 57.1 49Z',
        0.75,
      ],
      ['f', 'M80 22A2 2 0 1 0 80.1 22ZM95 27A2 2 0 1 0 95.1 27Z', INK, 3],
    ],
    turtle: [
      ['f', 'M80 74C86 58 100 58 100 68C100 76 92 80 82 82ZM28 78L18 94L34 95L42 80ZM62 80L68 95L84 93L76 76ZM16 80L4 86L16 84Z', GREEN, 0.95],
      ['f', 'M12 80C14 52 36 40 52 41C72 42 86 58 87 80C64 86 34 86 12 80Z', lerp(P.sumi, P.moss, 0.5), 1.45],
      [
        'x',
        'M12 78C34 84 66 84 87 78M36 48L30 62L40 74L60 74L70 62L63 47M30 62L15 66M70 62L85 66M40 74L36 82M60 74L64 82M36 48L30 45M63 47L70 48',
        1.6,
        0.75,
      ],
      ['f', 'M93 64A1.9 1.9 0 1 0 93.1 64Z', INK, 3],
    ],
  };
  const NAMES = {
    owl: 'Owl',
    hare: 'Hare',
    crane: 'Crane',
    goose: 'Wild goose',
    goat: 'Mountain goat',
    crow: 'Crow',
    frog: 'Frog',
    fox: 'Fox',
    kite: 'Kite',
    dragonfly: 'Dragonfly',
    deer: 'Deer',
    turtle: 'Turtle',
  };
  function animal(p, k, x, y, h, dir = 1, tone = 1) {
    const g = p.g,
      s = h / 100,
      b = [x - h * 0.7, y - h * 1.25, x + h * 0.7, y + h * 0.35],
      put = (f) => {
        g.save();
        g.translate(x, y);
        g.scale(s * dir, s);
        g.translate(-50, -100);
        g.lineCap = g.lineJoin = 'round';
        g.globalAlpha = 1;
        f();
        g.restore();
      };
    if (k === 'owl') y -= h * 0.26;
    put(() => V[k].forEach((q) => q[0] === 'f' && g.fill(new Path2D(q[1]))));
    wipe(p, [0.95, 0.93, 0.88], 0.88, b);
    for (const [t, d, a, c, e] of V[k]) {
      const path = new Path2D(d);
      if (t === 'f') {
        put(() => g.fill(path));
        pool(p, a, c * tone, b);
      }
      if (t === 'w') {
        put(() => g.fill(path));
        wipe(p, [0.965, 0.95, 0.91], a, b);
      }
      if (t === 's' || t === 'l') {
        put(() => {
          g.lineWidth = Math.max(a, 0.8 / s);
          g.stroke(path);
        });
        pool(p, c, e * tone, b);
      }
      if (t === 'x') {
        put(() => {
          g.lineWidth = a;
          g.stroke(path);
        });
        wipe(p, [0.86, 0.88, 0.78], c, b);
      }
    }
  }

  // Cairn numbers: the lake you keep coming back to keeps gaining.
  const STEPS = [1, 3, 7, 12, 42, 77, 108];
  function returning(p, w, cx, cy, wide, visits, o = {}) {
    const st = STEPS.filter((v) => visits >= v).length,
      r = rng(m0(w) + 77),
      g = p.g,
      L = X.lake(p, w, cx, cy, wide, {
        tilt: o.tilt || 0.42,
        deep: [0.12, 0.75, 0.8, 0.85, 0.92, 1, 1.05][st - 1],
        tone: [0.62, 1, 1, 1, 1.05, 1.08, 1.1][st - 1],
      }),
      s = wide / 760,
      B = [cx - wide * 0.6, cy - wide * 0.5, cx + wide * 0.6, cy + wide * 0.4];
    if (st >= 7) {
      const R = 58 * s,
        mx = cx + wide * 0.1,
        my = cy + wide * 0.02;
      for (let y = (my - R * 1.0) | 0; y < my + R * 3.0; y++)
        for (let x = (mx - R * 1.5) | 0; x < mx + R * 1.5; x++) {
          if (!L.inside(x, y)) continue;
          const e = Math.hypot(x - mx + (noise(x * 0.02, y * 0.35) - 0.5) * 14 * s, (y - my) / 0.62),
            a = 1 - ss(R - 2, R + 2, e),
            v = (y - my) / R,
            tr =
              v > 0.5
                ? ss(0.52, 0.66, noise(3, (y * 0.22) / s)) *
                  (1 - ss(0.3, 0.9, Math.abs(x - mx) / R + (noise(x * 0.05, y * 0.3) - 0.5) * 0.5)) *
                  (1 - ss(0.8, 2.6, v)) *
                  0.75
                : 0;
          p.lift(y * W + x, Math.max(a * 0.96, tr), [0.985, 0.965, 0.9]);
        }
    }
    if (st >= 3) {
      const pads = [];
      for (let t = 0; t < 900 && pads.length < [0, 0, 16, 26, 34, 38, 40][st - 1]; t++) {
        const a = r() * 6.28,
          q = 0.52 + 0.42 * r(),
          x = cx + Math.cos(a) * q * wide * 0.47,
          y = cy + Math.sin(a) * q * wide * L.tilt * 0.47,
          R = (15 + 17 * r()) * s * mix(0.75, 1.2, (y - cy) / (wide * L.tilt) + 0.5);
        if (
          !L.inside(x - R, y) ||
          !L.inside(x + R, y) ||
          !L.inside(x, y + R * 0.4) ||
          pads.some((k) => Math.hypot(k[0] - x, (k[1] - y) * 2.2) < (k[2] + R) * 0.86) ||
          Math.hypot(x - cx - wide * 0.1, (y - cy) * 1.6) < 92 * s
        )
          continue;
        pads.push([x, y, R, r() * 6.28]);
      }
      pads.sort((a, b) => a[1] - b[1]);
      const pad = ([x, y, R, a], q = 1) => {
        g.beginPath();
        g.moveTo(x, y);
        g.ellipse(x, y, R * q, R * 0.42 * q, 0, a + 0.22, a + 6.283 - 0.22);
        g.closePath();
        g.fill();
      };
      g.globalAlpha = 1;
      pads.forEach((k) => pad(k));
      wipe(p, p.spec.paper, 0.8, B);
      pads.forEach((k) => {
        g.globalAlpha = 0.55 + 0.4 * noise(k[0], k[1]);
        pad(k);
      });
      p.press(lerp(P.moss, matsu, 0.5), 1.0, B, 0.4);
      pads.forEach((k) => {
        for (let j = 0; j < 9; j++) {
          const a = k[3] + 0.5 + j * 0.66;
          g.globalAlpha = 0.6;
          brush(
            g,
            [
              [k[0], k[1]],
              [k[0] + Math.cos(a) * k[2] * 0.86, k[1] + Math.sin(a) * k[2] * 0.36],
            ],
            0.9 * s,
            0.4,
          );
        }
      });
      p.press(lerp(matsu, P.sumi, 0.4), 0.9, B);
      if (st >= 4)
        for (const k of pads.filter((_, i) => i % 3 === 1).slice(0, st >= 5 ? 9 : 7)) {
          const x = k[0] + k[2] * 0.3,
            h = (20 + r() * 16) * s,
            y = k[1],
            R = 14 * s * mix(0.8, 1.2, r());
          g.globalAlpha = 0.8;
          brush(g, curve([x, y], [x + 2, y - h * 0.5], [x, y - h]), 2 * s, 1.4 * s);
          p.press(lerp(P.moss, P.sumi, 0.3), 1.2, B);
          const pet = (q) => {
            for (const a of [-1.15, 1.15, -0.62, 0.62, 0]) {
              g.save();
              g.translate(x, y - h);
              g.rotate(a);
              g.beginPath();
              g.moveTo(0, R * 0.25);
              g.quadraticCurveTo(-R * 0.62 * q, -R * 0.5, 0, -R * 1.45 * q);
              g.quadraticCurveTo(R * 0.62 * q, -R * 0.5, 0, R * 0.25);
              g.fill();
              g.restore();
            }
          };
          g.globalAlpha = 1;
          pet(1);
          wipe(p, [0.985, 0.955, 0.93], 0.97, B);
          g.globalAlpha = 0.3;
          pet(1);
          p.press(P.rose, 0.85, B, 0.3);
          g.globalAlpha = 0.45;
          pet(0.55);
          p.press(P.rose, 0.7, B, 0.3);
        }
    }
    if (st >= 6) {
      const x = cx - wide * 0.2,
        y = cy + wide * 0.015,
        l = 82 * s,
        b = [x - l * 1.6, y - l * 1.4, x + l * 1.6, y + l * 0.8],
        hull = () => {
          g.beginPath();
          g.moveTo(x - l, y - l * 0.16);
          g.quadraticCurveTo(x - l * 0.55, y + l * 0.2, x, y + l * 0.19);
          g.quadraticCurveTo(x + l * 0.6, y + l * 0.19, x + l * 1.05, y - l * 0.22);
          g.quadraticCurveTo(x + l * 0.3, y + l * 0.02, x - l, y - l * 0.16);
          g.closePath();
        };
      g.globalAlpha = 1;
      hull();
      g.fill();
      wipe(p, p.spec.paper, 0.95, b);
      hull();
      g.globalAlpha = 1;
      g.fill();
      pool(p, lerp(P.rust, P.sumi, 0.55), 1.3, b);
      g.lineWidth = 2 * s;
      hull();
      g.stroke();
      brush(
        g,
        [
          [x + l * 0.55, y + l * 0.22],
          [x + l * 0.1, y - l * 0.95],
        ],
        2.4 * s,
        1.8 * s,
      );
      p.press(P.sumi, 1.5, b);
      for (let j = 0; j < 5; j++) {
        g.globalAlpha = 0.4;
        brush(
          g,
          [
            [x - l * (0.8 - j * 0.1), y + l * (0.27 + j * 0.07)],
            [x + l * (0.8 - j * 0.12), y + l * (0.27 + j * 0.07)],
          ],
          2 * s,
          1,
        );
      }
      p.press(P.sumi, 0.6, b);
    }
    if (st >= 5) {
      const x = cx + wide * 0.335,
        y = cy - wide * 0.015;
      animal(p, 'heron', x, y, 205 * s, -1);
      for (let j = 0; j < 4; j++) {
        g.globalAlpha = 0.4;
        brush(
          g,
          [
            [x - 24 * s, y + j * 6 * s],
            [x + 22 * s, y + j * 6 * s],
          ],
          1.6 * s,
          0.8,
        );
      }
      p.press(P.sumi, 0.6, B);
    }
    return L;
  }
  const AIR = { goose: 190, kite: 150, dragonfly: 120 },
    SIZE = { owl: 100, hare: 84, crane: 150, goat: 125, crow: 80, frog: 84, fox: 100, deer: 135, turtle: 62 };
  function visit(p, k, scene) {
    const mx = p.spec.moon.x,
      d = mx < 0.5 ? 1 : -1;
    if (AIR[k]) return animal(p, k, W * (0.5 + d * 0.2), H * (k === 'dragonfly' ? Math.min(0.66, p.spec.hz + 0.16) : p.spec.hz * 0.62), AIR[k], -d);
    const [x, y] = Scenes.perch(scene, p);
    animal(p, k, x, y, SIZE[k] * (scene === 'meadow' ? 0.55 : 1), x < p.at[0] ? 1 : -1);
  }
  const m0 = (w) => Math.round((w.route[40][0] + 9) * 1000);
  return { visit, animal, returning, STEPS, V, NAMES, pool };
})();
