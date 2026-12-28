(function (G) {
  const IF = G.IF || (G.IF = {});
  const { smooth, lerp, clamp, v3 } = IF.math;

  // material params: [roughness, metallic, emissive, type]
  const PAINT = [0.32, 0.65, 0, 1], STRIPE = [0.3, 0.5, 0, 11], GLASS = [0.05, 0.2, 0, 2], PLASTIC = [0.55, 0.1, 0, 0],
    RUBBER = [0.92, 0, 0, 3], CHROME = [0.18, 1, 0, 0], HEAD = [0.1, 0, 1, 9], TAIL = [0.15, 0, 1, 8];
  const BLACK = [0.012, 0.012, 0.014], W = [1, 1, 1];
  const skirt = { col: BLACK, par: PLASTIC }, paint = { col: W, par: PAINT }, stripe = { col: W, par: STRIPE };

  const spline = (pts, sub) => {
    const out = [];
    for (let i = 0; i < pts.length - 1; i++)
      for (let j = 0; j < sub; j++) {
        const t = j / sub, p0 = pts[Math.max(0, i - 1)], p1 = pts[i], p2 = pts[i + 1], p3 = pts[Math.min(pts.length - 1, i + 2)];
        out.push([0, 1].map(k => 0.5 * (2 * p1[k] + (p2[k] - p0[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t * t + (3 * p1[k] - p0[k] - 3 * p2[k] + p3[k]) * t * t * t)));
      }
    out.push(pts[pts.length - 1]);
    return out;
  };

  function build(spec) {
    const s = spec.shape, L = s.len, hl = L / 2, hw = s.wid / 2, R = s.wheel;
    const zf = L * 0.31, zr = -L * 0.3;
    const body = new IF.geom.Mesh();

    const width = z => {
      const t = z / hl;
      let w = hw * (1 - 0.2 * Math.pow(smooth(0.45, 1, t), 1.4) - 0.09 * smooth(0.65, 1, -t));
      w *= 1 + 0.035 * Math.exp(-(((z - zf) / 0.45) ** 2)) + 0.055 * Math.exp(-(((z - zr) / 0.5) ** 2)) - 0.03 * Math.exp(-((z / 0.6) ** 2));
      return w * Math.sqrt(1 - 0.4 * smooth(0.91, 1, Math.abs(t)));
    };
    const keys = [[-hl, s.tail - 0.06], [-hl * 0.88, s.tail], [s.cabR, s.tail + 0.01], [(s.cabR + s.cabF) / 2, (s.tail + s.hood) * 0.49],
      [s.cabF, s.hood], [hl * 0.8, lerp(s.nose, s.hood, 0.45)], [hl, s.nose * 0.86]];
    const top = z => {
      let i = 0;
      while (i < keys.length - 2 && z > keys[i + 1][0]) i++;
      const [z0, y0] = keys[i], [z1, y1] = keys[i + 1];
      return lerp(y0, y1, clamp((z - z0) / (z1 - z0), 0, 1));
    };
    const bottom = z => {
      let y = 0.2 + 0.12 * smooth(0.86, 1, Math.abs(z / hl));
      for (const c of [zf, zr]) {
        const dz = z - c, a = R * 1.2;
        if (Math.abs(dz) < a) y = Math.max(y, R + Math.sqrt(a * a - dz * dz) - 0.03);
      }
      return Math.min(y, top(z) - 0.12);
    };

    const zs = [];
    for (let i = 0; i <= 64; i++) zs.push(-hl + (L * i) / 64);
    const half = z => {
      const w = width(z), yb = bottom(z), yt = top(z), h = yt - yb;
      return spline([[0, yb], [w * 0.8, yb], [w * 0.955, yb + 0.025], [w, yb + h * 0.24], [w * 0.945, yb + h * 0.52],
        [w * 0.99, yb + h * 0.73], [w * 0.91, yt - 0.04], [w * 0.73, yt], [w * 0.4, yt + 0.012], [0, yt + 0.02]], 2);
    };
    const rings = zs.map(z => {
      const h = half(z);
      return h.map(p => [p[0], p[1], z]).concat(h.slice(1, -1).reverse().map(p => [-p[0], p[1], z]));
    });
    const nHalf = half(0).length, nRing = rings[0].length;
    // rounded nose and tail: shrink the end sections towards their middle
    for (const [end, dir] of [[0, -1], [1, 1]]) {
      const src = end ? rings[rings.length - 1] : rings[0], z = dir * hl;
      const mid = (top(z) + bottom(z)) / 2;
      for (const [out, k] of [[0.055, 0.955], [0.095, 0.84]]) {
        const ring = src.map(p => [p[0] * k, mid + (p[1] - mid) * k, z + dir * out]);
        if (end) { rings.push(ring); zs.push(z + dir * out); } else { rings.unshift(ring); zs.unshift(z + dir * out); }
      }
    }
    body.grid(rings, (r, c) => {
      const i = c < nHalf - 1 ? c : nRing - 1 - c; // profile index on either side
      const z = (zs[r] + zs[r + 1]) / 2, x = Math.abs(rings[r][c][0] + rings[r][(c + 1) % nRing][0]) / 2;
      if (i < 4) return skirt;
      if (z > hl - 0.13 && i < 9) return skirt;
      if (z < -hl + 0.06 && i < 8) return skirt;
      if (z > -0.75 && z < -0.25 && i >= 7 && i <= 9) return skirt;
      if (i >= 13) {
        if (s.stripe === 1 && x > 0.09 && x < 0.34) return stripe;
        if (s.stripe === 2 && x < 0.2) return stripe;
      }
      return paint;
    }, { wrap: true });
    for (const [ri, dir] of [[0, -1], [rings.length - 1, 1]]) {
      const ring = rings[ri], z = zs[ri];
      const mid = ring.reduce((a, p) => a + p[1], 0) / ring.length;
      // unshared vertices: colour and material must not blend between paint and trim
      ring.forEach((p, j) => {
        const q = ring[(j + 1) % nRing], low = (p[1] + q[1]) / 2 < mid - 0.02;
        const col = low ? BLACK : W, par = low ? PLASTIC : PAINT, n = [0, 0, dir];
        const k = [[0, mid, z + dir * 0.015], p, q].map(v => body.vert(v, n, col, [0, 0], par));
        body.tri(k[0], k[1], k[2]);
      });
    }

    // cabin
    const roofAt = z => {
      if (z < s.roofR) { const t = (z - s.cabR) / (s.roofR - s.cabR); return lerp(top(s.cabR), s.roof - 0.02, 1 - (1 - t) ** 1.7); }
      if (z > s.roofF) { const t = (s.cabF - z) / (s.cabF - s.roofF); return lerp(top(s.cabF), s.roof - 0.02, 1 - (1 - t) ** 1.45); }
      return s.roof - 0.02 + 0.03 * Math.sin(Math.PI * (z - s.roofR) / (s.roofF - s.roofR));
    };
    const cz = [];
    for (let i = 0; i <= 36; i++) cz.push(lerp(s.cabR - 0.05, s.cabF + 0.05, i / 36));
    const cab = cz.map(z => {
      const zc = clamp(z, s.cabR, s.cabF), w = width(z), base = top(z) - 0.03, roof = Math.max(roofAt(zc), base + 0.02);
      const k = smooth(0, 0.3, roof - base), wb = w * 0.8, wt = lerp(wb, w * 0.57, k);
      const h = spline([[wb, base], [lerp(wb, wt, 0.45) + 0.02, lerp(base, roof, 0.55)], [wt, roof - 0.05 * k], [wt * 0.84, roof - 0.004], [wt * 0.45, roof + 0.022], [0, roof + 0.028]], 2);
      return h.map(p => [p[0], p[1], z]).concat(h.slice(0, -1).reverse().map(p => [-p[0], p[1], z]));
    });
    const cn = cab[0].length;
    body.grid(cab, (r, c) => {
      const i = c < cn / 2 - 0.5 ? c : cn - 2 - c, z = (cz[r] + cz[r + 1]) / 2;
      const onRoof = z > s.roofR - 0.05 && z < s.roofF + 0.02;
      if (onRoof && i >= 5) {
        const x = Math.abs(cab[r][c][0] + cab[r][c + 1][0]) / 2;
        if (s.stripe === 1 && x > 0.09 && x < 0.34) return { col: W, par: STRIPE };
        if (s.stripe === 2 && x < 0.2) return { col: W, par: STRIPE };
        return { col: W, par: PAINT };
      }
      if (i === 4 || i === 5) return { col: W, par: PAINT };
      if (i < 4 && Math.abs(z - (s.roofR + s.roofF) / 2) < 0.05) return { col: BLACK, par: PLASTIC };
      return { col: [0.015, 0.02, 0.03], par: GLASS };
    });

    // lights, aero, mirrors, exhausts
    const fz = hl - 0.2, rz = -hl - 0.1;
    const head = [], tail = [];
    for (const sx of [-1, 1]) {
      const hx = sx * width(fz) * 0.66;
      body.box([sx * width(hl) * 0.5, 0.36, hl + 0.085], [0.4, 0.16, 0.05], BLACK, PLASTIC, sx * 0.28);
      body.box([hx, top(fz) - 0.035, fz + 0.02], [0.4, 0.06, 0.2], W, HEAD, sx * 0.3, 0.14);
      body.box([hx * 0.98, top(fz) - 0.1, hl + 0.07], [0.3, 0.025, 0.06], W, HEAD, sx * 0.45);
      head.push([hx, top(fz) - 0.04, hl + 0.1]);
      const tx = sx * width(-hl) * 0.56, ty = top(-hl) - 0.13;
      body.box([tx, ty, rz], [0.36, 0.07, 0.05], [1, 0.03, 0.02], TAIL, -sx * 0.12);
      tail.push([tx, ty, rz]);
      const mz = s.cabF - 0.12, mx = sx * (width(mz) * 0.95 + 0.11);
      body.box([mx, top(mz) + 0.1, mz], [0.22, 0.12, 0.15], W, PAINT);
      body.box([mx - sx * 0.14, top(mz) + 0.05, mz + 0.02], [0.24, 0.07, 0.08], BLACK, PLASTIC);
      body.box([sx * hw * 0.95, 0.24, (zf + zr) / 2], [0.12, 0.09, zf - zr - R * 2.4], BLACK, PLASTIC);
      body.tube([{ p: [sx * 0.46, 0.34, -hl + 0.22], r: 0.085 }, { p: [sx * 0.46, 0.34, -hl - 0.08], r: 0.09 }], 12, [0.5, 0.5, 0.52], CHROME, false);
      body.tube([{ p: [sx * 0.46, 0.34, -hl - 0.01], r: 0.06 }, { p: [sx * 0.46, 0.34, -hl - 0.05], r: 0.06 }], 10, BLACK, PLASTIC);
    }
    body.box([0, top(-hl) - 0.13, rz + 0.008], [width(-hl) * 0.8, 0.02, 0.035], [1, 0.03, 0.02], TAIL);
    body.box([0, 0.19, hl - 0.14], [width(hl - 0.3) * 1.95, 0.045, 0.36], BLACK, PLASTIC);
    for (let i = -2; i <= 2; i++) body.box([i * 0.24, 0.27, -hl + 0.16], [0.025, 0.17, 0.34], BLACK, PLASTIC);
    body.box([0, top(-hl) - 0.27, rz + 0.012], [0.46, 0.11, 0.02], [0.32, 0.32, 0.3], [0.6, 0, 0, 0]);
    const ww = width(-hl + 0.3);
    if (s.wing === 0) body.box([0, top(-hl + 0.15) + 0.04, -hl + 0.14], [ww * 1.7, 0.05, 0.22], W, PAINT, 0, 0.35);
    else {
      const wy = top(-hl + 0.3) + (s.wing === 2 ? 0.36 : 0.24);
      body.box([0, wy, -hl + 0.22], [ww * 1.96, 0.045, 0.34], s.wing === 2 ? BLACK : W, s.wing === 2 ? PLASTIC : PAINT, 0, 0.12);
      for (const sx of [-1, 1]) {
        body.box([sx * ww * 0.56, wy - 0.17, -hl + 0.3], [0.05, 0.34, 0.12], BLACK, PLASTIC, 0, 0.25);
        body.box([sx * ww * 0.99, wy, -hl + 0.22], [0.035, 0.17, 0.4], W, PAINT);
      }
    }

    // wheel, axle along x, outer face towards +x
    const wheel = new IF.geom.Mesh();
    const ring = (x, r, n = 32) => Array.from({ length: n }, (_, j) => [x, Math.cos((j / n) * Math.PI * 2) * r, Math.sin((j / n) * Math.PI * 2) * r]);
    wheel.grid([[-0.15, 0.7], [-0.17, 0.86], [-0.14, 0.975], [-0.07, 1], [-0.025, 0.975], [0.025, 0.975], [0.07, 1], [0.14, 0.975], [0.17, 0.86], [0.15, 0.7]].map(([x, r]) => ring(x, r * R)),
      r => ({ col: r === 4 ? [0.004, 0.004, 0.004] : [0.018, 0.018, 0.019], par: RUBBER }), { wrap: true });
    wheel.grid([ring(0.15, R * 0.71), ring(0.17, R * 0.68), ring(0.12, R * 0.63), ring(-0.14, R * 0.62)], () => ({ col: [0.55, 0.57, 0.6], par: CHROME }), { wrap: true });
    wheel.tube([{ p: [-0.13, 0, 0], r: R * 0.63 }, { p: [-0.12, 0, 0], r: R * 0.62 }], 24, BLACK, PLASTIC);
    wheel.tube([{ p: [0.01, 0, 0], r: R * 0.52 }, { p: [0.04, 0, 0], r: R * 0.52 }], 24, [0.25, 0.25, 0.27], [0.35, 1, 0, 0]);
    wheel.box([0.06, R * 0.28, -R * 0.36], [0.05, R * 0.34, R * 0.2], [0.7, 0.02, 0.01], [0.35, 0.3, 0, 0], 0, -0.9);
    for (let i = 0; i < 5; i++)
      for (const off of [-0.13, 0.13]) {
        const a = (i / 5) * Math.PI * 2 + off;
        wheel.box([0.125, Math.cos(a) * R * 0.37, Math.sin(a) * R * 0.37], [0.035, R * 0.55, R * 0.085], [0.6, 0.62, 0.66], CHROME, 0, a);
      }
    wheel.tube([{ p: [0.08, 0, 0], r: R * 0.17 }, { p: [0.16, 0, 0], r: R * 0.13 }], 14, [0.6, 0.62, 0.66], CHROME);

    const wx = hw - 0.16;
    return {
      body: body.data(), wheel: wheel.data(), radius: R, head, tail,
      wheels: [[wx, R, zf], [-wx, R, zf], [wx, R, zr], [-wx, R, zr]],
    };
  }

  IF.carModel = { build };
})(globalThis);
