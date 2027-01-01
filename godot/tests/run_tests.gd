extends SceneTree
## Headless checks: driving rules, circuit geometry, the car on Jolt physics,
## touch steering, saving, and that every map and car really builds.

const Data := preload("res://scripts/data.gd")
const Track := preload("res://scripts/track.gd")
const Drive := preload("res://scripts/drive_math.gd")
const Vehicle := preload("res://scripts/vehicle.gd")
const CarLoader := preload("res://scripts/car_loader.gd")
const Career := preload("res://scripts/career.gd")
const Touch := preload("res://scripts/touch.gd")
const World := preload("res://scripts/world.gd")
const Race := preload("res://scripts/race.gd")
const CityChecks := preload("res://tests/city_checks.gd")
const Menu := preload("res://scripts/menu.gd")
const Guard := preload("res://scripts/terrain_guard.gd")

var failures := 0
var checks := 0

func check(ok: bool, label: String, detail = "") -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS  " if ok else "FAIL  "), label, "  ", detail)

func _initialize() -> void:
	_run()

func _run() -> void:
	await process_frame
	Guard.enabled = false
	check(ProjectSettings.get_setting("physics/3d/physics_engine") == "Jolt Physics", "Jolt Physics is the 3D engine")
	for name_ in ["Terrain3D", "VoxelBuffer", "VoxelMesherTransvoxel", "EffekseerEmitter3D"]:
		check(ClassDB.class_exists(name_), "add-on class " + name_)
	_drive_rules()
	_circuits()
	CityChecks.run(check)
	_saving()
	_steering()
	await _screen_layout()
	_terrain_guard()
	_cars()
	await _physics()
	await _maps()
	print("RESULT: %d failures of %d checks" % [failures, checks])
	CarLoader.clear_cache()
	quit(1 if failures > 0 else 0)

func _drive_rules() -> void:
	check(Drive.tire_curve(0.16) > 0.9 and Drive.tire_curve(0.9) < Drive.tire_curve(0.16), "tyre grip peaks then falls (drift)")
	var gear := 1
	var hold := 0.0
	for i in range(20):
		var r := Drive.reverse_logic(gear, 0.0, 0.0, 1.0, hold)
		gear = r.gear
		hold = r.hold
	check(gear == 1, "a short brake tap does not select reverse")
	for i in range(30):
		var r := Drive.reverse_logic(gear, 0.0, 0.0, 1.0, hold)
		gear = r.gear
		hold = r.hold
	check(gear == -1, "holding the brake while stopped selects reverse")
	var back := Drive.reverse_logic(-1, 0.0, 1.0, 0.0, 0.0)
	check(back.gear == 1, "gas leaves reverse")
	check(Drive.auto_shift(2, 7700.0) == 3 and Drive.auto_shift(3, 3000.0) == 2, "automatic shifting")

func _circuits() -> void:
	for m in Data.MAPS:
		var track = Track.new()
		track.build(m)
		var n: int = track.count()
		check(track.length > 3000.0, m.id + " lap is long", "%.0f m" % track.length)
		check(track.points[0].distance_to(track.points[n - 1]) < Track.STEP * 2.0, m.id + " loop is closed")
		var error := 0.0
		for k in range(40):
			var s: float = track.length * k / 40.0 + 1.3
			var d := (k % 5 - 2) * 2.5
			var p: Dictionary = track.project(track.at(s, d))
			var along := absf(p.s - fposmod(s, track.length))
			error = maxf(error, maxf(minf(along, track.length - along), absf(p.d - d)))
		check(error < 2.5, m.id + " projection is accurate", "%.2f m" % error)
		var closest := 1.0e9
		for i in range(0, n, 3):
			for j in range(i + 40, n, 3):
				if n - j + i < 40:
					continue
				closest = minf(closest, track.points[i].distance_to(track.points[j]))
		check(closest > Track.HALF_WIDTH * 3.0, m.id + " road never crosses itself", "%.0f m" % closest)

func _saving() -> void:
	var career = Career.new()
	career.path = "user://test_save.json"
	career.state.coins = 5000
	check(career.upgrade("mercedes", "engine"), "buying an upgrade")
	check(career.buy("ford"), "buying a car")
	var again = Career.new()
	again.path = career.path
	again.load_state()
	check(again.owns("ford") and again.level("mercedes", "engine") == 1 and again.state.coins == career.state.coins, "career survives a save and load")
	check(again.tuned("mercedes").torque > Data.car("mercedes").torque, "upgrades change the car")
	DirAccess.remove_absolute(career.path)

func _steering() -> void:
	var touch = Touch.new()
	touch._wheel = Vector2(200, 400)
	var c := Vector2(200, 400)
	check(touch.wheel_target(c, c) == 0.0, "wheel centre is straight")
	check(touch.wheel_target(c, c + Vector2(45, 0)) > 0.4, "sliding right steers right at once")
	check(touch.wheel_target(c, c - Vector2(45, 0)) < -0.4, "sliding left steers left at once")
	check(touch.wheel_target(c + Vector2(80, 0), c + Vector2(80, 0)) > 0.8, "touching the right side steers right")
	var rim := c + Vector2(80, 0)
	check(touch.wheel_target(rim, rim + Vector2(0, 30)) > touch.wheel_target(rim, rim - Vector2(0, 30)), "rolling the rim turns the wheel")
	touch.free()

## the dashboard once collapsed into the top-left corner; keep it full screen
func _screen_layout() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var hud = Touch.new()
	var menu = Menu.new()
	layer.add_child(hud)
	layer.add_child(menu)
	await process_frame
	var screen: Vector2 = hud.get_viewport_rect().size
	check(screen != Vector2.ZERO and hud.size.is_equal_approx(screen), "the dashboard covers the whole screen", "%s of %s" % [hud.size, screen])
	check(menu.size.is_equal_approx(screen), "menus cover the whole screen", str(menu.size))
	hud.size = Vector2(1280, 592)
	hud._layout()
	var map_box := Rect2(hud.minimap_centre() - Vector2.ONE * Touch.MAP_R, Vector2.ONE * Touch.MAP_R * 2.0)
	var covered: Array = []
	for key in hud._rects:
		if hud._rects[key].intersects(map_box):
			covered.append(key)
	check(covered.is_empty(), "the map is clear of every button", str(covered))
	var clashing: Array = []
	var keys: Array = hud._rects.keys()
	for i in range(keys.size()):
		for j in range(i + 1, keys.size()):
			if hud._rects[keys[i]].intersects(hud._rects[keys[j]]):
				clashing.append("%s+%s" % [keys[i], keys[j]])
	check(clashing.is_empty(), "no two buttons overlap", str(clashing))
	for kind in ["gas", "brake", "clutch"]:
		var path := Touch.pedal_path(kind, hud._rects[kind])
		var inside: bool = path.size() > 12
		for point in path:
			inside = inside and hud._rects[kind].grow(0.5).has_point(point)
		check(inside, kind + " pedal outline stays in its button", "%d points" % path.size())
	var gauge: Rect2 = hud.dial_rect()
	var under: Array = []
	for key in hud._rects:
		if hud._rects[key].intersects(gauge):
			under.append(key)
	check(under.is_empty(), "the tachometer is clear of every button", str(under))
	var bottle := Touch.bottle_shape(Vector2.ZERO, 54.0)
	check(not Geometry2D.triangulate_polygon(bottle).is_empty(), "the nitro bottle can be filled")
	layer.queue_free()

func _terrain_guard() -> void:
	check(Guard.decide("", "1") == [true, "trying:1"], "first start tries Terrain3D")
	check(Guard.decide("ok:1", "1") == [true, "ok:1"], "a device that drew it keeps it")
	check(Guard.decide("trying:1", "1") == [false, "failed:1"], "a start that never finished falls back")
	check(Guard.decide("failed:1", "1") == [false, "failed:1"], "and stays on the fallback")
	check(Guard.decide("failed:1", "2") == [true, "trying:2"], "an update tries again")

func _cars() -> void:
	for spec in Data.CARS:
		check(ResourceLoader.exists(spec.model), spec.id + " model was imported")
		var visual := CarLoader.build(spec, Color.WHITE, true)
		var wheels := 0
		for pivot in visual.wheel_pivots:
			if pivot != null:
				wheels += 1
		check(wheels == 4, spec.id + " has four separate spinning wheels", "%d" % wheels)
		var body: Node3D = visual.root.get_node("Body")
		var box := CarLoader._bounds(body, visual.root)
		check(absf(box.size.z - CarLoader.LENGTH) < 0.7 and box.size.x < 3.0, spec.id + " is car sized and points forward", str(box.size))
		var depths: Array = CarLoader._cache[spec.id].lamp_z
		var placed := true
		for i in range(depths.size()):
			var side: float = CarLoader.LAMP_SPOTS[i].z
			placed = placed and float(depths[i]) * side > 0.9 and float(depths[i]) * side < CarLoader.LENGTH * 0.5 + 0.05
		check(placed, spec.id + " lamps sit on the front and back of the body", str(depths))
		visual.root.free()

func _step(seconds: float) -> void:
	for i in range(int(seconds * Engine.physics_ticks_per_second)):
		await physics_frame

func _physics() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000, 2, 4000)
	shape.shape = box
	shape.position = Vector3(0, -1, 0)
	floor_body.add_child(shape)
	root.add_child(floor_body)
	var track = Track.new()
	track.build(Data.map("neon"))
	var car = Vehicle.new()
	car.setup(Data.car("mercedes"), track, true)
	root.add_child(car)
	car.place(100.0, 0.0)
	car.frozen_start = false
	await _step(1.0)
	check(car.grounded == 4, "rests on four wheels", "grounded=%d y=%.2f" % [car.grounded, car.global_position.y])
	check(absf(car.global_position.y - 0.45) < 0.12, "ride height", "%.3f" % car.global_position.y)

	car.throttle_input = 1.0
	await _step(3.0)
	check(car.speed > 22.0, "accelerates", "%.1f m/s gear %d" % [car.speed, car.gear])

	car.place(100.0, 0.0)
	await _step(0.3)
	car.throttle_input = 0.6
	await _step(1.5)
	var right_before: Vector3 = car.global_transform.basis.x
	car.steer_input = 1.0
	await _step(0.6)
	var turned: float = (-car.global_transform.basis.z).dot(right_before)
	check(turned > 0.2, "steering right turns right, quickly", "%.2f" % turned)
	check(car.global_transform.basis.y.y > 0.95, "stays upright in a corner")
	car.steer_input = -1.0
	await _step(1.2)
	car.steer_input = 0.0
	await _step(0.3)

	car.place(100.0, 0.0)
	await _step(0.2)
	car.throttle_input = 1.0
	await _step(2.5)
	var top: float = car.speed
	car.throttle_input = 0.0
	car.brake_input = 1.0
	await _step(1.2)
	check(car.speed < top * 0.5, "brakes", "%.1f -> %.1f" % [top, car.speed])
	await _step(3.0)
	check(car.gear == -1 and car.forward_speed < -1.0, "keeps braking to reverse", "gear %d v %.1f" % [car.gear, car.forward_speed])
	car.brake_input = 0.0
	car.throttle_input = 1.0
	await _step(2.0)
	check(car.gear >= 1 and car.forward_speed > 1.0, "gas drives forward again")

	car.place(100.0, 0.0)
	await _step(0.3)
	await _step(2.5)
	car.steer_input = 0.7
	car.handbrake_input = true
	var drifted := false
	var spun := 0.0
	for i in range(int(1.2 * Engine.physics_ticks_per_second)):
		await physics_frame
		drifted = drifted or car.drifting
		spun = maxf(spun, absf(car.slip_angle))
	check(drifted, "handbrake starts a drift", "max slip %.2f" % spun)
	check(spun < 1.4, "a drift does not become a full spin", "max slip %.2f" % spun)
	car.handbrake_input = false
	car.steer_input = 0.0
	await _step(1.5)
	check(absf(car.slip_angle) < 0.15, "grip comes back after the drift", "%.2f" % car.slip_angle)

	car.place(100.0, 0.0)
	await _step(0.2)
	car.throttle_input = 1.0
	await _step(2.0)
	car.clutch_input = true
	await _step(0.5)
	check(car.rpm > 6500.0, "clutch lets the engine rev free", "%.0f" % car.rpm)
	car.take_events()
	car.clutch_input = false
	await _step(0.1)
	check(car.take_events().has("kick"), "releasing the clutch gives a kick")
	var charge: float = car.nitro
	car.nitro_input = true
	await _step(0.8)
	check(car.nitro < charge and car.nitro_input, "nitro burns its charge")
	car.queue_free()
	floor_body.queue_free()
	await process_frame

func _maps() -> void:
	for m in Data.MAPS:
		var start := Time.get_ticks_msec()
		var world = World.new()
		root.add_child(world)
		world.build(m.id)
		print("      ", m.id, " build ms ", world.build_ms, " total ", Time.get_ticks_msec() - start, "  trees ", world.scenery.tree_count, "  rocks ", world.scenery.rock_count)
		check(world.scenery.tree_count > 100, m.id + " has its forest")
		if m.id == "neon":
			check(world.city != null and world.city.stats.buildings > 300 and world.city.stats.colliders > 20, "neon builds its city", str(world.city.stats))
		check(world.terrain.terrain != null, m.id + " terrain uses Terrain3D")
		check((world.water.road_material != null) == m.get("wet", false), m.id + " road mirrors only when wet")
		if m.id == "rain":
			check(world.trackside.boards > 100, "rain circuit has its advertising boards", str(world.trackside.boards))
		if m.id == "neon":
			check(world.trackside.boards > 10 and world.trackside.bridges >= 4 and world.trackside.holograms.size() == 3,
				"neon has billboards, footbridges and holograms", "%d %d" % [world.trackside.boards, world.trackside.bridges])
		var race = Race.new()
		root.add_child(race)
		race.setup(world, Data.car("mercedes"), 0, 5, false)
		race.countdown = 0.05
		var player = race.player
		# let the rivals' driver steer the player too
		var driver = load("res://scripts/ai.gd").new()
		driver.setup(player, world.track, 0.0, 1.0)
		for i in range(int(5.0 * Engine.physics_ticks_per_second)):
			if not player.frozen_start:
				driver.drive(1.0 / Engine.physics_ticks_per_second, 0.0, 0.0)
			await physics_frame
		var on_road := 0
		var moving := 0
		for car in race.cars:
			if car.grounded >= 3 and absf(car.lateral) < Track.HALF_WIDTH + 2.0 and car.global_transform.basis.y.y > 0.8:
				on_road += 1
			if car.speed > 8.0:
				moving += 1
		check(on_road >= 5, m.id + " cars stay on the road", "%d of 6" % on_road)
		check(moving >= 5, m.id + " cars are racing", "%d of 6" % moving)
		# drive through the first ford
		var s: float = float(m.water[0][0]) * world.track.length - 20.0
		player.place(s, 0.0)
		player.linear_velocity = world.track.tangent_at(s) * 25.0
		player.take_events()
		var splashed := false
		for i in range(int(2.0 * Engine.physics_ticks_per_second)):
			driver.drive(1.0 / Engine.physics_ticks_per_second, 0.0, 0.0)
			await physics_frame
			splashed = splashed or player.events.has("splash")
		check(splashed, m.id + " entering the ford splashes")
		race.queue_free()
		world.queue_free()
		await process_frame
		await process_frame
