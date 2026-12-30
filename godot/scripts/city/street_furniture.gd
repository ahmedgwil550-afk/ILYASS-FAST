extends RefCounted
## Lamp posts, corner bollards, and the barriers that close each street where
## it reaches the circuit.

const Grid := preload("res://scripts/city/city_grid.gd")

static func build(network, junctions: Array) -> Dictionary:
	var lamps: Array[Dictionary] = []
	var bollards := PackedVector2Array()
	var barriers: Array[Dictionary] = []
	var half := Grid.STREET * 0.5
	for key in network.segments:
		var v: Vector4i = key
		var at := Grid.node_position(Vector2i(v.x, v.y))
		var ahead := Vector2(v.z, v.w)
		var side := Vector2(-ahead.y, ahead.x)
		for pair in [[26.0, 1.0], [62.0, -1.0]]:
			var reach: Vector2 = side * float(pair[1])
			lamps.append({"position": at + ahead * float(pair[0]) + reach * (half + 0.7), "toward": -reach})
	for key in network.stubs:
		var v: Vector4i = key
		var node := Vector2i(v.x, v.y)
		if not network.nodes.has(node):
			continue
		var at := Grid.node_position(node)
		var ahead := Vector2(v.z, v.w)
		var reach: Vector2 = network.stubs[key].road
		var end := minf(reach.x, reach.y) - 1.2
		if end > half + 1.0:
			barriers.append({"position": at + ahead * end, "along": Vector2(-ahead.y, ahead.x), "length": Grid.STREET - 0.6})
		if end > 30.0:
			var side := Vector2(-ahead.y, ahead.x)
			lamps.append({"position": at + ahead * 24.0 + side * (half + 0.7), "toward": -side})
	for junction in junctions:
		var at: Vector2 = junction.position
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				bollards.append(at + Vector2(sx, sz) * (half + 0.35))
	return {"lamps": lamps, "bollards": bollards, "barriers": barriers}
