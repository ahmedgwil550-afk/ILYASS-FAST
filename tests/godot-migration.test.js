const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.resolve(__dirname, '..');
const read = (name) => fs.readFileSync(path.join(root, name), 'utf8');

test('Godot project uses mobile renderer and Jolt', () => {
  const project = read('godot/project.godot');
  assert.ok(project.includes('config/features=PackedStringArray("4.8", "Mobile")'));
  assert.ok(project.includes('renderer/rendering_method="mobile"'));
  assert.ok(project.includes('3d/physics_engine="Jolt Physics"'));
  assert.ok(project.includes('run/main_scene="res://scenes/main.tscn"'));
});

test('native scene references the race controller and required scripts', () => {
  const scene = read('godot/scenes/main.tscn');
  const game = read('godot/scripts/race_game.gd');
  assert.ok(scene.includes('res://scripts/race_game.gd'));
  for (const script of ['circuit_builder.gd', 'track_environment.gd', 'player_car.gd', 'touch_controls.gd']) {
    assert.ok(fs.existsSync(path.join(root, 'godot/scripts', script)), script + ' exists');
    assert.ok(game.includes(script), script + ' is loaded');
  }
});

test('Mercedes asset path and fallback are present', () => {
  const car = read('godot/scripts/player_car.gd');
  assert.ok(car.includes('res://assets/vehicles/mercedes_benz_amg_gt3_red_bull.glb'));
  assert.ok(car.includes('_create_fallback_visual()'));
});

test('native slice includes drift, spray, palms and adaptive resolution', () => {
  const car = read('godot/scripts/player_car.gd');
  const env = read('godot/scripts/track_environment.gd');
  const game = read('godot/scripts/race_game.gd');
  assert.ok(car.includes('drift_active'));
  assert.ok(car.includes('Water_Spray'));
  assert.ok(env.includes('Coastal_Water'));
  assert.ok(env.includes('_make_palm_fronds'));
  assert.ok(game.includes('_update_dynamic_resolution'));
});
