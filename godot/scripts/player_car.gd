extends RigidBody3D

const VehicleMaterials = preload("res://scripts/vehicle_materials.gd")

const MAX_ENGINE_FORCE := 7200.0
const MAX_BRAKE_FORCE := 9800.0
const WHEEL_RADIUS := 0.51
const REST_LENGTH := 0.22
const SPRING_RATE := 30000.0
const DAMPING_RATE := 3600.0
const LATERAL_STIFFNESS := 1850.0
const MAX_TIRE_GRIP := 1.78
const MAX_SPEED_MPS := 78.0
const GEAR_RATIOS := [3.18, 2.12, 1.58, 1.27, 1.04, 0.86]
const FINAL_DRIVE := 3.55

var is_ai := false
var track_points: Array[Vector3] = []
var track_theme := "coast"
var car_model_path := "res://assets/vehicles/mercedes_benz_amg_gt3_red_bull.glb"
var steering_input := 0.0
var throttle_input := 0.0
var brake_input := 0.0
var clutch_input := false
var handbrake_input := false
var nitro_active := false
var drift_active := false
var gear := 1
var manual_shift_timer := 0.0
var engine_rpm := 1200.0
var wheel_rays: Array[RayCast3D] = []
var wheel_pivots: Array[Node3D] = []
var headlights: Array[SpotLight3D] = []
var dust_particles: GPUParticles3D
var spray_particles: GPUParticles3D
var skid_particles: GPUParticles3D
var water_drag_active := false
var water_sensor: Area3D
var ai_progress := 0
var ai_tick := 0.0
var last_speed := 0.0
var wheel_spin := 0.0

func configure(points: Array[Vector3], ai_mode: bool = false, theme: String = "coast", model_path: String = "res://assets/vehicles/mercedes_benz_amg_gt3_red_bull.glb") -> void:
	track_points = points
	is_ai = ai_mode
	track_theme = theme
	car_model_path = model_path

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	mass = 1320.0
	linear_damp = 0.035
	angular_damp = 0.42
	can_sleep = false
	continuous_cd = true
	max_contacts_reported = 8
	gravity_scale = 1.0
	collision_layer = 1
	collision_mask = 1
	axis_lock_angular_y = false
	_setup_chassis()
	_setup_visual()
	_setup_suspension_rays()
	_setup_water_sensor()
	_setup_lights()
	_setup_particles()

func _setup_chassis() -> void:
	var collision := CollisionShape3D.new()
	collision.name = "GT3_Chassis_Collision"
	var box := BoxShape3D.new()
	box.size = Vector3(1.94, 0.48, 4.18)
	collision.shape = box
	collision.position = Vector3(0.0, 0.34, 0.0)
	var physics_material := PhysicsMaterial.new()
	physics_material.friction = 1.15
	physics_material.bounce = 0.0
	physics_material_override = physics_material
	add_child(collision)

func _setup_visual() -> void:
	if not ResourceLoader.exists(car_model_path):
		push_warning("Vehicle model missing: " + car_model_path)
		_create_fallback_visual()
		return
	var packed := load(car_model_path) as PackedScene
	if packed == null:
		push_error("Godot could not import vehicle model: " + car_model_path)
		_create_fallback_visual()
		return
	var visual := packed.instantiate() as Node3D
	VehicleMaterials.apply_to(visual, car_model_path)
	visual.name = "Vehicle_Model"
	# The Mercedes GLB uses +X as its longitudinal axis; the supplied FBX
	# models use the common +Z forward convention and are turned toward -Z.
	visual.rotation.y = PI * 0.5 if car_model_path.ends_with(".glb") else PI
	visual.position = Vector3(0.0, -0.39, 0.0)
	add_child(visual)
	if car_model_path.ends_with(".glb"):
		_setup_visual_wheel_pivots(visual)

func _setup_visual_wheel_pivots(visual: Node3D) -> void:
	# Wheel pivots are authored in the GLB's pre-rotated coordinate frame.
	var centers := [
		Vector3(1.66, -0.035, -0.855), Vector3(1.66, -0.035, 0.855),
		Vector3(-1.66, -0.035, -0.855), Vector3(-1.66, -0.035, 0.855)
	]
	var meshes := visual.find_children("*", "MeshInstance3D", true, false)
	var claimed: Array[Node] = []
	for axle_index in range(centers.size()):
		var pivot := Node3D.new()
		pivot.name = "Wheel_Pivot_%d" % axle_index
		pivot.position = centers[axle_index]
		visual.add_child(pivot)
		wheel_pivots.append(pivot)
		for candidate in meshes:
			var mesh_node := candidate as MeshInstance3D
			if mesh_node == null or claimed.has(mesh_node) or mesh_node.mesh == null:
				continue
			var center_world := mesh_node.global_transform * mesh_node.get_aabb().get_center()
			var center_local := visual.to_local(center_world)
			if center_local.distance_to(centers[axle_index]) < 0.34:
				mesh_node.reparent(pivot, true)
				claimed.append(mesh_node)

func _create_fallback_visual() -> void:
	var shell := BoxMesh.new()
	shell.size = Vector3(1.78, 0.48, 3.55)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.74, 0.035, 0.025)
	paint.metallic = 0.76
	paint.roughness = 0.2
	shell.material = paint
	var body := MeshInstance3D.new()
	body.mesh = shell
	body.position.y = 0.18
	add_child(body)
	var cabin_mesh := BoxMesh.new()
	cabin_mesh.size = Vector3(1.34, 0.42, 1.48)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.012, 0.035, 0.055)
	glass.metallic = 0.3
	glass.roughness = 0.1
	cabin_mesh.material = glass
	var cabin := MeshInstance3D.new()
	cabin.mesh = cabin_mesh
	cabin.position = Vector3(0, 0.57, 0.1)
	add_child(cabin)
	for x in [-0.88, 0.88]:
		for z in [-1.24, 1.24]:
			var tyre_mesh := CylinderMesh.new()
			tyre_mesh.top_radius = WHEEL_RADIUS
			tyre_mesh.bottom_radius = WHEEL_RADIUS
			tyre_mesh.height = 0.25
			var rubber := StandardMaterial3D.new()
			rubber.albedo_color = Color(0.018, 0.02, 0.023)
			rubber.roughness = 0.98
			tyre_mesh.material = rubber
			var tyre := MeshInstance3D.new()
			tyre.mesh = tyre_mesh
			tyre.position = Vector3(x, -0.025, z)
			tyre.rotation.z = PI * 0.5
			add_child(tyre)

func _setup_suspension_rays() -> void:
	var wheel_specs := [
		{"name": "Front_Left", "pos": Vector3(-0.84, -0.035, -1.48)},
		{"name": "Front_Right", "pos": Vector3(0.84, -0.035, -1.48)},
		{"name": "Rear_Left", "pos": Vector3(-0.84, -0.035, 1.42)},
		{"name": "Rear_Right", "pos": Vector3(0.84, -0.035, 1.42)}
	]
	for spec in wheel_specs:
		var ray := RayCast3D.new()
		ray.name = "%s_Suspension_Ray" % spec.name
		ray.position = spec.pos
		ray.target_position = Vector3(0, -(REST_LENGTH + WHEEL_RADIUS + 0.18), 0)
		ray.collision_mask = 1
		ray.enabled = true
		ray.exclude_parent = true
		add_child(ray)
		wheel_rays.append(ray)

func _setup_water_sensor() -> void:
	water_sensor = Area3D.new()
	water_sensor.name = "Water_Immersion_Sensor"
	water_sensor.collision_layer = 0
	water_sensor.collision_mask = 2
	water_sensor.monitoring = true
	var volume := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.8, 1.0, 3.7)
	volume.shape = shape
	volume.position.y = -0.18
	water_sensor.add_child(volume)
	add_child(water_sensor)

func _setup_lights() -> void:
	for x in [-0.62, 0.62]:
		var light := SpotLight3D.new()
		light.name = "LED_Headlight"
		light.position = Vector3(x, 0.23, -2.05)
		light.rotation.x = -0.08
		light.spot_range = 72.0
		light.spot_angle = 32.0
		light.spot_attenuation = 1.35
		light.light_energy = 3.6
		light.light_color = Color(0.8, 0.89, 1.0)
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		headlights.append(light)

func _setup_particles() -> void:
	dust_particles = _make_particles("Rear_Dust", Color(0.48, 0.36, 0.22, 0.62), 54, Vector3(0, -0.12, 1.72))
	spray_particles = _make_particles("Water_Spray", Color(0.62, 0.82, 0.96, 0.68), 96, Vector3(0, 0.0, 1.72))
	skid_particles = _make_particles("Tyre_Smoke", Color(0.18, 0.19, 0.20, 0.38), 38, Vector3(0, -0.10, 1.48))

func _make_particles(node_name: String, tint: Color, particle_count: int, local_position: Vector3) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = node_name
	particles.position = local_position
	particles.amount = particle_count
	particles.lifetime = 0.74 if node_name == "Water_Spray" else 1.1
	particles.emitting = false
	particles.explosiveness = 0.0
	particles.randomness = 0.58
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0, 0.72, 1)
	process.spread = 40.0 if node_name == "Water_Spray" else 28.0
	process.initial_velocity_min = 1.8
	process.initial_velocity_max = 7.2
	process.gravity = Vector3(0, 1.8, 0)
	process.scale_min = 0.07
	process.scale_max = 0.25 if node_name == "Water_Spray" else 0.38
	process.color = tint
	particles.process_material = process
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.09
	particle_mesh.height = 0.18
	var particle_material := StandardMaterial3D.new()
	particle_material.albedo_color = tint
	particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	particle_mesh.material = particle_material
	particles.draw_pass_1 = particle_mesh
	add_child(particles)
	return particles

func set_night_mode(enabled: bool) -> void:
	for light in headlights:
		light.visible = enabled

func get_speed_kmh() -> float:
	return linear_velocity.length() * 3.6

func get_rpm() -> int:
	return int(engine_rpm)

func get_gear() -> int:
	return gear

func shift_gear(direction: int) -> void:
	if direction == 0:
		return
	var next_gear := clampi(gear + signi(direction), 1, GEAR_RATIOS.size())
	if next_gear == gear:
		return
	gear = next_gear
	manual_shift_timer = 1.15
	engine_rpm = clampf(engine_rpm, 1200.0, 7600.0)


func is_drifting() -> bool:
	return drift_active

func _physics_process(delta: float) -> void:
	if is_ai:
		ai_tick += delta
		if ai_tick >= 0.075:
			ai_tick = 0.0
			_update_ai_inputs()
	else:
		_read_player_inputs()
	_update_powertrain(delta)
	_apply_wheel_forces(delta)
	_update_visual_wheels(delta)
	_update_effects()

func _read_player_inputs() -> void:
	steering_input = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
	throttle_input = Input.get_action_strength("accelerate")
	brake_input = Input.get_action_strength("brake")
	clutch_input = Input.is_action_pressed("clutch")
	handbrake_input = Input.is_action_pressed("handbrake")
	nitro_active = Input.is_action_pressed("nitro") and throttle_input > 0.1 and not clutch_input

func _update_ai_inputs() -> void:
	if track_points.is_empty():
		return
	var nearest := ai_progress
	var best_distance := INF
	var count := track_points.size()
	for offset in range(-12, 20):
		var index := posmod(ai_progress + offset, count)
		var distance := global_position.distance_squared_to(track_points[index])
		if distance < best_distance:
			best_distance = distance
			nearest = index
	ai_progress = nearest
	var target := track_points[posmod(nearest + 18, count)] + Vector3(0, 0.2, 0)
	var local_target := global_transform.basis.inverse() * (target - global_position)
	steering_input = clampf(atan2(local_target.x, -local_target.z) * 1.52, -1.0, 1.0)
	throttle_input = 0.96 if best_distance < 520.0 else 0.4
	brake_input = 0.28 if absf(steering_input) > 0.78 and get_speed_kmh() > 168.0 else 0.0
	clutch_input = false
	handbrake_input = false
	nitro_active = get_speed_kmh() < 240.0 and throttle_input > 0.8

func _update_powertrain(delta: float) -> void:
	var speed := linear_velocity.length()
	manual_shift_timer = maxf(0.0, manual_shift_timer - delta)
	var gear_ratio: float = GEAR_RATIOS[gear - 1]
	if clutch_input:
		engine_rpm = move_toward(engine_rpm, 1800.0 + throttle_input * 5700.0, 7200.0 * delta)
	else:
		var target_rpm := maxf(1050.0, speed * gear_ratio * FINAL_DRIVE * 92.0)
		if manual_shift_timer <= 0.0:
			if target_rpm > 7350.0 and gear < GEAR_RATIOS.size():
				gear += 1
			elif target_rpm < 3150.0 and gear > 1 and throttle_input < 0.85:
				gear -= 1
		gear_ratio = GEAR_RATIOS[gear - 1]
		engine_rpm = lerpf(engine_rpm, clampf(maxf(1050.0, speed * gear_ratio * FINAL_DRIVE * 92.0), 1050.0, 7600.0), delta * 6.5)

func _apply_wheel_forces(_delta: float) -> void:
	var speed := linear_velocity.length()
	var speed_factor := clampf(speed / 54.0, 0.0, 1.0)
	var steering_angle := steering_input * lerpf(0.49, 0.15, speed_factor)
	var drift_condition := speed > 7.5 and absf(steering_input) > 0.19 and (handbrake_input or clutch_input or brake_input > 0.58)
	drift_active = drift_condition
	var torque_curve := 1.0 - pow(clampf((engine_rpm - 5600.0) / 2200.0, 0.0, 1.0), 1.55) * 0.34
	var drive_force := MAX_ENGINE_FORCE * throttle_input * torque_curve
	if clutch_input:
		drive_force = 0.0
	if nitro_active:
		drive_force *= 1.5
	var speed_limiter := clampf(1.0 - maxf(0.0, speed - MAX_SPEED_MPS * 0.82) / (MAX_SPEED_MPS * 0.18), 0.06, 1.0)
	drive_force *= speed_limiter

	for i in range(wheel_rays.size()):
		var ray := wheel_rays[i]
		ray.force_raycast_update()
		if not ray.is_colliding():
			continue
		var contact := ray.get_collision_point()
		var normal := ray.get_collision_normal().normalized()
		var distance := ray.global_position.distance_to(contact)
		var suspension_length := distance - WHEEL_RADIUS
		var compression := clampf(REST_LENGTH - suspension_length, 0.0, 0.28)
		var offset: Vector3 = contact - global_position
		var contact_velocity := linear_velocity + angular_velocity.cross(offset)
		var suspension_speed := contact_velocity.dot(normal)
		var normal_force := clampf(SPRING_RATE * compression - DAMPING_RATE * suspension_speed, 0.0, 22000.0)
		if normal_force <= 0.0:
			continue
		apply_force(normal * normal_force, offset)

		var is_front := i < 2
		var wheel_forward := -global_transform.basis.z
		var wheel_right := global_transform.basis.x
		if is_front:
			wheel_forward = wheel_forward.rotated(Vector3.UP, -steering_angle)
			wheel_right = wheel_right.rotated(Vector3.UP, -steering_angle)
		wheel_forward = (wheel_forward - normal * wheel_forward.dot(normal)).normalized()
		wheel_right = (wheel_right - normal * wheel_right.dot(normal)).normalized()
		var lateral_speed := contact_velocity.dot(wheel_right)
		var longitudinal_speed := contact_velocity.dot(wheel_forward)
		var lateral_force := -lateral_speed * LATERAL_STIFFNESS
		var longitudinal_force := drive_force * 0.5 if not is_front else 0.0
		var brake_level := brake_input
		if not is_front and handbrake_input:
			brake_level = maxf(brake_level, 0.96)
		if absf(longitudinal_speed) > 0.35:
			longitudinal_force -= signf(longitudinal_speed) * brake_level * MAX_BRAKE_FORCE * 0.25
		var surface_grip := 1.0
		var surface_object := ray.get_collider()
		if surface_object is Node and surface_object.has_meta("surface_grip"):
			surface_grip = float(surface_object.get_meta("surface_grip"))
		var grip := MAX_TIRE_GRIP * surface_grip
		if not is_front and drift_condition:
			grip = 0.72 if handbrake_input else 0.92
		var max_tire_force := normal_force * grip
		var tire_force_length := Vector2(lateral_force, longitudinal_force).length()
		if tire_force_length > max_tire_force and tire_force_length > 0.001:
			var force_scale := max_tire_force / tire_force_length
			lateral_force *= force_scale
			longitudinal_force *= force_scale
		apply_force(wheel_right * lateral_force + wheel_forward * longitudinal_force, offset)

	water_drag_active = false
	for area in water_sensor.get_overlapping_areas():
		if area.has_meta("water_surface"):
			water_drag_active = true
			break
	if water_drag_active:
		apply_central_force(Vector3.UP * mass * 7.2)
		apply_central_force(-linear_velocity * 2.8)
		throttle_input *= 0.38
		brake_input = maxf(brake_input, 0.18)
	if nitro_active:
		apply_central_force(-global_transform.basis.z * 720.0)
	apply_central_force(Vector3.DOWN * speed * speed * 0.36)
	apply_central_force(-linear_velocity * speed * 0.25)
	last_speed = speed

func _update_visual_wheels(delta: float) -> void:
	wheel_spin += last_speed * delta / WHEEL_RADIUS
	for i in range(wheel_pivots.size()):
		var pivot := wheel_pivots[i]
		pivot.rotation.z = wheel_spin
		if i < 2:
			pivot.rotation.y = -steering_input * 0.34

func _update_effects() -> void:
	if is_ai:
		dust_particles.emitting = false
		spray_particles.emitting = false
		skid_particles.emitting = false
		return
	var nearest_track_distance := INF
	for track_point in track_points:
		nearest_track_distance = minf(nearest_track_distance, global_position.distance_to(track_point))
	var offroad := nearest_track_distance > 10.5
	dust_particles.emitting = last_speed > 8.0 and (drift_active or offroad) and track_theme == "desert"
	spray_particles.emitting = last_speed > 5.0 and water_drag_active
	skid_particles.emitting = last_speed > 13.0 and drift_active and not spray_particles.emitting
