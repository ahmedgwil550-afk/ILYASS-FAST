(function (G) {
  const IF = G.IF || (G.IF = {});
  let ac, master, musicBus, sfxBus, noiseBuf, eng, wind, skid, boost, timer, beat = 0, next = 0;
  let soundOn = true, musicOn = true;

  function loopNoise(type, freq, q) {
    const src = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
    src.buffer = noiseBuf; src.loop = true; f.type = type; f.frequency.value = freq; f.Q.value = q; g.gain.value = 0;
    src.connect(f).connect(g).connect(sfxBus); src.start();
    return { f, g };
  }

  function unlock() {
    if (ac) { if (ac.state !== 'running') ac.resume(); return; }
    const AC = G.AudioContext || G.webkitAudioContext;
    if (!AC) return;
    ac = new AC();
    master = ac.createDynamicsCompressor(); master.connect(ac.destination);
    musicBus = ac.createGain(); musicBus.gain.value = musicOn ? 0.32 : 0; musicBus.connect(master);
    sfxBus = ac.createGain(); sfxBus.gain.value = soundOn ? 0.8 : 0; sfxBus.connect(master);
    noiseBuf = ac.createBuffer(1, ac.sampleRate * 2, ac.sampleRate);
    const d = noiseBuf.getChannelData(0);
    for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;

    const f = ac.createBiquadFilter(), g = ac.createGain();
    f.type = 'lowpass'; f.frequency.value = 700; f.Q.value = 3; g.gain.value = 0;
    const oscs = [['sawtooth', 1, 0.5], ['square', 0.5, 0.35], ['sawtooth', 1.505, 0.18]].map(([type, mul, vol]) => {
      const o = ac.createOscillator(), v = ac.createGain();
      o.type = type; o.frequency.value = 60 * mul; v.gain.value = vol; o.connect(v).connect(f); o.start();
      return { o, mul };
    });
    f.connect(g).connect(sfxBus);
    eng = { f, g, oscs };
    wind = loopNoise('bandpass', 600, 0.5);
    skid = loopNoise('bandpass', 1100, 6);
    boost = loopNoise('lowpass', 900, 8);
    next = ac.currentTime + 0.1;
    timer = setInterval(schedule, 40);
  }

  function tone(type, f0, f1, dur, vol, at, bus) {
    if (!ac) return;
    const t = at || ac.currentTime, o = ac.createOscillator(), g = ac.createGain();
    o.type = type; o.frequency.setValueAtTime(f0, t); o.frequency.exponentialRampToValueAtTime(f1, t + dur);
    g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(0.001, t + dur);
    o.connect(g).connect(bus || sfxBus); o.start(t); o.stop(t + dur + 0.02);
  }
  function burst(freq, dur, vol, at, bus, type = 'highpass') {
    if (!ac) return;
    const t = at || ac.currentTime, s = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
    s.buffer = noiseBuf; f.type = type; f.frequency.value = freq;
    g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(0.001, t + dur);
    s.connect(f).connect(g).connect(bus || sfxBus); s.start(t, Math.random()); s.stop(t + dur + 0.02);
  }

  // original loop: four-on-the-floor, bass and arpeggio in A minor
  const ROOTS = [55, 55, 43.65, 49];
  const ARP = [1, 1.5, 2, 2.4, 3, 2.4, 2, 1.5];
  function schedule() {
    if (!ac || !musicOn) { next = ac ? ac.currentTime + 0.1 : 0; return; }
    const step = 60 / 126 / 4;
    while (next < ac.currentTime + 0.2) {
      const root = ROOTS[Math.floor(beat / 32) % 4], s = beat % 16;
      if (s % 4 === 0) tone('sine', 140, 42, 0.2, 0.9, next, musicBus);
      if (s === 4 || s === 12) burst(1500, 0.14, 0.3, next, musicBus, 'bandpass');
      if (s % 2 === 1) burst(7000, 0.04, 0.16, next, musicBus);
      if (s % 4 === 2 || s % 8 === 7) tone('sawtooth', root * 2, root * 1.98, step * 1.7, 0.28, next, musicBus);
      if (Math.floor(beat / 64) % 2 === 1 || s % 2 === 0) tone('square', root * 4 * ARP[beat % 8], root * 4 * ARP[beat % 8], step * 0.9, 0.05, next, musicBus);
      next += step; beat++;
    }
  }

  function drive(v, vmax, throttle, drifting, nitro, racing) {
    if (!ac) return;
    const t = ac.currentTime, k = Math.min(1.3, Math.abs(v) / vmax);
    const gear = Math.min(5, Math.floor(k * 5.2)), rpm = 0.32 + 0.68 * Math.min(1, k * 5.2 - gear);
    const base = 42 + rpm * 118 + gear * 9 + (nitro ? 25 : 0);
    for (const e of eng.oscs) e.o.frequency.setTargetAtTime(base * e.mul, t, 0.05);
    eng.f.frequency.setTargetAtTime(350 + rpm * 900 + throttle * 600, t, 0.08);
    eng.g.gain.setTargetAtTime(racing ? 0.11 + throttle * 0.11 : 0, t, 0.08);
    wind.g.gain.setTargetAtTime(racing ? k * k * 0.16 : 0, t, 0.2);
    skid.g.gain.setTargetAtTime(racing && drifting ? 0.22 : 0, t, 0.05);
    boost.g.gain.setTargetAtTime(racing && nitro ? 0.45 : 0, t, 0.08);
    boost.f.frequency.setTargetAtTime(nitro ? 2400 : 500, t, 0.4);
  }

  const sfx = {
    beep: () => tone('square', 520, 520, 0.16, 0.18),
    go: () => tone('square', 1040, 1040, 0.45, 0.22),
    hit: () => { burst(500, 0.18, 0.7, 0, null, 'lowpass'); tone('sine', 110, 40, 0.2, 0.6); },
    pickup: () => { tone('sine', 660, 1320, 0.18, 0.3); tone('sine', 990, 1980, 0.22, 0.18); },
    nitro: () => burst(300, 0.6, 0.5, 0, null, 'highpass'),
    land: () => { tone('sine', 90, 35, 0.3, 0.8); burst(800, 0.2, 0.3, 0, null, 'lowpass'); },
    win: () => [523, 659, 784, 1047].forEach((f, i) => tone('triangle', f, f, 0.35, 0.3, ac && ac.currentTime + i * 0.13)),
    click: () => tone('triangle', 900, 600, 0.06, 0.2),
  };

  function set(sound, music) {
    soundOn = sound; musicOn = music;
    if (!ac) return;
    sfxBus.gain.value = sound ? 0.8 : 0;
    musicBus.gain.value = music ? 0.32 : 0;
  }
  const suspend = () => ac && ac.suspend();
  IF.audio = { unlock, drive, sfx, set, suspend };
})(globalThis);
