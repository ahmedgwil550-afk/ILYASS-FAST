extends RefCounted
## Distance from any point to the race circuit, from a small spatial hash.

const CELL := 32.0

var half_width := 8.0
var _cells := {}

func _init(track) -> void:
	half_width = track.HALF_WIDTH
	var points: PackedVector3Array = track.points
	for p in points:
		var key := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
		var list: PackedVector2Array = _cells.get(key, PackedVector2Array())
		list.append(Vector2(p.x, p.z))
		_cells[key] = list

## distance to the circuit centre line, never more than `reach`
func distance(p: Vector2, reach: float = 40.0) -> float:
	var best := reach * reach
	for gx in range(floori((p.x - reach) / CELL), floori((p.x + reach) / CELL) + 1):
		for gz in range(floori((p.y - reach) / CELL), floori((p.y + reach) / CELL) + 1):
			var list: PackedVector2Array = _cells.get(Vector2i(gx, gz), PackedVector2Array())
			for q in list:
				var d: float = p.distance_squared_to(q)
				if d < best:
					best = d
	return sqrt(best)
