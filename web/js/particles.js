(function (G) {
  const IF = G.IF || (G.IF = {});

  // fixed-size pool; instance data is [x y z size r g b a]
  function create(max) {
    const P = [], data = new Float32Array(max * 8);
    let next = 0;
    for (let i = 0; i < max; i++) P.push({ t: 0, life: 0, p: [0, 0, 0], v: [0, 0, 0], c: [1, 1, 1], a: 0, s0: 0, s1: 0, g: 0, drag: 0 });
    return {
      data, count: 0,
      emit(o) {
        const q = P[next];
        next = (next + 1) % max;
        q.t = 0; q.life = o.life; q.p[0] = o.p[0]; q.p[1] = o.p[1]; q.p[2] = o.p[2];
        q.v[0] = o.v[0]; q.v[1] = o.v[1]; q.v[2] = o.v[2];
        q.c = o.c; q.a = o.a; q.s0 = o.s0; q.s1 = o.s1; q.g = o.g || 0; q.drag = o.drag || 0;
      },
      update(dt) {
        let n = 0;
        for (const q of P) {
          if (q.t >= q.life) continue;
          q.t += dt;
          if (q.t >= q.life) continue;
          const k = Math.max(0, 1 - q.drag * dt), u = q.t / q.life;
          q.v[0] *= k; q.v[1] = q.v[1] * k - q.g * dt; q.v[2] *= k;
          q.p[0] += q.v[0] * dt; q.p[1] += q.v[1] * dt; q.p[2] += q.v[2] * dt;
          const o = n * 8;
          data[o] = q.p[0]; data[o + 1] = q.p[1]; data[o + 2] = q.p[2]; data[o + 3] = q.s0 + (q.s1 - q.s0) * u;
          data[o + 4] = q.c[0]; data[o + 5] = q.c[1]; data[o + 6] = q.c[2]; data[o + 7] = q.a * (1 - u) * Math.min(1, u * 8);
          n++;
        }
        this.count = n;
      },
      clear() { for (const q of P) q.t = q.life = 0; this.count = 0; },
    };
  }
  IF.particles = { create };
})(globalThis);
