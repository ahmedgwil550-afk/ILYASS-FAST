extends SceneTree

const PlayerCar = preload("res://scripts/player_car.gd")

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

	for frame in range(120):
		await physics_frame

	var player: PlayerCar = game.player
	var start_point: Vector3 = game.track_data.points[0]
	var height_above_track := player.global_position.y - start_point.y
	var grounded_wheels := 0
	var total_load := 0.0
	for load_value in player.wheel_normal_loads:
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

	# Dynamic longitudinal test: throttle must accelerate the chassis through
	# the four tire contact patches, not simply spin the visual model.
	Input.action_press("accelerate")
	for frame in range(180):
		await physics_frame
	Input.action_release("accelerate")
	var driven_speed := player.linear_velocity.length()
	var driven_distance := player.global_position.distance_to(start_point)
	if driven_speed < 5.0 or driven_distance < 3.0:
		push_error("VEHICLE_RUNTIME_TEST: tire/drivetrain forces failed to propel vehicle (speed=%.2f, distance=%.2f)" % [driven_speed, driven_distance])
		quit(1)
		return
	if player.engine_rpm <= 950.0:
		push_error("VEHICLE_RUNTIME_TEST: engine RPM did not respond to throttle load")
		quit(1)
		return

	# Braking test: service brake must materially reduce vehicle speed.
	Input.action_press("brake")
	for frame in range(120):
		await physics_frame
	Input.action_release("brake")
	var braked_speed := player.linear_velocity.length()
	if braked_speed >= driven_speed * 0.88:
		push_error("VEHICLE_RUNTIME_TEST: brakes failed to reduce speed (before=%.2f after=%.2f)" % [driven_speed, braked_speed])
		quit(1)
		return

	# Sequential transmission must feed the selected gear state.
	var old_gear := player.get_gear()
	player.shift_gear(1)
	if player.get_gear() != mini(old_gear + 1, 6):
		push_error("VEHICLE_RUNTIME_TEST: manual gear shift did not change transmission state")
		quit(1)
		return

	print("VEHICLE_RUNTIME_TEST: PASS height=%.3f grounded=%d load=%.1f accel=%.2f brake=%.2f gear=%d" % [
		height_above_track, grounded_wheels, total_load, driven_speed, braked_speed, player.get_gear()
	])
	quit(0)
