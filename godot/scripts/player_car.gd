extends RigidBody3D

const VehicleMaterials = preload("res://scripts/vehicle_materials.gd")
const TireModel = preload("res://scripts/vehicle_tire_model.gd")
const PowertrainModel = preload("res://scripts/vehicle_powertrain.gd")
const Aerodynamics = preload("res://scripts/vehicle_aerodynamics.gd")
const SurfaceDatabase = preload("res://scripts/vehicle_surface_database.gd")
const VehicleProfiles = preload("res://scripts/vehicle_physics_profiles.gd")

const REST_LENGTH := 0.28
const SUSPENSION_TRAVEL := 0.34
const WHEEL_INERTIA := 1.42
const HANDBRAKE_TORQUE := 3100.0
const MAX_SPEED_MPS := 88.0
const AIR_DRAG_EXTRA := 0.0
const WATER_SURFACE_LAYER := 2

var is_ai := false
var track_points: Array[Vector3] = []
var track_theme := "coast"
var car_model_path := "res://assets/vehicles/mercedes_benz_amg_gt3_red_bull.glb"
var physics_profile: Dictionary = VehicleProfiles.resolve(car_model_path)
var wheel_radius := 0.355
var wheelbase := 2.78
var track_width := 1.92
var spring_rate := 36000.0
var damper_rate := 4600.0
var front_anti_roll_rate := 9200.0
var rear_anti_roll_rate := 7600.0
var front_steer_max := 0.55
var brake_front_bias := 0.67
var brake_torque_max := 3950.0
var steering_input := 0.0
var throttle_input := 0.0
var external_controls_enabled := false
var external_steering_input := 0.0
var external_throttle_input := 0.0
var external_brake_input := 0.0
var external_clutch_input := false
var external_handbrake_input := false
var external_nitro_input := false
var brake_input := 0.0
var clutch_input := false
var handbrake_input := false
var nitro_active := false
var drift_active := false
var powertrain = PowertrainModel.new()
var engine_rpm := 950.0
var front_axle_drive_torque := 0.0
var rear_axle_drive_torque := 0.0
var wheel_angular_speeds: Array[float] = [0.0, 0.0, 0.0, 0.0]
var wheel_compressions: Array[float] = [0.0, 0.0, 0.0, 0.0]
var wheel_normal_loads: Array[float] = [0.0, 0.0, 0.0, 0.0]
var wheel_contacts: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var wheel_surface_grip: Array[float] = [1.0, 1.0, 1.0, 1.0]
var tyre_temperatures: Array[float] = [78.0, 78.0, 78.0, 78.0]
var tyre_wear: Array[float] = [0.0, 0.0, 0.0, 0.0]
var brake_temperatures: Array[float] = [80.0, 80.0, 80.0, 80.0]
var abs_pressure_scale: Array[float] = [1.0, 1.0, 1.0, 1.0]
var abs_active := false
var traction_control_active := false
var weather_wetness := 0.0
var wind_velocity := Vector3.ZERO
var water_surface_y := 0.35
var water_submerged_fraction := 0.0
var wheel_rays: Array[RayCast3D] = []
var wheel_pivots: Array[Node3D] = []
var visual_wheels_spin_on_x := false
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
var wheel_rotation_angles: Array[float] = [0.0, 0.0, 0.0, 0.0]

func configure(points: Array[Vector3], ai_mode: bool = false, theme: String = "coast", model_path: String = "res://assets/vehicles/mercedes_benz_amg_gt3_red_bull.glb") -> void:
	track_points = points
	is_ai = ai_mode
	track_theme = theme
	car_model_path = model_path
	physics_profile = VehicleProfiles.resolve(model_path)
	powertrain.configure(physics_profile)
	wheel_radius = float(physics_profile["wheel_radius"])
	wheelbase = float(physics_profile["wheelbase"])
	track_width = float(physics_profile["track_width"])
	spring_rate = float(physics_profile["spring_rate"])
	damper_rate = float(physics_profile["damper_rate"])
	front_anti_roll_rate = float(physics_profile["front_anti_roll"])
	rear_anti_roll_rate = float(physics_profile["rear_anti_roll"])
	front_steer_max = float(physics_profile["max_steer"])
	brake_front_bias = float(physics_profile["brake_front_bias"])
	brake_torque_max = float(physics_profile["brake_torque_max"])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	mass = float(physics_profile["mass"])
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = physics_profile["center_of_mass"]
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
	box.size = physics_profile["chassis_size"]
	collision.shape = box
	collision.position = Vector3(0.0, 0.34, 0.0)
	var physics_material := PhysicsMaterial.new()
	physics_material.friction = 0.35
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
		visual_wheels_spin_on_x = false
		_setup_visual_wheel_pivots(visual)
	else:
		visual_wheels_spin_on_x = true
		_setup_fbx_visual_wheel_pivots(visual)

func _setup_fbx_visual_wheel_pivots(visual: Node3D) -> void:
	# FBX car assets use +Z as forward and +X as the wheel axle.
	# Detect the four wheel assemblies by their authored mesh names,
	# group adjacent rim/tyre pieces by position, then rotate each assembly.
	var groups: Array[Dictionary] = []
	var meshes := visual.find_children("*", "MeshInstance3D", true, false)
	for candidate in meshes:
		var mesh_node := candidate as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null:
			continue
		var label := mesh_node.name.to_lower()
		if "wheelbrake" in label or "brake" in label or "caliper" in label or "disc" in label:
			continue
		var is_wheel_part := "wheel" in label or "tyre" in label or "tire" in label or "rim speedline" in label
		if not is_wheel_part:
			continue
		var mesh_aabb := mesh_node.get_aabb()
		var center_world := mesh_node.global_transform * mesh_aabb.get_center()
		var center_local := visual.to_local(center_world)
		print("FBX_WHEEL_CANDIDATE|vehicle=", car_model_path.get_file(), "|mesh=", mesh_node.name, "|center=", center_local, "|size=", mesh_aabb.size, "|basis_scale=", mesh_node.global_transform.basis.get_scale())
		if absf(center_local.y) > 1.25 or absf(center_local.z) < 0.45:
			print("FBX_WHEEL_REJECTED|vehicle=", car_model_path.get_file(), "|mesh=", mesh_node.name, "|center=", center_local)
			continue
		var group_index := -1
		for i in range(groups.size()):
			var existing_center: Vector3 = groups[i]["center"]
			if existing_center.distance_to(center_local) < 0.48:
				group_index = i
				break
		if group_index < 0:
			groups.append({"center": center_local, "meshes": [mesh_node], "count": 1})
		else:
			var group: Dictionary = groups[group_index]
			var count: int = int(group["count"])
			group["center"] = ((group["center"] as Vector3) * float(count) + center_local) / float(count + 1)
			var mesh_group: Array = group["meshes"]
			mesh_group.append(mesh_node)
			group["meshes"] = mesh_group
			group["count"] = count + 1
			groups[group_index] = group

	# Normalize three-part FBX exports: two single-side wheel meshes plus
	# one wide centreline mesh containing the paired tyres on the other axle.
	if groups.size() == 3:
		var centreline_index := -1
		var side_indices: Array[int] = []
		for i in range(groups.size()):
			var center: Vector3 = groups[i]["center"]
			if absf(center.x) < 0.25:
				centreline_index = i
			else:
				side_indices.append(i)
		if centreline_index >= 0 and side_indices.size() == 2:
			var left_index := side_indices[0]
			var right_index := side_indices[1]
			var left_center: Vector3 = groups[left_index]["center"]
			var right_center: Vector3 = groups[right_index]["center"]
			if left_center.x > right_center.x:
				var swap_index := left_index
				left_index = right_index
				right_index = swap_index
			var ordered_groups: Array[Dictionary] = []
			ordered_groups.append(groups[left_index])
			ordered_groups.append(groups[right_index])
			ordered_groups.append(groups[centreline_index])
			groups = ordered_groups
		else:
			groups.sort_custom(func(a, b):
				var ac: Vector3 = a["center"]
				var bc: Vector3 = b["center"]
				if absf(ac.z - bc.z) > 0.25:
					return ac.z > bc.z
				return ac.x < bc.x
			)
	else:
		# Four separate wheel meshes: sort by axle then side.
		groups.sort_custom(func(a, b):
			var ac: Vector3 = a["center"]
			var bc: Vector3 = b["center"]
			if absf(ac.z - bc.z) > 0.25:
				return ac.z > bc.z
			return ac.x < bc.x
		)
	if groups.size() > 4:
		groups.resize(4)
	for i in range(groups.size()):
		var group: Dictionary = groups[i]
		var pivot := Node3D.new()
		pivot.name = "Wheel_Pivot_%d" % i
		pivot.position = group["center"]
		visual.add_child(pivot)
		wheel_pivots.append(pivot)
		for mesh_node in group["meshes"]:
			(mesh_node as MeshInstance3D).reparent(pivot, true)

	# The third group is a combined axle mesh that carries two tyres. Both
	# rear physics wheels drive the same visual pivot at their average omega.
	if groups.size() == 3 and wheel_pivots.size() == 3:
		var centreline: Vector3 = groups[2]["center"]
		if absf(centreline.x) < 0.25:
			wheel_pivots.append(wheel_pivots[2])
	print("FBX_WHEEL_SUMMARY|vehicle=", car_model_path.get_file(), "|groups=", groups.size(), "|pivots=", wheel_pivots.size())
	if wheel_pivots.size() != 4:
		push_warning("Detected %d physical wheel pivots for %s; expected four." % [wheel_pivots.size(), car_model_path])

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
			tyre_mesh.top_radius = wheel_radius
			tyre_mesh.bottom_radius = wheel_radius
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
	var half_track := track_width * 0.5
	var front_axle := -wheelbase * 0.52
	var rear_axle := wheelbase * 0.48
	var wheel_specs := [
		{"name": "Front_Left", "pos": Vector3(-half_track, -0.035, front_axle)},
		{"name": "Front_Right", "pos": Vector3(half_track, -0.035, front_axle)},
		{"name": "Rear_Left", "pos": Vector3(-half_track, -0.035, rear_axle)},
		{"name": "Rear_Right", "pos": Vector3(half_track, -0.035, rear_axle)}
	]
	for spec in wheel_specs:
		var ray := RayCast3D.new()
		ray.name = "%s_Suspension_Ray" % spec.name
		ray.position = spec.pos
		ray.target_position = Vector3(0, -(REST_LENGTH + wheel_radius + 0.18), 0)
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
	volume.position.y = -0.55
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
	return powertrain.gear

func shift_gear(direction: int) -> void:
	powertrain.shift_gear(direction)

func set_physics_inputs(steer: float, throttle: float, brake: float, clutch: bool = false, handbrake: bool = false, nitro: bool = false) -> void:
	external_controls_enabled = true
	external_steering_input = clampf(steer, -1.0, 1.0)
	external_throttle_input = clampf(throttle, 0.0, 1.0)
	external_brake_input = clampf(brake, 0.0, 1.0)
	external_clutch_input = clutch
	external_handbrake_input = handbrake
	external_nitro_input = nitro

func clear_physics_input_override() -> void:
	external_controls_enabled = false

func set_weather_conditions(wetness: float, wind: Vector3 = Vector3.ZERO) -> void:
	weather_wetness = clampf(wetness, 0.0, 1.0)
	wind_velocity = wind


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
	if external_controls_enabled:
		steering_input = external_steering_input
		throttle_input = external_throttle_input
		brake_input = external_brake_input
		clutch_input = external_clutch_input
		handbrake_input = external_handbrake_input
		nitro_active = external_nitro_input and throttle_input > 0.1 and not clutch_input
		return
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
	var rear_average_rpm := ((wheel_angular_speeds[2] + wheel_angular_speeds[3]) * 0.5) * 60.0 / TAU
	var front_average_rpm := ((wheel_angular_speeds[0] + wheel_angular_speeds[1]) * 0.5) * 60.0 / TAU
	var front_share := float(physics_profile["front_drive_share"])
	var driven_average_rpm := lerpf(rear_average_rpm, front_average_rpm, front_share)
	var result: Dictionary = powertrain.simulate(delta, driven_average_rpm, throttle_input, clutch_input)
	engine_rpm = float(result["engine_rpm"])
	front_axle_drive_torque = float(result["front_axle_torque"])
	rear_axle_drive_torque = float(result["rear_axle_torque"])
	if nitro_active:
		front_axle_drive_torque *= 1.32
		rear_axle_drive_torque *= 1.32

func _apply_wheel_forces(delta: float) -> void:
	var speed := linear_velocity.length()
	var speed_factor := clampf(speed / 62.0, 0.0, 1.0)
	var steering_angle := steering_input * lerpf(front_steer_max, 0.17, speed_factor)
	var drift_condition := speed > 8.0 and absf(steering_input) > 0.2 and (handbrake_input or brake_input > 0.62)
	drift_active = drift_condition
	abs_active = false
	traction_control_active = false

	var compression_sum := 0.0
	var grounded_count := 0
	var rear_left_torque := 0.0
	var rear_right_torque := 0.0
	# Limited-slip differential: bias torque away from the faster-spinning rear wheel.
	var rear_delta := wheel_angular_speeds[2] - wheel_angular_speeds[3]
	var rear_diff_bias := clampf(0.5 - rear_delta * 0.018, 0.36, 0.64)
	var front_delta := wheel_angular_speeds[0] - wheel_angular_speeds[1]
	var front_diff_bias := clampf(0.5 - front_delta * 0.018, 0.36, 0.64)
	rear_left_torque = rear_axle_drive_torque * rear_diff_bias
	rear_right_torque = rear_axle_drive_torque * (1.0 - rear_diff_bias)
	var front_left_torque := front_axle_drive_torque * front_diff_bias
	var front_right_torque := front_axle_drive_torque * (1.0 - front_diff_bias)

	for i in range(wheel_rays.size()):
		var ray := wheel_rays[i]
		ray.force_raycast_update()
		if not ray.is_colliding():
			wheel_compressions[i] = 0.0
			wheel_normal_loads[i] = 0.0
			continue

		var contact := ray.get_collision_point()
		var normal := ray.get_collision_normal().normalized()
		var offset: Vector3 = contact - global_position
		var contact_velocity := linear_velocity + angular_velocity.cross(offset)
		var suspension_length := ray.global_position.distance_to(contact) - wheel_radius
		var compression := clampf(REST_LENGTH - suspension_length, 0.0, SUSPENSION_TRAVEL)
		var compression_speed := contact_velocity.dot(normal)
		var spring_force := spring_rate * compression
		var damper_force := damper_rate * compression_speed
		var bump_stop := 0.0
		if compression > REST_LENGTH * 0.88:
			bump_stop = pow((compression - REST_LENGTH * 0.88) * 18.0, 2.0) * 4200.0
		var normal_load := clampf(spring_force - damper_force + bump_stop, 0.0, 28000.0)
		wheel_compressions[i] = compression
		wheel_normal_loads[i] = normal_load
		wheel_contacts[i] = contact
		compression_sum += compression
		grounded_count += 1
		if normal_load <= 40.0:
			continue
		apply_force(normal * normal_load, offset)

		var is_front := i < 2
		var wheel_steer := 0.0
		if is_front and absf(steering_angle) > 0.001:
			var turn_radius := wheelbase / maxf(absf(tan(steering_angle)), 0.001)
			var inner_angle := atan(wheelbase / maxf(turn_radius - track_width * 0.5, 0.25))
			var outer_angle := atan(wheelbase / (turn_radius + track_width * 0.5))
			wheel_steer = signf(steering_angle) * (inner_angle if ((steering_angle > 0.0 and i == 1) or (steering_angle < 0.0 and i == 0)) else outer_angle)

		var wheel_forward := -global_transform.basis.z
		var wheel_right := global_transform.basis.x
		if is_front:
			wheel_forward = wheel_forward.rotated(Vector3.UP, -wheel_steer)
			wheel_right = wheel_right.rotated(Vector3.UP, -wheel_steer)
		wheel_forward = (wheel_forward - normal * wheel_forward.dot(normal)).normalized()
		wheel_right = (wheel_right - normal * wheel_right.dot(normal)).normalized()
		var longitudinal_speed := contact_velocity.dot(wheel_forward)
		var lateral_speed := contact_velocity.dot(wheel_right)

		var surface: Dictionary = SurfaceDatabase.resolve(ray.get_collider(), weather_wetness)
		var surface_mu := float(surface["mu"])
		var wetness := float(surface["wetness"])
		var surface_sensitivity := float(surface.get("wet_sensitivity", 1.0))
		var tyre_temperature_factor := clampf(1.03 - absf(tyre_temperatures[i] - 88.0) / 185.0, 0.64, 1.03)
		var tyre_wear_factor := 1.0 - tyre_wear[i] * 0.30
		var hydroplane_factor := clampf((absf(longitudinal_speed) - 18.0) / 28.0, 0.0, 0.58) * wetness * surface_sensitivity
		surface_mu *= tyre_temperature_factor * tyre_wear_factor * (1.0 - hydroplane_factor)
		wheel_surface_grip[i] = surface_mu

		var slip_ratio := TireModel.slip_ratio(wheel_angular_speeds[i], wheel_radius, longitudinal_speed)
		var slip_angle := atan2(-lateral_speed, maxf(absf(longitudinal_speed), 1.8))
		var drive_torque := 0.0
		if i == 0:
			drive_torque = front_left_torque
		elif i == 1:
			drive_torque = front_right_torque
		elif i == 2:
			drive_torque = rear_left_torque
		else:
			drive_torque = rear_right_torque

		var brake_torque := (brake_torque_max * brake_front_bias) * brake_input if is_front else (brake_torque_max * (1.0 - brake_front_bias)) * brake_input
		if not is_front and handbrake_input:
			brake_torque = maxf(brake_torque, HANDBRAKE_TORQUE)
		var brake_fade := clampf(1.0 - maxf(0.0, brake_temperatures[i] - 520.0) * 0.0011, 0.56, 1.0)
		brake_torque *= brake_fade
		if brake_input > 0.02 and not handbrake_input and slip_ratio < -0.16:
			abs_pressure_scale[i] = move_toward(abs_pressure_scale[i], 0.34, delta * 7.5)
			abs_active = true
		else:
			abs_pressure_scale[i] = move_toward(abs_pressure_scale[i], 1.0, delta * 3.8)
		brake_torque *= abs_pressure_scale[i]

		var traction_factor := 1.0
		if drive_torque > 0.1 and slip_ratio > 0.20:
			traction_factor = clampf(1.0 - (slip_ratio - 0.20) * 2.1, 0.12, 1.0)
			traction_control_active = true
		drive_torque *= traction_factor

		var effective_wetness := wetness * surface_sensitivity
		var body_up := global_transform.basis.y.normalized()
		var camber_angle := atan2(wheel_right.dot(normal), maxf(body_up.dot(normal), 0.1))
		var tyre: Dictionary = TireModel.evaluate(normal_load, slip_ratio, slip_angle, surface_mu, effective_wetness, camber_angle)
		var longitudinal_force := float(tyre["longitudinal"])
		var lateral_force := float(tyre["lateral"])
		var rolling_force := float(surface["rolling"]) * normal_load
		if absf(longitudinal_speed) > 0.2:
			longitudinal_force -= signf(longitudinal_speed) * rolling_force

		apply_force(wheel_forward * longitudinal_force + wheel_right * lateral_force, offset)

		# Tire carcass temperature and tread wear respond to slip work; brakes
		# heat under braking and cool through airflow.
		var slip_energy_rate := absf(longitudinal_force * (wheel_angular_speeds[i] * wheel_radius - longitudinal_speed)) + absf(lateral_force * lateral_speed)
		var tyre_cooling := 0.28 + speed * 0.018
		tyre_temperatures[i] = clampf(tyre_temperatures[i] + (slip_energy_rate * 0.000035 - tyre_cooling) * delta, 25.0, 165.0)
		tyre_wear[i] = clampf(tyre_wear[i] + slip_energy_rate * delta * 0.00000000016, 0.0, 1.0)
		var brake_heat := brake_torque * absf(wheel_angular_speeds[i]) * 0.000012
		var brake_cooling := 0.42 + speed * 0.014
		brake_temperatures[i] = clampf(brake_temperatures[i] + (brake_heat - brake_cooling) * delta, 20.0, 950.0)

		# Wheel rotational inertia couples drivetrain torque, braking torque,
		# and road force. This is what makes wheelspin and lockup emerge naturally.
		var brake_sign := signf(wheel_angular_speeds[i])
		if absf(wheel_angular_speeds[i]) < 0.8 and brake_torque > 0.0:
			brake_sign = signf(longitudinal_speed)
		var net_wheel_torque := drive_torque - brake_sign * brake_torque - longitudinal_force * wheel_radius
		wheel_angular_speeds[i] += (net_wheel_torque / WHEEL_INERTIA) * delta
		if brake_torque > 0.0 and absf(wheel_angular_speeds[i]) < 0.4 and absf(longitudinal_speed) < 0.6:
			wheel_angular_speeds[i] = 0.0

	# Anti-roll bars transfer load between left/right suspension units on each axle.
	_apply_anti_roll_bar(0, 1, front_anti_roll_rate)
	_apply_anti_roll_bar(2, 3, rear_anti_roll_rate)

	# Water is solved at four wheel/chassis sample points. Each submerged
	# sample contributes buoyancy at its own offset and hydrodynamic drag.
	water_submerged_fraction = 0.0
	var active_water_area: Area3D = null
	for area in water_sensor.get_overlapping_areas():
		if area.has_meta("water_surface"):
			active_water_area = area as Area3D
			break
	if active_water_area != null:
		var base_surface_y := float(active_water_area.get_meta("water_surface_y")) if active_water_area.has_meta("water_surface_y") else water_surface_y
		var water_origin: Vector3 = active_water_area.get_meta("water_origin") if active_water_area.has_meta("water_origin") else active_water_area.global_position
		var wave_time := float(Time.get_ticks_msec()) * 0.001
		var total_submersion := 0.0
		for i in range(wheel_rays.size()):
			var wheel_center := wheel_rays[i].global_position - global_transform.basis.y * (REST_LENGTH + wheel_radius * 0.52)
			var water_local := wheel_center - water_origin
			var wave_a := sin(water_local.x * 0.035 + wave_time * 0.38) * cos(water_local.z * 0.026 - wave_time * 0.266)
			var wave_b := sin((water_local.x + water_local.z) * 0.045 - wave_time * 0.18)
			var local_surface_y := base_surface_y + (wave_a + wave_b * 0.35) * 0.09
			var tyre_bottom_y := wheel_center.y - wheel_radius
			var submersion := clampf((local_surface_y - tyre_bottom_y) / maxf(wheel_radius * 2.0, 0.1), 0.0, 1.0)
			total_submersion += submersion
			var wheel_buoyancy := mass * 9.8 * 0.26 * 1.04 * submersion
			var buoyancy_offset: Vector3 = wheel_center - global_position
			apply_force(Vector3.UP * wheel_buoyancy, buoyancy_offset)
		water_submerged_fraction = total_submersion / float(maxi(wheel_rays.size(), 1))
	if water_submerged_fraction > 0.0:
		var water_drag := 1.2 + water_submerged_fraction * 6.0
		apply_central_force(-linear_velocity * water_drag)
		throttle_input *= 1.0 - water_submerged_fraction * 0.72
		brake_input = maxf(brake_input, water_submerged_fraction * 0.3)

	# Aerodynamic drag, downforce and lateral aerodynamic stability use
	# velocity relative to the moving air mass.
	Aerodynamics.apply_to(self, linear_velocity - wind_velocity, -global_transform.basis.z, physics_profile)
	last_speed = speed

func _apply_anti_roll_bar(left_index: int, right_index: int, stiffness: float) -> void:
	if wheel_normal_loads[left_index] <= 40.0 or wheel_normal_loads[right_index] <= 40.0:
		return
	var difference := wheel_compressions[left_index] - wheel_compressions[right_index]
	var force := difference * stiffness
	var left_offset: Vector3 = wheel_contacts[left_index] - global_position
	var right_offset: Vector3 = wheel_contacts[right_index] - global_position
	apply_force(Vector3.UP * force, left_offset)
	apply_force(Vector3.DOWN * force, right_offset)

func _update_visual_wheels(delta: float) -> void:
	for i in range(wheel_rotation_angles.size()):
		wheel_rotation_angles[i] = wrapf(wheel_rotation_angles[i] + wheel_angular_speeds[i] * delta, -TAU * 1000.0, TAU * 1000.0)
	for i in range(wheel_pivots.size()):
		var pivot := wheel_pivots[i]
		if i > 0 and wheel_pivots[i - 1] == pivot:
			continue
		var visual_angle := wheel_rotation_angles[i]
		var shared_count := 1
		for j in range(i + 1, wheel_pivots.size()):
			if wheel_pivots[j] == pivot:
				visual_angle += wheel_rotation_angles[j]
				shared_count += 1
		visual_angle /= float(shared_count)
		if visual_wheels_spin_on_x:
			pivot.rotation.x = visual_angle
		else:
			pivot.rotation.z = visual_angle
		if i < 2:
			pivot.rotation.y = -steering_input * lerpf(front_steer_max, 0.17, clampf(last_speed / 62.0, 0.0, 1.0))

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
	spray_particles.emitting = last_speed > 5.0 and water_submerged_fraction > 0.04
	skid_particles.emitting = last_speed > 13.0 and drift_active and not spray_particles.emitting
