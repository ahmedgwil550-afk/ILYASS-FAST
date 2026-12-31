extends RefCounted
## Fills every block with building footprints that stay clear of the circuit.

const Grid := preload("res://scripts/city/city_grid.gd")
const Districts := preload("res://scripts/city/district_system.gd")

const ROAD_CLEARANCE := 8.0   # from the race road edge to any wall

static func _lots(area: Rect2, split: int) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var size := area.size / float(split)
	for i in range(split):
		for j in range(split):
			out.append(Rect2(area.position + Vector2(i, j) * size, size))
	return out

## every part of the outline, sampled closely, is far enough from the road
static func clear_of_circuit(area: Rect2, field) -> bool:
	var need: float = field.half_width + ROAD_CLEARANCE
	var nx := int(ceil(area.size.x / 6.0))
	var ny := int(ceil(area.size.y / 6.0))
	for i in range(nx + 1):
		for j in range(ny + 1):
			if i > 0 and i < nx and j > 0 and j < ny and (i % 2 == 1 or j % 2 == 1):
				continue
			var p := area.position + area.size * Vector2(float(i) / nx, float(j) / ny)
			if field.distance(p, need + 1.0) < need:
				return false
	return true

static func build(field, seed_value: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array[Dictionary] = []
	for i in range(-Grid.HALF, Grid.HALF):
		for j in range(-Grid.HALF, Grid.HALF):
			var block := Vector2i(i, j)
			var district := Districts.of_block(block)
			var spec: Dictionary = Districts.DISTRICTS[district]
			var split: int = spec.split
			for lot in _lots(Grid.block_interior(block), split):
				if _place(out, lot, spec, district, block, field, rng):
					continue
				# the circuit cuts this lot: try smaller pieces of it
				for piece in _lots(lot, 2):
					_place(out, piece, spec, district, block, field, rng)
	return out

static func _place(out: Array[Dictionary], lot: Rect2, spec: Dictionary, district: String, block: Vector2i, field, rng: RandomNumberGenerator) -> bool:
	var inset: Vector2 = spec.inset
	var gap := rng.randf_range(inset.x, inset.y)
	gap = minf(gap, minf(lot.size.x, lot.size.y) * 0.2)
	var area := lot.grow(-gap)
	if area.size.x < 9.0 or area.size.y < 9.0:
		return false
	if not clear_of_circuit(area, field):
		return false
	var height: Vector2 = spec.height
	var tall := rng.randf()
	out.append({
		"footprint": area, "height": lerpf(height.x, height.y, tall * tall), "district": district,
		"style": spec.style, "block": block, "seed": rng.randf(), "hue": rng.randf(), "lit": rng.randf_range(0.25, 0.65),
	})
	return true
