(function (G) {
  const IF = G.IF || (G.IF = {});
  const { rng, fbm, noise2, clamp, lerp, smooth, v3 } = IF.math;
  const PI = Math.PI;
  const P = (rough = 0.8, metal = 0, emis = 0, type = 0) => [rough, metal, emis, type];
  const MATTE = P(), FOLIAGE = P(0.85, 0, 0, 5), SNOWY = P(0.7, 0, 0, 6), GLOW = P(0.4, 0, 1, 7), WINDOW = P(0.35, 0.2, 0, 4), LIT = P(0.3, 0, 1, 9);

  const newMesh = () => new IF.geom.Mesh();
  const rope = (m, pts, seg, col, par) => m.tube(pts.map(p => ({ p: [p[0], p[1], p[2]], r: p[3] })), seg, col, par);

  function blob(m, center, rad, rnd, col, par, rows = 9, cols = 12) {
    const off = rnd() * 50, pts = [];
    for (let r = 0; r <= rows; r++) {
      const th = (r / rows) * PI, row = [];
      for (let c = 0; c < cols; c++) {
        const ph = (c / cols) * PI * 2, k = 0.72 + 0.56 * noise2(off + c * 1.7, off + r * 1.9);
        row.push([center[0] + Math.sin(th) * Math.cos(ph) * rad[0] * k, center[1] + Math.cos(th) * rad[1] * k, center[2] + Math.sin(th) * Math.sin(ph) * rad[2] * k]);
      }
      pts.push(row);
    }
    m.grid(pts, () => ({ col, par }), { wrap: true });
  }

  const props = {
    pine(rnd) {
      const m = newMesh();
      rope(m, [[0, 0, 0, 0.28], [0, 2.4, 0, 0.18]], 7, [0.07, 0.04, 0.025], MATTE);
      for (let i = 0; i < 4; i++) {
        const y = 1.3 + i * 1.6, r = 2.7 - i * 0.52, h = 2.7;
        const jag = (rad, yy, col, par) => {
          const pts = [[0.05, yy + 0.25], [1, yy], [0.55, yy + h * 0.38], [0.02, yy + h]].map(([k, py], row) => Array.from({ length: 12 }, (_, j) => {
            const a = (j / 12) * PI * 2 + i, q = row === 1 ? (j % 2 ? 0.76 : 1.08) : 1;
            return [Math.cos(a) * rad * k * q, py - (row === 1 && !(j % 2) ? 0.22 : 0), Math.sin(a) * rad * k * q];
          }));
          m.grid(pts, () => ({ col, par }), { wrap: true });
        };
        jag(r, y, [0.018, 0.075, 0.048], FOLIAGE);
        jag(r * 0.74, y + h * 0.34, [0.72, 0.78, 0.86], P(0.65, 0, 0, 6));
      }
      return m;
    },
    rock(rnd, col = [0.14, 0.14, 0.15], par = SNOWY) {
      const m = newMesh();
      blob(m, [0, 0.5, 0], [1.6, 1.1, 1.3], rnd, col, par);
      return m;
    },
    palm(rnd) {
      const m = newMesh(), bend = 1.4;
      const trunk = Array.from({ length: 9 }, (_, i) => { const t = i / 8; return [bend * t * t, t * 7.6, 0, 0.27 - t * 0.12 + (i % 2) * 0.025]; });
      rope(m, trunk, 8, [0.17, 0.1, 0.05], MATTE);
      for (let f = 0; f < 9; f++) {
        const a = (f / 9) * PI * 2 + rnd() * 0.3, len = 3.4 + rnd();
        const rows = Array.from({ length: 8 }, (_, i) => {
          const t = i / 7, x = bend + Math.cos(a) * len * t, z = Math.sin(a) * len * t;
          const y = 7.6 + Math.sin(t * PI) * 1.0 - t * t * 1.9, w = Math.sin(Math.min(1, t * 1.05) * PI) * 0.75 * (i % 2 ? 0.7 : 1) + 0.02;
          return [[x - Math.sin(a) * w, y - 0.25 * w, z + Math.cos(a) * w], [x, y + 0.12, z], [x + Math.sin(a) * w, y - 0.25 * w, z - Math.cos(a) * w]];
        });
        m.grid(rows, () => ({ col: [0.035, 0.17, 0.035], par: FOLIAGE }));
      }
      blob(m, [bend, 7.3, 0], [0.42, 0.35, 0.42], rnd, [0.12, 0.07, 0.02], MATTE, 5, 8);
      return m;
    },
    cactus(rnd) {
      const m = newMesh(), g = [0.045, 0.14, 0.055];
      rope(m, [[0, 0, 0, 0.42], [0, 3.6, 0, 0.4], [0, 4.1, 0, 0.28], [0, 4.3, 0, 0.05]], 12, g, FOLIAGE);
      for (const [dir, y] of [[1, 1.7], [-1, 2.3]])
        rope(m, [[0, y, 0, 0.24], [dir * 0.75, y + 0.05, 0, 0.26], [dir * 1.05, y + 0.45, 0, 0.26], [dir * 1.08, y + 1.5, 0, 0.23], [dir * 1.08, y + 1.75, 0, 0.04]], 10, g, FOLIAGE);
      return m;
    },
    mesa(rnd) {
      const m = newMesh(), bands = [[0, 1.25], [0.12, 1.02], [0.3, 0.9], [0.33, 0.78], [0.55, 0.74], [0.58, 0.66], [0.82, 0.6], [0.86, 0.66], [1, 0.58], [1.02, 0.05]];
      const off = rnd() * 40;
      const pts = bands.map(([y, r], i) => Array.from({ length: 18 }, (_, j) => {
        const a = (j / 18) * PI * 2, k = r * (0.75 + 0.5 * noise2(off + j * 0.8, off + i * 0.25));
        return [Math.cos(a) * 9 * k, y * 17, Math.sin(a) * 9 * k];
      }));
      m.grid(pts, r => ({ col: [[0.3, 0.1, 0.04], [0.42, 0.17, 0.065], [0.22, 0.07, 0.035], [0.5, 0.25, 0.1]][r % 4], par: P(0.95) }), { wrap: true });
      return m;
    },
    building(rnd) {
      const m = newMesh(), h = 1;
      m.box([0, h / 2, 0], [1, h, 1], [0.025 + rnd() * 0.03, 0.025, 0.045], WINDOW);
      return m;
    },
    lamp() {
      const m = newMesh();
      rope(m, [[0, 0, 0, 0.14], [0, 6.4, 0, 0.09], [0.5, 7, 0, 0.08], [1.8, 7.1, 0, 0.07]], 8, [0.08, 0.08, 0.1], P(0.35, 0.8));
      m.box([2.1, 7.05, 0], [0.8, 0.14, 0.4], [1, 0.62, 0.3], P(0.4, 0, 1.2, 7));
      return m;
    },
    sign(rnd, col) {
      const m = newMesh();
      m.box([0, 0, 0], [0.18, 5.5, 1.5], [0.01, 0.01, 0.02], P(0.3, 0.6));
      for (const z of [-0.78, 0.78]) m.box([0, 0, z], [0.24, 5.6, 0.09], col, GLOW);
      for (let i = 0; i < 6; i++) m.box([0, -2.1 + i * 0.83, 0], [0.24, 0.4 * (0.4 + rnd() * 0.8), 0.9], col, GLOW);
      for (const y of [-2.8, 2.8]) m.box([0, y, 0], [0.24, 0.09, 1.6], col, GLOW);
      return m;
    },
    cabin() {
      const m = newMesh(), wood = [0.16, 0.075, 0.035];
      m.box([0, 1.5, 0], [7, 3, 5], wood, MATTE);
      const roof = [0.75, 0.8, 0.9];
      m.quad([-4, 2.8, 3.1], [4, 2.8, 3.1], [4, 5.2, 0], [-4, 5.2, 0], roof, SNOWY);
      m.quad([4, 2.8, -3.1], [-4, 2.8, -3.1], [-4, 5.2, 0], [4, 5.2, 0], roof, SNOWY);
      for (const x of [-3.5, 3.5]) m.quad([x, 3, 2.5], [x, 3, -2.5], [x, 4.9, 0], [x, 4.9, 0], wood, MATTE);
      for (const x of [-2, 2]) m.box([x, 1.7, 2.53], [1.2, 1, 0.08], [1, 0.55, 0.18], LIT);
      m.box([0, 1.1, 2.53], [1.1, 2.2, 0.08], [0.06, 0.03, 0.015], MATTE);
      return m;
    },
    pole() {
      const m = newMesh();
      m.box([0, 0.75, 0], [0.12, 1.5, 0.12], [0.03, 0.025, 0.02], MATTE);
      m.box([0, 1.55, 0], [0.16, 0.22, 0.16], [1, 0.18, 0.02], P(0.4, 0, 0.5, 7));
      return m;
    },
    crowd() {
      const m = newMesh(), r = rng(7);
      for (let row = 0; row < 3; row++) {
        m.box([0, 0.35 + row * 0.55, -row * 0.9], [14, 0.3 + row * 0.1, 0.9], [0.2, 0.2, 0.22], P(0.7, 0.3));
        for (let i = 0; i < 18; i++) {
          const col = [[0.7, 0.05, 0.05], [0.05, 0.2, 0.6], [0.8, 0.6, 0.05], [0.8, 0.8, 0.8], [0.05, 0.35, 0.15]][(r() * 5) | 0];
          const x = -6.6 + i * 0.76 + r() * 0.2, y = 0.7 + row * 0.6;
          m.box([x, y + 0.3, -row * 0.9], [0.42, 0.6, 0.3], col, MATTE);
          m.box([x, y + 0.75, -row * 0.9], [0.26, 0.26, 0.26], [0.45, 0.24, 0.14], MATTE);
        }
      }
      return m;
    },
  };

  function inLoop(track, x, z) {
    const s = track.samples;
    let inside = false;
    for (let i = 0, j = s.length - 8; i < s.length; j = i, i += 8)
      if ((s[i].z > z) !== (s[j].z > z) && x < ((s[j].x - s[i].x) * (z - s[i].z)) / (s[j].z - s[i].z) + s[i].x) inside = !inside;
    return inside;
  }

  function roadHash(track) {
    const cell = 40, map = new Map(), key = (i, j) => i * 10007 + j;
    for (const s of track.samples) {
      const k = key(Math.floor(s.x / cell), Math.floor(s.z / cell));
      if (!map.has(k)) map.set(k, []);
      map.get(k).push(s);
    }
    return (x, z) => {
      const ci = Math.floor(x / cell), cj = Math.floor(z / cell);
      let best = null, bd = 80 * 80;
      for (let i = -2; i <= 2; i++)
        for (let j = -2; j <= 2; j++)
          for (const s of map.get(key(ci + i, cj + j)) || []) {
            const d = (s.x - x) ** 2 + (s.z - z) ** 2;
            if (d < bd) { bd = d; best = s; }
          }
      return { s: best, d: Math.sqrt(bd) };
    };
  }

  const THEMES = { atlas: 0, coast: 1, neon: 2, desert: 3 };

  function build(kit, track) {
    const theme = THEMES[track.id], rnd = rng(97 + theme * 31), near = roadHash(track), H = track.half, L = track.length;
    const water = [-0.3, -1.0, -50, -1.0][theme], planeY = [-0.02, -1.0, 0, -1.0][theme]; // the ice road mirrors just above the terrain under it
    const iceMid = track.ice.length ? track.at((track.ice[0][0] + track.ice[0][1]) / 2) : null;
    const oasis = theme === 3 ? (() => { const p = track.at(L * 0.6); return { x: p.x + p.rx * 48, z: p.z + p.rz * 48 }; })() : null;

    const natural = (x, z, info) => {
      let h = 0;
      if (theme === 0) {
        h = (fbm(x * 0.008 + 3, z * 0.008, 5) - 0.42) * 30;
        const d = Math.hypot(x - iceMid.x, z - iceMid.z);
        h = lerp(-3, h, smooth(100, 190, d));
      } else if (theme === 1) {
        h = (fbm(x * 0.009, z * 0.009, 4) - 0.35) * 16;
        if (x > -40 && !inLoop(track, x, z)) h = lerp(h, -4, smooth(-40, 40, x));
        h = lerp(-4, h, smooth(70, 150, Math.hypot(x, z)));
      } else if (theme === 3) {
        h = (fbm(x * 0.007, z * 0.007 + 9, 5) - 0.42) * 34;
        h = lerp(-4, h, smooth(22, 46, Math.hypot(x - oasis.x, z - oasis.z)));
      }
      return h;
    };
    const height = (x, z) => {
      const info = near(x, z);
      const n = theme === 2 ? -0.03 : natural(x, z, info);
      if (!info.s) return n;
      const lake = theme !== 2 && n < water - 1;
      const t = smooth(H + (lake ? 4.5 : 8), H + (lake ? 16 : 40), info.d);
      return theme === 2 ? Math.min(n, info.s.y - 0.03) : lerp(info.s.y - 0.22, n, t);
    };

    // scatter props
    const groups = {}, occluders = [], lamps = [];
    const geo = {};
    const proto = (name, ...args) => geo[name] || (geo[name] = props[name.split(':')[0]](rng(name.length * 13 + theme), ...args));
    const place = (name, x, y, z, yaw, s, args = []) => {
      proto(name, ...args);
      const k = name + '|' + Math.floor(x / 220) + ',' + Math.floor(z / 220);
      (groups[k] || (groups[k] = { name, list: [] })).list.push(x, y, z, yaw, s[0], s[1], s[2], rnd());
    };
    const scatter = (name, count, minD, maxD, size, opts = {}) => {
      for (let i = 0, made = 0; i < count * 4 && made < count; i++) {
        const s = rnd() * L, p = track.at(s), side = rnd() < 0.5 ? -1 : 1, d = H + lerp(minD, maxD, Math.pow(rnd(), opts.bias || 1.6));
        const x = p.x + p.rx * side * d, z = p.z + p.rz * side * d;
        const info = near(x, z);
        if (info.s && info.d < H + minD - 0.5) continue;
        const y = height(x, z);
        if (y < water + 0.1 && theme !== 2) continue;
        const k = size * (0.7 + rnd() * 0.65);
        place(name, x, y - 0.15, z, rnd() * PI * 2, [k, k * (0.85 + rnd() * 0.35), k], opts.args || []);
        if (opts.ao) occluders.push([x, z, opts.ao * k]);
        made++;
      }
    };

    if (theme === 0) {
      scatter('pine', 650, 7, 95, 1, { ao: 4.2, bias: 1.3 });
      scatter('rock', 160, 5.5, 60, 1, { ao: 2.4 });
      for (const f of [0.03, 0.34, 0.77]) { const p = track.at(f * L), x = p.x - p.rx * (H + 16), z = p.z - p.rz * (H + 16); place('cabin', x, height(x, z), z, p.h + PI / 2, [1, 1, 1]); occluders.push([x, z, 7]); }
    } else if (theme === 1) {
      scatter('palm', 420, 6, 60, 1, { ao: 2 });
      scatter('rock', 190, 6, 70, 1.3, { ao: 2.6, args: [[0.24, 0.19, 0.14], P(0.85)] });
      scatter('rock:bush', 420, 5.5, 45, 0.55, { args: [[0.03, 0.12, 0.03], FOLIAGE] });
    } else if (theme === 3) {
      scatter('cactus', 260, 6, 60, 1, { ao: 1.4 });
      scatter('rock', 260, 5.5, 55, 1, { ao: 2.4, args: [[0.3, 0.11, 0.045], P(0.95)] });
      scatter('mesa', 90, 20, 150, 1, { ao: 14, bias: 1 });
      for (let i = 0; i < 16; i++) { const a = (i / 16) * PI * 2, x = oasis.x + Math.cos(a) * 36, z = oasis.z + Math.sin(a) * 36, info = near(x, z); if (info.d > H + 6) place('palm', x, height(x, z) - 0.2, z, rnd() * 6, [1, 1, 1]); }
    } else {
      const cols = [[1, 0.05, 0.45], [0.02, 0.75, 1], [0.55, 0.1, 1], [1, 0.45, 0.02]];
      for (let i = 0, made = 0; i < 2600 && made < 420; i++) {
        const s = rnd() * L, p = track.at(s), side = rnd() < 0.5 ? -1 : 1, w = 10 + rnd() * 14, d = H + 9 + w / 2 + Math.pow(rnd(), 2) * 90;
        const x = p.x + p.rx * side * d, z = p.z + p.rz * side * d;
        if (near(x, z).s && near(x, z).d < H + 8 + w * 0.72) continue;
        const hgt = 12 + Math.pow(rnd(), 2) * 55;
        place('building', x, -0.1, z, p.h, [w, hgt, w]);
        made++;
      }
      for (let s = 8, i = 0; s < L; s += 32, i++) {
        const p = track.at(s), side = i % 2 ? 1 : -1, x = p.x + p.rx * side * (H + 4.4), z = p.z + p.rz * side * (H + 4.4);
        place('lamp', x, 0, z, Math.atan2(p.rz * side, -p.rx * side), [1, 1, 1]);
        lamps.push([p.x + p.rx * side * (H + 2.3), 6.9, p.z + p.rz * side * (H + 2.3)]);
        if (i % 2 === 0) {
          const c = (i / 2) % 4, q = track.at(s + 14), sx = q.x - q.rx * side * (H + 6), sz = q.z - q.rz * side * (H + 6);
          place('sign:' + c, sx, 5, sz, q.h, [1, 1, 1], [cols[c]]);
        }
      }
    }
    if (theme !== 2)
      for (let s = 0; s < L; s += 22)
        for (const side of [-1, 1]) { const p = track.at(s); place('pole', p.x + p.rx * side * (H + 4.3), p.y - 0.2, p.z + p.rz * side * (H + 4.3), p.h, [1, 1, 1]); }
    for (const [f, side] of [[0.005, 1], [0.99, -1], [0.46, 1]]) {
      const p = track.at(f * L);
      place('crowd', p.x + p.rx * side * (H + 8), p.y - 0.2, p.z + p.rz * side * (H + 8), Math.atan2(-p.rx * side, -p.rz * side), [1, 1, 1]);
    }

    const statics = [];
    for (const { name, list } of Object.values(groups)) {
      let cx = 0, cz = 0;
      for (let i = 0; i < list.length; i += 8) { cx += list[i]; cz += list[i + 2]; }
      const n = list.length / 8;
      cx /= n; cz /= n;
      let r = 0;
      for (let i = 0; i < list.length; i += 8) r = Math.max(r, Math.hypot(list[i] - cx, list[i + 2] - cz));
      statics.push({ mesh: kit.mesh(geo[name].data(), new Float32Array(list)), center: [cx, 0, cz], radius: r + 30, small: /pole|crowd|bush/.test(name) });
    }

    // baked ambient occlusion lookup
    const occ = new Map(), okey = (x, z) => Math.floor(x / 16) * 10007 + Math.floor(z / 16);
    for (const o of occluders) { const k = okey(o[0], o[1]); if (!occ.has(k)) occ.set(k, []); occ.get(k).push(o); }
    const ao = (x, z) => {
      let a = 1;
      for (let i = -1; i <= 1; i++)
        for (let j = -1; j <= 1; j++)
          for (const [ox, oz, r] of occ.get(okey(x + i * 16, z + j * 16)) || []) {
            const d = Math.hypot(x - ox, z - oz);
            if (d < r) a *= 1 - 0.55 * (1 - d / r);
          }
      return clamp(a, 0.3, 1);
    };

    // terrain chunks
    const ground = [];
    const xs = track.samples.map(s => s.x), zsz = track.samples.map(s => s.z);
    const pad = 180, cell = 5, chunk = 36;
    const x0 = Math.min(...xs) - pad, x1 = Math.max(...xs) + pad, z0 = Math.min(...zsz) - pad, z1 = Math.max(...zsz) + pad;
    for (let cz = z0; cz < z1; cz += cell * chunk)
      for (let cx = x0; cx < x1; cx += cell * chunk) {
        const m = newMesh(), hs = [];
        for (let j = -1; j <= chunk + 1; j++) for (let i = -1; i <= chunk + 1; i++) hs.push(height(cx + i * cell, cz + j * cell));
        const at = (i, j) => hs[(j + 1) * (chunk + 3) + i + 1];
        for (let j = 0; j <= chunk; j++)
          for (let i = 0; i <= chunk; i++) {
            const x = cx + i * cell, z = cz + j * cell;
            const n = v3.norm([at(i - 1, j) - at(i + 1, j), 2 * cell, at(i, j - 1) - at(i, j + 1)]);
            m.vert([x, at(i, j), z], n, [ao(x, z), 0, 0], [x, z], MATTE);
          }
        for (let j = 0; j < chunk; j++)
          for (let i = 0; i < chunk; i++) {
            const a = j * (chunk + 1) + i, b = a + 1, c = a + chunk + 2, d = a + chunk + 1;
            m.tri(a, c, b); m.tri(a, d, c);
          }
        ground.push({ mesh: kit.mesh(m.data()), center: [cx + (cell * chunk) / 2, 0, cz + (cell * chunk) / 2], radius: cell * chunk * 0.72 });
      }

    // road, curbs and barriers
    const N = track.samples.length, per = 60;
    const strips = [[-(H + 4), -(H + 1), 0], [-(H + 1), -H, 2], [-H, -H / 2, 1], [-H / 2, 0, 1], [0, H / 2, 1], [H / 2, H, 1], [H, H + 1, 2], [H + 1, H + 4, 0]];
    const barrier = [
      { profile: [[0, -0.2], [0.15, 0.55], [0.7, 0.85], [1.4, 0.6], [2.1, -0.4]], col: () => [0.75, 0.8, 0.9], par: SNOWY },
      { profile: [[0, -0.2], [0.02, 0.62], [0.12, 0.72], [0.55, 0.72], [0.65, -0.5]], col: s => (Math.floor(s / 4) % 2 ? [0.72, 0.68, 0.6] : [0.55, 0.12, 0.07]), par: P(0.7) },
      { profile: [[0, -0.1], [0.12, 0.3], [0.22, 0.95], [0.42, 0.95], [0.6, -0.1]], col: () => [0.12, 0.12, 0.15], par: P(0.55) },
      { profile: [[0, -0.2], [0.25, 0.7], [0.8, 1.05], [1.5, 0.55], [2, -0.5]], col: s => (noise2(s * 0.3, 1) > 0.5 ? [0.36, 0.13, 0.055] : [0.45, 0.19, 0.08]), par: P(0.95) },
    ][theme];
    for (let start = 0; start < N; start += per) {
      const road = newMesh(), walls = newMesh();
      const end = Math.min(N, start + per);
      for (let i = start; i < end; i++) {
        const a = track.samples[i], b = track.samples[(i + 1) % N], sa = a.s, sb = i + 1 === N ? L : b.s;
        const pt = (s, d, drop) => [s.x - s.tz * d, s.y - drop + (theme === 2 ? 0 : 0), s.z + s.tx * d];
        for (const [d0, d1, type] of strips) {
          const drop = d => (Math.abs(d) > H + 2 ? 0.32 : 0);
          const vs = [[a, d0, sa], [a, d1, sa], [b, d1, sb], [b, d0, sb]].map(([s, d, along]) =>
            road.vert(pt(s, d, drop(d)), [0, 1, 0], [ao(s.x - s.tz * d, s.z + s.tx * d), type, 0], [d, along], MATTE));
          road.tri(vs[0], vs[1], vs[2]); road.tri(vs[0], vs[2], vs[3]);
        }
        const low = track.ice.some(([u, v]) => sa > u - 40 && sa < v + 40) ? 0.4 : 1;
        for (const side of [-1, 1]) {
          const P0 = (s, k) => { const [u, v] = barrier.profile[k], d = side * (H + 3.5 + u); return [s.x - s.tz * d, s.y + v * (v > 0 ? low : 1), s.z + s.tx * d]; };
          for (let k = 0; k < barrier.profile.length - 1; k++) {
            const q = [P0(a, k), P0(b, k), P0(b, k + 1), P0(a, k + 1)];
            if (side < 0) q.reverse();
            walls.quad(q[0], q[1], q[2], q[3], barrier.col(sa), barrier.par);
          }
          if (theme === 2 && i % 2 === 0) walls.box([a.x - a.tz * side * (H + 3.6), a.y + 0.98, a.z + a.tx * side * (H + 3.6)], [0.07, 0.07, 2.4], side < 0 ? [0.02, 0.8, 1] : [1, 0.06, 0.5], GLOW, a.h);
        }
      }
      const mid = track.samples[(start + (per >> 1)) % N];
      ground.push({ mesh: kit.mesh(road.data()), center: [mid.x, mid.y, mid.z], radius: per * 1.3, road: true });
      statics.push({ mesh: kit.mesh(walls.data()), center: [mid.x, mid.y, mid.z], radius: per * 1.3 });
    }

    // ramps, arches, start gantry
    const extra = newMesh();
    for (const r of track.ramps) {
      const pt = (u, d, y) => { const s = track.at(r.s + u); return [s.x + s.rx * (r.d + d), s.y + y, s.z + s.rz * (r.d + d)]; };
      const n = 8, w = r.w / 2;
      for (let i = 0; i < n; i++) {
        const u0 = (i / n) * r.len, u1 = ((i + 1) / n) * r.len, y0 = (i / n) * r.h + 0.02, y1 = ((i + 1) / n) * r.h + 0.02;
        const col = i % 2 ? [0.9, 0.35, 0.01] : [0.03, 0.03, 0.035];
        extra.quad(pt(u0, -w, y0), pt(u0, w, y0), pt(u1, w, y1), pt(u1, -w, y1), col, P(0.45, 0.4));
        extra.quad(pt(u0, w, 0), pt(u1, w, 0), pt(u1, w, y1), pt(u0, w, y0), [0.09, 0.09, 0.1], P(0.5, 0.6));
        extra.quad(pt(u1, -w, 0), pt(u0, -w, 0), pt(u0, -w, y0), pt(u1, -w, y1), [0.09, 0.09, 0.1], P(0.5, 0.6));
        for (const d of [-w, w]) extra.box(pt((u0 + u1) / 2, d, (y0 + y1) / 2 + 0.04), [0.2, 0.1, r.len / n], r.roll ? [1, 0.1, 0.55] : [0.05, 0.8, 1], GLOW, track.at(r.s).h, -Math.atan(r.h / r.len));
      }
      extra.quad(pt(r.len, w, 0), pt(r.len, -w, 0), pt(r.len, -w, r.h), pt(r.len, w, r.h), [0.05, 0.05, 0.06], P(0.6));
    }
    const g = track.at(0), gp = d => [g.x + g.rx * d, g.y, g.z + g.rz * d];
    for (const d of [-(H + 2.6), H + 2.6]) {
      const p = gp(d);
      extra.box([p[0], p[1] + 3.8, p[2]], [0.6, 7.6, 0.6], [0.06, 0.06, 0.07], P(0.3, 0.8), g.h);
      extra.box([p[0] - g.tx * 0.33, p[1] + 3.8, p[2] - g.tz * 0.33], [0.12, 7.2, 0.04], [1, 0.45, 0.05], GLOW, g.h);
    }
    const bw = H + 2.6, up = y => d => { const p = gp(d); return [p[0], p[1] + y, p[2]]; };
    const lo = up(6), hi = up(7.9);
    extra.box(up(8.1)(0), [bw * 2, 0.3, 0.6], [0.06, 0.06, 0.07], P(0.3, 0.8), g.h);
    extra.quad(lo(-bw), lo(bw), hi(bw), hi(-bw), [1, 1, 1], P(0.5, 0, 0.35, 10), [[0, 1], [1, 1], [1, 0], [0, 0]]);
    if (theme === 3) {
      const p = track.at(L * 0.33), pts = [];
      for (let i = 0; i <= 16; i++) { const a = (i / 16) * PI, d = Math.cos(a) * (H + 7); pts.push([p.x + p.rx * d, p.y - 1 + Math.sin(a) * 13, p.z + p.rz * d, 3.4 - Math.sin(a) * 1.3 + noise2(i * 0.9, 3) * 0.9]); }
      rope(extra, pts, 10, [0.38, 0.14, 0.055], P(0.95));
    }
    statics.push({ mesh: kit.mesh(extra.data()), center: [0, 0, 0], radius: 1e5 });

    // water
    let waterMesh = null;
    if (theme !== 2) {
      const m = newMesh();
      m.quad([x0, water, z1], [x1, water, z1], [x1, water, z0], [x0, water, z0], [0, 0, 0], MATTE);
      waterMesh = kit.mesh(m.data());
    }

    // far scenery ring
    const far = newMesh();
    if (theme === 2) {
      for (let i = 0; i < 190; i++) {
        const a = (i / 190) * PI * 2 + rnd() * 0.02, r = 620 + rnd() * 260, h = 40 + Math.pow(rnd(), 3) * 190, w = 18 + rnd() * 30;
        far.box([Math.sin(a) * r, h / 2, Math.cos(a) * r], [w, h, w], [0.012, 0.012, 0.03], WINDOW, a);
      }
    } else {
      const seg = 160, amp = [230, 75, 0, 120][theme], rows = [[820, -8], [960, 0.45], [1060, 1], [1220, 0.1]];
      const pts = rows.map(([r, k]) => Array.from({ length: seg }, (_, j) => {
        const a = (j / seg) * PI * 2, n = fbm(j * 0.11 + theme * 9, r * 0.002, 5, 0);
        let y = k < 0 ? k : amp * k * Math.pow(n, 1.6) * 1.7;
        if (theme === 3 && k > 0.3) y = Math.round(y / 34) * 34;
        return [Math.sin(a) * r, y, Math.cos(a) * r];
      }));
      far.grid(pts, (r, c) => {
        const y = (pts[r][c][1] + pts[r + 1][c][1]) / 2;
        const col = theme === 0 ? (y > 50 ? [0.62, 0.68, 0.8] : [0.07, 0.1, 0.14]) : theme === 1 ? [0.05, 0.15, 0.09] : [0.34, 0.13, 0.06];
        return { col, par: P(0.95) };
      }, { wrap: true });
    }
    statics.push({ mesh: kit.mesh(far.data()), center: [0, 0, 0], radius: 1e5, far: true });

    return { theme, track, ground, statics, water: waterMesh, waterY: water, planeY, lamps, height };
  }

  function free(world) {
    for (const b of world.ground) b.mesh.free();
    for (const b of world.statics) b.mesh.free();
    if (world.water) world.water.free();
  }

  IF.world = { build, free, props };
})(globalThis);
