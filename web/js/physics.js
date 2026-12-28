(function (G) {
  const IF = G.IF || (G.IF = {});
  const { clamp, lerp, wrapAngle } = IF.math;
  const GRAVITY = 20;

  function create(stats, track, s, d) {
    const p = track.at(s);
    return {
      stats, x: p.x + p.rx * d, y: p.y, z: p.z + p.rz * d, h: p.h, m: p.h, v: 0, vy: 0, s: p.s, d,
      nitro: 0.35, nitroOn: false, drifting: false, air: false, airTime: 0, roll: 0, rollLeft: 0, pitch: 0, lean: 0,
      steer: 0, braking: false, lap: 0, finish: 0, events: [],
    };
  }

  const topSpeed = st => 56 + st.speed * 2.8;

  function rampAt(track, s, d) {
    for (const r of track.ramps) {
      const u = track.mod(s - r.s);
      if (u < r.len && Math.abs(d - r.d) < r.w / 2) return { r, u };
    }
    return null;
  }

  function step(c, input, track, dt) {
    const st = c.stats, vmax0 = topSpeed(st);
    c.events.length = 0;
    if (input.nitro && !c.nitroOn && c.nitro > 0.12 && !input.brake) { c.nitroOn = true; c.events.push('nitro'); }
    if (c.nitroOn) {
      c.nitro -= dt * (0.3 - st.nitro * 0.012);
      if (c.nitro <= 0 || input.brake) { c.nitro = Math.max(0, c.nitro); c.nitroOn = false; }
    }
    const vmax = vmax0 * (c.nitroOn ? 1.26 : 1);
    const throttle = c.nitroOn ? 1 : clamp(input.throttle, 0, 1);

    // steering, with optional assist that keeps the car following the road
    let steer = clamp(input.steer, -1, 1);
    if (input.assist && c.v > 2) {
      const p = track.at(c.s + 8 + c.v * 0.35);
      const lane = clamp(c.d, -track.half * 0.55, track.half * 0.55);
      const want = Math.atan2(p.x + p.rx * lane - c.x, p.z + p.rz * lane - c.z);
      const auto = clamp(-wrapAngle(want - c.h) * 2.8, -1, 1);
      steer = clamp(steer + auto * (1 - Math.min(1, Math.abs(steer)) * 0.8), -1, 1);
    }
    c.steer = lerp(c.steer, steer, Math.min(1, dt * 14));

    const wasDrifting = c.drifting;
    if (!c.air && input.brake > 0.3 && Math.abs(input.steer) > 0.25 && c.v > 24) c.drifting = true;
    if (c.drifting && (c.v < 18 || Math.abs(input.steer) < 0.12)) c.drifting = false;
    if (c.drifting && !wasDrifting) c.events.push('drift');
    c.braking = input.brake > 0.3;

    if (!c.air) {
      if (throttle > 0 && c.v >= -0.5) {
        const room = 1 - (c.v / vmax) ** 2;
        c.v += (15 + st.accel * 1.5) * (c.nitroOn ? 1.7 : 1) * room * throttle * dt;
      } else if (c.v > 0) c.v = Math.max(0, c.v - 7 * dt);
      if (c.v > vmax) c.v = Math.max(vmax, c.v - 14 * dt);
      if (input.brake > 0) {
        if (c.v > 0.5) c.v = Math.max(0, c.v - (c.drifting ? 8 : 42) * input.brake * dt);
        else if (throttle === 0) c.v = Math.max(-9, c.v - 9 * input.brake * dt);
      } else if (c.v < 0) c.v = Math.min(0, c.v + 20 * dt);
      if (Math.abs(c.d) > track.half) c.v -= c.v * 0.35 * dt;
    }

    const rate = (1.42 + st.handling * 0.088) * clamp(Math.abs(c.v) / 12, 0, 1) * (1 - 0.29 * Math.min(1, Math.abs(c.v) / vmax0));
    c.h = wrapAngle(c.h - c.steer * rate * (c.drifting ? 1.3 : 1) * (c.air ? 0.15 : 1) * Math.sign(c.v || 1) * dt);
    const grip = c.drifting ? 2.6 : 5 + st.handling * 0.7;
    if (!c.air) c.m = wrapAngle(c.m + wrapAngle(c.h - c.m) * Math.min(1, grip * dt));
    c.x += Math.sin(c.m) * c.v * dt;
    c.z += Math.cos(c.m) * c.v * dt;

    let pr = track.project(c.x, c.z, c.s);
    const limit = track.half + 2.2;
    if (Math.abs(pr.d) > limit) {
      const p = track.at(pr.s), side = Math.sign(pr.d);
      c.x = p.x + p.rx * side * limit;
      c.z = p.z + p.rz * side * limit;
      const along = Math.cos(wrapAngle(c.m - p.h)) >= 0 ? p.h : wrapAngle(p.h + Math.PI);
      const impact = Math.abs(Math.sin(wrapAngle(c.m - p.h)));
      if (impact * Math.abs(c.v) > 6) { c.events.push('wall'); c.v *= 1 - impact * 0.5; }
      c.m = along;
      c.h = wrapAngle(c.h + wrapAngle(along - c.h) * 0.6);
      pr = { s: pr.s, d: side * limit };
    }
    c.s = pr.s; c.d = pr.d;

    // height, ramps and jumps
    const road = track.at(c.s), ramp = rampAt(track, c.s, c.d);
    const ground = road.y + (ramp ? (ramp.r.h * ramp.u) / ramp.r.len : 0);
    const forward = Math.cos(wrapAngle(c.m - road.h));
    if (!c.air) {
      if (c.onRamp && !ramp && c.v > 12) {
        c.air = true; c.airTime = 0;
        c.vy = (c.v * c.onRamp.h) / c.onRamp.len * 0.9;
        c.rollLeft = c.onRamp.roll && c.v > 30 ? Math.PI * 2 : 0;
        c.airSpan = (2 * c.vy) / GRAVITY + 0.12;
        c.events.push('jump');
      } else {
        c.vy = 0; c.y = ground;
        c.pitch = lerp(c.pitch, -Math.atan(road.slope * forward + (ramp ? ramp.r.h / ramp.r.len : 0)), Math.min(1, dt * 15));
      }
      c.onRamp = ramp && forward > 0.5 ? ramp.r : null;
    }
    if (c.air) {
      c.airTime += dt; c.vy -= GRAVITY * dt; c.y += c.vy * dt;
      c.pitch = lerp(c.pitch, 0.05, Math.min(1, dt * 2));
      if (c.rollLeft > 0) c.roll = Math.min(Math.PI * 2, c.roll + (Math.PI * 2 / c.airSpan) * dt);
      if (c.y <= ground && c.vy < 0) {
        c.y = ground; c.air = false; c.roll = 0; c.rollLeft = 0; c.onRamp = null;
        c.events.push('land');
      }
    }
    c.lean = lerp(c.lean, c.air ? 0 : -c.steer * Math.min(1, c.v / 40) * 0.045, Math.min(1, dt * 8));

    if (c.drifting && !c.air) c.nitro += 0.13 * dt;
    if (c.air) c.nitro += 0.25 * dt;
    c.nitro = clamp(c.nitro + 0.012 * dt, 0, 1);
  }

  function collide(cars) {
    for (let i = 0; i < cars.length; i++)
      for (let j = i + 1; j < cars.length; j++) {
        const a = cars[i], b = cars[j];
        if (Math.abs(a.y - b.y) > 1.4) continue;
        for (const oa of [-1.15, 1.15])
          for (const ob of [-1.15, 1.15]) {
            const dx = b.x + Math.sin(b.h) * ob - a.x - Math.sin(a.h) * oa;
            const dz = b.z + Math.cos(b.h) * ob - a.z - Math.cos(a.h) * oa;
            const dist = Math.hypot(dx, dz), min = 2.05;
            if (dist >= min || dist < 1e-4) continue;
            const push = (min - dist) / 2, nx = dx / dist, nz = dz / dist;
            a.x -= nx * push; a.z -= nz * push; b.x += nx * push; b.z += nz * push;
            const dv = (a.v - b.v) * 0.12;
            a.v -= dv; b.v += dv;
            if (Math.abs(dv) > 0.8) { a.events.push('hit'); b.events.push('hit'); }
          }
      }
  }

  IF.physics = { create, step, collide, topSpeed, rampAt };
})(globalThis);
