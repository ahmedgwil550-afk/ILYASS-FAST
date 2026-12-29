extends Node3D

const CircuitBuilder = preload("res://scripts/circuit_builder.gd")
const TrackEnvironment = preload("res://scripts/track_environment.gd")
const PlayerCar = preload("res://scripts/player_car.gd")
const TouchControls = preload("res://scripts/touch_controls.gd")
const MainMenu = preload("res://scripts/main_menu.gd")
const VehicleMaterials = preload("res://scripts/vehicle_materials.gd")
const WeatherSystem = preload("res://scripts/weather_system.gd")
const TOTAL_LAPS := 2
const START_GRID_ROAD_LIFT := 0.14

var track_data: Dictionary = {}
var player: PlayerCar
var rivals: Array[PlayerCar] = []
var camera: Camera3D
var world_environment: WorldEnvironment
var sun: DirectionalLight3D
var sun_disc: MeshInstance3D
var moon_disc: MeshInstance3D
var reflection_probe: ReflectionProbe
var sky_material_ref: ProceduralSkyMaterial
var controls: TouchControls
var menu: MainMenu
var showroom_car: Node3D
var showroom_camera: Camera3D
var elapsed := 0.0
var day_cycle_seconds := 260.0
var is_night := false
var race_started := false
var race_finished := false
var camera_cockpit := false
var paused_by_user := false
var race_time := 0.0
var current_lap := 1
var last_track_index := 0
var progress_index := 0
var race_progress := 0.0
var fps_sample_time := 0.0
var fps_samples := 0
var render_scale := 1.0
var selected_track := "coast"
var selected_vehicle_id := "mercedes"
var track_lamps: Array[OmniLight3D] = []
var finish_gate: Node3D
var road_dry_albedo := Color(0.11, 0.12, 0.13)
var road_base_roughness := 0.9
var road_base_metallic := 0.03
var weather: RacingWeatherSystem

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input_map()
	_build_lighting()
	_build_reflection_probe()
	weather = WeatherSystem.new()
	weather.name = "Dynamic_Weather_System"
	weather.configure(6421, WeatherSystem.WeatherState.CLEAR)
	add_child(weather)
	menu = MainMenu.new()
	add_child(menu)
	menu.start_requested.connect(_on_start_requested)
	menu.vehicle_selected.connect(_on_vehicle_selected)
	_build_showroom()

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
	_bind_key("pause_game", KEY_ESCAPE)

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
	sky_material_ref = ProceduralSkyMaterial.new()
	var sky_material := sky_material_ref
	sky_material.sky_top_color = Color(0.055, 0.17, 0.34)
	sky_material.sky_horizon_color = Color(0.88, 0.53, 0.28)
	sky_material.ground_bottom_color = Color(0.12, 0.12, 0.11)
	sky_material.ground_horizon_color = Color(0.43, 0.36, 0.29)
	sky_material.use_debanding = true
	sky.sky_material = sky_material
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.72
	env.fog_enabled = true
	env.fog_light_color = Color(0.53, 0.62, 0.69)
	env.fog_density = 0.00042
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.38
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.06
	world_environment.environment = env
	add_child(world_environment)
	sun = DirectionalLight3D.new()
	sun.name = "Sun_and_Night_Key_Light"
	sun.rotation_degrees = Vector3(-38, -28, 0)
	sun.light_energy = 1.4
	sun.light_color = Color(1.0, 0.82, 0.64)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(sun)
	var sun_mesh := SphereMesh.new()
	sun_mesh.radius = 13.0
	sun_mesh.height = 26.0
	sun_disc = MeshInstance3D.new()
	sun_disc.name = "Visible_Sun_Disc"
	sun_disc.mesh = sun_mesh
	var sun_material := StandardMaterial3D.new()
	sun_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sun_material.albedo_color = Color(1.0, 0.72, 0.34)
	sun_material.emission_enabled = true
	sun_material.emission = Color(1.0, 0.46, 0.16)
	sun_material.emission_energy_multiplier = 4.0
	sun_disc.material_override = sun_material
	add_child(sun_disc)
	moon_disc = MeshInstance3D.new()
	moon_disc.name = "Visible_Moon_Disc"
	var moon_mesh := SphereMesh.new()
	moon_mesh.radius = 8.0
	moon_mesh.height = 16.0
	moon_disc.mesh = moon_mesh
	var moon_material := StandardMaterial3D.new()
	moon_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	moon_material.albedo_color = Color(0.62, 0.75, 0.95)
	moon_material.emission_enabled = true
	moon_material.emission = Color(0.22, 0.32, 0.55)
	moon_material.emission_energy_multiplier = 0.8
	moon_disc.material_override = moon_material
	add_child(moon_disc)

func _apply_track_theme(track_id: String) -> void:
	if sky_material_ref == null:
		return
	match track_id:
		"atlas":
			sky_material_ref.sky_top_color = Color(0.12, 0.25, 0.42)
			sky_material_ref.sky_horizon_color = Color(0.63, 0.75, 0.84)
			sky_material_ref.ground_bottom_color = Color(0.44, 0.51, 0.58)
			sky_material_ref.ground_horizon_color = Color(0.66, 0.72, 0.77)
		"neon":
			sky_material_ref.sky_top_color = Color(0.004, 0.008, 0.025)
			sky_material_ref.sky_horizon_color = Color(0.025, 0.065, 0.14)
			sky_material_ref.ground_bottom_color = Color(0.006, 0.008, 0.018)
			sky_material_ref.ground_horizon_color = Color(0.018, 0.03, 0.07)
		"desert":
			sky_material_ref.sky_top_color = Color(0.13, 0.12, 0.22)
			sky_material_ref.sky_horizon_color = Color(0.92, 0.39, 0.16)
			sky_material_ref.ground_bottom_color = Color(0.23, 0.12, 0.08)
			sky_material_ref.ground_horizon_color = Color(0.70, 0.31, 0.16)
		_:
			sky_material_ref.sky_top_color = Color(0.055, 0.17, 0.34)
			sky_material_ref.sky_horizon_color = Color(0.88, 0.53, 0.28)
			sky_material_ref.ground_bottom_color = Color(0.12, 0.12, 0.11)
			sky_material_ref.ground_horizon_color = Color(0.43, 0.36, 0.29)

func _build_reflection_probe() -> void:
	reflection_probe = ReflectionProbe.new()
	var probe := reflection_probe
	probe.name = "Mercedes_PBR_Reflection_Probe"
	probe.position = Vector3(0, 2.0, 0)
	probe.size = Vector3(38, 24, 48)
	probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
	probe.intensity = 0.85
	probe.max_distance = 48.0
	probe.box_projection = true
	add_child(probe)

func _build_showroom() -> void:
	# A visible, lit garage floor and backdrop behind the transparent menu.
	var floor := MeshInstance3D.new()
	floor.name = "Garage_Floor"
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(52, 52)
	floor.mesh = floor_mesh
	floor.position = Vector3(0, -0.42, 0)
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.045, 0.065, 0.085)
	floor_material.metallic = 0.42
	floor_material.roughness = 0.34
	floor.material_override = floor_material
	add_child(floor)

	var back_wall := MeshInstance3D.new()
	back_wall.name = "Garage_Back_Wall"
	var wall_mesh := BoxMesh.new()
	wall_mesh.size = Vector3(52, 13, 0.55)
	back_wall.mesh = wall_mesh
	back_wall.position = Vector3(0, 6.0, -12.5)
	var wall_material := StandardMaterial3D.new()
	wall_material.albedo_color = Color(0.018, 0.035, 0.055)
	wall_material.metallic = 0.32
	wall_material.roughness = 0.52
	back_wall.material_override = wall_material
	add_child(back_wall)

	var platform := MeshInstance3D.new()
	var disk := CylinderMesh.new()
	disk.top_radius = 4.8
	disk.bottom_radius = 5.0
	disk.height = 0.28
	disk.radial_segments = 64
	var platform_material := StandardMaterial3D.new()
	platform_material.albedo_color = Color(0.025, 0.04, 0.055)
	platform_material.metallic = 0.78
	platform_material.roughness = 0.28
	disk.material = platform_material
	platform.mesh = disk
	platform.position.y = -0.24
	platform.name = "Showroom_Rotation_Platform"
	add_child(platform)

	var ring := TorusMesh.new()
	ring.inner_radius = 4.55
	ring.outer_radius = 4.62
	ring.rings = 12
	ring.ring_segments = 72
	var ring_material := StandardMaterial3D.new()
	ring_material.albedo_color = Color(0.07, 0.66, 0.96)
	ring_material.emission_enabled = true
	ring_material.emission = Color(0.02, 0.28, 0.6)
	ring_material.emission_energy_multiplier = 1.5
	ring.material = ring_material
	var showroom_line := MeshInstance3D.new()
	showroom_line.name = "Showroom_Accent_Ring"
	showroom_line.mesh = ring
	showroom_line.position.y = -0.04
	add_child(showroom_line)

	var key_light := OmniLight3D.new()
	key_light.name = "Garage_Key_Light"
	key_light.position = Vector3(1.5, 7.0, 5.0)
	key_light.light_color = Color(0.72, 0.86, 1.0)
	key_light.light_energy = 2.2
	key_light.omni_range = 30.0
	add_child(key_light)
	var rim_light := OmniLight3D.new()
	rim_light.name = "Garage_Rim_Light"
	rim_light.position = Vector3(-7.0, 4.0, -5.0)
	rim_light.light_color = Color(0.08, 0.52, 1.0)
	rim_light.light_energy = 3.0
	rim_light.omni_range = 22.0
	add_child(rim_light)

	_load_showroom_vehicle(selected_vehicle_id)
	showroom_camera = Camera3D.new()
	showroom_camera.name = "Garage_Showroom_Camera"
	showroom_camera.current = true
	showroom_camera.fov = 43.0
	showroom_camera.near = 0.08
	showroom_camera.position = Vector3(8.2, 3.7, 10.8)
	add_child(showroom_camera)
	showroom_camera.look_at(Vector3(0, 0.72, 0), Vector3.UP)

func _vehicle_model_path(vehicle_id: String) -> String:
	match vehicle_id:
		"bugatti":
			return "res://assets/vehicles/bugatti/source/Bugatti.fbx"
		"ford":
			return "res://assets/vehicles/ford/source/FortGT.fbx"
		_:
			return "res://assets/vehicles/mercedes_benz_amg_gt3_red_bull.glb"

func _load_showroom_vehicle(vehicle_id: String) -> void:
	if showroom_car != null:
		showroom_car.queue_free()
		showroom_car = null
	var model_path := _vehicle_model_path(vehicle_id)
	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed != null:
			showroom_car = packed.instantiate() as Node3D
			VehicleMaterials.apply_to(showroom_car, model_path)
			showroom_car.name = vehicle_id.to_upper() + "_Showroom"
			showroom_car.rotation.y = PI * 0.5 if vehicle_id == "mercedes" else PI
			showroom_car.position.y = 0.06
			add_child(showroom_car)
	if showroom_car == null:
		showroom_car = Node3D.new()
		add_child(showroom_car)

func _on_vehicle_selected(vehicle_id: String) -> void:
	selected_vehicle_id = vehicle_id
	if not race_started:
		_load_showroom_vehicle(selected_vehicle_id)

func _on_start_requested(track_id: String, vehicle_id: String) -> void:
	if race_started:
		return
	selected_track = track_id
	selected_vehicle_id = vehicle_id
	if weather != null:
		weather.configure(abs(hash(selected_track)) + 6421, WeatherSystem.WeatherState.CLEAR)
	_apply_track_theme(selected_track)
	if menu != null:
		menu.queue_free()
		menu = null
	if showroom_camera != null:
		showroom_camera.queue_free()
		showroom_camera = null
	if showroom_car != null:
		showroom_car.queue_free()
		showroom_car = null
	for child in get_children():
		if child.name == "Showroom_Rotation_Platform" or child.name == "Showroom_Accent_Ring":
			child.queue_free()
	var builder := CircuitBuilder.new()
	track_data = builder.build(self, selected_track)
	var road_node := track_data.get("road") as MeshInstance3D
	if road_node != null and road_node.mesh != null:
		var road_material := road_node.mesh.surface_get_material(0) as StandardMaterial3D
		if road_material != null:
			road_dry_albedo = road_material.albedo_color
			road_base_roughness = road_material.roughness
			road_base_metallic = road_material.metallic
	var environment := TrackEnvironment.new()
	environment.name = "World_Environment_Geometry"
	add_child(environment)
	environment.build(track_data.points, selected_track)
	_create_start_grid_support(track_data.points[0], (track_data.points[1] - track_data.points[0]).normalized())
	_spawn_cars()
	if weather != null:
		weather.bind_follow_target(player)
	if reflection_probe != null:
		reflection_probe.reparent(player, false)
		reflection_probe.position = Vector3(0, 1.15, 0)
	_build_camera()
	_build_trackside_lighting()
	_build_finish_gate()
	controls = TouchControls.new()
	add_child(controls)
	controls.return_to_menu_requested.connect(_return_to_menu)
	controls.camera_toggle_requested.connect(_toggle_camera)
	controls.pause_requested.connect(_toggle_pause)
	controls.gear_up_requested.connect(_shift_gear_up)
	controls.gear_down_requested.connect(_shift_gear_down)
	controls.process_mode = Node.PROCESS_MODE_ALWAYS
	current_lap = 1
	last_track_index = 0
	progress_index = 0
	race_progress = 0.0
	race_time = 0.0
	elapsed = 0.0
	race_finished = false
	paused_by_user = false
	race_started = false
	get_tree().paused = false
	_update_day_night(0.0, 1.0 if selected_track == "neon" else 0.0)

	# Let road collision and suspension rays enter physics before the start.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if controls != null:
		for count_down in ["3", "2", "1", "GO!"]:
			controls.set_start_countdown(count_down)
			if count_down != "GO!":
				await get_tree().create_timer(0.8).timeout
	player.freeze = false
	player.linear_velocity = Vector3.ZERO
	player.angular_velocity = Vector3.ZERO
	for rival in rivals:
		rival.freeze = false
		rival.linear_velocity = Vector3.ZERO
		rival.angular_velocity = Vector3.ZERO
	race_started = true
	if controls != null:
		controls.set_start_countdown("")

func _create_start_grid_support(point: Vector3, tangent: Vector3) -> void:
	var support := StaticBody3D.new()
	support.name = "Starting_Grid_Support"
	support.position = point + Vector3.UP * (START_GRID_ROAD_LIFT - 0.19)
	support.rotation.y = atan2(-tangent.x, -tangent.z)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(17.0, 0.38, 28.0)
	shape.shape = box
	support.add_child(shape)
	add_child(support)

func _spawn_cars() -> void:
	var points: Array[Vector3] = track_data.points
	var count := points.size()
	var tangent: Vector3 = (points[1] - points[count - 1]).normalized()
	var right: Vector3 = tangent.cross(Vector3.UP).normalized()
	player = PlayerCar.new()
	player.name = "Player_" + selected_vehicle_id.to_upper()
	player.configure(points, false, selected_track, _vehicle_model_path(selected_vehicle_id))
	player.freeze = true
	add_child(player)
	player.global_position = points[0] + right * 2.8 + Vector3(0, 0.68, 0)
	player.look_at(player.global_position + tangent, Vector3.UP)
	var start_offsets := [Vector2(-2.8, 2), Vector2(2.8, 4), Vector2(0.0, 6)]
	for i in range(start_offsets.size()):
		var rival: PlayerCar = PlayerCar.new()
		rival.name = "Rival_GT3_%d" % (i + 1)
		var start_index := posmod(count - int(start_offsets[i].y), count)
		rival.configure(points, true, selected_track, _vehicle_model_path(selected_vehicle_id))
		rival.ai_progress = start_index
		rival.freeze = true
		add_child(rival)
		var p: Vector3 = points[start_index]
		var rival_tangent := (points[(start_index + 1) % count] - points[(start_index - 1 + count) % count]).normalized()
		var rival_right := rival_tangent.cross(Vector3.UP).normalized()
		rival.global_position = p + rival_right * start_offsets[i].x + Vector3(0, 0.68, 0)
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
		var p: Vector3 = track_data.points[posmod(i * 15, track_data.points.size())]
		var tangent: Vector3 = (track_data.points[posmod(i * 15 + 1, track_data.points.size())] - p).normalized()
		var right: Vector3 = tangent.cross(Vector3.UP).normalized()
		var pole := MeshInstance3D.new()
		var pole_mesh := CylinderMesh.new()
		pole_mesh.top_radius = 0.12
		pole_mesh.bottom_radius = 0.19
		pole_mesh.height = 8.0
		pole.mesh = pole_mesh
		var pole_material := StandardMaterial3D.new()
		pole_material.albedo_color = Color(0.15, 0.18, 0.22)
		pole_material.metallic = 0.64
		pole_material.roughness = 0.42
		pole.material_override = pole_material
		pole.position = p + right * 11.5 + Vector3.UP * 4.0
		add_child(pole)
		var lamp := OmniLight3D.new()
		lamp.name = "Circuit_Floodlight_%02d" % i
		lamp.position = p + right * 11.5 + Vector3.UP * 8.0
		lamp.omni_range = 30.0
		lamp.light_energy = 2.1
		lamp.light_color = Color(0.75, 0.87, 1.0)
		lamp.shadow_enabled = i % 5 == 0
		lamp.visible = false
		add_child(lamp)
		track_lamps.append(lamp)

func _build_finish_gate() -> void:
	finish_gate = Node3D.new()
	finish_gate.name = "Start_Finish_Gantry"
	finish_gate.position = track_data.points[0] + Vector3(0, 0.0, 0)
	var gate_tangent: Vector3 = (track_data.points[1] - track_data.points[track_data.points.size() - 1]).normalized()
	finish_gate.rotation.y = atan2(-gate_tangent.x, -gate_tangent.z)
	var post_material := StandardMaterial3D.new()
	post_material.albedo_color = Color(0.065, 0.10, 0.14)
	post_material.metallic = 0.7
	post_material.roughness = 0.35
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.48, 5.5, 0.48)
	for x in [-9.3, 9.3]:
		var post := MeshInstance3D.new()
		post.mesh = post_mesh
		post.material_override = post_material
		post.position = Vector3(x, 2.75, 0)
		finish_gate.add_child(post)
	var crossbar := MeshInstance3D.new()
	var beam := BoxMesh.new()
	beam.size = Vector3(19.0, 0.42, 0.55)
	crossbar.mesh = beam
	crossbar.material_override = post_material
	crossbar.position = Vector3(0, 5.25, 0)
	finish_gate.add_child(crossbar)
	add_child(finish_gate)
	var gate_light := OmniLight3D.new()
	gate_light.position = Vector3(0, 4.5, 0)
	gate_light.omni_range = 18
	gate_light.light_energy = 1.3
	gate_light.light_color = Color(0.12, 0.65, 0.95)
	finish_gate.add_child(gate_light)

func _physics_process(delta: float) -> void:
	if weather != null:
		var wind := weather.get_wind_velocity()
		if player != null:
			player.set_weather_conditions(weather.wetness, wind)
		for rival in rivals:
			rival.set_weather_conditions(weather.wetness, wind)
		_update_road_weather(weather.wetness)

	# Lap timing and progress are advanced on the fixed physics clock.
	if not race_started or player == null or paused_by_user:
		return
	if not race_finished:
		race_time += delta
	elapsed += delta
	_update_progress()
	if controls != null:
		controls.update_race(player.get_speed_kmh(), player.get_rpm(), player.get_gear(), race_progress, current_lap, TOTAL_LAPS, race_time, is_night, camera_cockpit, player.is_drifting(), race_finished)

func _update_road_weather(wetness: float) -> void:
	if track_data.is_empty():
		return
	var road_node := track_data.get("road") as MeshInstance3D
	if road_node == null or road_node.mesh == null:
		return
	var road_material := road_node.mesh.surface_get_material(0) as StandardMaterial3D
	if road_material == null:
		return
	var moisture := clampf(wetness, 0.0, 1.0)
	# A continuous water film darkens the asphalt, increases specular response,
	# and reduces microscopic roughness as rain accumulates.
	road_material.albedo_color = road_dry_albedo.lerp(road_dry_albedo * 0.68, moisture)
	road_material.roughness = lerpf(road_base_roughness, 0.22, moisture)
	road_material.metallic = lerpf(road_base_metallic, 0.14, moisture)

func _process(delta: float) -> void:
	if showroom_car != null and not race_started:
		showroom_car.rotate_y(delta * 0.18)
	if Input.is_action_just_pressed("pause_game") and race_started and not race_finished:
		_toggle_pause()
	if not race_started or player == null or paused_by_user:
		return
	var phase := fposmod(elapsed / day_cycle_seconds, 1.0)
	var night_amount := 1.0 if selected_track == "neon" else clampf((sin(phase * TAU - PI * 0.5) + 0.15) / 1.15, 0.0, 1.0)
	is_night = selected_track == "neon" or night_amount > 0.63
	_update_day_night(phase, night_amount)
	_update_camera(delta)
	_update_dynamic_resolution(delta)

func _update_day_night(phase: float, night_amount: float) -> void:
	var angle := phase * TAU
	sun.rotation = Vector3(-0.12 - sin(angle) * 0.95, -0.65 + cos(angle) * 0.7, 0.0)
	var cloud_attenuation := 1.0 - (weather.cloudiness * 0.42 if weather != null else 0.0)
	sun.light_energy = lerpf(1.45, 0.045, night_amount) * cloud_attenuation
	sun.light_color = Color(1.0, 0.82, 0.65).lerp(Color(0.25, 0.36, 0.62), night_amount)
	world_environment.environment.ambient_light_energy = lerpf(0.72, 0.22, night_amount) * lerpf(1.0, 0.72, weather.cloudiness if weather != null else 0.0)
	world_environment.environment.background_energy_multiplier = lerpf(1.0, 0.42, night_amount)
	var sky_center: Vector3 = player.global_position if player != null else Vector3.ZERO
	var sun_direction := -sun.global_transform.basis.z.normalized()
	sun_disc.global_position = sky_center + sun_direction * 520.0
	sun_disc.visible = sun_direction.y > -0.08
	moon_disc.global_position = sky_center - sun_direction * 500.0
	moon_disc.visible = night_amount > 0.35
	if player != null:
		player.set_night_mode(is_night)
	for lamp in track_lamps:
		lamp.visible = is_night

func _update_camera(delta: float) -> void:
	# Render against the interpolated physics transform to avoid camera jitter.
	var interpolated: Transform3D = player.get_global_transform_interpolated()
	var desired: Vector3
	var target: Vector3
	if camera_cockpit:
		desired = interpolated.origin + interpolated.basis * Vector3(0, 0.96, -0.28)
		target = desired + -interpolated.basis.z * 40.0
		camera.fov = 86.0
	else:
		desired = interpolated.origin + interpolated.basis * Vector3(0, 4.1, 10.6)
		target = interpolated.origin + Vector3(0, 0.72, 0)
		camera.fov = lerpf(camera.fov, 72.0 + player.get_speed_kmh() * 0.018, delta * 2.0)
	camera.global_position = camera.global_position.lerp(desired, 1.0 - exp(-delta * (11.0 if not camera_cockpit else 18.0)))
	camera.look_at(target, Vector3.UP)

func _update_progress() -> void:
	var points: Array[Vector3] = track_data.points
	var count := points.size()
	var nearest := progress_index
	var best := INF
	for offset in range(-35, 45):
		var index := posmod(progress_index + offset, count)
		var distance: float = player.global_position.distance_squared_to(points[index])
		if distance < best:
			best = distance
			nearest = index
	if best > 3600.0:
		for i in range(count):
			var distance: float = player.global_position.distance_squared_to(points[i])
			if distance < best:
				best = distance
				nearest = i
	if last_track_index > int(count * 0.82) and nearest < int(count * 0.18) and race_time > 4.0:
		current_lap += 1
		if current_lap > TOTAL_LAPS:
			_finish_race()
	progress_index = nearest
	last_track_index = nearest
	race_progress = float(nearest) / float(count)

func _finish_race() -> void:
	race_finished = true
	player.linear_velocity *= 0.25
	player.angular_velocity *= 0.25
	for rival in rivals:
		rival.freeze = true
	if controls != null:
		controls.update_race(player.get_speed_kmh(), player.get_rpm(), player.get_gear(), 1.0, TOTAL_LAPS, TOTAL_LAPS, race_time, is_night, camera_cockpit, false, true)

func _respawn_player() -> void:
	var point: Vector3 = track_data.points[progress_index]
	var next_point: Vector3 = track_data.points[(progress_index + 1) % track_data.points.size()]
	var tangent: Vector3 = (next_point - point).normalized()
	player.global_position = point + Vector3(0, 0.68, 0)
	player.look_at(player.global_position + tangent, Vector3.UP)
	player.linear_velocity = Vector3.ZERO
	player.angular_velocity = Vector3.ZERO
	if controls != null:
		controls.reset_controls()

func _shift_gear_up() -> void:
	if player != null and not race_finished:
		player.shift_gear(1)

func _shift_gear_down() -> void:
	if player != null and not race_finished:
		player.shift_gear(-1)

func _toggle_camera() -> void:
	camera_cockpit = not camera_cockpit
	camera.name = "Cockpit_Camera" if camera_cockpit else "Chase_Camera"

func _toggle_pause() -> void:
	if not race_started or race_finished:
		return
	paused_by_user = not paused_by_user
	get_tree().paused = paused_by_user
	if controls != null:
		controls.set_paused(paused_by_user)

func _return_to_menu() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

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
