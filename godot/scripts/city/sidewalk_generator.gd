extends RefCounted
## Street carriageways between junctions, their pavements and lane lines, and
## the wide pavement along both sides of the race boulevard.

const Grid := preload("res://scripts/city/city_grid.gd")

static func _lane_lines(paint: Array, at: Vector2, ahead: Vector2, from: float, to: float) -> void:
	var t := from
	while t + 3.0 <= to:
		paint.append(Grid.strip(at, ahead, t, t + 3.0, -0.12, 0.12))
		t += 7.0

static func streets_and_walks(network, streets: Array, walks: Array, paint: Array) -> void:
	var half := Grid.STREET * 0.5
	var walk := Grid.SIDEWALK
	for key in network.segments:
		var v: Vector4i = key
		var at := Grid.node_position(Vector2i(v.x, v.y))
		var ahead := Vector2(v.z, v.w)
		streets.append(Grid.strip(at, ahead, half, Grid.BLOCK - half, -half, half))
		walks.append(Grid.strip(at, ahead, half + walk, Grid.BLOCK - half - walk, half, half + walk))
		walks.append(Grid.strip(at, ahead, half + walk, Grid.BLOCK - half - walk, -half - walk, -half))
		_lane_lines(paint, at, ahead, half + 6.0, Grid.BLOCK - half - 6.0)
	for key in network.stubs:
		var v: Vector4i = key
		var node := Vector2i(v.x, v.y)
		if not network.nodes.has(node):
			continue
		var at := Grid.node_position(node)
		var ahead := Vector2(v.z, v.w)
		var side := Vector2(-ahead.y, ahead.x)
		var reach: Vector2 = network.stubs[key].road
		var pave: Vector2 = network.stubs[key].walk
		# the far end is slanted so that it follows the edge of the circuit
		streets.append(PackedVector2Array([
			at + ahead * half - side * half, at + ahead * reach.x - side * half,
			at + ahead * reach.y + side * half, at + ahead * half + side * half]))
		var inner := half + walk
		if pave.x > inner + 1.0:
			walks.append(Grid.strip(at, ahead, inner, pave.x, -half - walk, -half))
		if pave.y > inner + 1.0:
			walks.append(Grid.strip(at, ahead, inner, pave.y, half, half + walk))
		_lane_lines(paint, at, ahead, half + 6.0, minf(reach.x, reach.y) - 3.0)

## pavement following the circuit, open where a street comes in
static func boulevard(track, field, network, walks: Array) -> void:
	var count: int = track.count()
	var hw: float = track.HALF_WIDTH
	var near := hw + 3.0
	var far := hw + 6.8
	var points: PackedVector3Array = track.points
	var rights: PackedVector3Array = track.rights
	for side in [-1.0, 1.0]:
		for i in range(count):
			var j := (i + 1) % count
			var a := Vector2(points[i].x, points[i].z)
			var b := Vector2(points[j].x, points[j].z)
			var ra := Vector2(rights[i].x, rights[i].z) * float(side)
			var rb := Vector2(rights[j].x, rights[j].z) * float(side)
			var quad := PackedVector2Array([a + ra * near, b + rb * near, b + rb * far, a + ra * far])
			var middle := (quad[0] + quad[1] + quad[2] + quad[3]) * 0.25
			if network.covers(middle):
				continue
			# on a bend the inner pavement must not spill back onto the road
			var spills := false
			for p in quad:
				spills = spills or field.distance(p, near + 1.0) < near - 0.4
			if not spills:
				walks.append(quad)
