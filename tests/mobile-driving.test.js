const test = require('node:test');
const assert = require('node:assert/strict');
require('../web/js/math.js');
require('../web/js/input.js');
require('../web/js/tracks.js');

function element(rect = { left: 100, top: 100, width: 100, height: 100 }) {
  const listeners = {};
  return {
    style: {}, classList: { add() {}, remove() {} }, dataset: {},
    offsetWidth: rect.width,
    getBoundingClientRect: () => rect,
    addEventListener: (name, fn) => { (listeners[name] ||= []).push(fn); },
    setPointerCapture() {},
    fire(name, event) { for (const fn of listeners[name] || []) fn(event); },
  };
}

test('touch steering reads the visual horizontal axis even when the game surface is portrait-rotated', () => {
  const oldAdd = globalThis.addEventListener;
  globalThis.addEventListener = () => {};
  const wheel = element(), gas = element(), brake = element(), clutch = element(), nitro = element(), wheelArt = element();
  const input = globalThis.IF.input;
  input.state.portrait = true;
  input.init({ wheel, gas, brake, clutch, nitro, wheelArt });
  wheel.fire('pointerdown', { preventDefault() {}, pointerId: 1, clientX: 184, clientY: 150 });
  input.state.poll(1 / 60);
  assert.ok(input.state.steer > 0.9, 'moving right should steer right');
  wheel.fire('pointermove', { pointerId: 1, clientX: 116, clientY: 150 });
  input.state.poll(1 / 60);
  assert.ok(input.state.steer < -0.9, 'moving left should steer left');
  wheel.fire('pointerup', { pointerId: 1 });
  input.state.poll(1 / 60);
  assert.equal(input.state.steer, 0);
  input.state.reset();
  globalThis.addEventListener = oldAdd;
});

test('clutch is exposed as a held input and reset safely', () => {
  const oldAdd = globalThis.addEventListener;
  globalThis.addEventListener = () => {};
  const wheel = element(), gas = element(), brake = element(), clutch = element(), nitro = element(), wheelArt = element();
  globalThis.IF.input.init({ wheel, gas, brake, clutch, nitro, wheelArt });
  clutch.fire('pointerdown', { preventDefault() {}, pointerId: 4 });
  globalThis.IF.input.state.poll(1 / 60);
  assert.equal(globalThis.IF.input.state.clutch, true);
  globalThis.IF.input.state.reset();
  globalThis.IF.input.state.poll(1 / 60);
  assert.equal(globalThis.IF.input.state.clutch, false);
  globalThis.addEventListener = oldAdd;
});

test('track routes are extended without changing their closed-loop structure', () => {
  for (const route of globalThis.IF.tracks.list) {
    const track = globalThis.IF.tracks.build(route.id);
    assert.ok(track.length > 1500, route.id + ' should remain a long continuous course');
    assert.equal(track.samples.length > 500, true);
    assert.ok(track.at(track.length + 1), route.id + ' should wrap around the circuit');
  }
});
