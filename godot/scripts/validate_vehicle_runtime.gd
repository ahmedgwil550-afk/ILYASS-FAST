extends SceneTree

func _initialize() -> void:
	call_deferred("_run_vehicle_runtime_test")

func _run_vehicle_runtime_test() -> void:
	var scene_resource := load("res://scenes/main.tscn") as PackedScene
	if scene_resource == null:
		push_error("VEHICLE_RUNTIME_TEST: main scene failed to load")
		quit(1)
		return
	var game := scene_resource.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame

	# Invoke the same start path as the Garage UI and wait for its 3-2-1-GO.
	await game._on_start_requested("coast", "mercedes")
	if game.player == null or not game.race_started:
		push_error("VEHICLE_RUNTIME_TEST: race did not reach active state")
		quit(1)
		return

	for frame in range(240):
		await physics_frame

	var player: RigidBody3D = game.player
	var start_point: Vector3 = game.track_data.points[0]
	var height_above_track := player.global_position.y - start_point.y
	var loads: Array = player.wheel_normal_loads
	var grounded_wheels := 0
	var total_load := 0.0
	for load_value in loads:
		if float(load_value) > 80.0:
			grounded_wheels += 1
			total_load += float(load_value)

	if height_above_track < 0.05 or height_above_track > 2.2:
		push_error("VEHICLE_RUNTIME_TEST: chassis height is outside the stable start window: %.3f" % height_above_track)
		quit(1)
		return
	if grounded_wheels < 3:
		push_error("VEHICLE_RUNTIME_TEST: fewer than three wheels carry load: %d" % grounded_wheels)
		quit(1)
		return
	if total_load < player.mass * 5.5 or total_load > player.mass * 15.0:
		push_error("VEHICLE_RUNTIME_TEST: suspension load is outside expected static range: %.1f" % total_load)
		quit(1)
		return
	if player.global_position.y < -5.0:
		push_error("VEHICLE_RUNTIME_TEST: car fell below the track")
		quit(1)
		return

	print("VEHICLE_RUNTIME_TEST: PASS height=%.3f grounded_wheels=%d total_load=%.1f" % [height_above_track, grounded_wheels, total_load])
	quit(0)
