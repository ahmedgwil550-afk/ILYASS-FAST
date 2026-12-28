extends RigidBody3D

const CAR_MODEL := "res://assets/vehicles/mercedes_benz_amg_gt3_red_bull.glb"
const MAX_ENGINE_FORCE := 5200.0
const MAX_BRAKE_FORCE := 4200.0
const WHEEL_RADIUS := 0.405
const REST_LENGTH := 0.225
const SPRING_RATE := 55000.0
const DAMPING_RATE := 4800.0
const CORNERING_STIFFNESS := 7600.0

var is_ai := false
var track_points: Array[Vector3] = []
var steering_input := 0.0
var throttle_input := 0.0
var brake_input := 0.0
var clutch_input := false
var handbrake_input := false
var nitro_active := false
var drift_active := false
var max_speed_mps := 78.0
var wheel_rays: Array[RayCast3D] = []
var wheel_mounts: Array[Vector3] = []
var wheel_pivots: Array[Node3D] = []
var headlights: Array[SpotLight3D] = []
var dust_particles: GPUParticles3D
var spray_particles: GPUParticles3D
var ai_progress := 0
var last_forward_speed := 0.0

func configure(points: Array[Vector3], ai_mode: bool = false) -> void:
	track_points = points
	is_ai = ai_mode

func _ready() -> void:
	mass = 1320.0
	linear_damp = 0.018
	angular_damp = 0.32
	can_sleep = false
	continuous_cd = true
	max_contacts_reported = 8
	_setup_chassis()
	_setup_visual()
	_setup_suspension_rays()
	_setup_lights()
	_setup_particles()

func _setup_chassis() -> void:
	var collision := CollisionShape3D.new()
	collision.name = "GT3_Chassis_Collision"
	var box := BoxShape3D.new()
	box.size = Vector3(1.96, 0.52, 4.20)
	collision.shape = box
	collision.position = Vector3(0, 0.31, 0.0)
	var physics_material := PhysicsMaterial.new()
	physics_material.friction = 1.25
	physics_material.bounce = 0.0
	collision.physics_material_override = physics_material
	add_child(collision)

func _setup_visual() -> void:
	if not ResourceLoader.exists(CAR_MODEL):
		push_warning("Mercedes GLB missing. Using a temporary low-poly placeholder; install the supplied GLB at " + CAR_MODEL)
		_create_fallback_visual()
		return
	var packed := load(CAR_MODEL) as PackedScene
	if packed == null:
		push_error("Godot could not import the Mercedes GLB scene. Using placeholder geometry.")
		_create_fallback_visual()
		return
	var visual := packed.instantiate() as Node3D
	visual.name = "Mercedes_AMG_GT3_Evo"
	visual.rotation.y = PI * 0.5
	visual.position = Vector3(0, -0.40, 0)
	add_child(visual)
	_setup_visual_wheel_pivots(visual)

func _create_fallback_visual() -> void:
	var body := MeshInstance3D.new()
	var shell := BoxMesh.new()
	shell.size = Vector3(1.72, 0.48, 3.42)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.72, 0.045, 0.025)
	paint.metallic = 0.72
	paint.roughness = 0.22
	shell.material = paint
	body.mesh = shell
	body.position.y = 0.20
	add_child(body)
	var cabin := MeshInstance3D.new()
	var cabin_mesh := BoxMesh.new()
	cabin_mesh.size = Vector3(1.34, 0.42, 1.45)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.018, 0.045, 0.065)
	glass.metallic = 0.35
	glass.roughness = 0.12
	cabin_mesh.material = glass
	cabin.mesh = cabin_mesh
	cabin.position = Vector3(0, 0.58, 0.12)
	add_child(cabin)
	for x in [-0.86, 0.86]:
		for z in [-1.2, 1.2]:
			var tyre := MeshInstance3D.new()
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = WHEEL_RADIUS
			cylinder.bottom_radius = WHEEL_RADIUS
			cylinder.height = 0.26
			var rubber := StandardMaterial3D.new()
			rubber.albedo_color = Color(0.025, 0.027, 0.03)
			rubber.roughness = 0.98
			cylinder.material = rubber
			tyre.mesh = cylinder
			tyre.position = Vector3(x, -0.02, z)
			tyre.rotation.z = PI * 0.5
			add_child(tyre)

func _setup_visual_wheel_pivots(visual: Node3D) -> void:
	var centers := [
		Vector3(0.86, -0.015, -1.48), Vector3(-0.86, -0.015, -1.48),
		Vector3(0.86, -0.015, 1.48), Vector3(-0.86, -0.015, 1.48)
	]
	var meshes := visual.find_children("*", "MeshInstance3D", true, false)
	var claimed: Array[Node] = []
	for axle_index in range(centers.size()):
		var pivot := Node3D.new()
		pivot.name = "Visual_Wheel_Pivot_%d" % axle_index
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

func _setup_suspension_rays() -> void:
	var wheel_specs := [
		{"name": "Front_Left", "pos": Vector3(-0.84, 0.14, -1.47)},
		{"name": "Front_Right", "pos": Vector3(0.84, 0.14, -1.47)},
		{"name": "Rear_Left", "pos": Vector3(-0.84, 0.14, 1.43)},
		{"name": "Rear_Right", "pos": Vector3(0.84, 0.14, 1.43)}
	]
	for spec in wheel_specs:
		var ray := RayCast3D.new()
		ray.name = "%s_Suspension_Ray" % spec.name
		ray.position = spec.pos
		ray.target_position = Vector3(0, -(REST_LENGTH + WHEEL_RADIUS + 0.12), 0)
		ray.collision_mask = 1
		ray.enabled = true
		ray.exclude_parent = true
		add_child(ray)
		wheel_rays.append(ray)
		wheel_mounts.append(spec.pos)

func _setup_lights() -> void:
	for x in [-0.62, 0.62]:
		var light := SpotLight3D.new()
		light.name = "LED_Headlight"
		light.position = Vector3(x, 0.24, -2.05)
		light.rotation.x = -0.08
		light.spot_range = 75.0
		light.spot_angle = 34.0
		light.spot_attenuation = 1.35
		light.light_energy = 3.8
		light.light_color = Color(0.78, 0.88, 1.0)
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		headlights.append(light)

func _setup_particles() -> void:
	dust_particles = _make_particles("Rear_Dust", Color(0.48, 0.36, 0.22, 0.62), 46, Vector3(0, -0.12, 1.75))
	spray_particles = _make_particles("Water_Spray", Color(0.55, 0.78, 0.92, 0.68), 74, Vector3(0, 0.0, 1.72))

func _make_particles(node_name: String, tint: Color, particle_count: int, local_position: Vector3) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = node_name
	particles.position = local_position
	particles.amount = particle_count
	particles.lifetime = 0.78 if node_name == "Water_Spray" else 1.05
	particles.emitting = false
	particles.explosiveness = 0.0
	particles.randomness = 0.55
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0, 0.85, 1)
	process.spread = 38.0 if node_name == "Water_Spray" else 25.0
	process.initial_velocity_min = 2.0
	process.initial_velocity_max = 7.0
	process.gravity = Vector3(0, 1.4, 0)
	process.scale_min = 0.08 if node_name == "Water_Spray" else 0.12
	process.scale_max = 0.24 if node_name == "Water_Spray" else 0.36
	process.color = tint
	particles.process_material = process
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.10
	particle_mesh.height = 0.20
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

func is_drifting() -> bool:
	return drift_active

func _physics_process(delta: float) -> void:
	if is_ai:
		_update_ai_inputs()
	else:
		_read_player_inputs()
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
	for offset in range(-8, 13):
		var index := posmod(ai_progress + offset, count)
		var distance := global_position.distance_squared_to(track_points[index])
		if distance < best_distance:
			best_distance = distance
			nearest = index
	ai_progress = nearest
	var target := track_points[posmod(nearest + 14, count)] + Vector3(0, 0.15, 0)
	var local_target := global_transform.basis.inverse() * (target - global_position)
	steering_input = clampf(atan2(-local_target.x, -local_target.z) * 1.65, -1.0, 1.0)
	throttle_input = 0.92 if best_distance < 420.0 else 0.35
	brake_input = 0.22 if absf(steering_input) > 0.78 and get_speed_kmh() > 155.0 else 0.0
	clutch_input = false
	handbrake_input = false
	nitro_active = get_speed_kmh() < 235.0 and throttle_input > 0.8

func _apply_wheel_forces(_delta: float) -> void:
	var speed := linear_velocity.length()
	var speed_factor := clampf(speed / 48.0, 0.0, 1.0)
	var steering_angle := steering_input * lerpf(0.46, 0.17, speed_factor)
	var drift_condition := speed > 8.0 and absf(steering_input) > 0.20 and (handbrake_input or clutch_input or brake_input > 0.56)
	drift_active = drift_condition
	var drive_force := MAX_ENGINE_FORCE * throttle_input
	if clutch_input:
		drive_force = 0.0
	elif nitro_active:
		drive_force *= 1.58
	var speed_limiter := clampf(1.0 - maxf(0.0, speed - max_speed_mps * 0.82) / (max_speed_mps * 0.18), 0.08, 1.0)
	drive_force *= speed_limiter

	for i in range(wheel_rays.size()):
		var ray := wheel_rays[i]
		ray.force_raycast_update()
		if not ray.is_colliding():
			continue
		var contact := ray.get_collision_point()
		var normal := ray.get_collision_normal().normalized()
		var origin := ray.global_position
		var distance := origin.distance_to(contact)
		var suspension_length := distance - WHEEL_RADIUS
		var compression := clampf(REST_LENGTH - suspension_length, 0.0, 0.28)
		var offset := contact - global_position
		var contact_velocity := linear_velocity + angular_velocity.cross(offset)
		var suspension_speed := contact_velocity.dot(normal)
		var normal_force := clampf(SPRING_RATE * compression - DAMPING_RATE * suspension_speed, 0.0, 26000.0)
		if normal_force <= 0.0:
			continue
		apply_force(normal * normal_force, offset)

		var is_front := i < 2
		var is_rear := i >= 2
		var wheel_forward := -global_transform.basis.z
		var wheel_right := global_transform.basis.x
		if is_front:
			wheel_forward = wheel_forward.rotated(Vector3.UP, steering_angle)
			wheel_right = wheel_right.rotated(Vector3.UP, steering_angle)
		wheel_forward = (wheel_forward - normal * wheel_forward.dot(normal)).normalized()
		wheel_right = (wheel_right - normal * wheel_right.dot(normal)).normalized()
		var lateral_speed := contact_velocity.dot(wheel_right)
		var longitudinal_speed := contact_velocity.dot(wheel_forward)
		var lateral_force := -lateral_speed * CORNERING_STIFFNESS
		var longitudinal_force := drive_force * 0.5 if is_rear else 0.0
		var brake_level := brake_input
		if is_rear and handbrake_input:
			brake_level = maxf(brake_level, 0.92)
		if absf(longitudinal_speed) > 0.45:
			longitudinal_force -= signf(longitudinal_speed) * brake_level * MAX_BRAKE_FORCE
		var grip := 1.82
		if is_rear and drift_condition:
			grip = 0.92 if handbrake_input else 1.12
		var max_tire_force := normal_force * grip
		var tire_force_length := Vector2(lateral_force, longitudinal_force).length()
		if tire_force_length > max_tire_force and tire_force_length > 0.001:
			var force_scale := max_tire_force / tire_force_length
			lateral_force *= force_scale
			longitudinal_force *= force_scale
		apply_force(wheel_right * lateral_force + wheel_forward * longitudinal_force, offset)

	if nitro_active:
		apply_central_force(-global_transform.basis.z * 620.0)
	apply_central_force(Vector3.DOWN * speed * speed * 0.30)
	apply_central_force(-linear_velocity * speed * 0.48)
	last_forward_speed = speed

func _update_visual_wheels(delta: float) -> void:
	var roll := last_forward_speed * delta / WHEEL_RADIUS
	for i in range(wheel_pivots.size()):
		var pivot := wheel_pivots[i]
		pivot.rotate_x(roll)
		if i < 2:
			pivot.rotation.y = steering_input * 0.34

func _update_effects() -> void:
	if is_ai:
		dust_particles.emitting = false
		spray_particles.emitting = false
		return
	var closest_track_distance := INF
	for track_point in track_points:
		closest_track_distance = minf(closest_track_distance, global_position.distance_to(track_point))
	var offroad := global_position.y < -0.5 or closest_track_distance > 11.0
	dust_particles.emitting = last_forward_speed > 8.0 and (drift_active or offroad)
	spray_particles.emitting = last_forward_speed > 9.0 and global_position.x > 340.0 and global_position.x < 880.0 and absf(global_position.z) < 225.0 and global_position.y < 1.2
