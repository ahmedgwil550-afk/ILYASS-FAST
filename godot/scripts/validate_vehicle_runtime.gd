extends SceneTree

const PlayerCar = preload("res://scripts/player_car.gd")
const CircuitBuilder = preload("res://scripts/circuit_builder.gd")
const TrackEnvironment = preload("res://scripts/track_environment.gd")

func _initialize() -> void:
	call_deferred("_run_full_physics_suite")

func _run_full_physics_suite() -> void:
	var scene_resource := load("res://scenes/main.tscn") as PackedScene
	if scene_resource == null:
		push_error("VEHICLE_RUNTIME_TEST: main scene failed to load")
		quit(1)
		return

	for vehicle_id in ["mercedes", "bugatti", "ford"]:
		Input.action_release("accelerate")
		Input.action_release("brake")
		Input.action_release("steer_left")
		Input.action_release("steer_right")
		var game := scene_resource.instantiate()
		root.add_child(game)
		await process_frame
		await process_frame

		# Use the real Garage -> race start path for each vehicle.
		await game._on_start_requested("coast", vehicle_id)
		if game.player == null or not game.race_started:
			push_error("VEHICLE_RUNTIME_TEST: %s did not reach active race state" % vehicle_id)
			quit(1)
			return

		for frame in range(120):
			await physics_frame

		var player: PlayerCar = game.player
		var start_point: Vector3 = game.track_data.points[0]
		var start_position: Vector3 = player.global_position
		var height_above_track := player.global_position.y - start_point.y
		var grounded_wheels := 0
		var total_load := 0.0
		for load_value in player.wheel_normal_loads:
			if float(load_value) > 80.0:
				grounded_wheels += 1
				total_load += float(load_value)

		if height_above_track < 0.05 or height_above_track > 2.2:
			push_error("VEHICLE_RUNTIME_TEST: %s chassis height unstable: %.3f" % [vehicle_id, height_above_track])
			quit(1)
			return
		if grounded_wheels < 3:
			push_error("VEHICLE_RUNTIME_TEST: %s has fewer than three loaded wheels: %d" % [vehicle_id, grounded_wheels])
			quit(1)
			return
		if total_load < player.mass * 5.5 or total_load > player.mass * 15.0:
			push_error("VEHICLE_RUNTIME_TEST: %s suspension load out of range: %.1f" % [vehicle_id, total_load])
			quit(1)
			return

		# Straight, collision-backed asphalt runway isolates braking physics
		# from cornering and prevents the car leaving the curved racing line.
		var runway := StaticBody3D.new()
		runway.name = "Runtime_Physics_Test_Runway"
		runway.collision_layer = 1
		runway.collision_mask = 1
		runway.set_meta("surface_type", "asphalt")
		runway.set_meta("surface_grip", 1.18)
		runway.set_meta("rolling_resistance", 0.014)
		var runway_shape := CollisionShape3D.new()
		var runway_box := BoxShape3D.new()
		runway_box.size = Vector3(56.0, 0.5, 300.0)
		runway_shape.shape = runway_box
		runway.add_child(runway_shape)
		var race_forward := -player.global_transform.basis.z.normalized()
		var runway_center := start_point + race_forward * 70.0 + Vector3.UP * (0.14 - 0.25)
		runway.global_transform = Transform3D(Basis(Vector3.UP, player.global_rotation.y), runway_center)
		game.add_child(runway)
		await physics_frame

		# Dynamic longitudinal test: throttle must accelerate the chassis
		# through four real wheel/tire contact patches.
		player.linear_velocity = Vector3.ZERO
		player.angular_velocity = Vector3.ZERO
		player.set_physics_inputs(0.0, 1.0, 0.0)
		for frame in range(120):
			await physics_frame
		player.set_physics_inputs(0.0, 0.0, 0.0)
		var driven_speed := player.linear_velocity.length()
		var driven_forward_speed := player.linear_velocity.dot(race_forward)
		var driven_distance := player.global_position.distance_to(start_position)
		if driven_speed < 5.0 or driven_forward_speed < 4.0 or driven_distance < 3.0:
			push_error("VEHICLE_RUNTIME_TEST: %s did not accelerate on runway (speed=%.2f forward=%.2f distance=%.2f)" % [vehicle_id, driven_speed, driven_forward_speed, driven_distance])
			quit(1)
			return
		if player.engine_rpm <= 950.0:
			push_error("VEHICLE_RUNTIME_TEST: %s engine RPM did not respond to throttle" % vehicle_id)
			quit(1)
			return

		# Apply service brakes with the throttle explicitly at zero.
		player.set_physics_inputs(0.0, 0.0, 1.0)
		for frame in range(120):
			await physics_frame
		var braked_speed := player.linear_velocity.length()
		var braked_forward_speed := player.linear_velocity.dot(race_forward)
		var brake_wheel_rotation := player.wheel_angular_speeds.duplicate()
		player.set_physics_inputs(0.0, 0.0, 0.0)
		if braked_speed >= driven_speed * 0.82 or braked_forward_speed >= driven_forward_speed * 0.82:
			push_error("VEHICLE_RUNTIME_TEST: %s service brakes failed on runway (before=%.2f forward=%.2f after=%.2f forward_after=%.2f omega=%s)" % [vehicle_id, driven_speed, driven_forward_speed, braked_speed, braked_forward_speed, str(brake_wheel_rotation)])
			quit(1)
			return
		var old_gear: int = player.get_gear()
		player.shift_gear(1)
		if player.get_gear() != mini(old_gear + 1, 6):
			push_error("VEHICLE_RUNTIME_TEST: %s manual gearbox failed to shift" % vehicle_id)
			quit(1)
			return

		print("VEHICLE_RUNTIME_TEST: PASS car=%s height=%.3f grounded=%d load=%.1f accel=%.2f brake=%.2f gear=%d" % [
			vehicle_id, height_above_track, grounded_wheels, total_load, driven_speed, braked_speed, player.get_gear()
		])
		game.queue_free()
		await process_frame

	# Test world collision and surface assemblies on every circuit theme.
	for theme_id in ["coast", "atlas", "neon", "desert"]:
		var world_root := Node3D.new()
		root.add_child(world_root)
		var circuit := CircuitBuilder.new()
		var track_data: Dictionary = circuit.build(world_root, theme_id)
		var environment := TrackEnvironment.new()
		environment.name = "World_Environment_Geometry"
		world_root.add_child(environment)
		environment.build(track_data.points, theme_id)

		var required_nodes := [
			"Road_Collision",
			"Trackside_Barrier_Collision"
		]
		for node_name in required_nodes:
			var node := world_root.get_node_or_null(node_name)
			if not (node is StaticBody3D) or node.find_children("*", "CollisionShape3D", true, false).is_empty():
				push_error("WORLD_PHYSICS_TEST: %s missing physical collision for %s" % [theme_id, node_name])
				quit(1)
				return

		if environment.get_node_or_null("Terrain_Height_Collision") == null:
			push_error("WORLD_PHYSICS_TEST: %s terrain collision missing" % theme_id)
			quit(1)
			return
		if environment.get_node_or_null("Mountain_Collision_00") == null:
			push_error("WORLD_PHYSICS_TEST: %s mountain collision missing" % theme_id)
			quit(1)
			return

		var theme_collision_name := ""
		match theme_id:
			"coast":
				theme_collision_name = "Palm_Trunk_Collisions"
				if environment.get_node_or_null("Coastal_Water_Physics_Area") == null:
					push_error("WORLD_PHYSICS_TEST: coastal water volume missing")
					quit(1)
					return
			"atlas":
				theme_collision_name = "Pine_Trunk_Collisions"
			"neon":
				theme_collision_name = "Neon_Building_Collisions"
			"desert":
				theme_collision_name = "Desert_Rock_Collisions"

		var obstacle_body := environment.get_node_or_null(theme_collision_name)
		if not (obstacle_body is StaticBody3D) or obstacle_body.find_children("*", "CollisionShape3D", true, false).is_empty():
			push_error("WORLD_PHYSICS_TEST: %s obstacle collision missing (%s)" % [theme_id, theme_collision_name])
			quit(1)
			return

		print("WORLD_PHYSICS_TEST: PASS theme=%s road+terrain+mountains+obstacles" % theme_id)
		world_root.queue_free()
		await process_frame

	print("VEHICLE_AND_WORLD_PHYSICS_SUITE: PASS")
	quit(0)
