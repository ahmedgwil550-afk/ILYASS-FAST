(function (G) {
  const IF = G.IF || (G.IF = {});
  const { clamp, lerp, smooth, wrapAngle } = IF.math;

  const polar = (radii, ys, R, sx, sz) => radii.map((r, i) => {
    const a = (i / radii.length) * Math.PI * 2;
    return [Math.sin(a) * r * R * sx, ys[i], Math.cos(a) * r * R * sz];
  });

  // flat: fraction ranges forced to y=0 (the ice crossing); ramps: [fraction, lateral, roll]
  const list = [
    { id: 'atlas', name: 'قمم الأطلس', sub: 'ثلج وبحيرة جليدية', half: 9, laps: 2, flat: [[0.5, 0.72]], ice: [[0.54, 0.68]],
      points: polar([1, 0.9, 1.1, 1.18, 0.96, 0.78, 0.92, 1.1, 1.05, 0.86, 0.96, 1.14], [0, 2, 8, 14, 16, 9, 2, 0, 0, 3, 7, 3], 340, 1.14, 0.96),
      ramps: [[0.3, 0, true], [0.82, -3, false]] },
    { id: 'coast', name: 'ساحل اللؤلؤ', sub: 'بحر يلمع ونخيل', half: 9.5, laps: 2, flat: [], ice: [],
      points: polar([1.18, 1.14, 0.92, 0.84, 1, 1.18, 1.22, 1, 0.8, 0.88, 1.02, 1.1], [1, 1, 3, 9, 12, 7, 2, 1, 1, 4, 3, 1], 330, 1.12, 0.86),
      ramps: [[0.18, 2, false], [0.63, 0, true]] },
    { id: 'neon', name: 'مدينة النيون', sub: 'ليل ومطر وأضواء', half: 9, laps: 2, flat: [[0, 1]], ice: [],
      points: [[0, -285], [170, -282], [285, -235], [345, -125], [320, 0], [255, 80], [262, 170], [315, 255], [240, 330], [110, 332], [-25, 285], [-140, 248], [-255, 238], [-340, 150], [-355, 0], [-335, -150], [-262, -250], [-140, -285]].map((p, i, a) => { const q = a[(i + a.length - 1) % a.length], r = a[(i + 1) % a.length]; return [q[0] * 0.2 + p[0] * 0.6 + r[0] * 0.2, 0, q[1] * 0.2 + p[1] * 0.6 + r[1] * 0.2]; }),
      ramps: [[0.4, 0, false], [0.75, 3, true]] },
    { id: 'desert', name: 'أخاديد الصحراء', sub: 'غروب وغبار', half: 9.5, laps: 2, flat: [], ice: [],
      points: polar([1, 1.2, 1.1, 0.84, 0.76, 1, 1.18, 0.96, 1.12, 1.18, 0.88, 0.82], [0, 1, 6, 13, 15, 8, 2, 0, 5, 11, 6, 1], 340, 0.96, 1.1),
      ramps: [[0.12, 0, true], [0.56, -2, false], [0.86, 3, false]] },
  ];

  const catmull = (p0, p1, p2, p3, t) => p1.map((_, k) => 0.5 * (2 * p1[k] + (p2[k] - p0[k]) * t +
    (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t * t + (3 * p1[k] - p0[k] - 3 * p2[k] + p3[k]) * t * t * t));

  const cache = {};
  function build(id) {
    if (cache[id]) return cache[id];
    const def = list.find(t => t.id === id);
    const P = def.points.map(([x, y, z]) => [x * 1.22, y, z * 1.22]), n = P.length, dense = [];
    for (let i = 0; i < n; i++)
      for (let j = 0; j < 60; j++)
        dense.push(catmull(P[(i + n - 1) % n], P[i], P[(i + 1) % n], P[(i + 2) % n], j / 60));
    const cum = [0];
    for (let i = 1; i <= dense.length; i++) {
      const a = dense[i - 1], b = dense[i % dense.length];
      cum.push(cum[i - 1] + Math.hypot(b[0] - a[0], b[2] - a[2]));
    }
    const length = cum[dense.length];
    const N = Math.round(length / 2), step = length / N, samples = [];
    for (let i = 0, j = 0; i < N; i++) {
      const s = i * step;
      while (cum[j + 1] < s) j++;
      const t = (s - cum[j]) / (cum[j + 1] - cum[j] || 1), a = dense[j], b = dense[(j + 1) % dense.length];
      let y = lerp(a[1], b[1], t);
      const f = s / length;
      for (const [f0, f1] of def.flat) y *= 1 - smooth(f0 - 0.06, f0, f) * (1 - smooth(f1, f1 + 0.06, f));
      samples.push({ s, x: lerp(a[0], b[0], t), y, z: lerp(a[2], b[2], t) });
    }
    for (let i = 0; i < N; i++) {
      const a = samples[(i + N - 1) % N], b = samples[(i + 1) % N], c = samples[i];
      const l = Math.hypot(b.x - a.x, b.z - a.z);
      c.tx = (b.x - a.x) / l; c.tz = (b.z - a.z) / l; c.h = Math.atan2(c.tx, c.tz);
      c.slope = (b.y - a.y) / l;
    }
    for (let i = 0; i < N; i++) // positive k = right-hand bend
      samples[i].k = -wrapAngle(samples[(i + 3) % N].h - samples[(i + N - 3) % N].h) / (6 * step);

    const mod = s => ((s % length) + length) % length;
    function at(s) {
      const u = mod(s) / step, i = Math.floor(u) % N, t = u - Math.floor(u);
      const a = samples[i], b = samples[(i + 1) % N];
      let tx = lerp(a.tx, b.tx, t), tz = lerp(a.tz, b.tz, t);
      const l = Math.hypot(tx, tz); tx /= l; tz /= l;
      return { s: mod(s), x: lerp(a.x, b.x, t), y: lerp(a.y, b.y, t), z: lerp(a.z, b.z, t), tx, tz, rx: -tz, rz: tx,
        h: Math.atan2(tx, tz), k: lerp(a.k, b.k, t), slope: lerp(a.slope, b.slope, t) };
    }
    function project(x, z, hint) {
      let best = 0, bd = Infinity;
      const check = i => {
        const c = samples[((i % N) + N) % N], d = (c.x - x) ** 2 + (c.z - z) ** 2;
        if (d < bd) { bd = d; best = ((i % N) + N) % N; }
      };
      if (hint >= 0) for (let i = -25; i <= 25; i++) check(Math.round(hint / step) + i);
      if (hint < 0 || bd > 900) for (let i = 0; i < N; i++) check(i);
      const c = samples[best];
      let s = c.s + clamp((x - c.x) * c.tx + (z - c.z) * c.tz, -step, step);
      const p = at(s);
      return { s: mod(s), d: (x - p.x) * p.rx + (z - p.z) * p.rz };
    }
    const ramps = def.ramps.map(([f, d, roll]) => ({ s: f * length, d, roll, w: 6, len: 11, h: 1.9 }));
    const pickups = [];
    for (let i = 1; i <= 9; i++) pickups.push({ s: (i / 9.6) * length, d: [-4.5, 0, 4.5][(i * 2) % 3], t: 0 });
    const ice = def.ice.map(([a, b]) => [a * length, b * length]);
    return (cache[id] = { def, id, length, half: def.half, samples, step, at, project, mod, ramps, pickups, ice });
  }
  IF.tracks = { list, build };
})(globalThis);
