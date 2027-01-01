extends Node3D
## Assembles one circuit: sky, land, road, water, scenery and effects.

const Data := preload("res://scripts/data.gd")
const Track := preload("res://scripts/track.gd")
const Atmosphere := preload("res://scripts/atmosphere.gd")
const Terrain := preload("res://scripts/terrain.gd")
const Road := preload("res://scripts/road.gd")
const Water := preload("res://scripts/water.gd")
const Scenery := preload("res://scripts/scenery.gd")
const Vfx := preload("res://scripts/vfx.gd")
const City := preload("res://scripts/city/city_generator.gd")
const Trackside := preload("res://scripts/trackside.gd")

var map_def: Dictionary
var track
var atmosphere
var terrain
var road
var water
var scenery
var vfx
var city
var trackside
var probe: ReflectionProbe
var build_ms := {}
var _probe_anchor := Vector3(1.0e9, 0, 0)

func _timed(label: String, work: Callable) -> void:
	var start := Time.get_ticks_msec()
	work.call()
	build_ms[label] = Time.get_ticks_msec() - start

func build(map_id: String) -> void:
	map_def = Data.map(map_id)
	track = Track.new()
	track.build(map_def)
	atmosphere = Atmosphere.new()
	add_child(atmosphere)
	_timed("sky", func(): atmosphere.build(map_id))
	terrain = Terrain.new()
	add_child(terrain)
	_timed("terrain", func(): terrain.build(track, map_def))
	road = Road.new()
	add_child(road)
	_timed("road", func(): road.build(track, map_def))
	water = Water.new()
	add_child(water)
	water.set_environment(atmosphere.mirror_env)
	for range_def in map_def.water:
		water.add_ford(track, range_def)
	if map_id == "coast":
		water.add_sea(Terrain.SEA_LEVEL, 7000.0)
	if map_def.get("wet", false):
		water.set_road(road.material)
	if map_id == "neon":
		city = City.new()
		add_child(city)
		_timed("city", func(): city.build(track, "neon".hash()))
		print("city ", city.stats)
	scenery = Scenery.new()
	scenery.city = city
	add_child(scenery)
	_timed("scenery", func(): scenery.build(track, terrain, map_def))
	trackside = Trackside.new()
	trackside.city = city
	add_child(trackside)
	_timed("trackside", func(): trackside.build(track, map_def))
	vfx = Vfx.new()
	add_child(vfx)
	_timed("effects", func(): vfx.build(map_id))
	probe = ReflectionProbe.new()
	probe.size = Vector3(60, 30, 60)
	probe.max_distance = 90.0
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.enable_shadows = false
	probe.cull_mask = 0xFFFFF & ~(2 | 4)
	probe.intensity = 0.85
	add_child(probe)
	if map_id == "neon":
		set_night(0.95)

func set_night(value: float) -> void:
	atmosphere.set_night(value)
	scenery.set_night(atmosphere.night)
	if city:
		city.set_night(atmosphere.night)
	trackside.set_night(atmosphere.night)

## keeps reflections, lamp lights and weather around the viewer
func follow(focus: Vector3, forward: Vector3, delta: float) -> void:
	if focus.distance_squared_to(_probe_anchor) > 26.0 * 26.0:
		_probe_anchor = focus
		probe.global_position = focus + Vector3(0, 6, 0)
	atmosphere.tick(delta)
	trackside.tick(delta)
	scenery.update_lights(focus, delta)
	vfx.update(focus, forward)
