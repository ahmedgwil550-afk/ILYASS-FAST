extends Node3D
## One race: the grid, countdown, laps, positions and the nightfall.

const Data := preload("res://scripts/data.gd")
const Vehicle := preload("res://scripts/vehicle.gd")
const CarLoader := preload("res://scripts/car_loader.gd")
const Driver := preload("res://scripts/ai.gd")
const NAMES := ["ياسين", "سلمى", "مروان", "هبة", "آدم"]
const COUNTDOWN := 3.6

var world
var cars: Array = []
var names: Array[String] = []
var drivers: Array = []
var player
var laps := 2
var countdown := COUNTDOWN
var time := 0.0
var lap_start := 0.0
var best_lap := 0.0
var finished := false
var finish_order: Array[String] = []
var night := 0.0
var night_override := -1.0
var _laps_done: Array[int] = []
var _last_s: Array[float] = []
var _done: Array[bool] = []
var _counted := 0

func setup(world_ref, player_spec: Dictionary, paint: int, rivals: int, manual: bool) -> void:
	world = world_ref
	laps = world.map_def.laps
	var ids: Array = []
	for c in Data.CARS:
		ids.append(c.id)
	for i in range(rivals + 1):
		var is_player := i == rivals  # the player starts at the back
		var spec: Dictionary = player_spec if is_player else Data.car(ids[i % ids.size()])
		var tint: Color = Data.PAINTS[paint] if is_player else Data.PAINTS[(i + 1) % Data.PAINTS.size()]
		var car = Vehicle.new()
		car.setup(spec, world.track, is_player)
		car.manual_gearbox = manual and is_player
		var visual := CarLoader.build(spec, tint, is_player)
		car.add_child(visual.root)
		car.wheel_pivots = visual.wheel_pivots
		car.rain_light = world.map_def.get("wet", false)
		car.brake_material = visual.brake_material
		car.reverse_lamps = visual.reverse_lamps
		car.headlamps = visual.headlamps
		add_child(car)
		var row := i / 2
		var s: float = world.track.length - 12.0 - row * 8.5
		car.place(s, -3.2 if i % 2 == 0 else 3.2)
		world.vfx.attach(car, is_player)
		cars.append(car)
		names.append("إلياس" if is_player else NAMES[i % NAMES.size()])
		_laps_done.append(-1)
		_last_s.append(car.progress_s)
		_done.append(false)
		if is_player:
			player = car
		else:
			var driver = Driver.new()
			driver.setup(car, world.track, -3.2 if i % 2 == 0 else 3.2, 0.9 + 0.025 * i)
			drivers.append(driver)

## distance raced, negative until the start line is first crossed
func progress(index: int) -> float:
	return _laps_done[index] * world.track.length + _last_s[index]

func player_index() -> int:
	return cars.find(player)

func player_lap() -> int:
	return clampi(_laps_done[player_index()] + 1, 1, laps)

func order() -> Array:
	var list: Array = []
	for i in range(cars.size()):
		var finished_at := finish_order.find(names[i])
		var score := progress(i) if finished_at < 0 else 1.0e9 - finished_at
		list.append([score, i])
	list.sort_custom(func(a, b): return a[0] > b[0])
	var out: Array = []
	for entry in list:
		out.append(entry[1])
	return out

func player_place() -> int:
	return order().find(player_index()) + 1

func standings_names() -> Array:
	var out: Array = []
	for i in order():
		out.append(names[i])
	return out

## red lamps during the countdown; returns true on the tick the race starts
func _count(delta: float) -> bool:
	if countdown <= 0.0:
		return false
	countdown -= delta
	var lit := clampi(int((COUNTDOWN - countdown) / COUNTDOWN * 6.0), 0, 5)
	world.scenery.set_start_lights(lit, countdown <= 0.0)
	if countdown <= 0.0:
		for car in cars:
			car.frozen_start = false
		return true
	return false

func _physics_process(delta: float) -> void:
	_count(delta)
	if countdown > 0.0:
		return
	time += delta
	if time > 3.0:
		world.scenery.set_start_lights(0, false)
	var length: float = world.track.length
	var p := player_index()
	for i in range(cars.size()):
		var s: float = cars[i].progress_s
		if _last_s[i] > length * 0.75 and s < length * 0.25:
			_laps_done[i] += 1
			if i == p and _laps_done[i] >= 1:
				var lap := time - lap_start
				lap_start = time
				best_lap = lap if best_lap <= 0.0 else minf(best_lap, lap)
		elif _last_s[i] < length * 0.25 and s > length * 0.75:
			_laps_done[i] -= 1
		_last_s[i] = s
		if not _done[i] and _laps_done[i] >= laps:
			_done[i] = true
			finish_order.append(names[i])
			if i == p:
				finished = true
	var index := 0
	for i in range(cars.size()):
		if cars[i] == player:
			continue
		drivers[index].drive(delta, progress(p), progress(i))
		index += 1
	_update_night(p)

## daylight at the start, sunset halfway, full dark for the last stretch
func _update_night(p: int) -> void:
	var done := clampf(progress(p) / (laps * world.track.length), 0.0, 1.0)
	if world.map_def.id == "neon":
		night = lerpf(0.78, 1.0, smoothstep(0.0, 0.6, done))
	elif world.map_def.id == "rain":
		night = lerpf(0.0, 0.2, done)  # a grey day that slowly darkens
	else:
		night = smoothstep(0.22, 0.78, done)
	if night_override >= 0.0:
		night = night_override
	world.set_night(night)
	for car in cars:
		car.set_headlights(night > 0.42)
