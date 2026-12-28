(function (G) {
  const IF = G.IF || (G.IF = {});
  const { v3 } = IF.math;

  class Mesh {
    constructor() { this.v = []; this.i = []; this.n = 0; }
    vert(p, n, c, uv, par) {
      this.v.push(p[0], p[1], p[2], n[0], n[1], n[2], c[0], c[1], c[2], uv[0], uv[1], par[0], par[1], par[2], par[3]);
      return this.n++;
    }
    tri(a, b, c) { this.i.push(a, b, c); }
    // flat quad a-b-c-d (counter-clockwise from the visible side)
    quad(a, b, c, d, col, par, uvs = [[0, 0], [1, 0], [1, 1], [0, 1]]) {
      const n = v3.norm(v3.cross(v3.sub(b, a), v3.sub(d, a)));
      const k = [a, b, c, d].map((p, j) => this.vert(p, n, col, uvs[j], par));
      this.tri(k[0], k[1], k[2]); this.tri(k[0], k[2], k[3]);
    }
    // smooth grid: rows x cols points; face(r, c) -> {col, par} per quad
    grid(pts, face, { wrap = false } = {}) {
      const R = pts.length, C = pts[0].length;
      const normal = (r, c) => {
        const u = v3.sub(pts[Math.min(R - 1, r + 1)][c], pts[Math.max(0, r - 1)][c]);
        const w = v3.sub(pts[r][wrap ? (c + 1) % C : Math.min(C - 1, c + 1)], pts[r][wrap ? (c + C - 1) % C : Math.max(0, c - 1)]);
        return v3.norm(v3.cross(w, u));
      };
      const normals = pts.map((row, r) => row.map((_, c) => normal(r, c)));
      // orient outwards: normals should point away from the centre of their row
      let score = 0;
      pts.forEach((row, r) => {
        const mid = v3.scale(row.reduce(v3.add, [0, 0, 0]), 1 / C);
        row.forEach((p, c) => { score += v3.dot(normals[r][c], v3.sub(p, mid)); });
      });
      if (score < 0) normals.forEach(row => row.forEach((n, c) => { row[c] = v3.scale(n, -1); }));
      const seen = new Map();
      for (let r = 0; r < R - 1; r++)
        for (let c = 0; c < (wrap ? C : C - 1); c++) {
          const c1 = (c + 1) % C, f = face(r, c);
          const k = [[r, c], [r, c1], [r + 1, c1], [r + 1, c]].map(([y, x]) => {
            const id = y * C + x, old = seen.get(id);
            if (old && old.col === f.col && old.par === f.par) return old.i;
            const i = this.vert(pts[y][x], normals[y][x], f.col, [x / (C - 1), y / (R - 1)], f.par);
            seen.set(id, { i, col: f.col, par: f.par });
            return i;
          });
          this.tri(k[0], k[1], k[2]); this.tri(k[0], k[2], k[3]);
        }
    }
    box(c, s, col, par, yaw = 0, pitch = 0) {
      const m = IF.math.m4.trs(c, yaw, pitch, 0);
      const P = (x, y, z) => {
        const a = x * s[0] / 2, b = y * s[1] / 2, d = z * s[2] / 2;
        return [m[0] * a + m[4] * b + m[8] * d + m[12], m[1] * a + m[5] * b + m[9] * d + m[13], m[2] * a + m[6] * b + m[10] * d + m[14]];
      };
      const F = [
        [[-1, -1, 1], [1, -1, 1], [1, 1, 1], [-1, 1, 1]], [[1, -1, -1], [-1, -1, -1], [-1, 1, -1], [1, 1, -1]],
        [[1, -1, 1], [1, -1, -1], [1, 1, -1], [1, 1, 1]], [[-1, -1, -1], [-1, -1, 1], [-1, 1, 1], [-1, 1, -1]],
        [[-1, 1, 1], [1, 1, 1], [1, 1, -1], [-1, 1, -1]], [[-1, -1, -1], [1, -1, -1], [1, -1, 1], [-1, -1, 1]],
      ];
      for (const f of F) this.quad(P(...f[0]), P(...f[1]), P(...f[2]), P(...f[3]), col, par);
    }
    // tube along a path of {p, r}; used for trunks, poles, cacti, arches
    tube(path, seg, col, par, cap = true) {
      const rows = path.map((s, i) => {
        const dir = v3.norm(v3.sub(path[Math.min(path.length - 1, i + 1)].p, path[Math.max(0, i - 1)].p));
        const ref = Math.abs(dir[1]) > 0.9 ? [1, 0, 0] : [0, 1, 0];
        const a = v3.norm(v3.cross(ref, dir)), b = v3.cross(dir, a);
        const row = [];
        for (let j = 0; j < seg; j++) {
          const t = (j / seg) * Math.PI * 2;
          row.push(v3.add(s.p, v3.add(v3.scale(a, Math.cos(t) * s.r), v3.scale(b, Math.sin(t) * s.r))));
        }
        return row;
      });
      this.grid(rows, () => ({ col, par }), { wrap: true });
      if (cap) {
        const last = path[path.length - 1], row = rows[rows.length - 1];
        const up = v3.norm(v3.sub(last.p, path[path.length - 2].p));
        const centre = this.vert(last.p, up, col, [0, 0], par);
        const ring = row.map(p => this.vert(p, up, col, [0, 0], par));
        for (let j = 0; j < seg; j++) this.tri(centre, ring[j], ring[(j + 1) % seg]);
      }
    }
    data() { return { verts: new Float32Array(this.v), index: new Uint32Array(this.i) }; }
  }

  IF.geom = { Mesh };
})(globalThis);
