(function (G) {
  const IF = G.IF || (G.IF = {});
  const { m4, v3, lerp, clamp, smooth } = IF.math;

  const dir = (elev, az) => { const e = (elev * Math.PI) / 180, a = (az * Math.PI) / 180; return [Math.cos(e) * Math.sin(a), Math.sin(e), Math.cos(e) * Math.cos(a)]; };

  // [start of race, end of race]
  const SKIES = [
    { elev: [21, 7], az: [40, 62], sun: [[3.3, 2.8, 2.2], [3.9, 1.7, 0.7]], zen: [[0.05, 0.19, 0.58], [0.09, 0.11, 0.32]], hor: [[0.46, 0.62, 0.9], [1.15, 0.52, 0.36]], ground: [[0.34, 0.4, 0.56], [0.36, 0.26, 0.32]], fog: 0.0017, night: 0,
      grade: { exposure: 0.74, sat: 1.18, contrast: 1.15, lift: [0.01, 0.018, 0.045], gain: [1.03, 1.0, 0.98], bloom: 0.22, rays: 0.32 } },
    { elev: [48, 16], az: [-30, -8], sun: [[3.4, 3.15, 2.7], [4.2, 2.4, 1.1]], zen: [[0.02, 0.2, 0.62], [0.05, 0.14, 0.42]], hor: [[0.5, 0.75, 0.92], [1.2, 0.68, 0.42]], ground: [[0.3, 0.3, 0.24], [0.3, 0.2, 0.16]], fog: 0.0013, night: 0,
      grade: { exposure: 0.85, sat: 1.22, contrast: 1.1, lift: [0.0, 0.02, 0.035], gain: [1.05, 1.01, 0.96], bloom: 0.2, rays: 0.25 } },
    { elev: [38, 38], az: [120, 120], sun: [[0.2, 0.3, 0.6], [0.2, 0.3, 0.6]], zen: [[0.004, 0.006, 0.022], [0.004, 0.006, 0.022]], hor: [[0.1, 0.035, 0.15], [0.1, 0.035, 0.15]], ground: [[0.035, 0.028, 0.05], [0.035, 0.028, 0.05]], fog: 0.0026, night: 1,
      grade: { exposure: 1.2, sat: 1.18, contrast: 1.12, lift: [0.012, 0.004, 0.035], gain: [1.02, 0.98, 1.05], bloom: 0.55, rays: 0 } },
    { elev: [22, 4], az: [10, 25], sun: [[4.1, 2.7, 1.5], [4.0, 1.35, 0.5]], zen: [[0.1, 0.17, 0.46], [0.07, 0.06, 0.24]], hor: [[1.0, 0.66, 0.42], [1.25, 0.4, 0.2]], ground: [[0.42, 0.2, 0.1], [0.3, 0.12, 0.09]], fog: 0.0019, night: 0,
      grade: { exposure: 0.8, sat: 1.16, contrast: 1.12, lift: [0.025, 0.006, 0.03], gain: [1.07, 0.99, 0.92], bloom: 0.26, rays: 0.38 } },
  ];

  const QUALITY = {
    high: { samples: 4, shadow: 2048, scale: 1, reflect: 0.5, probe: true, blur: true },
    medium: { samples: 2, shadow: 1536, scale: 0.85, reflect: 0.4, probe: true, blur: true },
    low: { samples: 0, shadow: 1024, scale: 0.65, reflect: 0.3, probe: false, blur: false },
  };

  const CUBE_DIRS = [[[1, 0, 0], [0, -1, 0]], [[-1, 0, 0], [0, -1, 0]], [[0, 1, 0], [0, 0, 1]], [[0, -1, 0], [0, 0, -1]], [[0, 0, 1], [0, -1, 0]], [[0, 0, -1], [0, -1, 0]]];
  const UNITS = { uEnv: 0, uShadow: 1, uProbe: 2, uDecal: 3, uRoadTex: 4, uRoadNrm: 5, uGndTex: 6, uGndNrm: 7, uTrail: 8, uReflect: 9, uTex: 0, uColorTex: 0, uDepthTex: 1, uBloomTex: 2 };

  function planes(m) {
    const row = i => [m[i], m[4 + i], m[8 + i], m[12 + i]], w = row(3), out = [];
    for (let i = 0; i < 3; i++)
      for (const s of [1, -1]) {
        const r = row(i), p = [w[0] + s * r[0], w[1] + s * r[1], w[2] + s * r[2], w[3] + s * r[3]], l = Math.hypot(p[0], p[1], p[2]);
        out.push(p.map(x => x / l));
      }
    return out;
  }
  const visible = (pl, c, r) => pl.every(p => p[0] * c[0] + p[1] * c[1] + p[2] * c[2] + p[3] > -r);

  class Renderer {
    constructor(canvas) {
      const kit = (this.kit = IF.glkit.create(canvas));
      const gl = (this.gl = kit.gl);
      this.canvas = canvas;
      const S = IF.shaders;
      const prog = (vs, fs) => {
        const p = kit.program(vs, fs);
        gl.useProgram(p.p);
        for (const [n, u] of Object.entries(UNITS)) if (p.loc(n)) gl.uniform1i(p.loc(n), u);
        return p;
      };
      this.prog = {
        static: prog(S.VS_STATIC, S.FS_STATIC), ground: prog(S.VS_GROUND, S.FS_GROUND), water: prog(S.VS_GROUND, S.FS_WATER),
        depth: prog(S.VS_DEPTH, S.FS_DEPTH), sky: prog(S.VS_FULL, S.FS_SKY), part: prog(S.VS_PART, S.FS_PART),
        weather: prog(S.VS_WEATHER, S.FS_WEATHER), cone: prog(S.VS_CONE, S.FS_CONE), trail: prog(S.VS_TRAIL, S.FS_TRAIL),
        down: prog(S.VS_FULL, S.FS_DOWN), up: prog(S.VS_FULL, S.FS_UP), final: prog(S.VS_FULL, S.FS_FINAL),
      };
      this.empty = gl.createVertexArray();
      this.env = kit.cube(128);
      this.probe = kit.cube(128);
      this.probeFace = 0;
      this.banner = IF.textures.banner(kit);
      this.dummy = kit.texture(1, 1, { data: new Uint8Array([0, 0, 0, 255]) });
      this.trail = kit.target(256, 4096, { hdr: false });
      gl.bindTexture(gl.TEXTURE_2D, this.trail.color);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.REPEAT);

      // particle and weather quad
      const corners = new Float32Array([-1, -1, 1, -1, 1, 1, -1, -1, 1, 1, -1, 1]);
      this.quadBuf = gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER, this.quadBuf);
      gl.bufferData(gl.ARRAY_BUFFER, corners, gl.STATIC_DRAW);
      this.partBuf = gl.createBuffer();
      this.partVao = gl.createVertexArray();
      gl.bindVertexArray(this.partVao);
      gl.enableVertexAttribArray(0);
      gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 8, 0);
      gl.bindBuffer(gl.ARRAY_BUFFER, this.partBuf);
      for (const [loc, off] of [[1, 0], [2, 16]]) {
        gl.enableVertexAttribArray(loc);
        gl.vertexAttribPointer(loc, 4, gl.FLOAT, false, 32, off);
        gl.vertexAttribDivisor(loc, 1);
      }
      this.weatherVao = gl.createVertexArray();
      gl.bindVertexArray(this.weatherVao);
      gl.bindBuffer(gl.ARRAY_BUFFER, this.quadBuf);
      gl.enableVertexAttribArray(0);
      gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 8, 0);
      this.trailBuf = gl.createBuffer();
      this.trailVao = gl.createVertexArray();
      gl.bindVertexArray(this.trailVao);
      gl.bindBuffer(gl.ARRAY_BUFFER, this.trailBuf);
      gl.enableVertexAttribArray(0);
      gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 12, 0);
      gl.bindVertexArray(null);

      const cone = new IF.geom.Mesh();
      cone.grid(Array.from({ length: 9 }, (_, i) => {
        const t = i / 8, r = 0.1 + t * 2.1;
        return Array.from({ length: 20 }, (_, j) => { const a = (j / 20) * Math.PI * 2; return [Math.cos(a) * r * 1.25, Math.sin(a) * r * 0.55 - t * 1.0, t * 17]; });
      }), () => ({ col: [1, 1, 1], par: [0, 0, 0, 0] }), { wrap: true });
      this.cone = kit.mesh(cone.data());
      const can = new IF.geom.Mesh();
      can.tube([{ p: [0, -0.5, 0], r: 0.26 }, { p: [0, 0.3, 0], r: 0.26 }, { p: [0, 0.45, 0], r: 0.12 }, { p: [0, 0.62, 0], r: 0.12 }], 14, [0.03, 0.6, 1], [0.3, 0, 0.6, 7]);
      for (const y of [-0.45, 0.25]) can.tube([{ p: [0, y, 0], r: 0.29 }, { p: [0, y + 0.07, 0], r: 0.29 }], 14, [0.6, 0.65, 0.7], [0.2, 1, 0, 0], false);
      this.canister = kit.mesh(can.data());

      this.shadowFb = gl.createFramebuffer();
      this.setQuality('high');
      this.prevVP = null;
      this.lastEnvT = -1;
    }

    setQuality(name) {
      const gl = this.gl;
      this.quality = QUALITY[name] || QUALITY.high;
      if (this.shadowTex) gl.deleteTexture(this.shadowTex);
      const s = this.quality.shadow;
      this.shadowTex = this.kit.texture(s, s, { internal: gl.DEPTH_COMPONENT24, format: gl.DEPTH_COMPONENT, type: gl.UNSIGNED_INT });
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE);
      gl.bindFramebuffer(gl.FRAMEBUFFER, this.shadowFb);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, this.shadowTex, 0);
      gl.drawBuffers([gl.NONE]);
      this.w = 0;
    }

    resize(w, h) {
      if (w === this.w && h === this.h) return;
      this.w = w; this.h = h;
      const kit = this.kit, gl = this.gl;
      for (const t of [this.scene, this.msaa, this.reflection, ...(this.bloom || [])]) if (t) t.free();
      const samples = Math.min(this.quality.samples, gl.getParameter(gl.MAX_SAMPLES));
      this.msaa = samples ? kit.msaaTarget(w, h, samples) : null;
      this.scene = kit.target(w, h, { depth: true });
      const rw = Math.max(2, Math.round(w * this.quality.reflect)), rh = Math.max(2, Math.round(h * this.quality.reflect));
      this.reflection = kit.target(rw, rh, { depth: true });
      this.bloom = [];
      for (let i = 1; i <= 5; i++) this.bloom.push(kit.target(Math.max(2, w >> i), Math.max(2, h >> i)));
    }

    setWorld(world) {
      const gl = this.gl;
      this.world = world;
      this.tex = IF.textures.forTheme(this.kit, world.theme);
      this.skyDef = SKIES[world.theme];
      this.lastEnvT = -1;
      this.prevVP = null;
      gl.bindFramebuffer(gl.FRAMEBUFFER, this.trail.fb);
      gl.clearColor(0, 0, 0, 1);
      gl.clear(gl.COLOR_BUFFER_BIT);
    }

    // verts: [clipX, clipY, depth] triples
    stamp(verts) {
      if (!verts.length) return;
      const gl = this.gl;
      gl.bindFramebuffer(gl.FRAMEBUFFER, this.trail.fb);
      gl.viewport(0, 0, this.trail.w, this.trail.h);
      gl.disable(gl.DEPTH_TEST);
      gl.enable(gl.BLEND);
      gl.blendEquation(gl.MAX);
      gl.useProgram(this.prog.trail.p);
      gl.bindVertexArray(this.trailVao);
      gl.bindBuffer(gl.ARRAY_BUFFER, this.trailBuf);
      gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(verts), gl.STREAM_DRAW);
      gl.drawArrays(gl.TRIANGLES, 0, verts.length / 3);
      gl.blendEquation(gl.FUNC_ADD);
      gl.disable(gl.BLEND);
    }

    skyAt(t) {
      const d = this.skyDef, mix = p => p[0].map((a, i) => lerp(a, p[1][i], t));
      return { sunDir: dir(lerp(d.elev[0], d.elev[1], t), lerp(d.az[0], d.az[1], t)), sun: mix(d.sun), zen: mix(d.zen), hor: mix(d.hor), ground: mix(d.ground), fog: d.fog, night: d.night, grade: d.grade };
    }

    use(p, vp, eye, clipY = -1e9) {
      const gl = this.gl, k = this.sky, u = n => p.loc(n);
      gl.useProgram(p.p);
      gl.uniformMatrix4fv(u('uVP'), false, vp);
      gl.uniform3fv(u('uCam'), eye);
      gl.uniform3fv(u('uSunDir'), k.sunDir);
      gl.uniform3fv(u('uSunColor'), k.sun);
      gl.uniform3fv(u('uZenith'), k.zen);
      gl.uniform3fv(u('uHorizon'), k.hor);
      gl.uniform3fv(u('uGround'), k.ground);
      gl.uniform1f(u('uTime'), this.time);
      gl.uniform1f(u('uNight'), k.night);
      gl.uniform1f(u('uFogDensity'), k.fog);
      gl.uniform1f(u('uEnvMips'), this.env.levels);
      gl.uniform1f(u('uClipY'), clipY);
      gl.uniformMatrix4fv(u('uShadowVP'), false, this.shadowVP);
      gl.uniform1i(u('uLights'), this.lights.length);
      gl.uniform1f(u('uLightScale'), p === this.prog.static ? 0.16 : 1);
      if (this.lights.length) {
        gl.uniform4fv(u('uLightPos[0]'), this.lights.flatMap(l => [...l.pos, l.range]));
        gl.uniform4fv(u('uLightDir[0]'), this.lights.flatMap(l => [...l.dir, l.cos]));
        gl.uniform3fv(u('uLightCol[0]'), this.lights.flatMap(l => l.color));
      }
    }

    bind(unit, tex, target = this.gl.TEXTURE_2D) {
      this.gl.activeTexture(this.gl.TEXTURE0 + unit);
      this.gl.bindTexture(target, tex);
    }

    drawSky(vp, eye) {
      const gl = this.gl, p = this.prog.sky;
      gl.disable(gl.DEPTH_TEST);
      this.use(p, vp, eye);
      gl.uniformMatrix4fv(p.loc('uInvVP'), false, m4.invert(vp));
      gl.bindVertexArray(this.empty);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
      gl.enable(gl.DEPTH_TEST);
    }

    updateEnv() {
      const gl = this.gl, proj = m4.persp(Math.PI / 2, 1, 0.1, 10);
      this.bind(0, null, gl.TEXTURE_CUBE_MAP);
      this.bind(2, null, gl.TEXTURE_CUBE_MAP);
      CUBE_DIRS.forEach(([d, up], i) => {
        this.env.bindFace(i);
        this.drawSky(m4.mul(proj, m4.look([0, 0, 0], d, up)), [0, 0, 0]);
      });
      this.env.mips();
    }

    // sky + ground + scenery from an arbitrary view (used by mirror and probe passes)
    drawWorld(vp, eye, { clipY = -1e9, ground = true, range = 600, reflect = null, probeTex }) {
      const gl = this.gl, w = this.world, pl = planes(vp);
      const near = (b, r) => b.radius > 1e4 || Math.hypot(b.center[0] - eye[0], b.center[2] - eye[2]) - b.radius < r;
      const seen = b => b.radius > 1e4 || (near(b, range) && visible(pl, b.center, b.radius));
      if (ground) {
        const p = this.prog.ground;
        this.use(p, vp, eye, clipY);
        this.bind(9, reflect || this.dummy);
        gl.uniform1f(p.loc('uHasReflect'), reflect ? 1 : 0);
        gl.uniform2f(p.loc('uViewport'), this.viewW, this.viewH);
        for (const b of w.ground) {
          if (!seen(b) || (b.road && clipY > -1e8)) continue;
          gl.uniform1i(p.loc('uIsRoad'), b.road ? 1 : 0);
          b.mesh.draw();
        }
      }
      const p = this.prog.static;
      this.use(p, vp, eye, clipY);
      this.bind(2, probeTex, gl.TEXTURE_CUBE_MAP);
      gl.uniformMatrix4fv(p.loc('uModel'), false, m4.ident());
      gl.uniform1f(p.loc('uMask'), 1);
      for (const b of w.statics) if (seen(b) && (!b.small || near(b, 160))) b.mesh.draw();
    }

    drawCars(vp, eye, cars, probeTex, clipY = -1e9) {
      const gl = this.gl, p = this.prog.static;
      this.use(p, vp, eye, clipY);
      this.bind(2, probeTex, gl.TEXTURE_CUBE_MAP);
      for (const c of cars) {
        gl.uniform3fv(p.loc('uTint'), c.tint);
        gl.uniform1f(p.loc('uBrake'), c.brake);
        gl.uniform1f(p.loc('uHead'), c.head);
        gl.uniform1f(p.loc('uMask'), c.player ? 0 : 1);
        gl.uniformMatrix4fv(p.loc('uModel'), false, c.matrix);
        c.gpu.body.draw();
        for (const m of c.wheels) { gl.uniformMatrix4fv(p.loc('uModel'), false, m); c.gpu.wheel.draw(); }
      }
    }

    shadowPass(focus, cars) {
      const gl = this.gl, p = this.prog.depth, size = this.quality.shadow, R = 62;
      const sd = this.sky.sunDir, up = [0, 1, 0];
      const lightDir = v3.norm([sd[0], Math.max(sd[1], 0.22), sd[2]]);
      // snap to texels so shadows do not shimmer
      const view = m4.look(lightDir.map(x => x * 150), [0, 0, 0], up), texel = (2 * R) / size;
      const lx = view[0] * focus[0] + view[4] * focus[1] + view[8] * focus[2], ly = view[1] * focus[0] + view[5] * focus[1] + view[9] * focus[2];
      const lz = view[2] * focus[0] + view[6] * focus[1] + view[10] * focus[2] + view[14];
      const sx = Math.round(lx / texel) * texel, sy = Math.round(ly / texel) * texel;
      this.shadowVP = m4.mul(m4.ortho(sx - R, sx + R, sy - R, sy + R, -lz - 130, -lz + 130), view);
      gl.bindFramebuffer(gl.FRAMEBUFFER, this.shadowFb);
      gl.viewport(0, 0, size, size);
      gl.clear(gl.DEPTH_BUFFER_BIT);
      gl.enable(gl.POLYGON_OFFSET_FILL);
      gl.polygonOffset(2, 4);
      gl.useProgram(p.p);
      gl.uniformMatrix4fv(p.loc('uVP'), false, this.shadowVP);
      gl.uniform1f(p.loc('uTime'), this.time);
      gl.uniformMatrix4fv(p.loc('uModel'), false, m4.ident());
      for (const b of this.world.statics)
        if (!b.far && (b.radius > 1e4 || Math.hypot(b.center[0] - focus[0], b.center[2] - focus[2]) - b.radius < R)) b.mesh.draw();
      for (const c of cars) {
        gl.uniformMatrix4fv(p.loc('uModel'), false, c.matrix);
        c.gpu.body.draw();
        for (const m of c.wheels) { gl.uniformMatrix4fv(p.loc('uModel'), false, m); c.gpu.wheel.draw(); }
      }
      gl.disable(gl.POLYGON_OFFSET_FILL);
    }

    render(f) {
      const gl = this.gl, world = this.world, q = this.quality;
      this.time = f.time;
      const t = smooth(0, 1, f.dayT);
      this.sky = this.skyAt(t);
      this.lights = f.lights.slice(0, 10);
      this.viewW = this.w; this.viewH = this.h;
      if (!this.shadowVP) this.shadowVP = m4.ident();
      const lightsKeep = this.lights;

      gl.disable(gl.BLEND);
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LEQUAL);
      gl.depthMask(true);
      this.bind(1, null);
      const envStale = this.lastEnvT < 0 || Math.abs(t - this.lastEnvT) > 0.035;
      if (envStale) { this.lights = []; this.updateEnv(); this.lights = lightsKeep; }

      this.shadowPass(f.focus, f.cars);

      this.bind(0, this.env.tex, gl.TEXTURE_CUBE_MAP);
      this.bind(1, this.shadowTex);
      this.bind(3, this.banner);
      this.bind(4, this.tex.road.albedo);
      this.bind(5, this.tex.road.normal);
      this.bind(6, this.tex.ground.albedo);
      this.bind(7, this.tex.ground.normal);
      this.bind(8, this.trail.color);

      // ground uniforms that stay fixed during the frame
      const gp = this.prog.ground, track = world.track;
      gl.useProgram(gp.p);
      gl.uniform1i(gp.loc('uTheme'), world.theme);
      gl.uniform2f(gp.loc('uTrailSize'), track.half + 4, track.length);
      const ice = track.ice[0] || [-10, -10];
      gl.uniform4f(gp.loc('uIce'), ice[0], ice[1], 0, 0);
      gl.uniform1f(gp.loc('uPlaneY'), world.planeY);
      gl.uniform1f(gp.loc('uWaterY'), world.waterY);
      const carData = new Float32Array(24).fill(1e6), carY = new Float32Array(18);
      f.cars.slice(0, 6).forEach((c, i) => { carData.set([c.pos[0], c.pos[2], Math.sin(c.h), Math.cos(c.h)], i * 4); carY[i * 3] = c.pos[1]; });
      gl.uniform4fv(gp.loc('uCars[0]'), carData);
      gl.uniform3fv(gp.loc('uCarY[0]'), carY);

      // live reflection probe around the player's car
      if (q.probe || envStale) {
        const proj = m4.persp(Math.PI / 2, 1, 0.3, 400), all = envStale;
        for (let n = 0; n < (all ? 6 : 1); n++) {
          const i = all ? n : this.probeFace;
          const [d, up] = CUBE_DIRS[i], eye = f.probePos, vp = m4.mul(proj, m4.look(eye, v3.add(eye, d), up));
          this.probe.bindFace(i);
          gl.clear(gl.DEPTH_BUFFER_BIT);
          this.viewW = this.viewH = this.probe.size;
          this.drawSky(vp, eye);
          this.drawWorld(vp, eye, { range: 130, probeTex: this.env.tex });
          if (!all) this.probeFace = (this.probeFace + 1) % 6;
        }
        if (all || this.probeFace === 0) this.probe.mips();
        this.viewW = this.w; this.viewH = this.h;
      }
      if (envStale) this.lastEnvT = t;

      const view = m4.look(f.cam.eye, f.cam.at, f.cam.up || [0, 1, 0]);
      const proj = m4.persp(f.cam.fov, this.w / this.h, 0.4, 2400);
      const vp = m4.mul(proj, view);

      // planar reflection: draw the scene mirrored about the water or wet road
      const py = world.planeY;
      const mirror = m4.ident();
      mirror[5] = -1; mirror[13] = 2 * py;
      const mvp = m4.mul(vp, mirror), meye = [f.cam.eye[0], 2 * py - f.cam.eye[1], f.cam.eye[2]];
      gl.bindFramebuffer(gl.FRAMEBUFFER, this.reflection.fb);
      gl.viewport(0, 0, this.reflection.w, this.reflection.h);
      gl.clear(gl.DEPTH_BUFFER_BIT | gl.COLOR_BUFFER_BIT);
      this.viewW = this.reflection.w; this.viewH = this.reflection.h;
      this.drawSky(mvp, meye);
      this.drawWorld(mvp, meye, { clipY: py - 0.06, ground: world.theme !== 2, range: 320, probeTex: this.env.tex });
      this.drawCars(mvp, meye, f.cars, this.probe.tex, py - 0.06);
      this.viewW = this.w; this.viewH = this.h;

      // main pass
      const mainFb = this.msaa ? this.msaa.fb : this.scene.fb;
      gl.bindFramebuffer(gl.FRAMEBUFFER, mainFb);
      gl.viewport(0, 0, this.w, this.h);
      gl.clear(gl.DEPTH_BUFFER_BIT | gl.COLOR_BUFFER_BIT);
      this.drawSky(vp, f.cam.eye);
      this.drawCars(vp, f.cam.eye, f.cars, q.probe ? this.probe.tex : this.env.tex);
      this.drawWorld(vp, f.cam.eye, { reflect: this.reflection.color, range: 650, probeTex: this.probe.tex });
      if (world.water) {
        const p = this.prog.water;
        this.use(p, vp, f.cam.eye);
        this.bind(9, this.reflection.color);
        gl.uniform1i(p.loc('uTheme'), world.theme);
        gl.uniform1f(p.loc('uHasReflect'), 1);
        gl.uniform2f(p.loc('uViewport'), this.w, this.h);
        world.water.draw();
      }
      if (f.pickups.length) {
        const p = this.prog.static;
        this.use(p, vp, f.cam.eye);
        this.bind(2, this.env.tex, gl.TEXTURE_CUBE_MAP);
        gl.uniform1f(p.loc('uMask'), 1);
        for (const k of f.pickups) { gl.uniformMatrix4fv(p.loc('uModel'), false, k); this.canister.draw(); }
      }

      // translucent effects keep the motion blur mask in alpha untouched
      gl.enable(gl.BLEND);
      gl.depthMask(false);
      if (f.cones.length) {
        const p = this.prog.cone;
        gl.useProgram(p.p);
        gl.blendFuncSeparate(gl.ONE, gl.ONE, gl.ZERO, gl.ONE);
        gl.uniformMatrix4fv(p.loc('uVP'), false, vp);
        gl.uniform3fv(p.loc('uCam'), f.cam.eye);
        gl.uniform1f(p.loc('uTime'), f.time);
        for (const c of f.cones) {
          gl.uniformMatrix4fv(p.loc('uModel'), false, c.matrix);
          gl.uniform3fv(p.loc('uColor'), c.color);
          gl.uniform1f(p.loc('uStrength'), c.strength);
          gl.uniform1f(p.loc('uGroundY'), c.ground);
          this.cone.draw();
        }
      }
      const right = [view[0], view[4], view[8]], upv = [view[1], view[5], view[9]];
      const part = this.prog.part;
      gl.useProgram(part.p);
      gl.uniformMatrix4fv(part.loc('uVP'), false, vp);
      gl.uniform3fv(part.loc('uRight'), right);
      gl.uniform3fv(part.loc('uUp'), upv);
      gl.bindVertexArray(this.partVao);
      gl.bindBuffer(gl.ARRAY_BUFFER, this.partBuf);
      for (const [batch, additive] of [[f.soft, false], [f.glow, true]]) {
        if (!batch.count) continue;
        gl.blendFuncSeparate(gl.SRC_ALPHA, additive ? gl.ONE : gl.ONE_MINUS_SRC_ALPHA, gl.ZERO, gl.ONE);
        // lit particles follow the time of day
        const data = batch.data.subarray(0, batch.count * 8);
        gl.bufferData(gl.ARRAY_BUFFER, data, gl.STREAM_DRAW);
        gl.drawArraysInstanced(gl.TRIANGLES, 0, 6, batch.count);
      }
      if (world.theme === 0 || world.theme === 2) {
        const p = this.prog.weather;
        gl.useProgram(p.p);
        gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ZERO, gl.ONE);
        gl.uniformMatrix4fv(p.loc('uVP'), false, vp);
        gl.uniform3fv(p.loc('uCam'), f.cam.eye);
        gl.uniform3fv(p.loc('uRight'), right);
        gl.uniform3fv(p.loc('uUp'), upv);
        gl.uniform1f(p.loc('uTime'), f.time);
        gl.uniform1f(p.loc('uRain'), world.theme === 2 ? 1 : 0);
        gl.bindVertexArray(this.weatherVao);
        gl.drawArraysInstanced(gl.TRIANGLES, 0, 6, world.theme === 2 ? 1400 : 700);
      }
      gl.depthMask(true);
      gl.disable(gl.BLEND);

      if (this.msaa) {
        gl.bindFramebuffer(gl.READ_FRAMEBUFFER, this.msaa.fb);
        gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, this.scene.fb);
        gl.blitFramebuffer(0, 0, this.w, this.h, 0, 0, this.w, this.h, gl.COLOR_BUFFER_BIT, gl.NEAREST);
        gl.blitFramebuffer(0, 0, this.w, this.h, 0, 0, this.w, this.h, gl.DEPTH_BUFFER_BIT, gl.NEAREST);
      }
      this.post(f, vp);
      this.prevVP = vp;
    }

    post(f, vp) {
      const gl = this.gl, k = this.sky, g = k.grade;
      gl.disable(gl.DEPTH_TEST);
      gl.bindVertexArray(this.empty);
      let src = this.scene;
      const down = this.prog.down;
      gl.useProgram(down.p);
      this.bloom.forEach((t, i) => {
        gl.bindFramebuffer(gl.FRAMEBUFFER, t.fb);
        gl.viewport(0, 0, t.w, t.h);
        this.bind(0, src.color);
        gl.uniform2f(down.loc('uTexel'), 0.5 / src.w, 0.5 / src.h);
        gl.uniform1f(down.loc('uThreshold'), i ? 0 : k.night ? 0.8 : 1.45);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        src = t;
      });
      const up = this.prog.up;
      gl.useProgram(up.p);
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.ONE, gl.ONE);
      for (let i = this.bloom.length - 1; i > 0; i--) {
        const from = this.bloom[i], to = this.bloom[i - 1];
        gl.bindFramebuffer(gl.FRAMEBUFFER, to.fb);
        gl.viewport(0, 0, to.w, to.h);
        this.bind(0, from.color);
        gl.uniform2f(up.loc('uTexel'), 1 / from.w, 1 / from.h);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
      }
      gl.disable(gl.BLEND);

      const p = this.prog.final;
      gl.useProgram(p.p);
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      gl.viewport(0, 0, this.canvas.width, this.canvas.height);
      this.bind(0, this.scene.color);
      this.bind(1, this.scene.depth);
      this.bind(2, this.bloom[0].color, gl.TEXTURE_2D);
      gl.uniformMatrix4fv(p.loc('uInvVP'), false, m4.invert(vp));
      gl.uniformMatrix4fv(p.loc('uPrevVP'), false, this.prevVP || vp);
      gl.uniform1f(p.loc('uBlur'), this.quality.blur ? f.blur : 0);
      gl.uniform1f(p.loc('uSpeed'), this.quality.blur ? f.speed : 0);
      gl.uniform1f(p.loc('uNitro'), f.nitro);
      gl.uniform1f(p.loc('uExposure'), g.exposure);
      gl.uniform1f(p.loc('uSat'), g.sat);
      gl.uniform1f(p.loc('uContrast'), g.contrast);
      gl.uniform3fv(p.loc('uLift'), g.lift);
      gl.uniform3fv(p.loc('uGain'), g.gain);
      gl.uniform1f(p.loc('uBloom'), g.bloom);
      gl.uniform1f(p.loc('uTime'), f.time);
      const sd = k.sunDir, far = [f.cam.eye[0] + sd[0] * 1000, f.cam.eye[1] + sd[1] * 1000, f.cam.eye[2] + sd[2] * 1000];
      const cx = vp[0] * far[0] + vp[4] * far[1] + vp[8] * far[2] + vp[12], cy = vp[1] * far[0] + vp[5] * far[1] + vp[9] * far[2] + vp[13];
      const cw = vp[3] * far[0] + vp[7] * far[1] + vp[11] * far[2] + vp[15];
      const u = cw > 0 ? (cx / cw) * 0.5 + 0.5 : -5, v = cw > 0 ? (cy / cw) * 0.5 + 0.5 : -5;
      gl.uniform2f(p.loc('uSunUV'), u, v);
      gl.uniform1f(p.loc('uRays'), g.rays * clamp(1.6 - Math.hypot(u - 0.5, v - 0.5) * 1.6, 0, 1));
      gl.drawArrays(gl.TRIANGLES, 0, 3);
      // unit 2 is shared with the cube probe: release the 2D texture
      this.bind(2, null);
      this.bind(1, null);
      this.bind(0, null);
    }

    carGpu(model) { return { body: this.kit.mesh(model.body), wheel: this.kit.mesh(model.wheel) }; }
  }
  IF.Renderer = Renderer;
})(globalThis);
