extends Node
## Ties the game together: showroom, menus, loading a circuit, racing, pause,
## results and the championship.

const Data := preload("res://scripts/data.gd")
const World := preload("res://scripts/world.gd")
const Race := preload("res://scripts/race.gd")
const CarLoader := preload("res://scripts/car_loader.gd")
const Career := preload("res://scripts/career.gd")
const GameAudio := preload("res://scripts/audio.gd")
const Touch := preload("res://scripts/touch.gd")
const Menu := preload("res://scripts/menu.gd")
const Perf := preload("res://scripts/perf.gd")
const Vfx := preload("res://scripts/vfx.gd")
const Terrain := preload("res://scripts/terrain.gd")
const ChaseCamera := preload("res://scripts/chase_camera.gd")
const MotionBlur := preload("res://scripts/motion_blur.gd")
const Driver := preload("res://scripts/ai.gd")
const Tour := preload("res://scripts/tour.gd")
const Guard := preload("res://scripts/terrain_guard.gd")
const RIVALS := 5

var career
var audio
var touch
var menu
var perf
var camera
var blur
var world
var race
var mode := "menu"
var cup_race := false
var shown_car := "mercedes"

var _showroom_car: Node3D
var _orbit := 0.6
var _after_finish := 0.0
var _autopilot
var _beep := 0
var _was_nitro := false
var _drift_base := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	career = Career.new()
	career.load_state()
	shown_car = career.state.car
	audio = GameAudio.new()
	add_child(audio)
	camera = ChaseCamera.new()
	add_child(camera)
	camera.current = true
	blur = MotionBlur.new()
	var compositor := Compositor.new()
	var effects: Array[CompositorEffect] = [blur]
	compositor.compositor_effects = effects
	camera.compositor = compositor
	perf = Perf.new()
	add_child(perf)
	var layer := CanvasLayer.new()
	add_child(layer)
	touch = Touch.new()
	touch.perf = perf
	touch.visible = false
	layer.add_child(touch)
	menu = Menu.new()
	menu.career = career
	layer.add_child(menu)
	menu.action.connect(_on_action)
	touch.pause_pressed.connect(pause)
	touch.camera_pressed.connect(func(): camera.next_view())
	# test-only: --plain=name,name switches parts of the renderer off
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--plain="):
			perf.disabled = arg.trim_prefix("--plain=").split(",")
			if perf.disabled.has("blur"):
				camera.compositor = null
			Vfx.effekseer_allowed = not perf.disabled.has("effekseer")
			Terrain.use_terrain3d = not perf.disabled.has("terrain")
			get_tree().node_added.connect(_plain_node)
	_apply_settings()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			# the tour wants to see Terrain3D fail, not to fall back quietly
			Guard.enabled = false
			var tour := Tour.new()
			add_child(tour)
			tour.run(self, arg.trim_prefix("--shots="))
			return
	show_home()

## test-only: finds out which part a software renderer cannot draw
func _plain_node(node: Node) -> void:
	var off: PackedStringArray = perf.disabled
	if (off.has("particles") and node is GPUParticles3D) or (off.has("decal") and node is Decal) \
			or (off.has("probe") and node is ReflectionProbe) or (off.has("occlusion") and node is OccluderInstance3D) \
			or (off.has("multimesh") and node is MultiMeshInstance3D):
		node.set_deferred("visible", false)
	elif off.has("shadows") and node is Light3D:
		node.set_deferred("shadow_enabled", false)
	elif node is WorldEnvironment:
		_plain_environment.call_deferred(node)

func _plain_environment(node: WorldEnvironment) -> void:
	if node.environment == null:
		return
	if perf.disabled.has("glow"):
		node.environment.glow_enabled = false
	if perf.disabled.has("fog"):
		node.environment.fog_enabled = false

func _apply_settings() -> void:
	var options: Dictionary = career.state.settings
	touch.settings = options
	audio.enabled = options.sound
	audio.music_on = options.music
	perf.blur_allowed = options.blur
	perf.set_preset(int(options.quality), int(options.fps))

func _clear() -> void:
	mode = "loading"
	get_tree().paused = false
	touch.begin(null)
	camera.follow(null, null)
	audio.silence()
	perf.attach(null, null)
	_showroom_car = null
	_autopilot = null
	for node in [race, world]:
		if node:
			remove_child(node)
			node.queue_free()
	race = null
	world = null

func load_world(map_id: String) -> void:
	_clear()
	menu.loading("جارٍ بناء حلبة " + Data.map(map_id).name + " …")
	await get_tree().process_frame
	await get_tree().process_frame
	world = World.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	world.build(map_id)
	print("world ", map_id, " built ", world.build_ms)
	world.terrain.set_camera(camera)
	perf.attach(world, blur)

func show_home() -> void:
	mode = "menu"
	if world == null or race != null:
		await load_world(career.state.map)
	mode = "menu"
	_show_car(shown_car)
	menu.home()

func _show_car(car_id: String) -> void:
	shown_car = car_id
	if _showroom_car:
		_showroom_car.get_parent().remove_child(_showroom_car)
		_showroom_car.queue_free()
	var visual := CarLoader.build(Data.car(car_id), Data.PAINTS[int(career.state.paint)], true)
	_showroom_car = visual.root
	world.add_child(_showroom_car)
	var s: float = 30.0
	var t: Vector3 = world.track.tangent_at(s)
	_showroom_car.global_transform = Transform3D(Basis.looking_at(t, Vector3.UP), world.track.at(s, 2.0) + Vector3(0, 0.49, 0))

func start_race(map_id: String) -> void:
	career.state.map = map_id
	career.save_state()
	await load_world(map_id)
	race = Race.new()
	race.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(race)
	var options: Dictionary = career.state.settings
	race.setup(world, career.tuned(career.state.car), int(career.state.paint), RIVALS, options.manual)
	camera.follow(race.player, world.terrain)
	menu.close()
	touch.begin(race)
	mode = "race"
	_after_finish = 0.0
	_beep = 0
	_drift_base = 0.0

func pause() -> void:
	if mode != "race":
		return
	mode = "paused"
	get_tree().paused = true
	audio.silence()
	audio.music(0.0)
	touch.begin(null)
	menu.pause()

func resume() -> void:
	get_tree().paused = false
	menu.close()
	touch.begin(race)
	mode = "race"

func _on_action(name_: String, value) -> void:
	audio.play("shift", 0.6)
	var options: Dictionary = career.state.settings
	match name_:
		"home":
			shown_car = career.state.car
			_show_car(shown_car)
			menu.home()
		"maps":
			menu.maps()
		"race":
			cup_race = false
			start_race(value)
		"championship":
			if not career.state.championship.active:
				career.championship_start()
			cup_race = true
			start_race(Data.MAPS[int(career.state.championship.round)].id)
		"garage":
			menu.garage(shown_car)
		"show_car":
			_show_car(value)
			menu.garage(value)
		"buy":
			if career.buy(value):
				audio.play("coin")
			menu.garage(value)
		"upgrade":
			if career.upgrade(value[0], value[1]):
				audio.play("coin")
			menu.garage(value[0])
		"paint":
			career.state.paint = value
			career.save_state()
			_show_car(shown_car)
			menu.garage(shown_car)
		"use_car":
			career.state.car = value
			career.save_state()
			menu.garage(value)
		"settings":
			menu.settings()
		"sensitivity":
			options.sensitivity = value
			career.save_state()
		"toggle":
			options[value] = not options[value]
			career.save_state()
			_apply_settings()
			menu.settings()
		"quality":
			options.quality = (int(options.quality) + 1) % 3
			career.save_state()
			_apply_settings()
			menu.settings()
		"fps":
			options.fps = 30 if int(options.fps) == 60 else 60
			career.save_state()
			_apply_settings()
			menu.settings()
		"resume":
			resume()
		"restart":
			get_tree().paused = false
			start_race(world.map_def.id)
		"quit_race":
			get_tree().paused = false
			shown_car = career.state.car
			show_home()
		"next_round":
			start_race(Data.MAPS[int(career.state.championship.round)].id)

func _finish() -> void:
	mode = "results"
	var place: int = race.player_place()
	var reward: int = career.finish(world.map_def.id, place, race.best_lap, race.player.drift_score)
	var next_label := ""
	var table: Array = []
	var names: Array = race.standings_names()
	if cup_race:
		career.championship_result(names)
		var standing: Array = career.standings()
		for i in range(standing.size()):
			table.append("%d.  %s — %d نقطة" % [i + 1, standing[i][0], standing[i][1]])
		if career.state.championship.active:
			next_label = "الجولة التالية"
		else:
			table.push_front("انتهت البطولة — البطل: %s" % standing[0][0])
	else:
		for i in range(names.size()):
			table.append("%d.  %s" % [i + 1, names[i]])
	touch.begin(null)
	menu.results(table, place, reward, race.best_lap, race.time, next_label)
	audio.play("coin")

func _events() -> void:
	for car in race.cars:
		var mine: bool = car == race.player
		for event in car.take_events():
			match event:
				"splash":
					world.vfx.splash(car.global_position + car.linear_velocity * 0.05 + Vector3(0, -0.2, 0))
					if mine:
						audio.play("splash")
						camera.shake(0.2)
				"hit":
					if mine:
						audio.play("hit")
						camera.shake(0.35)
						world.vfx.play("hit", car.global_position + Vector3(0, 0.4, 0), 0.3)
				"kick", "launch":
					if mine:
						world.vfx.play("kick", car.global_position, 0.25)
						touch.flash("ضربة كلتش!" if event == "kick" else "انطلاقة قوية!")
				"shift":
					if mine:
						audio.play("shift", 0.5)
				"drift":
					_drift_base = car.drift_score if mine else _drift_base
				"drift_end":
					if mine and car.drift_score - _drift_base > 40.0:
						touch.flash("دريفت رائع +%d" % int(car.drift_score - _drift_base))
				"reset":
					if mine:
						touch.flash("العودة إلى الحلبة")
	var player = race.player
	if player.nitro_active and not _was_nitro:
		world.vfx.play("nitro", player.global_transform * Vector3(0, 0, 2.8), 0.22)
	_was_nitro = player.nitro_active

func _process(delta: float) -> void:
	if world == null or mode == "loading":
		return
	if race == null:
		# showroom: the camera circles the parked car
		if _showroom_car:
			_orbit += delta * 0.16
			var at := _showroom_car.global_position
			var eye := at + Vector3(cos(_orbit) * 6.8, 1.5, sin(_orbit) * 6.8)
			# keep the car right of the menu column
			var side := (at - eye).cross(Vector3.UP).normalized()
			camera.fov = 52.0
			camera.look_at_from_position(eye, at - side * 1.7 + Vector3(0, 0.2, 0), Vector3.UP)
			world.follow(at, (at - eye).normalized(), delta)
		audio.music(0.45)
		return
	if mode == "paused":
		return
	_events()
	var player = race.player
	world.follow(player.global_position, -player.global_transform.basis.z, delta)
	audio.drive(player, player.throttle_input)
	audio.music(0.28)
	var number := ceili(race.countdown / race.COUNTDOWN * 3.0) if race.countdown > 0.0 else 0
	if number != _beep:
		_beep = number
		audio.play("go" if number == 0 else "beep")
	if race.finished:
		if _autopilot == null:
			# the car rolls on by itself once the flag has dropped
			_autopilot = Driver.new()
			_autopilot.setup(player, world.track, 0.0, 0.7)
			touch.begin(null)
		_after_finish += delta
		if _after_finish > 2.5 and mode == "race":
			_finish()

func _physics_process(delta: float) -> void:
	if _autopilot and race and not get_tree().paused:
		_autopilot.drive(delta, 0.0, 0.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if career:
			pause()
			career.save_state()
