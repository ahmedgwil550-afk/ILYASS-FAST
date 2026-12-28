(function (G) {
  const IF = G.IF;
  const { clamp, lerp, smooth, wrapAngle, m4, v3, rng } = IF.math;
  const U = IF.ui, $ = U.$, A = IF.audio, pad = IF.input.state;
  const manual = /[?&]manual/.test(G.location.search);
  const rnd = rng(12345);

  const SAVE_KEY = 'ilyass-fast-save';
  const PAINTS = [null, [0.62, 0.015, 0.02], [0.01, 0.12, 0.55], [0.75, 0.33, 0.0], [0.015, 0.015, 0.018], [0.78, 0.8, 0.82]];
  const DRIVERS = ['سليم', 'ياسين', 'أمين', 'ريان', 'نور'];
  const IDLE = { steer: 0, throttle: 0, brake: 0, nitro: false, assist: false };

  let save = (() => {
    let text = G.__IF_SAVE__;
    try { text = text || G.localStorage.getItem(SAVE_KEY); } catch (e) { /* storage may be blocked */ }
    return IF.career.parse(text || '');
  })();
  function persist() {
    const text = JSON.stringify(save);
    try { G.localStorage.setItem(SAVE_KEY, text); } catch (e) { /* storage may be blocked */ }
    const native = G.webkit && G.webkit.messageHandlers && G.webkit.messageHandlers.save;
    if (native) native.postMessage(text);
  }

  let renderer, world = null, loading = true, mode = 'menu';
  let race = null, entries = [], player = null, champRace = false, results = null;
  let time = 0, dayT = 0.7, dyn = 1, carIndex = 0, showcase = null;
  let camH = 0, camY = 0, shake = 0, finishT = 0, lastCount = 0, goT = 0, autopilot = false;
  const soft = IF.particles.create(1600), glow = IF.particles.create(700);
  const gpu = {};

  function carAssets(id) {
    if (!gpu[id]) {
      const model = IF.carModel.build(IF.cars.byId(id));
      gpu[id] = { ...renderer.carGpu(model), model };
    }
    return gpu[id];
  }
  const paintOf = id => PAINTS[save.colors[id] || 0] || IF.cars.byId(id).color;

  function resize() {
    const app = $('app');
    pad.portrait = G.innerWidth < G.innerHeight;
    app.classList.toggle('portrait', pad.portrait);
    const w = app.clientWidth, h = app.clientHeight, canvas = $('view');
    const scale = Math.min(G.devicePixelRatio || 1, 2) * renderer.quality.scale * dyn;
    canvas.width = Math.max(64, Math.round(Math.min(w * scale, 1900) / 2) * 2);
    canvas.height = Math.max(64, Math.round((h * canvas.width) / w / 2) * 2);
    renderer.resize(canvas.width, canvas.height);
  }

  function loadTrack(id, then) {
    if (world && world.track.id === id) { then && then(); return; }
    loading = true;
    $('loading').classList.remove('off');
    $('loadText').textContent = 'جارٍ تحضير ' + IF.tracks.list.find(t => t.id === id).name + '…';
    setTimeout(() => {
      try {
        if (world) IF.world.free(world);
        world = IF.world.build(renderer.kit, IF.tracks.build(id));
        renderer.setWorld(world);
        U.setMap(world.track);
        loading = false;
        $('loading').classList.add('off');
        then && then();
      } catch (e) { fail(e); }
    }, manual ? 0 : 60);
  }

  function fail(e) {
    console.error(e);
    loading = true;
    $('loading').classList.remove('off');
    $('loadText').textContent = 'تعذّر تشغيل الرسوميات: ' + e.message;
  }

  function park() {
    const track = world.track, ice = track.ice[0];
    const s = ice ? (ice[0] + ice[1]) / 2 : 40;
    const id = mode === 'garage' ? IF.cars.list[carIndex].id : save.selected;
    showcase = { id, car: IF.physics.create(IF.cars.byId(id).stats, track, s, 0), spin: 0, tint: paintOf(id), player: true };
  }

  // ---------- screens ----------
  function coins() { for (const el of document.querySelectorAll('[data-coins]')) el.textContent = save.coins; }

  function go(name) {
    A.sfx.click();
    mode = name;
    coins();
    if (name === 'garage') { carIndex = Math.max(0, IF.cars.list.findIndex(c => c.id === save.selected)); drawGarage(); }
    if (name === 'maps') drawMaps();
    if (name === 'champ') drawChamp();
    if (name === 'settings') drawSettings();
    U.screen(name);
    if (['menu', 'garage'].includes(name)) { race = null; entries = []; dayT = 0.72; soft.clear(); glow.clear(); park(); }
  }

  function drawMaps() {
    const art = { atlas: ['#1b3a5c', '#8fc3ee'], coast: ['#0b5a6b', '#ffb46b'], neon: ['#140a33', '#e0218a'], desert: ['#5a1e10', '#ff9a3c'] };
    $('mapList').innerHTML = '';
    for (const t of IF.tracks.list) {
      const pts = t.points.map(p => [p[0], p[2]]), xs = pts.map(p => p[0]), zs = pts.map(p => p[1]);
      const x0 = Math.min(...xs), z0 = Math.min(...zs), span = Math.max(Math.max(...xs) - x0, Math.max(...zs) - z0);
      const d = pts.map((p, i) => `${i ? 'L' : 'M'}${(90 - ((p[0] - x0) / span) * 80).toFixed(1)} ${(90 - ((p[1] - z0) / span) * 80).toFixed(1)}`).join('') + 'Z';
      const b = document.createElement('button');
      b.className = 'card';
      b.style.background = `linear-gradient(165deg, ${art[t.id][0]}, ${art[t.id][1]} 140%)`;
      b.innerHTML = `<svg viewBox="0 0 100 100"><path d="${d}" fill="none" stroke="#fff" stroke-width="4" stroke-linejoin="round"/></svg>
        <b>${t.name}</b><small>${t.sub}</small><small>${save.best[t.id] ? 'أفضل لفة ' + U.time(save.best[t.id]) : t.laps + ' لفات'}</small>`;
      b.onclick = () => { champRace = false; startRace(t.id); };
      $('mapList').appendChild(b);
    }
  }

  function drawGarage() {
    const car = IF.cars.list[carIndex], owned = save.owned.includes(car.id), st = IF.career.stats(save, car.id);
    $('carName').textContent = car.name;
    const labels = { speed: 'السرعة', accel: 'التسارع', handling: 'التحكم', nitro: 'النيترو' };
    $('stats').innerHTML = Object.entries(labels).map(([k, label]) => {
      const cost = IF.career.upgradeCost(save, car.id, k);
      return `<div class="stat"><span>${label}</span><div class="bar"><i style="width:${Math.min(100, (st[k] / 12.5) * 100)}%"></i></div>
        <button data-up="${k}" ${!owned || !cost || save.coins < cost ? 'disabled' : ''}>${cost ? '▲ ' + cost : 'أقصى'}</button></div>`;
    }).join('');
    for (const b of $('stats').querySelectorAll('[data-up]'))
      b.onclick = () => { if (IF.career.upgrade(save, car.id, b.dataset.up)) { A.sfx.pickup(); persist(); coins(); drawGarage(); } };
    $('paints').innerHTML = '';
    PAINTS.forEach((p, i) => {
      const b = document.createElement('button'), c = p || car.color;
      b.style.background = `rgb(${c.map(v => Math.round(255 * Math.pow(v, 1 / 2.2))).join(',')})`;
      b.className = (save.colors[car.id] || 0) === i ? 'on' : '';
      b.onclick = () => { save.colors[car.id] = i; persist(); drawGarage(); };
      $('paints').appendChild(b);
    });
    const act = $('carAction');
    act.disabled = owned ? save.selected === car.id : save.coins < car.price;
    act.textContent = owned ? (save.selected === car.id ? 'سيارتك الحالية' : 'اختيار') : `شراء · ${car.price}`;
    act.onclick = () => {
      if (owned) save.selected = car.id;
      else if (!IF.career.buy(save, car.id)) return;
      A.sfx.win(); persist(); coins(); drawGarage();
    };
    if (world) park();
  }

  const champMaps = () => IF.tracks.list.map(t => t.id);
  function drawChamp() {
    const c = save.champ, body = $('champBody'), maps = champMaps();
    const table = c ? '<ol>' + Object.entries(c.points).sort((a, b) => b[1] - a[1]).map(([n, p]) => `<li>${n === 'me' ? 'أنت' : n} — ${p}</li>`).join('') + '</ol>' : '';
    const over = c && c.round >= maps.length;
    const label = !c || over ? 'ابدأ بطولة جديدة' : `الجولة ${c.round + 1}: ${IF.tracks.list[c.round].name}`;
    const note = !c ? '4 جولات على 4 خرائط. الفائز يأخذ 3000 نقدة.' : over ? 'انتهت البطولة.' : `${c.round} من ${maps.length} جولات`;
    body.innerHTML = `<p>${note}</p>${table}<button class="primary" id="champGo">${label}</button>`;
    $('champGo').onclick = () => {
      if (!save.champ || over) save.champ = { round: 0, points: Object.fromEntries(['me', ...DRIVERS].map(n => [n, 0])) };
      persist();
      champRace = true;
      startRace(maps[save.champ.round]);
    };
  }

  function drawSettings() {
    const s = save.settings, q = { high: 'عالية', medium: 'متوسطة', low: 'منخفضة' };
    const rows = [['assist', 'مساعدة التوجيه', s.assist ? 'مفعّلة' : 'متوقفة'], ['sound', 'أصوات اللعبة', s.sound ? 'مفعّلة' : 'متوقفة'],
      ['music', 'الموسيقى', s.music ? 'مفعّلة' : 'متوقفة'], ['quality', 'جودة الرسوميات', q[s.quality]]];
    $('settingList').innerHTML = rows.map(([k, label, v]) => `<div class="row"><span>${label}</span><button data-set="${k}">${v}</button></div>`).join('');
    for (const b of $('settingList').querySelectorAll('[data-set]'))
      b.onclick = () => {
        const k = b.dataset.set;
        if (k === 'quality') { s.quality = { high: 'medium', medium: 'low', low: 'high' }[s.quality]; dyn = 1; renderer.setQuality(s.quality); resize(); }
        else s[k] = !s[k];
        A.set(s.sound, s.music); persist(); drawSettings();
      };
  }

  // ---------- race ----------
  function startRace(trackId) {
    loadTrack(trackId, () => {
      const track = world.track, L = track.length, mine = save.selected;
      renderer.setWorld(world); // fresh snow: clears the tyre tracks
      const others = IF.cars.list.filter(c => c.id !== mine);
      const round = champRace && save.champ ? save.champ.round : 0;
      let ai = 0;
      entries = [0, 1, 2, 3, 4, 5].map(i => {
        const isMe = i === 3, k = isMe ? -1 : ai++;
        const id = isMe ? mine : others[k % others.length].id;
        const stats = IF.career.stats(save, mine);
        const car = IF.physics.create(stats, track, L - 9 - Math.floor(i / 2) * 8 - (i % 2) * 2, i % 2 ? 3.2 : -3.2);
        return {
          id, car, player: isMe, name: isMe ? 'أنت' : DRIVERS[k], spin: 0, last: [], emit: 0,
          tint: isMe ? paintOf(id) : IF.cars.byId(id).color,
          ai: IF.ai.create({ skill: isMe ? 0.94 : [0.985, 0.962, 0.945, 0.928, 0.91][k] + round * 0.006, lane: i % 2 ? 3 : -3, seed: 11 + i * 7 + round }),
        };
      });
      player = entries[3];
      race = IF.race.create(track, entries.map(e => e.car), track.def.laps);
      mode = 'race'; dayT = 0; finishT = 0; lastCount = 4; goT = 0; results = null;
      camH = player.car.h; camY = player.car.y + 2.4;
      soft.clear(); glow.clear(); pad.reset();
      U.screen('hud');
    });
  }

  function finishRace() {
    const order = race.order.slice(), place = order.indexOf(player.car) + 1;
    const prize = IF.career.award(save, place);
    const trackId = world.track.id;
    if (player.car.best && (!save.best[trackId] || player.car.best < save.best[trackId])) save.best[trackId] = player.car.best;
    let extra = '';
    if (champRace && save.champ) {
      order.forEach((car, i) => { const e = entries.find(x => x.car === car); save.champ.points[e.player ? 'me' : e.name] += IF.career.POINTS[i]; });
      save.champ.round++;
      if (save.champ.round >= champMaps().length) {
        const best = Object.entries(save.champ.points).sort((a, b) => b[1] - a[1])[0][0];
        if (best === 'me') { save.coins += 3000; save.trophies++; extra = ' · بطل ILYASS! +3000'; }
      }
    }
    persist(); coins();
    results = { place };
    $('resTitle').textContent = place === 1 ? 'المركز الأول! 🏆' : `المركز ${place}`;
    $('resList').innerHTML = order.map((car, i) => {
      const e = entries.find(x => x.car === car);
      return `<li class="${e.player ? 'me' : ''}">${e.name} · ${IF.cars.byId(e.id).name} ${car.finish ? '· ' + U.time(car.finish) : ''}</li>`;
    }).join('');
    $('resPrize').textContent = `+${prize} نقدة${extra}`;
    mode = 'results';
    U.screen('results');
    if (place <= 3) A.sfx.win();
  }

  // ---------- effects ----------
  const carMatrix = c => m4.mul(m4.trs([c.x, c.y + 0.65, c.z], c.h, c.pitch, c.roll + c.lean), m4.trs([0, -0.65, 0]));
  const point = (m, p) => [m[0] * p[0] + m[4] * p[1] + m[8] * p[2] + m[12], m[1] * p[0] + m[5] * p[1] + m[9] * p[2] + m[13], m[2] * p[0] + m[6] * p[1] + m[10] * p[2] + m[14]];

  function dustColor() {
    const k = smooth(0.2, 1, dayT);
    return [[[0.95, 1.0, 1.1], [1.1, 0.75, 0.68]], [[0.85, 0.68, 0.45], [0.8, 0.45, 0.28]], [[0.22, 0.28, 0.42], [0.22, 0.28, 0.42]], [[0.9, 0.48, 0.24], [0.72, 0.26, 0.13]]][world.theme]
      .reduce((a, b) => a.map((v, i) => lerp(v, b[i], k)));
  }

  function burst(pool, p, n, o) {
    for (let i = 0; i < n; i++)
      pool.emit({ ...o, p, v: [(rnd() - 0.5) * o.spread, rnd() * o.up, (rnd() - 0.5) * o.spread], life: o.life * (0.6 + rnd() * 0.8) });
  }

  function effects(e, m, h, stamps) {
    const c = e.car, track = world.track, theme = world.theme, assets = carAssets(e.id), speed = Math.abs(c.v);
    const fx = Math.sin(c.m), fz = Math.cos(c.m), near = e.player || Math.hypot(c.x - player.car.x, c.z - player.car.z) < 70;
    const col = dustColor(), T = track.half + 4, road = track.at(c.s), off = Math.abs(c.d) > track.half;
    assets.model.wheels.forEach((w, i) => {
      const rear = i > 1, p = point(m, [w[0], 0.08, w[2] - 0.15]);
      // tracks pressed into snow and sand, rubber elsewhere
      const soft_ = theme === 0 || theme === 3 || off;
      const marking = !c.air && speed > 2 && (soft_ || c.drifting || (c.braking && speed > 20));
      const dx = p[0] - c.x, dz = p[2] - c.z;
      const d = c.d + dx * road.rx + dz * road.rz, s = track.mod(c.s + dx * road.tx + dz * road.tz);
      const cur = [(d + T) / T - 1, (s / track.length) * 2 - 1];
      const prev = e.last[i];
      if (!marking || Math.abs(d) > T - 0.3) e.last[i] = null;
      else if (!prev) e.last[i] = cur;
      else if (Math.abs(cur[1] - prev[1]) * track.length > 1.4 || Math.abs(cur[0] - prev[0]) * T > 0.5) {
        if (Math.abs(cur[1] - prev[1]) < 0.2) {
          const hw = 0.2 / T, a = c.drifting || c.braking ? 1 : 0.68;
          stamps.push(prev[0] - hw, prev[1], a, prev[0] + hw, prev[1], a, cur[0] + hw, cur[1], a,
            prev[0] - hw, prev[1], a, cur[0] + hw, cur[1], a, cur[0] - hw, cur[1], a);
        }
        e.last[i] = cur;
      }
      if (!near || c.air || speed < 6) return;
      if (!rear && theme !== 0 && !off) return;
      let rate = Math.min(1.3, speed / 42) * (theme === 0 || theme === 3 ? 0.85 : off ? 0.8 : theme === 2 ? 0.6 : 0.12);
      if (!e.player) rate *= 0.45;
      if (rnd() < rate) {
        const back = speed * (0.55 + rnd() * 0.2);
        soft.emit({ p, v: [fx * back + (rnd() - 0.5) * 2.5, 0.7 + rnd() * 2, fz * back + (rnd() - 0.5) * 2.5], life: 0.35 + rnd() * 0.45, c: col, a: theme === 2 ? 0.24 : 0.3, s0: 0.12, s1: 0.72, g: 3.5, drag: 2.2 });
      }
      if (theme === 0 && rnd() < rate * 0.8)
        soft.emit({ p, v: [fx * speed * 0.7 + (rnd() - 0.5) * 4, 1.5 + rnd() * 3, fz * speed * 0.7 + (rnd() - 0.5) * 4], life: 0.4 + rnd() * 0.3, c: col, a: 0.95, s0: 0.05, s1: 0.04, g: 13, drag: 0.6 });
      if (rear && c.drifting)
        soft.emit({ p, v: [fx * speed * 0.3, 0.8 + rnd(), fz * speed * 0.3], life: 0.9, c: [0.6, 0.6, 0.65], a: 0.3, s0: 0.3, s1: 1.7, g: -0.4, drag: 1.5 });
    });
    if (c.nitroOn && near) {
      for (const sx of [-0.46, 0.46])
        for (let k = 0; k < 3; k++) {
          const p = point(m, [sx, 0.34, -IF.cars.byId(e.id).shape.len / 2 - 0.1 - k * 0.14]);
          glow.emit({ p, v: [fx * (c.v - 9), (rnd() - 0.5) * 0.4, fz * (c.v - 9)], life: 0.07 + rnd() * 0.07, c: k ? [0.15, 0.45, 2.4] : [2.2, 2.4, 3], a: 0.85, s0: k ? 0.2 : 0.13, s1: 0.04 });
        }
    }
    for (const ev of c.events) {
      const p = point(m, [0, 0.5, 0]);
      if ((ev === 'wall' || ev === 'hit') && near) burst(glow, p, 24, { c: [3, 1.4, 0.3], a: 1, s0: 0.07, s1: 0.02, g: 14, drag: 0.8, spread: 14, up: 7, life: 0.4 });
      if (ev === 'land' && near) burst(soft, point(m, [0, 0.1, 0]), 34, { c: col, a: 0.55, s0: 0.3, s1: 1.8, g: 1, drag: 2.5, spread: 14, up: 3, life: 0.7 });
      if (ev === 'pickup' && e.player) burst(glow, p, 30, { c: [0.3, 1.8, 3], a: 1, s0: 0.14, s1: 0.02, g: 3, drag: 2, spread: 9, up: 6, life: 0.5 });
      if (!e.player) continue;
      if (ev === 'nitro') { A.sfx.nitro(); U.toast('نيترو!'); }
      if (ev === 'drift') U.toast('درفت!');
      if (ev === 'jump') U.toast(c.rollLeft > 0 ? 'دوران 360°!' : 'قفزة!');
      if (ev === 'land') { A.sfx.land(); shake = Math.max(shake, 0.25); }
      if (ev === 'pickup') { A.sfx.pickup(); U.toast('+ نيترو'); }
      if (ev === 'wall' || ev === 'hit') { A.sfx.hit(); shake = Math.max(shake, 0.3); }
      if (ev === 'lap' && c.lap === race.laps) U.toast('اللفة الأخيرة!');
    }
  }

  // ---------- simulation ----------
  function step(h) {
    pad.poll(h);
    const track = world.track, cars = entries.map(e => e.car), stamps = [];
    const started = race.countdown <= 0;
    for (const e of entries) {
      let inp = IDLE;
      if (started) {
        if (!e.player || e.car.finish || autopilot) inp = IF.ai.control(e.ai, e.car, track, cars, player.car, h);
        else inp = { steer: pad.steer, throttle: pad.throttle, brake: pad.brake, nitro: pad.nitro, assist: save.settings.assist };
      }
      e.input = inp;
      IF.physics.step(e.car, inp, track, h);
    }
    IF.physics.collide(cars);
    IF.race.update(race, h);
    for (const e of entries) {
      e.spin += (e.car.v * h) / carAssets(e.id).model.radius;
      effects(e, carMatrix(e.car), h, stamps);
    }
    renderer.stamp(stamps);
    soft.update(h); glow.update(h);

    const n = race.countdown > 0 ? Math.ceil(Math.min(3, race.countdown)) : 0;
    if (n !== lastCount) {
      lastCount = n;
      if (n) A.sfx.beep(); else { A.sfx.go(); goT = 0.9; }
    }
    goT = Math.max(0, goT - h);
    const goal = clamp(IF.race.progress(race, player.car) / (race.laps * track.length), 0, 1);
    dayT = lerp(dayT, goal, Math.min(1, h * 2));
    if (player.car.finish && mode === 'race') { finishT += h; if (finishT > 2.2) finishRace(); }
    shake = Math.max(0, shake - h * 1.2);
  }

  function visual(e, head) {
    const assets = carAssets(e.id), c = e.car, m = carMatrix(c), steer = c.steer || 0;
    const wheels = assets.model.wheels.map((w, i) => {
      const left = w[0] < 0;
      return m4.mul(m, m4.trs(w, (i < 2 ? -steer * 0.42 : 0) + (left ? Math.PI : 0), left ? -e.spin : e.spin));
    });
    return { gpu: assets, matrix: m, wheels, tint: e.tint, brake: c.braking ? 1 : 0, head, player: e.player, pos: [c.x, c.y, c.z], h: c.h };
  }

  function buildFrame(dt) {
    const track = world.track, theme = world.theme;
    const me = mode === 'race' || mode === 'results' || mode === 'pause' ? player : showcase;
    const c = me.car, night = theme === 2;
    const head = night ? 1 : smooth(0.45, 0.85, dayT) * (theme === 1 ? 0.5 : 1);
    const list = race ? entries : [showcase];
    const sorted = [me, ...list.filter(e => e !== me).sort((a, b) => Math.hypot(a.car.x - c.x, a.car.z - c.z) - Math.hypot(b.car.x - c.x, b.car.z - c.z))];

    let cam, speedK = 0;
    if (race) {
      speedK = clamp(Math.abs(c.v) / 80, 0, 1.2);
      const target = c.h + wrapAngle(c.m - c.h) * 0.45;
      camH = wrapAngle(camH + wrapAngle(target - camH) * Math.min(1, dt * 7));
      camY = lerp(camY, c.y + 2.25, Math.min(1, dt * 9));
      const dist = 6.7 - (c.nitroOn ? 0.5 : 0) + (c.air ? 1 : 0), sh = shake * 0.35 + (c.nitroOn ? 0.035 : 0);
      const eye = [c.x - Math.sin(camH) * dist + (rnd() - 0.5) * sh, camY + (rnd() - 0.5) * sh, c.z - Math.cos(camH) * dist];
      const under = track.at(c.s - dist);
      eye[1] = Math.max(eye[1], under.y + 1);
      const fov = 0.86 + speedK * 0.17 + (c.nitroOn ? 0.17 : 0);
      me.fov = lerp(me.fov || fov, fov, Math.min(1, dt * 5));
      cam = { eye, at: [c.x + Math.sin(camH) * 5, c.y + 0.85, c.z + Math.cos(camH) * 5], fov: me.fov };
    } else {
      const garage = mode === 'garage';
      const a = c.h + 2.5 + time * 0.14, r = garage ? 7.4 : 6.6;
      const eye = [c.x + Math.sin(a) * r, c.y + (garage ? 1.75 : 1.4), c.z + Math.cos(a) * r];
      const right = v3.norm(v3.cross(v3.sub([c.x, c.y, c.z], eye), [0, 1, 0]));
      const side = garage ? 1.75 : -2.0;
      cam = { eye, at: [c.x + right[0] * side, c.y + 0.65, c.z + right[2] * side], fov: garage ? 0.7 : 0.74 };
    }

    const cones = [], lights = [];
    const fwd = [Math.sin(c.h), 0, Math.cos(c.h)];
    sorted.forEach((e, i) => {
      if (head < 0.05 || i > 3) return;
      const car = e.car, m = carMatrix(car), assets = carAssets(e.id), f = [Math.sin(car.h), 0, Math.cos(car.h)];
      for (const hp of assets.model.head)
        cones.push({ matrix: m4.mul(m, m4.trs(hp, 0, 0.015)), color: [1, 0.92, 0.74], strength: head * (night ? 0.065 : 0.045) * (e.player ? 0.75 : 1), ground: car.y });
      if (i < 3)
        lights.push({ pos: point(m, [0, 0.75, assets.model.head[0][2] - 0.2]), dir: v3.norm([f[0], -0.13, f[2]]), cos: 0.8, range: 42, color: [13 * head, 11.5 * head, 9 * head] });
    });
    if (head > 0.05) lights.push({ pos: [c.x - fwd[0] * 2.6, c.y + 0.6, c.z - fwd[2] * 2.6], dir: [0, -1, 0], cos: -1, range: 5, color: [2.4 * head * (c.braking ? 2.5 : 1), 0.08, 0.05] });
    if (c.nitroOn) lights.push({ pos: [c.x - fwd[0] * 3, c.y + 0.5, c.z - fwd[2] * 3], dir: [0, -1, 0], cos: -1, range: 8, color: [0.4, 1.6, 6] });
    if (night)
      world.lamps.map(p => [Math.hypot(p[0] - c.x - fwd[0] * 22, p[2] - c.z - fwd[2] * 22), p]).sort((a, b) => a[0] - b[0]).slice(0, 10 - lights.length)
        .forEach(([, p]) => lights.push({ pos: p, dir: [0, -1, 0], cos: 0.2, range: 24, color: [9, 5.6, 3] }));

    const pickups = !race ? [] : track.pickups.filter(p => p.t === 0).map(p => {
      const r = track.at(p.s);
      return m4.trs([r.x + r.rx * p.d, r.y + 0.95 + Math.sin(time * 3 + p.s) * 0.12, r.z + r.rz * p.d], time * 2.4, 0, 0.25);
    });

    const active = mode === 'race' || mode === 'results';
    return {
      time, dayT, cam, focus: [c.x + fwd[0] * 20, c.y, c.z + fwd[2] * 20], probePos: [c.x, c.y + 1.15, c.z],
      cars: sorted.filter(e => e === me || Math.hypot(e.car.x - cam.eye[0], e.car.z - cam.eye[2]) > 4.2).map(e => visual(e, head)), cones, lights, pickups, soft, glow,
      blur: active ? 0.55 * clamp(speedK * 1.5 - 0.25, 0, 1) : 0, speed: active ? clamp(speedK - 0.45, 0, 1) : 0,
      nitro: active && c.nitroOn ? 1 : 0,
    };
  }

  function hud() {
    if (mode !== 'race') return;
    const c = player.car;
    $('pos').textContent = race.order.indexOf(c) + 1;
    $('lap').textContent = `LAP ${clamp(c.lap, 1, race.laps)}/${race.laps}`;
    $('timer').textContent = U.time(c.finish || race.t);
    $('kmh').textContent = Math.round(Math.abs(c.v) * 3.6);
    $('nfill').style.width = c.nitro * 100 + '%';
    $('nitro').classList.toggle('empty', c.nitro < 0.12 && !c.nitroOn);
    $('count').textContent = race.countdown > 0 && race.countdown <= 3 ? Math.ceil(race.countdown) : goT > 0 ? 'GO' : '';
    U.drawMap(entries.map(e => e.car).sort((a, b) => (a === c ? -1 : b === c ? 1 : 0)));
  }

  let last = 0, acc = 0, frames = 0, spent = 0;
  function tick(now) {
    G.requestAnimationFrame(tick);
    const raw = (now - last) / 1000;
    last = now;
    if (loading || !world) return;
    const dt = clamp(raw, 0, 0.066);
    if (mode !== 'pause') {
      time += dt;
      if (race) {
        acc += dt;
        let n = 0;
        while (acc >= 1 / 60 && n++ < 4) { step(1 / 60); acc -= 1 / 60; }
        if (acc > 1 / 60) acc = 0;
        A.drive(player.car.v, IF.physics.topSpeed(player.car.stats), player.input ? player.input.throttle : 0, player.car.drifting, player.car.nitroOn, mode === 'race');
      } else A.drive(0, 80, 0, false, false, false);
    }
    renderer.render(buildFrame(mode === 'pause' ? 0 : dt));
    hud();
    // trade resolution for frame rate
    spent += raw; frames++;
    if (frames >= 90) {
      const avg = spent / frames, next = avg > 0.022 ? Math.max(0.55, dyn - 0.1) : avg < 0.0175 ? Math.min(1, dyn + 0.05) : dyn;
      frames = 0; spent = 0;
      if (next !== dyn) { dyn = next; resize(); }
    }
  }

  function pause(on) {
    if (on && mode === 'race') { mode = 'pause'; U.screen('pause'); A.suspend(); }
    else if (!on && mode === 'pause') { mode = 'race'; U.screen('hud'); pad.reset(); A.unlock(); }
  }

  function boot() {
    U.install();
    IF.input.init({ gas: $('gas'), brake: $('brake'), nitro: $('nitro'), wheel: $('wheel'), wheelArt: $('wheelArt') });
    try { renderer = new IF.Renderer($('view')); } catch (e) { return fail(e); }
    renderer.setQuality(save.settings.quality);
    A.set(save.settings.sound, save.settings.music);
    for (const t of ['pointerdown', 'touchend']) G.addEventListener(t, () => { if (mode !== 'pause') A.unlock(); }, { passive: true });
    for (const b of document.querySelectorAll('[data-go]')) b.addEventListener('click', () => go(b.dataset.go));
    $('prevCar').onclick = () => { carIndex = (carIndex + IF.cars.list.length - 1) % IF.cars.list.length; drawGarage(); };
    $('nextCar').onclick = () => { carIndex = (carIndex + 1) % IF.cars.list.length; drawGarage(); };
    $('pauseBtn').onclick = () => pause(true);
    $('resumeBtn').onclick = () => pause(false);
    $('restartBtn').onclick = () => startRace(world.track.id);
    $('quitBtn').onclick = () => go('menu');
    $('nextBtn').onclick = () => go(champRace ? 'champ' : 'menu');
    $('againBtn').onclick = () => { champRace = false; startRace(world.track.id); };
    G.addEventListener('resize', resize);
    document.addEventListener('visibilitychange', () => { if (document.hidden) { pause(true); A.suspend(); persist(); } });
    document.addEventListener('contextmenu', e => e.preventDefault());
    $('view').addEventListener('webglcontextlost', e => { e.preventDefault(); G.location.reload(); });
    // a hosted preview reloads when a new version is published: hand the progress over
    const hot = G.claude && G.claude.hot;
    if (hot) {
      if (hot.snapshot) hot.snapshot(() => ({ save: JSON.stringify(save) }));
      const carry = data => { if (data && data.save) { save = IF.career.parse(data.save); persist(); coins(); } };
      if (hot.ready) hot.ready(carry); else carry(hot.data);
    }
    resize();
    loadTrack('atlas', () => {
      go('menu');
      if (!manual) G.requestAnimationFrame(t => { last = t; tick(t); });
    });
  }

  // used by scripts/shoot.js to drive the game without a display
  G.IFGame = {
    go, start: startRace,
    ready: () => !loading,
    autopilot: v => { autopilot = v; },
    run(seconds) { for (let i = 0; i < seconds * 60 && race; i++) { step(1 / 60); time += 1 / 60; if (i % 4 === 0 || i > seconds * 60 - 40) camStep(1 / 15); } },
    draw() { renderer.render(buildFrame(1 / 30)); hud(); },
    state: () => ({ mode, results, car: player && { v: player.car.v, lap: player.car.lap, s: player.car.s, d: player.car.d, finish: player.car.finish }, pos: race && race.order.indexOf(player.car) + 1 }),
    car: () => player && player.car,
    setCar(i) { carIndex = i; drawGarage(); },
  };
  function camStep(dt) {
    const c = player.car;
    camH = wrapAngle(camH + wrapAngle(c.h + wrapAngle(c.m - c.h) * 0.45 - camH) * Math.min(1, dt * 7));
    camY = lerp(camY, c.y + 2.25, Math.min(1, dt * 9));
  }

  boot();
})(globalThis);
