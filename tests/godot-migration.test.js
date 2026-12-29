const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.resolve(__dirname, '..');
const read = (name) => fs.readFileSync(path.join(root, name), 'utf8');

test('Godot project uses the supported 4.8 mobile renderer and Jolt', () => {
  const project = read('godot/project.godot');
  assert.ok(project.includes('config/features=PackedStringArray("4.8", "Mobile")'));
  assert.ok(project.includes('renderer/rendering_method="mobile"'));
  assert.ok(project.includes('textures/vram_compression/import_etc2_astc=true'), 'ETC2/ASTC import is enabled for iOS export');
  assert.ok(project.includes('3d/physics_engine="Jolt Physics"'));
  assert.ok(project.includes('run/main_scene="res://scenes/main.tscn"'));
});

test('Godot main scene loads the game manager and its dependent scripts', () => {
  const scene = read('godot/scenes/main.tscn');
  const game = read('godot/scripts/race_game.gd');
  assert.ok(scene.includes('res://scripts/race_game.gd'));
  for (const script of ['circuit_builder.gd', 'track_environment.gd', 'player_car.gd', 'touch_controls.gd', 'main_menu.gd']) {
    assert.ok(fs.existsSync(path.join(root, 'godot/scripts', script)), `${script} exists`);
    assert.ok(game.includes(script), `${script} is preloaded by the game manager`);
  }
});

test('the supplied Mercedes GLB is a real glTF binary in the expected runtime path', () => {
  const model = path.join(root, 'godot/assets/vehicles/mercedes_benz_amg_gt3_red_bull.glb');
  if (fs.existsSync(model)) {
    assert.equal(fs.readFileSync(model).subarray(0, 4).toString('ascii'), 'glTF');
    assert.ok(fs.statSync(model).size > 10 * 1024 * 1024, 'model is not an empty placeholder');
  } else {
    const assetNotes = read('godot/assets/vehicles/README.md');
    assert.ok(assetNotes.includes('included in the downloadable Godot project ZIP'));
    assert.ok(assetNotes.includes('godot/assets/vehicles/mercedes_benz_amg_gt3_red_bull.glb'));
  }
});

test('four selectable circuits and their matching environment themes are defined', () => {
  const circuit = read('godot/scripts/circuit_builder.gd');
  const menu = read('godot/scripts/main_menu.gd');
  const environment = read('godot/scripts/track_environment.gd');
  for (const id of ['coast', 'atlas', 'neon', 'desert']) {
    assert.ok(circuit.includes(`"${id}"`), `${id} track exists`);
    assert.ok(menu.includes(`"${id}"`), `${id} is selectable`);
    assert.ok(environment.includes(`"${id}"`), `${id} environment exists`);
  }
});

test('custom vehicle simulation includes four ray suspensions, clutch, gears, drift and boost', () => {
  const car = read('godot/scripts/player_car.gd');
  assert.ok(car.includes('extends RigidBody3D'));
  assert.ok(car.includes('RayCast3D'));
  assert.ok(car.includes('clutch_input'));
  assert.ok(car.includes('PowertrainModel'));
  assert.ok(car.includes('powertrain.shift_gear(direction)'));
  assert.ok(read('godot/scripts/vehicle_powertrain.gd').includes('gear_ratios'));
  assert.ok(car.includes('drift_active'));
  assert.ok(car.includes('nitro_active'));
  assert.ok(car.includes('Water_Spray'));
});

test('race gameplay includes lap timing, AI rivals, lights and adaptive 3D scale', () => {
  const game = read('godot/scripts/race_game.gd');
  assert.ok(game.includes('TOTAL_LAPS'));
  assert.ok(game.includes('race_time'));
  assert.ok(game.includes('rivals'));
  assert.ok(game.includes('_update_day_night'));
  assert.ok(game.includes('_update_dynamic_resolution'));
});

test('mobile HUD uses compact transparent clutch, gear and bottle-nitro controls', () => {
  const ui = read('godot/scripts/touch_controls.gd');
  const player = read('godot/scripts/player_car.gd');
  const race = read('godot/scripts/race_game.gd');
  for (const token of ['Virtual_Steering_Wheel', 'CLUTCH', 'NITRO', 'BottleIcon', 'HANDBRAKE', 'gear_up_requested', 'gear_down_requested', 'RACE COMPLETE', 'camera_toggle_requested', 'pause_requested']) {
    assert.ok(ui.includes(token), `${token} exists`);
  }
  assert.ok(ui.includes('Color(0.08, 0.16, 0.23, 0.34)'), 'nitro button is translucent');
  assert.ok(ui.includes('Vector2(54, 44)'), 'clutch button is smaller and compact');
  assert.ok(player.includes('func shift_gear(direction: int)'));
  assert.ok(race.includes('controls.gear_up_requested.connect(_shift_gear_up)'));
  assert.ok(race.includes('controls.gear_down_requested.connect(_shift_gear_down)'));
});

test('vehicle download scripts use the exact Mercedes release asset name', () => {
  const shell = read('scripts/fetch_vehicle_assets.sh');
  const powershell = read('scripts/fetch_vehicle_assets.ps1');
  const publishedAsset = 'mercedes-amg-gt3-red-bull-racing.zip';
  const outdatedAsset = 'mercedes-amg-gt3-red-bull.zip';
  assert.ok(shell.includes(publishedAsset), 'shell downloader uses the published Mercedes asset name');
  assert.ok(powershell.includes(publishedAsset), 'PowerShell downloader uses the published Mercedes asset name');
  assert.ok(!shell.includes(outdatedAsset), 'shell downloader does not use the outdated filename');
  assert.ok(!powershell.includes(outdatedAsset), 'PowerShell downloader does not use the outdated filename');
});

test('Godot source contains no known parser regressions and CI fails on script errors', () => {
  const car = read('godot/scripts/player_car.gd');
  const circuit = read('godot/scripts/circuit_builder.gd');
  const environment = read('godot/scripts/track_environment.gd');
  const race = read('godot/scripts/race_game.gd');
  const workflow = read('.github/workflows/godot-validation.yml');

  assert.ok(car.includes('var offset: Vector3 = contact - global_position'));
  assert.ok(!car.includes('tye_mesh') && !car.includes('tye.'));
  assert.ok(circuit.includes('var low: Vector3 =') && circuit.includes('var high: Vector3 ='));
  assert.ok(circuit.includes('var offset: Vector3 ='));
  assert.ok(race.includes('var right: Vector3 = tangent.cross(Vector3.UP).normalized()'));
  assert.ok(!environment.includes('ConeMesh.new()'));
  assert.ok(environment.includes('CylinderMesh.new()'));
  assert.ok(workflow.includes('grep -q "SCRIPT ERROR:"'));
});

test('vehicle textures use original-quality import settings and receive a source audit', () => {
  const project = read('godot/project.godot');
  const audit = read('scripts/audit_vehicle_textures.py');
  const validator = read('godot/scripts/validate_vehicle_imports.gd');
  const workflow = read('.github/workflows/godot-validation.yml');

  assert.ok(project.includes('"compress/mode": 0'));
  assert.ok(project.includes('"detect_3d/compress_to": 0'));
  assert.ok(project.includes('"mipmaps/generate": true'));
  assert.ok(project.includes('"fbx/embedded_image_handling": 1'));
  assert.ok(project.includes('"gltf/embedded_image_handling": 1'));
  assert.ok(audit.includes('extract_glb_images'));
  assert.ok(audit.includes('vehicle-texture-contact-sheet.png'));
  assert.ok(validator.includes('PBR_MATERIAL|vehicle='));
  assert.ok(validator.includes('normal_texture'));
  assert.ok(workflow.includes('Upload vehicle texture audit'));
});

test('Godot PBR vehicle materials are applied and the iOS IPA exports the Godot project', () => {
  const projectSettings = read('godot/project.godot');
  const materials = read('godot/scripts/vehicle_materials.gd');
  const player = read('godot/scripts/player_car.gd');
  const race = read('godot/scripts/race_game.gd');
  const validator = read('godot/scripts/validate_vehicle_imports.gd');
  const preset = read('godot/export_presets.cfg');
  const build = read('scripts/build_ipa.sh');
  const workflow = read('.github/workflows/build-ipa.yml');

  assert.ok(materials.includes('clearcoat_enabled = true'));
  assert.ok(materials.includes('TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC'));
  assert.ok(materials.includes('material.metallic = 0.18'));
  assert.ok(projectSettings.includes('textures/default_filters/texture_filter=3'));
  assert.ok(projectSettings.includes('textures/default_filters/anisotropic_filtering_level=3'));
  assert.ok(materials.includes('TRANSPARENCY_ALPHA_DEPTH_PRE_PASS'));
  assert.ok(materials.includes('Used Metal_basecolor.jpeg'));
  assert.ok(materials.includes('Used Metal_normal.jpeg'));
  assert.ok(materials.includes('Rubber_Tile_CircularDesign_basecolor.png'));
  assert.ok(materials.includes('Rubber_Tile_CircularDesign_normal.png'));
  assert.ok(materials.includes('Tyre Bump Normal.jpeg'));
  assert.ok(player.includes('VehicleMaterials.apply_to(visual, car_model_path)'));
  assert.ok(race.includes('VehicleMaterials.apply_to(showroom_car, model_path)'));
  assert.ok(validator.includes('has_ford_used_metal_maps'));
  assert.ok(validator.includes('has_ford_rubber_maps'));
  assert.ok(validator.includes('has_bugatti_tyre_normal'));
  assert.ok(preset.includes('platform="iOS"'));
  assert.ok(preset.includes('application/bundle_identifier="com.ilyassfast.racing"'));
  assert.ok(build.includes('scripts/fetch_vehicle_assets.sh'));
  assert.ok(build.includes('--export-release "iOS"'));
  assert.ok(!build.includes('swiftc'));
  assert.ok(workflow.includes('Godot_v4.8-stable_export_templates.tpz'));
});

test('IPA builder has valid shell structure, checks ETC2 ASTC, and outputs both packages', () => {
  const project = read('godot/project.godot');
  const build = read('scripts/build_ipa.sh');
  const workflow = read('.github/workflows/build-ipa.yml');

  assert.ok(project.includes('textures/vram_compression/import_etc2_astc=true'));
  assert.ok(build.includes("grep -Fqx 'textures/vram_compression/import_etc2_astc=true'"));
  assert.ok(build.includes('xcodebuild -list -project'));
  assert.ok(!build.includes("awk '/Schemes:/"));
  assert.ok(build.includes('ILYASS-FAST.ipa'));
  assert.ok(build.includes('ILYASS-FAST-Godot-iOS.zip'));
  assert.ok(workflow.includes('run: bash -n scripts/build_ipa.sh'));
});


test('iOS export produces an unsigned Xcode project before packaging the IPA', () => {
  const preset = read('godot/export_presets.cfg');
  const build = read('scripts/build_ipa.sh');

  assert.ok(preset.includes('application/export_project_only=true'), 'Godot exports project files without starting a signed archive');
  assert.ok(build.includes('application/export_project_only=true'), 'builder rejects the signing-conflict export mode');
  assert.ok(build.includes('CODE_SIGNING_ALLOWED=NO'));
  assert.ok(build.includes('CODE_SIGNING_REQUIRED=NO'));
  assert.ok(build.includes('CODE_SIGN_IDENTITY=""'));
  assert.ok(build.includes('IOS_PROJECT_OUTPUT="$ROOT/dist/ios-export/$IOS_PROJECT_NAME"'), 'Godot project-only export targets a directory');
  assert.ok(build.includes("find \"$ROOT/dist/ios-export\" -maxdepth 4 -type d -name '*.xcodeproj'"), 'Xcode project is discovered as a directory');
  assert.ok(!build.includes('unzip -tq dist/ILYASS-FAST-ios.zip'), 'the Xcode project directory is not mistaken for a ZIP archive');
  assert.ok(build.includes('trap on_error ERR'), 'failed build commands expose the exact failing line');
});


test('race begins from a physics-ready starting grid and the garage previews selectable vehicles', () => {
  const race = read('godot/scripts/race_game.gd');
  const menu = read('godot/scripts/main_menu.gd');
  const controls = read('godot/scripts/touch_controls.gd');

  assert.ok(race.includes('Garage_Floor'));
  assert.ok(race.includes('Garage_Back_Wall'));
  assert.ok(race.includes('Garage_Showroom_Camera'));
  assert.ok(menu.includes('RACING GARAGE'));
  assert.ok(menu.includes('Vehicle_'));
  assert.ok(menu.includes('vehicle_selected.emit(vehicle_id)'));
  assert.ok(race.includes('Starting_Grid_Support'));
  assert.ok(race.includes('await get_tree().physics_frame'));
  assert.ok(race.includes('player.freeze = true'));
  assert.ok(race.includes('player.freeze = false'));
  assert.ok(race.includes('controls.set_start_countdown(count_down)'));
  assert.ok(controls.includes('func set_start_countdown(value: String)'));
});

test('mobile race controls remain translucent and compact', () => {
  const controls = read('godot/scripts/touch_controls.gd');
  assert.ok(controls.includes('Color(tint.r, tint.g, tint.b, 0.25)'));
  assert.ok(controls.includes('Vector2(58, 88)'));
  assert.ok(controls.includes('Vector2(54, 72)'));
  assert.ok(controls.includes('Vector2(54, 44)'));
  assert.ok(controls.includes('Vector2(46, 40)'));
});


test('vehicle physics reads physical surface grip and responds to coastal water', () => {
  const car = read('godot/scripts/player_car.gd');
  const circuit = read('godot/scripts/circuit_builder.gd');
  const environment = read('godot/scripts/track_environment.gd');
  assert.ok(car.includes('SurfaceDatabase.resolve(ray.get_collider(), weather_wetness)'));
  assert.ok(car.includes('Water_Immersion_Sensor'));
  assert.ok(car.includes('water_sensor.get_overlapping_areas()'));
  assert.ok(car.includes('apply_central_force(-linear_velocity * water_drag)'));
  assert.ok(car.includes('water_origin'));
  assert.ok(car.includes('wheel_buoyancy'));
  assert.ok(circuit.includes('Road_Collision'));
  assert.ok(circuit.includes('SurfaceDatabase.apply_surface_metadata(road_body, "asphalt")'));
  assert.ok(environment.includes('Terrain_Height_Collision'));
  assert.ok(environment.includes('SurfaceDatabase.apply_surface_metadata(terrain_body, terrain_surface)'));
  assert.ok(environment.includes('Coastal_Water_Physics_Area'));
});

test('world environment objects have physical collision and a visible sun/moon cycle', () => {
  const environment = read('godot/scripts/track_environment.gd');
  const race = read('godot/scripts/race_game.gd');
  assert.ok(environment.includes('Neon_Building_Collisions'));
  assert.ok(environment.includes('Mountain_Collision_%02d'));
  assert.ok(environment.includes('Palm_Trunk_Collisions'));
  assert.ok(environment.includes('Pine_Trunk_Collisions'));
  assert.ok(environment.includes('Desert_Rock_Collisions'));
  assert.ok(race.includes('Visible_Sun_Disc'));
  assert.ok(race.includes('Visible_Moon_Disc'));
  assert.ok(race.includes('sun_disc.global_position'));
  assert.ok(race.includes('moon_disc.global_position'));
});


test('vehicle simulation has per-wheel tire, thermal, brake and aero systems with vehicle-specific profiles', () => {
  const car = read('godot/scripts/player_car.gd');
  const tire = read('godot/scripts/vehicle_tire_model.gd');
  const powertrain = read('godot/scripts/vehicle_powertrain.gd');
  const aero = read('godot/scripts/vehicle_aerodynamics.gd');
  const profiles = read('godot/scripts/vehicle_physics_profiles.gd');
  assert.ok(tire.includes('_magic_formula'));
  assert.ok(tire.includes('Combined-slip friction ellipse'));
  assert.ok(car.includes('wheel_angular_speeds'));
  assert.ok(car.includes('tyre_temperatures'));
  assert.ok(car.includes('tyre_wear'));
  assert.ok(car.includes('brake_temperatures'));
  assert.ok(car.includes('_apply_anti_roll_bar'));
  assert.ok(car.includes('abs_active'));
  assert.ok(car.includes('traction_control_active'));
  assert.ok(powertrain.includes('TORQUE_NM') || powertrain.includes('torque_nm'));
  assert.ok(powertrain.includes('front_axle_torque'));
  assert.ok(powertrain.includes('rear_axle_torque'));
  assert.ok(aero.includes('DRAG_COEFFICIENT') || aero.includes('drag_coefficient'));
  for (const id of ['mercedes', 'bugatti', 'ford']) assert.ok(profiles.includes('"'+id+'"'));
});

test('weather changes surface grip, wind-relative aero and visible rain conditions', () => {
  const weather = read('godot/scripts/weather_system.gd');
  const race = read('godot/scripts/race_game.gd');
  const car = read('godot/scripts/player_car.gd');
  const surface = read('godot/scripts/vehicle_surface_database.gd');
  assert.ok(weather.includes('wetness = move_toward'));
  assert.ok(weather.includes('Weather_Rain_Particles'));
  assert.ok(weather.includes('get_wind_velocity'));
  assert.ok(race.includes('player.set_weather_conditions(weather.wetness, wind)'));
  assert.ok(car.includes('linear_velocity - wind_velocity'));
  assert.ok(surface.includes('wet_sensitivity'));
});


test('Godot CI runs headless vehicle dynamics tests after project import', () => {
  const workflow = read('.github/workflows/godot-validation.yml');
  const physicsTests = read('godot/scripts/validate_vehicle_dynamics.gd');
  assert.ok(workflow.includes('Run Godot vehicle dynamics physics tests'));
  assert.ok(workflow.includes('res://scripts/validate_vehicle_dynamics.gd'));
  assert.ok(physicsTests.includes('VEHICLE_DYNAMICS_TESTS: PASS'));
  for (const check of ['_test_tire_forces', '_test_combined_grip_and_wetness', '_test_powertrain_and_differentials', '_test_surface_profiles', '_test_vehicle_profiles']) {
    assert.ok(physicsTests.includes(check), check + ' must run');
  }
});


test('Godot CI simulates a car on the actual track scene before accepting physics', () => {
  const workflow = read('.github/workflows/godot-validation.yml');
  const runtime = read('godot/scripts/validate_vehicle_runtime.gd');
  assert.ok(workflow.includes('Run full vehicle-on-track physics runtime test'));
  assert.ok(workflow.includes('res://scripts/validate_vehicle_runtime.gd'));
  for (const marker of ['for vehicle_id in ["mercedes", "bugatti", "ford"]', 'await game._on_start_requested("coast", vehicle_id)', 'Runtime_Physics_Test_Runway', 'player.set_physics_inputs(0.0, 1.0, 0.0)', 'player.set_physics_inputs(0.0, 0.0, 1.0)', 'player.shift_gear(1)', 'grounded_wheels < 3', 'height_above_track', 'total_load < player.mass']) {
    assert.ok(runtime.includes(marker), marker);
  }
});


test('physical wheel rotation is integrated over time instead of resetting each frame', () => {
  const car = read('godot/scripts/player_car.gd');
  assert.ok(car.includes('var wheel_rotation_angles: Array[float]'));
  assert.ok(car.includes('wheel_rotation_angles[i] + wheel_angular_speeds[i] * delta'));
  assert.ok(car.includes('pivot.rotation.z = visual_angle'));
  assert.ok(!car.includes('pivot.rotation.z = wheel_angular_speeds[i] * delta'));
});

test('physics runtime test exercises actual throttle, braking and manual shifting', () => {
  const runtime = read('godot/scripts/validate_vehicle_runtime.gd');
  assert.ok(runtime.includes('player.set_physics_inputs(0.0, 1.0, 0.0)'));
  assert.ok(runtime.includes('player.set_physics_inputs(0.0, 0.0, 1.0)'));
  assert.ok(runtime.includes('player.shift_gear(1)'));
  assert.ok(runtime.includes('driven_speed < 4.5'));
  assert.ok(!runtime.includes('Input.action_release("accelerate")'));
  assert.ok(!runtime.includes('Input.action_release("brake")'));
  assert.ok(runtime.includes('braked_forward_speed >= driven_forward_speed * 0.82'));
  assert.ok(runtime.includes('runway_box.size = Vector3(56.0, 0.5, 300.0)'));
  assert.ok(runtime.includes('braked_speed >= driven_speed * 0.82'));
});


test('dynamic rain changes both vehicle grip and visible asphalt wetness', () => {
  const race = read('godot/scripts/race_game.gd');
  const surface = read('godot/scripts/vehicle_surface_database.gd');
  const weather = read('godot/scripts/weather_system.gd');
  assert.ok(race.includes('func _update_road_weather(wetness: float)'));
  assert.ok(race.includes('road_material.roughness = lerpf(road_base_roughness, 0.22, moisture)'));
  assert.ok(race.includes('player.set_weather_conditions(weather.wetness, wind)'));
  assert.ok(surface.includes('profile["wetness"]'));
  assert.ok(weather.includes('wetness = move_toward'));
});


test('runtime integration covers rain transfer, wet asphalt rendering and water immersion', () => {
  const runtime = read('godot/scripts/validate_vehicle_runtime.gd');
  assert.ok(runtime.includes('WeatherSystem.WeatherState.RAIN'));
  assert.ok(runtime.includes('game.weather.wetness < 0.01'));
  assert.ok(runtime.includes('road_material.roughness >= 0.9'));
  assert.ok(runtime.includes('Runtime_Water_Immersion_Test'));
  assert.ok(runtime.includes('player.water_submerged_fraction < 0.15'));
});


test('missing FBX PBR maps receive cached detail fallbacks without replacing source maps', () => {
  const materials = read('godot/scripts/vehicle_materials.gd');
  const validator = read('godot/scripts/validate_vehicle_imports.gd');
  assert.ok(materials.includes('static var _procedural_detail_cache'));
  assert.ok(materials.includes('static func _make_procedural_detail_maps(kind: String)'));
  assert.ok(materials.includes('if material.albedo_texture == null and kind != "metal"'));
  assert.ok(materials.includes('if material.normal_texture == null'));
  assert.ok(materials.includes('if material.roughness_texture == null'));
  assert.ok(materials.includes('"Generated PBR " + kind + " normal"'));
  assert.ok(materials.includes('"iron" in label'));
  assert.ok(materials.includes('"internal" in label'));
  assert.ok(validator.includes('procedural_pbr_map_count == 0'));
  assert.ok(validator.includes('Vehicle PBR fallback maps applied'));
});


test('Mercedes GLB and Bugatti/Ford FBX wheels follow simulated wheel angular speed', () => {
  const car = read('godot/scripts/player_car.gd');
  assert.ok(car.includes('func _setup_fbx_visual_wheel_pivots(visual: Node3D)'));
  assert.ok(car.includes('"mycar-wheel"') === false, 'FBX wheel recognition is semantic, not tied to one full mesh ID');
  assert.ok(car.includes('"wheel" in label or "tyre" in label or "tire" in label or "rim speedline" in label'));
  assert.ok(car.includes('visual_wheels_spin_on_x'));
  assert.ok(car.includes('pivot.rotation.x = visual_angle'));
  assert.ok(car.includes('pivot.rotation.z = visual_angle'));
  assert.ok(car.includes('wheel_pivots.size() != 4'));
  assert.ok(!car.includes('absf(center_local.z) < 0.45'), 'FBX wheel recognition must allow rims whose pivot lies near longitudinal centre');
  assert.ok(car.includes('var centreline_index := -1'));
});
