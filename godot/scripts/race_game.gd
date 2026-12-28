extends Node3D

const CircuitBuilder = preload("res://scripts/circuit_builder.gd")
const TrackEnvironment = preload("res://scripts/track_environment.gd")
const PlayerCar = preload("res://scripts/player_car.gd")
const TouchControls = preload("res://scripts/touch_controls.gd")

var track_data: Dictionary = {}
var player
var rivals: Array = []
var camera: Camera3D
var world_environment: WorldEnvironment
var sun: DirectionalLight3D
var controls: CanvasLayer
var elapsed := 0.0
var day_cycle_seconds := 260.0
var is_night := false
var race_started := false
var camera_cockpit := false
var last_track_check := 0.0
var race_progress := 0.0
var fps_sample_time := 0.0
var fps_samples := 0
var render_scale := 1.0

func _ready() -> void:
	_setup_input_map()
	_build_lighting()
	var builder := CircuitBuilder.new()
	track_data = builder.build(self)
	var environment := TrackEnvironment.new()
	environment.name = "World_Environment_Geometry"
	add_child(environment)
	environment.build(track_data.points)
	_spawn_cars()
	_build_camera()
	_build_trackside_lighting()
	controls = TouchControls.new()
	add_child(controls)
	race_started = true

func _setup_input_map() -> void:
	_bind_key("accelerate", KEY_W)
	_bind_key("accelerate", KEY_UP)
	_bind_key("brake", KEY_S)
	_bind_key("brake", KEY_DOWN)
	_bind_key("steer_left", KEY_A)
	_bind_key("steer_left", KEY_LEFT)
	_bind_key("steer_right", KEY_D)
	_bind_key("steer_right", KEY_RIGHT)
	_bind_key("nitro", KEY_SPACE)
	_bind_key("clutch", KEY_SHIFT)
	_bind_key("handbrake", KEY_CTRL)
	_bind_key("camera_toggle", KEY_C)

func _bind_key(action: String, keycode: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	InputMap.action_add_event(action, event)

func _build_lighting() -> void:
	world_environment = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.055, 0.17, 0.34)
	sky_material.sky_horizon_color = Color(0.88, 0.53, 0.28)
	sky_material.ground_bottom_color = Color(0.12, 0.12, 0.11)
	sky_material.ground_horizon_color = Color(0.43, 0.36, 0.29)
	sky_material.use_debanding = true
	sky.sky_material = sky_material
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.35
	world_environment.environment = env
	add_child(world_environment)
	sun = DirectionalLight3D.new()
	sun.name = "Sun_and_Night_Key_Light"
	sun.rotation_degrees = Vector3(-38, -28, 0)
	sun.light_energy = 1.4
	sun.light_color = Color(1.0, 0.82, 0.64)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 180.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(sun)

func _spawn_cars() -> void:
	var points: Array[Vector3] = track_data.points
	player = PlayerCar.new()
	player.name = "Player_Mercedes_AMG_GT3"
	player.configure(points, false)
	add_child(player)
	var start: Vector3 = points[0]
	var tangent := (points[1] - points[points.size() - 1]).normalized()
	player.global_position = start + Vector3(0, 0.56, 0)
	player.look_at(player.global_position + tangent, Vector3.UP)
	var offsets := [Vector2(-4.2, -18.0), Vector2(4.2, -36.0), Vector2(-4.2, -54.0)]
	for i in range(offsets.size()):
		var rival := PlayerCar.new()
		rival.name = "Rival_GT3_%d" % (i + 1)
		rival.configure(points, true)
		add_child(rival)
		var anchor_index := posmod(12 + i * 8, points.size())
		var anchor := points[anchor_index]
		rival.ai_progress = anchor_index
		rival.global_position = anchor + Vector3(offsets[i].x, 0.56, offsets[i].y)
		var rival_tangent := (points[(anchor_index + 1) % points.size()] - points[(anchor_index - 1 + points.size()) % points.size()]).normalized()
		rival.look_at(rival.global_position + rival_tangent, Vector3.UP)
		rivals.append(rival)

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "Chase_Camera"
	camera.current = true
	camera.fov = 72.0
	camera.near = 0.08
	camera.far = 1800.0
	add_child(camera)
	camera.global_position = player.global_position + Vector3(0, 4.3, 10.5)
	camera.look_at(player.global_position + Vector3(0, 0.75, 0), Vector3.UP)

func _build_trackside_lighting() -> void:
	for i in range(14):
		var point: Vector3 = track_data.points[posmod(i * 37, track_data.points.size())]
		var lamp := OmniLight3D.new()
		lamp.name = "Circuit_Floodlight_%02d" % i
		lamp.position = point + Vector3(0, 8.0, 0)
		lamp.omni_range = 35.0
		lamp.light_energy = 2.6
		lamp.light_color = Color(0.78, 0.87, 1.0)
		lamp.shadow_enabled = i % 4 == 0
		lamp.visible = false
		add_child(lamp)

func _process(delta: float) -> void:
	if not race_started or player == null:
		return
	elapsed += delta
	var phase := fposmod(elapsed / day_cycle_seconds, 1.0)
	var night_amount := clampf((sin(phase * TAU - PI * 0.5) + 0.15) / 1.15, 0.0, 1.0)
	is_night = night_amount > 0.63
	_update_day_night(phase, night_amount)
	_update_camera(delta)
	last_track_check += delta
	if last_track_check > 0.22:
		last_track_check = 0.0
		_update_progress()
	if Input.is_action_just_pressed("camera_toggle"):
		camera_cockpit = not camera_cockpit
		camera.name = "Cockpit_Camera" if camera_cockpit else "Chase_Camera"
	if controls != null:
		controls.update_race(player.get_speed_kmh(), player.is_drifting(), race_progress, float(track_data.length), is_night, camera_cockpit)
	_update_dynamic_resolution(delta)

func _update_day_night(phase: float, night_amount: float) -> void:
	var angle := phase * TAU
	sun.rotation = Vector3(-0.12 - sin(angle) * 0.95, -0.65 + cos(angle) * 0.7, 0.0)
	sun.light_energy = lerpf(1.45, 0.045, night_amount)
	sun.light_color = Color(1.0, 0.82, 0.65).lerp(Color(0.25, 0.36, 0.62), night_amount)
	world_environment.environment.ambient_light_energy = lerpf(0.72, 0.22, night_amount)
	world_environment.environment.background_energy_multiplier = lerpf(1.0, 0.42, night_amount)
	player.set_night_mode(is_night)
	for child in get_children():
		if child is OmniLight3D and child.name.begins_with("Circuit_Floodlight"):
			child.visible = is_night

func _update_camera(delta: float) -> void:
	var desired: Vector3
	if camera_cockpit:
		desired = player.global_position + player.global_transform.basis * Vector3(0, 0.93, -0.32)
		camera.fov = 86.0
		camera.look_at(desired + -player.global_transform.basis.z * 36.0, Vector3.UP)
	else:
		desired = player.global_position + player.global_transform.basis * Vector3(0, 4.2, 10.8)
		camera.fov = lerpf(camera.fov, 72.0 + player.get_speed_kmh() * 0.018, delta * 2.0)
		camera.look_at(player.global_position + Vector3(0, 0.72, 0), Vector3.UP)
	camera.global_position = camera.global_position.lerp(desired, 1.0 - exp(-delta * (11.0 if not camera_cockpit else 18.0)))

func _update_progress() -> void:
	var points: Array[Vector3] = track_data.points
	var nearest := 0
	var best := INF
	for i in range(points.size()):
		var distance := player.global_position.distance_squared_to(points[i])
		if distance < best:
			best = distance
			nearest = i
	race_progress = float(nearest) / float(points.size())

func _update_dynamic_resolution(delta: float) -> void:
	fps_sample_time += delta
	fps_samples += 1
	if fps_sample_time < 2.5:
		return
	var sampled_fps := float(fps_samples) / fps_sample_time
	fps_sample_time = 0.0
	fps_samples = 0
	var next_scale := render_scale
	if sampled_fps < 48.0:
		next_scale = maxf(0.72, render_scale - 0.06)
	elif sampled_fps > 59.0:
		next_scale = minf(1.0, render_scale + 0.025)
	if not is_equal_approx(next_scale, render_scale):
		render_scale = next_scale
		get_viewport().scaling_3d_scale = render_scale
