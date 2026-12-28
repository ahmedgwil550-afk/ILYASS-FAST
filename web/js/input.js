(function (G) {
  const IF = G.IF || (G.IF = {});
  const { clamp } = IF.math;
  const state = { steer: 0, throttle: 0, brake: 0, clutch: false, nitro: false, portrait: false };
  const keys = {};
  let wheelId = null, wheelVal = 0, wheelShown = 0;

  function hold(el, on) {
    const ids = new Set();
    const up = e => { if (ids.delete(e.pointerId) && !ids.size) { el.classList.remove('down'); on(false); } };
    el.addEventListener('pointerdown', e => { e.preventDefault(); ids.add(e.pointerId); el.setPointerCapture(e.pointerId); el.classList.add('down'); on(true); });
    el.addEventListener('pointerup', up);
    el.addEventListener('pointercancel', up);
    el.addEventListener('lostpointercapture', up);
  }

  function init(els) {
    let gas = false, brk = false, nos = false, clutch = false;
    hold(els.gas, v => (gas = v));
    hold(els.brake, v => (brk = v));
    hold(els.nitro, v => (nos = v));
    if (els.clutch) hold(els.clutch, v => (clutch = v));

    const steerAt = e => {
      const r = els.wheel.getBoundingClientRect();
      // Use visual viewport coordinates. The app is CSS-rotated in portrait,
      // so converting through the unrotated game surface swaps the steering axis.
      const dx = e.clientX - (r.left + r.width * 0.5);
      const raw = clamp(dx / Math.max(1, r.width * 0.34), -1, 1);
      const magnitude = Math.abs(raw);
      const deadZone = 0.025;
      wheelVal = magnitude <= deadZone ? 0 : Math.sign(raw) * Math.pow((magnitude - deadZone) / (1 - deadZone), 0.95);
    };
    els.wheel.addEventListener('pointerdown', e => { e.preventDefault(); wheelId = e.pointerId; els.wheel.setPointerCapture(e.pointerId); steerAt(e); });
    els.wheel.addEventListener('pointermove', e => { if (e.pointerId === wheelId) steerAt(e); });
    for (const t of ['pointerup', 'pointercancel', 'lostpointercapture'])
      els.wheel.addEventListener(t, e => { if (e.pointerId === wheelId) { wheelId = null; wheelVal = 0; } });

    G.addEventListener('keydown', e => { keys[e.key] = true; });
    G.addEventListener('keyup', e => { keys[e.key] = false; });

    state.poll = dt => {
      const kx = (keys.ArrowRight ? 1 : 0) - (keys.ArrowLeft ? 1 : 0);
      state.steer = kx || wheelVal;
      state.throttle = gas || keys.ArrowUp ? 1 : 0;
      state.brake = brk || keys.ArrowDown ? 1 : 0;
      state.nitro = nos || !!keys[' '];
      state.clutch = clutch || !!keys['Shift'];
      wheelShown += ((kx || wheelVal) - wheelShown) * Math.min(1, dt * 18);
      els.wheelArt.style.transform = `rotate(${wheelShown * 105}deg)`;
    };
    state.reset = () => { gas = brk = nos = clutch = false; wheelId = null; wheelVal = 0; wheelShown = 0; for (const k in keys) keys[k] = false; };
  }
  IF.input = { state, init };
})(globalThis);
