(function (G) {
  const IF = G.IF || (G.IF = {});

  function create(track, cars, laps) {
    for (const p of track.pickups) p.t = 0;
    for (const c of cars) { c.lap = 0; c.finish = 0; c.prevS = c.s; c.lapStart = 0; c.best = 0; }
    return { track, cars, laps, t: 0, countdown: 3.6, order: cars.slice(), done: false };
  }

  const progress = (race, c) => (c.lap - 1) * race.track.length + c.s;

  function update(race, dt) {
    if (race.countdown > 0) { race.countdown -= dt; return; }
    race.t += dt;
    const L = race.track.length;
    for (const p of race.track.pickups) p.t = Math.max(0, p.t - dt);
    for (const c of race.cars) {
      if (c.prevS > L * 0.75 && c.s < L * 0.25) {
        c.lap++;
        if (c.lap > 1) { const lt = race.t - c.lapStart; c.best = c.best ? Math.min(c.best, lt) : lt; c.events.push('lap'); }
        c.lapStart = race.t;
        if (c.lap > race.laps && !c.finish) c.finish = race.t;
      } else if (c.prevS < L * 0.25 && c.s > L * 0.75) c.lap--;
      c.prevS = c.s;
      for (const p of race.track.pickups)
        if (p.t === 0 && !c.air && Math.abs(race.track.mod(c.s - p.s + L / 2) - L / 2) < 3 && Math.abs(c.d - p.d) < 2.2) {
          p.t = 5; c.nitro = Math.min(1, c.nitro + 0.34); c.events.push('pickup');
        }
    }
    race.order.sort((a, b) => (a.finish || b.finish)
      ? (a.finish || 1e9) - (b.finish || 1e9)
      : progress(race, b) - progress(race, a));
  }

  IF.race = { create, update, progress };
})(globalThis);
