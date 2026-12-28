const test = require('node:test');
const assert = require('node:assert');
for (const f of ['math', 'cars', 'tracks', 'physics', 'ai', 'race', 'career']) require(`../web/js/${f}.js`);
const IF = globalThis.IF;
const DT = 1 / 60;
const idle = { steer: 0, throttle: 0, brake: 0, nitro: false, assist: true };

const car = (track, d = 0, s = 10) => IF.physics.create(IF.cars.list[0].stats, track, s, d);
const run = (c, track, input, secs) => {
  for (let t = 0; t < secs; t += DT) IF.physics.step(c, input, track, DT);
};

test('four maps, six cars', () => {
  assert.strictEqual(IF.tracks.list.length, 4);
  assert.strictEqual(IF.cars.list.length, 6);
});

test('every track is a closed loop and projects back onto itself', () => {
  for (const def of IF.tracks.list) {
    const t = IF.tracks.build(def.id);
    assert.ok(t.length > 1400 && t.length < 4000, `${def.id} length ${t.length}`);
    const a = t.at(0), b = t.at(t.length - 0.01);
    assert.ok(Math.hypot(a.x - b.x, a.z - b.z) < 1, `${def.id} closed`);
    for (const s of [5, t.length * 0.33, t.length * 0.71]) {
      const p = t.at(s);
      const r = t.project(p.x + p.rx * 3, p.z + p.rz * 3, -1);
      assert.ok(Math.abs(r.s - s) < 1.5, `${def.id} s ${r.s} vs ${s}`);
      assert.ok(Math.abs(r.d - 3) < 0.3, `${def.id} d ${r.d}`);
    }
  }
});

test('no track turns tighter than a car can follow', () => {
  for (const def of IF.tracks.list) {
    const t = IF.tracks.build(def.id);
    let max = 0;
    for (let s = 0; s < t.length; s += 4) max = Math.max(max, Math.abs(t.at(s).k));
    assert.ok(max < 1 / 30, `${def.id} min radius ${(1 / max).toFixed(0)}`);
  }
});

test('gas accelerates, brake stops, nitro is faster', () => {
  const t = IF.tracks.build(IF.tracks.list[0].id);
  const a = car(t);
  run(a, t, { ...idle, throttle: 1 }, 4);
  assert.ok(a.v > 30, `speed ${a.v}`);
  const top = car(t), boost = car(t);
  run(top, t, { ...idle, throttle: 1 }, 14);
  boost.nitro = 1;
  run(boost, t, { ...idle, throttle: 1 }, 10);
  IF.physics.step(boost, { ...idle, throttle: 1, nitro: true }, t, DT);
  run(boost, t, { ...idle, throttle: 1 }, 4);
  assert.ok(boost.v > top.v + 3, `${boost.v} vs ${top.v}`);
  run(a, t, { ...idle, brake: 1 }, 1.5);
  assert.ok(a.v < 5, `after brake ${a.v}`);
});

test('walls keep the car beside the road', () => {
  const t = IF.tracks.build(IF.tracks.list[0].id);
  const c = car(t);
  run(c, t, { ...idle, assist: false, throttle: 1, steer: 1 }, 8);
  assert.ok(Math.abs(c.d) <= t.half + 2.3, `d ${c.d}`);
});

test('AI drivers finish a two lap race on every map', () => {
  for (const def of IF.tracks.list) {
    const t = IF.tracks.build(def.id);
    const cars = [0, 1, 2].map(i => IF.physics.create(IF.cars.list[i].stats, t, t.length - 10 - i * 7, i * 3 - 3));
    const ais = cars.map((c, i) => IF.ai.create({ skill: 0.9 + i * 0.03, lane: i * 3 - 3, seed: i + 1 }));
    const race = IF.race.create(t, cars, 2);
    for (let s = 0; s < 240 / DT && !cars.every(c => c.finish); s++) {
      cars.forEach((c, i) => IF.physics.step(c, race.countdown > 0 ? idle : IF.ai.control(ais[i], c, t, cars, cars[0], DT), t, DT));
      IF.physics.collide(cars);
      IF.race.update(race, DT);
    }
    assert.ok(cars.every(c => c.finish > 0), `${def.id}: ${cars.map(c => `${c.lap}@${c.s.toFixed(0)}`)}`);
    assert.deepStrictEqual(race.order.map(c => c.finish), cars.map(c => c.finish).sort((a, b) => a - b));
  }
});

test('career: award, buy, upgrade, survive a broken save', () => {
  const s = IF.career.parse('not json');
  assert.deepStrictEqual(s.owned, [IF.cars.list[0].id]);
  assert.strictEqual(IF.career.buy(s, 'zephyr'), false);
  s.coins = 2000;
  assert.strictEqual(IF.career.buy(s, 'sirocco'), true);
  assert.strictEqual(s.coins, 500);
  const before = IF.career.stats(s, 'sirocco').speed;
  assert.strictEqual(IF.career.upgrade(s, 'sirocco', 'speed'), true);
  assert.ok(IF.career.stats(s, 'sirocco').speed > before);
  assert.strictEqual(IF.career.upgrade(s, 'sirocco', 'speed'), false);
  assert.ok(IF.career.award(s, 1) > IF.career.award(s, 6));
  const back = IF.career.parse(JSON.stringify(s));
  assert.deepStrictEqual(back.owned, s.owned);
});
