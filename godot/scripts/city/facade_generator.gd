extends RefCounted
## Turns a footprint into the boxes that make one building: walls, tower,
## roof rim, rooftop plant, entrance canopy and neon sign.

const Grid := preload("res://scripts/city/city_grid.gd")

const BASE := -0.6   # walls start below the ground so nothing ever floats

static func _part(kind: String, area: Rect2, bottom: float, top: float, data: Color) -> Dictionary:
	var centre := area.get_center()
	return {"kind": kind, "center": Vector3(centre.x, (bottom + top) * 0.5, centre.y),
		"size": Vector3(area.size.x, top - bottom, area.size.y), "data": data}

static func build(building: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var area: Rect2 = building.footprint
	var height: float = building.height
	var style: int = building.style
	var chance: float = building.seed
	var data: Color = Color(style / 4.0, building.lit, building.hue, chance)
	var roof := height
	var top := area
	if style == 0:
		# podium with a slimmer tower standing on it
		var podium := 9.0 + chance * 5.0
		out.append(_part("body", area, BASE, podium, data))
		top = area.grow(-minf(area.size.x, area.size.y) * 0.17)
		out.append(_part("body", top, podium - 0.2, height, data))
		out.append(_part("rim", area.grow(0.35), podium, podium + 0.5, data))
	else:
		out.append(_part("body", area, BASE, height, data))
	out.append(_part("rim", top.grow(0.3), roof - 0.1, roof + 0.7, data))
	# plant rooms, water tanks and vents on the roof
	var units := 2 if style == 3 else 1
	for k in range(units):
		var size := top.size * (0.18 + 0.1 * fposmod(chance * (7.0 + k), 1.0))
		var at := top.position + top.size * Vector2(0.2 + 0.4 * k, 0.25 + 0.3 * fposmod(chance * 13.0 + k, 1.0))
		out.append(_part("roof", Rect2(at, size), roof - 0.1, roof + 1.6 + chance * 2.0, data))
	# entrance on one of the four faces
	var face := int(chance * 997.0) % 4
	var normal: Vector2 = [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)][face]
	var half := area.size * 0.5
	var edge := area.get_center() + normal * half
	var width := Vector2(1.4, 6.0) if normal.x != 0.0 else Vector2(6.0, 1.4)
	out.append(_part("canopy", Rect2(edge + normal * 0.6 - width * 0.5, width), 3.5, 3.8, data))
	# vertical neon sign beside the entrance
	if style == 1 or (style == 2 and chance > 0.6):
		var along := Vector2(absf(normal.y), absf(normal.x))
		var spot := edge + normal * 0.35 + along * (area.size.dot(along) * 0.3)
		var thin := Vector2(0.5, 1.5) if normal.x != 0.0 else Vector2(1.5, 0.5)
		var sign_top := minf(height - 1.0, 14.0 + chance * 8.0)
		if sign_top > 8.0:
			var tone := Color.from_hsv([0.92, 0.52, 0.13, 0.76][int(building.hue * 3.99)], 0.85, 1.0)
			out.append(_part("sign", Rect2(spot - thin * 0.5, thin), 5.0, sign_top, tone))
	return out
