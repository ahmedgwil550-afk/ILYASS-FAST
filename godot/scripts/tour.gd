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
	print("SHOT ", name_, "  ", game.perf.report(), "  draw_calls=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "  tris=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))

func _physics_process(delta: float) -> void:
	if driver and game.race:
		var car = game.race.player
		if not car.frozen_start:
			driver.drive(delta, 0.0, 0.0)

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
		print("state ", m.id, " speed=", race.player.speed, " gear=", race.player.gear, " grounded=", race.player.grounded, " surface=", race.player.surface)
		driver = null
	print("TOUR COMPLETE")
	get_tree().quit()
