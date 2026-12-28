(function (G) {
  const IF = G.IF || (G.IF = {});
  const { clamp, wrapAngle, rng } = IF.math;

  const create = ({ skill = 0.95, lane = 0, seed = 1 }) => ({ skill, lane, rnd: rng(seed), laneT: 0, stuck: 0, back: 0 });

  function control(ai, car, track, cars, player, dt) {
    ai.laneT -= dt;
    if (ai.laneT <= 0) { ai.laneT = 2 + ai.rnd() * 4; ai.lane = (ai.rnd() - 0.5) * track.half * 1.2; }
    const look = 9 + Math.max(0, car.v) * 0.42;
    const p = track.at(car.s + look);
    let lane = ai.lane * 0.55 + clamp(track.at(car.s + look * 1.6).k * 160, -1, 1) * track.half * 0.45;
    for (const r of track.ramps) if (track.mod(r.s - car.s) < 40) lane = r.d;
    for (const o of cars) {
      if (o === car) continue;
      const ahead = track.mod(o.s - car.s);
      if (ahead < 14 && Math.abs(o.d - car.d) < 2.6) lane = o.d + (o.d > 0 ? -3.6 : 3.6);
    }
    lane = clamp(lane, -track.half + 1.5, track.half - 1.5);
    const want = Math.atan2(p.x + p.rx * lane - car.x, p.z + p.rz * lane - car.z);
    const steer = clamp(-wrapAngle(want - car.h) * 2.6, -1, 1);

    let k = 0;
    for (let u = 8; u < 30 + car.v; u += 8) k = Math.max(k, Math.abs(track.at(car.s + u).k));
    let safe = Math.sqrt((34 + car.stats.handling * 3) / Math.max(k, 1e-4));
    const gap = (player.lap - car.lap) * track.length + (player.s - car.s);
    safe *= ai.skill * (car === player ? 1 : clamp(1 + gap / 900, 0.86, 1.13));
    const cruise = IF.physics.topSpeed(car.stats) * ai.skill * (car === player ? 1 : clamp(1 + gap / 700, 0.84, 1.14));
    const target = Math.min(safe, cruise);

    ai.stuck = car.v < 3 ? ai.stuck + dt : 0;
    if (ai.stuck > 2.5) { ai.back = 1; ai.stuck = 0; }
    if (ai.back > 0) { ai.back -= dt; return { steer: -steer, throttle: 0, brake: 1, nitro: false, assist: false }; }
    return {
      steer,
      throttle: car.v < target ? 1 : 0,
      brake: car.v > target * 1.18 ? 0.7 : 0,
      nitro: k < 0.004 && car.nitro > 0.55 && ai.rnd() < dt * 0.8,
      assist: false,
    };
  }
  IF.ai = { create, control };
})(globalThis);
