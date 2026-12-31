extends Node
## Test-only: started with `-- --shots=DIR`. Drives every map by itself, saves
## screenshots and prints timings, so CI can check the game really renders.

const Data := preload("res://scripts/data.gd")
const Driver := preload("res://scripts/ai.gd")

var game
var folder := ""
var driver

func run(main, out_dir: String) -> void:
	game = main
	folder = out_dir
	DirAccess.make_dir_recursive_absolute(folder)
	game.career.path = folder.path_join("save.json")
	game.perf.enabled = false
	_tour()

func _wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await get_tree().physics_frame
		left -= get_physics_process_delta_time()

func _shot(name_: String) -> void:
	for i in range(3):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(folder.path_join(name_ + ".png"))
	if name_.ends_with("_2_driving"):
		# an all-black road means something failed to draw, so say it loudly
		var light := _brightness(image)
		print("BRIGHTNESS ", name_, " ", snappedf(light, 0.001))
		if light < 0.012:
			print("BLACK FRAME ", name_)
	print("SHOT ", name_, "  ", game.perf.report(), "  draw_calls=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "  tris=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))

## average light of the road area just ahead of the car
func _brightness(image: Image) -> float:
	var sum := 0.0
	var samples := 0
	for y in range(int(image.get_height() * 0.5), int(image.get_height() * 0.72), 6):
		for x in range(int(image.get_width() * 0.22), int(image.get_width() * 0.72), 6):
			sum += image.get_pixel(x, y).get_luminance()
			samples += 1
	return sum / maxi(samples, 1)

func _physics_process(delta: float) -> void:
	if driver and game.race:
		var car = game.race.player
		if not car.frozen_start:
			driver.drive(delta, 0.0, 0.0)

## looks at the city from above and from its streets, to check by eye that
## roads join up and everything stands on the ground
func _city_views() -> void:
	var city = game.world.city
	var views := {}
	views["8_city_above"] = [Vector3(0, 520, 640), Vector3(0, 0, 40)]
	views["9_city_roofs"] = [Vector3(330, 120, 330), Vector3(0, 10, 0)]
	for key in city.network.stubs:
		var v: Vector4i = key
		var at := Vector2(v.x, v.y) * 88.0
		var ahead := Vector2(v.z, v.w)
		var reach: Vector2 = city.network.stubs[key].road
		if minf(reach.x, reach.y) > 40.0:
			var end := at + ahead * (minf(reach.x, reach.y) + 9.0)
			views["10_junction"] = [Vector3(end.x, 4.5, end.y), Vector3(at.x, 1.0, at.y)]
			views["11_street"] = [Vector3(at.x, 2.2, at.y), Vector3(at.x + ahead.x * 40.0, 3.0, at.y + ahead.y * 40.0)]
			break
	var eye := Camera3D.new()
	eye.far = 4000.0
	eye.fov = 62.0
	add_child(eye)
	game.touch.visible = false
	var env: Environment = game.world.atmosphere.env
	var volumetric: bool = env.volumetric_fog_enabled
	for night in [0.35, 1.0]:
		game.race.night_override = night
		for label in views:
			eye.look_at_from_position(views[label][0], views[label][1], Vector3.UP)
			eye.current = true
			game.world.terrain.set_camera(eye)
			# from high up the mist would hide whether the streets join
			var high: bool = views[label][0].y > 100.0
			env.fog_enabled = not high
			env.volumetric_fog_enabled = volumetric and not high
			await _wait(0.4)
			await _shot("neon_%s_%s" % [label, "dusk" if night < 0.5 else "night"])
	env.fog_enabled = true
	env.volumetric_fog_enabled = volumetric
	game.touch.visible = true
	game.camera.current = true
	game.world.terrain.set_camera(game.camera)
	eye.queue_free()

func _tour() -> void:
	await get_tree().process_frame
	await game.show_home()
	await _wait(0.6)
	await _shot("00_menu")
	game.menu.garage("mercedes")
	for c in Data.CARS:
		game._show_car(c.id)
		game.menu.garage(c.id)
		await _wait(0.3)
		await _shot("01_garage_" + c.id)
	for m in Data.MAPS:
		await game.start_race(m.id)
		var race = game.race
		driver = Driver.new()
		driver.setup(race.player, game.world.track, 0.0, 1.0)
		game.touch.active = true
		race.countdown = 0.3
		await _wait(0.2)
		await _shot(m.id + "_1_grid")
		await _wait(3.5)
		await _shot(m.id + "_2_driving")
		var track = game.world.track
		var spots := {"3_water": float(m.water[0][0]) - 0.004, "4_scenery": 0.4}
		if not m.ice.is_empty():
			spots["5_ice"] = float(m.ice[0]) + 0.03
		if not m.canyon.is_empty():
			spots["6_canyon"] = float(m.canyon[0][0]) + 0.04
		for label in spots:
			var s: float = spots[label] * track.length
			race.player.place(s, 0.0)
			race.player.linear_velocity = track.tangent_at(s) * 30.0
			game.camera.follow(race.player, game.world.terrain)
			await _wait(1.1)
			await _shot(m.id + "_" + label)
		race.night_override = 1.0
		race.player.throttle_input = 1.0
		await _wait(1.0)
		await _shot(m.id + "_7_night")
		if m.id == "neon":
			await _city_views()
		print("state ", m.id, " speed=", race.player.speed, " gear=", race.player.gear, " grounded=", race.player.grounded, " surface=", race.player.surface)
		driver = null
	print("TOUR COMPLETE")
	get_tree().quit()
