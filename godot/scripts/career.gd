extends RefCounted
## Coins, unlocked cars, upgrades, championship points and settings, saved as JSON.

const Data := preload("res://scripts/data.gd")
const PATH := "user://save.json"
const UPGRADES := ["engine", "tyres", "nitro"]
const UPGRADE_PRICE := [600, 1400, 2600]
const REWARDS := [1500, 900, 600, 400, 250, 150]
const POINTS := [10, 7, 5, 3, 2, 1]

var path := PATH
var state := {
	"coins": 0,
	"owned": ["mercedes"],
	"car": "mercedes",
	"paint": 0,
	"map": "atlas",
	"upgrades": {},
	"best": {},
	"championship": {"round": 0, "points": {}, "active": false},
	"settings": {"sensitivity": 1.0, "manual": false, "music": true, "sound": true, "quality": 0, "fps": 60, "stats": false, "blur": true},
}

func load_state() -> void:
	if not FileAccess.file_exists(path):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return
	_merge(state, parsed)

func _merge(into: Dictionary, from: Dictionary) -> void:
	for key in from:
		if into.has(key) and into[key] is Dictionary and from[key] is Dictionary and not into[key].is_empty():
			_merge(into[key], from[key])
		elif not into.has(key) or typeof(into[key]) == typeof(from[key]) or (from[key] is float and into[key] is int):
			into[key] = int(from[key]) if into.get(key) is int else from[key]

func save_state() -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(state))

func level(car_id: String, part: String) -> int:
	return int(state.upgrades.get(car_id, {}).get(part, 0))

func upgrade(car_id: String, part: String) -> bool:
	var current := level(car_id, part)
	if current >= UPGRADE_PRICE.size() or state.coins < UPGRADE_PRICE[current]:
		return false
	state.coins -= UPGRADE_PRICE[current]
	if not state.upgrades.has(car_id):
		state.upgrades[car_id] = {}
	state.upgrades[car_id][part] = current + 1
	save_state()
	return true

func owns(car_id: String) -> bool:
	return state.owned.has(car_id)

func buy(car_id: String) -> bool:
	var spec := Data.car(car_id)
	if owns(car_id) or state.coins < spec.price:
		return false
	state.coins -= spec.price
	state.owned.append(car_id)
	save_state()
	return true

## the car's numbers including bought upgrades
func tuned(car_id: String) -> Dictionary:
	var spec := Data.car(car_id).duplicate()
	spec.torque *= 1.0 + 0.08 * level(car_id, "engine")
	spec.top *= 1.0 + 0.04 * level(car_id, "engine")
	spec.grip *= 1.0 + 0.05 * level(car_id, "tyres")
	spec.nitro *= 1.0 + 0.15 * level(car_id, "nitro")
	return spec

## records a finished race and returns the coins won
func finish(map_id: String, place: int, lap_time: float, drift_score: float) -> int:
	var reward: int = REWARDS[clampi(place - 1, 0, REWARDS.size() - 1)] + int(drift_score / 25.0)
	state.coins += reward
	if lap_time > 0.0 and (not state.best.has(map_id) or lap_time < state.best[map_id]):
		state.best[map_id] = lap_time
	save_state()
	return reward

func championship_start() -> void:
	state.championship = {"round": 0, "points": {}, "active": true}
	save_state()

## order is a list of driver names, winner first
func championship_result(order: Array) -> void:
	var cup: Dictionary = state.championship
	for i in range(order.size()):
		cup.points[order[i]] = int(cup.points.get(order[i], 0)) + POINTS[clampi(i, 0, POINTS.size() - 1)]
	cup.round = int(cup.round) + 1
	if cup.round >= Data.MAPS.size():
		cup.active = false
		var standing := standings()
		if not standing.is_empty() and standing[0][0] == "إلياس":
			state.coins += 3000
	save_state()

func standings() -> Array:
	var out: Array = []
	for name in state.championship.points:
		out.append([name, int(state.championship.points[name])])
	out.sort_custom(func(a, b): return a[1] > b[1])
	return out
