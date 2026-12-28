const test = require('node:test');
const assert = require('node:assert/strict');
require('../web/js/math.js');
require('../web/js/mobile-camera.js');

const camera = globalThis.IF.mobileCamera;

test('cockpit view places the camera inside the car and removes only the player car model', () => {
  const frame = {
    cam: { eye: [0, 0, 0], at: [0, 0, 1], fov: 0.9 },
    focus: [0, 0, 0],
    cars: [{ player: true, id: 'player' }, { player: false, id: 'rival' }],
  };
  const car = { x: 4, y: 2, z: 8, h: 0, pitch: 0 };
  const result = camera.cockpitFrame(frame, car, 0);
  assert.ok(Math.abs(result.cam.eye[0] - 4) < 1e-9);
  assert.ok(Math.abs(result.cam.eye[1] - 3.12) < 1e-9);
  assert.ok(Math.abs(result.cam.eye[2] - 8.28) < 1e-9);
  assert.ok(result.cam.at[2] > result.cam.eye[2] + 20);
  assert.equal(result.cars.length, 1);
  assert.equal(result.cars[0].id, 'rival');
  assert.equal(frame.cars.length, 2, 'original frame remains unchanged');
});

test('cockpit camera follows the selected heading and keeps a mobile-friendly field of view', () => {
  const frame = { cam: { eye: [0, 0, 0], at: [0, 0, 1], fov: 0.8 }, cars: [] };
  const car = { x: 0, y: 0, z: 0, h: Math.PI / 2, pitch: 0 };
  const result = camera.cockpitFrame(frame, car, Math.PI / 2);
  assert.ok(result.cam.eye[0] > 0.2);
  assert.ok(result.cam.at[0] > 20);
  assert.ok(result.cam.fov >= 0.94);
});

test('camera mode is limited to the two supported views', () => {
  camera.setView('invalid');
  assert.equal(camera.getView(), 'chase');
  camera.setView('cockpit');
  assert.equal(camera.getView(), 'cockpit');
  camera.setView('chase');
  assert.equal(camera.getView(), 'chase');
});
