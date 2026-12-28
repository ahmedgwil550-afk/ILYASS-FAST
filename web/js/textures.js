(function (G) {
  const IF = G.IF || (G.IF = {});
  const { fbm, noise2, clamp, lerp, smooth } = IF.math;

  const srgb = v => Math.round(255 * Math.pow(clamp(v, 0, 1), 1 / 2.2));

  // fn(u, v) -> [r, g, b, roughness, height]; tiles seamlessly
  function bake(kit, size, fn, bump) {
    const gl = kit.gl, alb = new Uint8Array(size * size * 4), nrm = new Uint8Array(size * size * 4), h = new Float32Array(size * size);
    for (let y = 0; y < size; y++)
      for (let x = 0; x < size; x++) {
        const i = y * size + x, s = fn(x / size, y / size);
        alb[i * 4] = srgb(s[0]); alb[i * 4 + 1] = srgb(s[1]); alb[i * 4 + 2] = srgb(s[2]);
        alb[i * 4 + 3] = Math.round(255 * clamp(s[3], 0, 1));
        h[i] = s[4];
      }
    for (let y = 0; y < size; y++)
      for (let x = 0; x < size; x++) {
        const i = y * size + x;
        const dx = (h[y * size + ((x + 1) % size)] - h[y * size + ((x + size - 1) % size)]) * bump;
        const dy = (h[((y + 1) % size) * size + x] - h[((y + size - 1) % size) * size + x]) * bump;
        const l = Math.hypot(dx, dy, 1);
        nrm[i * 4] = 127.5 - (dx / l) * 127.5; nrm[i * 4 + 1] = 127.5 - (dy / l) * 127.5;
        nrm[i * 4 + 2] = 127.5 + (1 / l) * 127.5; nrm[i * 4 + 3] = 255;
      }
    const opts = { wrap: gl.REPEAT, mips: true };
    return { albedo: kit.texture(size, size, { ...opts, data: alb, internal: gl.SRGB8_ALPHA8 }), normal: kit.texture(size, size, { ...opts, data: nrm }) };
  }

  const n = (u, v, f, oct = 4) => fbm(u * f, v * f, oct, f);

  const asphalt = (tint, rough) => (u, v) => {
    const grain = noise2(u * 220, v * 220, 220), big = n(u, v, 5), crack = 1 - smooth(0.0, 0.03, Math.abs(n(u, v, 7) - 0.5));
    const k = 0.75 + grain * 0.5 + (big - 0.5) * 0.3 - crack * 0.1;
    return [tint[0] * k, tint[1] * k, tint[2] * k, rough + (grain - 0.5) * 0.2, grain * 0.3 + big * 0.2 - crack * 0.1];
  };

  const recipes = {
    road: [
      // atlas: packed snow with dark wet asphalt showing through
      (u, v) => {
        const patch = smooth(0.54, 0.66, n(u, v, 4, 5)), grain = noise2(u * 180, v * 180, 180), lumps = n(u, v, 24, 3);
        const snow = [0.62 + lumps * 0.2, 0.67 + lumps * 0.2, 0.76 + lumps * 0.18], tar = 0.035 + grain * 0.04;
        return [lerp(snow[0], tar, patch), lerp(snow[1], tar, patch), lerp(snow[2], tar * 1.15, patch),
          lerp(0.62, 0.22, patch), lerp(lumps * 0.9 + grain * 0.2, grain * 0.25, patch)];
      },
      asphalt([0.085, 0.085, 0.092], 0.7),
      asphalt([0.04, 0.042, 0.05], 0.34),
      (u, v) => {
        const a = asphalt([0.1, 0.075, 0.062], 0.78)(u, v), sand = smooth(0.64, 0.82, n(u, v, 3, 5));
        return [lerp(a[0], 0.5, sand), lerp(a[1], 0.27, sand), lerp(a[2], 0.12, sand), lerp(a[3], 0.9, sand), a[4] + sand * 0.3];
      },
    ],
    ground: [
      (u, v) => { const d = n(u, v, 6, 5), f = noise2(u * 130, v * 130, 130); return [0.76 + d * 0.14, 0.8 + d * 0.13, 0.88 + d * 0.1, 0.7, d * 1.6 + f * 0.25]; },
      (u, v) => { const d = n(u, v, 6, 5), f = noise2(u * 160, v * 160, 160), r = Math.sin((u * 14 + d * 2.5) * Math.PI * 2); return [0.66 + d * 0.2 + f * 0.08, 0.5 + d * 0.16 + f * 0.07, 0.3 + d * 0.1, 0.85, d + f * 0.3 + r * 0.08]; },
      (u, v) => { const tile = Math.max(smooth(0.96, 1, (u * 8) % 1), smooth(0.96, 1, (v * 8) % 1)), d = n(u, v, 16); const c = 0.05 + d * 0.05 - tile * 0.035; return [c, c * 1.02, c * 1.1, 0.4, d * 0.4 - tile]; },
      (u, v) => { const d = n(u, v, 5, 5), f = noise2(u * 150, v * 150, 150), r = Math.sin((v * 18 + d * 3) * Math.PI * 2); return [0.55 + d * 0.18 + f * 0.06, 0.24 + d * 0.1 + f * 0.04, 0.09 + d * 0.05, 0.92, d + f * 0.2 + r * 0.14]; },
    ],
  };

  const cache = {};
  function forTheme(kit, theme) {
    return cache[theme] || (cache[theme] = {
      road: bake(kit, 512, recipes.road[theme], 3.2),
      ground: bake(kit, 512, recipes.ground[theme], 3.5),
    });
  }

  function banner(kit) {
    const c = document.createElement('canvas');
    c.width = 1024; c.height = 160;
    const x = c.getContext('2d');
    x.fillStyle = '#07080c'; x.fillRect(0, 0, 1024, 160);
    x.fillStyle = '#ffb347'; x.fillRect(0, 148, 1024, 12);
    x.font = 'italic 900 108px -apple-system, Helvetica, Arial, sans-serif';
    x.textAlign = 'center'; x.textBaseline = 'middle';
    x.fillStyle = '#fff'; x.fillText('ILYASS', 350, 80);
    x.fillStyle = '#ffb347'; x.fillText('FAST', 728, 80);
    const gl = kit.gl, t = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, t);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.SRGB8_ALPHA8, gl.RGBA, gl.UNSIGNED_BYTE, c);
    gl.generateMipmap(gl.TEXTURE_2D);
    return t;
  }

  IF.textures = { forTheme, banner };
})(globalThis);
