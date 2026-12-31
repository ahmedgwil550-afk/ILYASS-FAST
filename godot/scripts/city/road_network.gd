extends RefCounted
## Streets along the grid, cut back wherever they would meet the race circuit.
## A "segment" joins two intersections; a "stub" leaves one intersection and
## ends at the circuit's barrier, which is where the city joins the race road.

const Grid := preload("res://scripts/city/city_grid.gd")
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

var nodes := {}      # Vector2i -> true
var segments := {}   # Vector4i(node, dir), dir only +x or +z -> true
var stubs := {}      # Vector4i(node, dir) -> {"road": Vector2, "walk": Vector2} lengths (left, right)
var field

static func key(node: Vector2i, dir: Vector2i) -> Vector4i:
	return Vector4i(node.x, node.y, dir.x, dir.y)

func build(road_field) -> void:
	field = road_field
	var candidates := {}
	var clear: float = field.half_width + Grid.MARGIN + 15.0
	for i in range(-Grid.HALF, Grid.HALF + 1):
		for j in range(-Grid.HALF, Grid.HALF + 1):
			var node := Vector2i(i, j)
			if field.distance(Grid.node_position(node), clear + 1.0) > clear:
				candidates[node] = true
	var road_edge: float = field.half_width + Grid.MARGIN
	var walk_edge: float = field.half_width + 6.8
	for node in candidates:
		var a: Vector2i = node
		for dir in DIRS:
			var b: Vector2i = a + dir
			if absi(b.x) > Grid.HALF or absi(b.y) > Grid.HALF:
				continue
			var reach := _clear_length(a, dir, Grid.STREET * 0.5, road_edge)
			var whole := reach.x >= Grid.BLOCK and reach.y >= Grid.BLOCK
			if whole:
				# its pavements must fit too: a street running beside the
				# circuit would otherwise spill them onto the race road
				var outer := _clear_length(a, dir, Grid.STREET * 0.5 + Grid.SIDEWALK, field.half_width + 3.0)
				if outer.x < Grid.BLOCK or outer.y < Grid.BLOCK:
					continue
			if whole and candidates.has(b):
				if dir.x + dir.y > 0:
					segments[key(a, dir)] = true
			elif minf(reach.x, reach.y) >= Grid.STREET * 0.5 + 3.0 and maxf(reach.x, reach.y) < Grid.BLOCK:
				var walk := _clear_length(a, dir, Grid.STREET * 0.5 + Grid.SIDEWALK, walk_edge)
				stubs[key(a, dir)] = {"road": reach, "walk": walk}
	_keep_connected(candidates)

## how far each edge of a street (left, right) runs before reaching the circuit
func _clear_length(node: Vector2i, dir: Vector2i, offset: float, limit: float) -> Vector2:
	var origin := Grid.node_position(node)
	var ahead := Vector2(dir)
	var side := Vector2(-ahead.y, ahead.x)
	var out := Vector2.ZERO
	for k in range(2):
		var lane := origin + side * (-offset if k == 0 else offset)
		var t := 0.0
		while t < Grid.BLOCK and field.distance(lane + ahead * (t + 1.0), limit + 1.0) > limit:
			t += 1.0
		out[k] = t
	return out

## keeps only what can be reached from a junction with the circuit
func _keep_connected(candidates: Dictionary) -> void:
	var queue: Array[Vector2i] = []
	for k in stubs:
		var v: Vector4i = k
		var node := Vector2i(v.x, v.y)
		if not nodes.has(node):
			nodes[node] = true
			queue.append(node)
	while not queue.is_empty():
		var a: Vector2i = queue.pop_back()
		for dir in DIRS:
			var b: Vector2i = a + dir
			if not nodes.has(b) and candidates.has(b) and linked(a, dir):
				nodes[b] = true
				queue.append(b)
	for k in segments.keys():
		var v: Vector4i = k
		if not nodes.has(Vector2i(v.x, v.y)):
			segments.erase(k)

## a whole street leaves `node` in direction `dir`
func linked(node: Vector2i, dir: Vector2i) -> bool:
	if dir.x + dir.y > 0:
		return segments.has(key(node, dir))
	return segments.has(key(node + dir, -dir))

## anything, street or stub, leaves `node` that way
func has_arm(node: Vector2i, dir: Vector2i) -> bool:
	return linked(node, dir) or stubs.has(key(node, dir))

func _edge_covers(node: Vector2i, dir: Vector2i, t: float, margin: float) -> bool:
	if segments.has(key(node, dir)):
		return true
	if stubs.has(key(node, dir)):
		var near: Vector2 = stubs[key(node, dir)].road
		if t <= maxf(near.x, near.y) + margin:
			return true
	if stubs.has(key(node + dir, -dir)):
		var far: Vector2 = stubs[key(node + dir, -dir)].road
		if Grid.BLOCK - t <= maxf(far.x, far.y) + margin:
			return true
	return false

## is this point on a street (used to leave gaps in the boulevard sidewalk)
func covers(p: Vector2, margin: float = 6.0) -> bool:
	var ix := roundi(p.x / Grid.BLOCK)
	if absf(p.x - ix * Grid.BLOCK) <= Grid.STREET * 0.5:
		var jz := floori(p.y / Grid.BLOCK)
		if _edge_covers(Vector2i(ix, jz), Vector2i(0, 1), p.y - jz * Grid.BLOCK, margin):
			return true
	var jy := roundi(p.y / Grid.BLOCK)
	if absf(p.y - jy * Grid.BLOCK) <= Grid.STREET * 0.5:
		var iz := floori(p.x / Grid.BLOCK)
		if _edge_covers(Vector2i(iz, jy), Vector2i(1, 0), p.x - iz * Grid.BLOCK, margin):
			return true
	return false
