extends RefCounted
## Geometry of the neon city: streets join each other and the circuit without
## covering the race road, and every building stands on the ground.

const Data := preload("res://scripts/data.gd")
const Track := preload("res://scripts/track.gd")
const City := preload("res://scripts/city/city_generator.gd")
const Grid := preload("res://scripts/city/city_grid.gd")
const Network := preload("res://scripts/city/road_network.gd")
const Facades := preload("res://scripts/city/facade_generator.gd")

## the smallest distance from any edge of any quad to the circuit centre line
static func _closest(quads: Array, field) -> float:
	var out := 1.0e9
	for quad in quads:
		for i in range(4):
			var a: Vector2 = quad[i]
			var b: Vector2 = quad[(i + 1) % 4]
			var steps := maxi(1, int(a.distance_to(b) / 3.0))
			for k in range(steps + 1):
				var d: float = field.distance(a.lerp(b, float(k) / steps), 16.0)
				out = minf(out, d)
	return out

static func run(check: Callable) -> void:
	var track = Track.new()
	track.build(Data.map("neon"))
	var city = City.new()
	var started := Time.get_ticks_msec()
	var plan: Dictionary = city.plan(track, "neon".hash())
	print("      city plan took ", Time.get_ticks_msec() - started, " ms")
	var network = city.network
	var field = city.field
	var hw: float = track.HALF_WIDTH

	check.call(plan.junctions.size() > 60, "city: a grid of intersections", "%d" % plan.junctions.size())
	check.call(network.stubs.size() > 20, "city: streets reach the circuit", "%d" % network.stubs.size())

	var seen := {}
	var queue: Array[Vector2i] = []
	for key in network.stubs:
		var v: Vector4i = key
		var node := Vector2i(v.x, v.y)
		if network.nodes.has(node) and not seen.has(node):
			seen[node] = true
			queue.append(node)
	while not queue.is_empty():
		var a: Vector2i = queue.pop_back()
		for dir in Network.DIRS:
			if network.linked(a, dir) and not seen.has(a + dir):
				seen[a + dir] = true
				queue.append(a + dir)
	check.call(seen.size() == network.nodes.size(), "city: every intersection connects to the circuit", "%d of %d" % [seen.size(), network.nodes.size()])

	var loose := 0
	for key in network.stubs:
		var v: Vector4i = key
		if not network.nodes.has(Vector2i(v.x, v.y)):
			continue
		var at := Grid.node_position(Vector2i(v.x, v.y))
		var ahead := Vector2(v.z, v.w)
		var side := Vector2(-ahead.y, ahead.x)
		var reach: Vector2 = network.stubs[key].road
		for end in [at + ahead * reach.x - side * Grid.STREET * 0.5, at + ahead * reach.y + side * Grid.STREET * 0.5]:
			var d: float = field.distance(end, 20.0)
			if d > hw + 4.2:
				loose += 1
	check.call(loose == 0, "city: no street stops short of the circuit", "%d loose ends" % loose)

	var streets := _closest(plan.streets, field)
	check.call(streets > hw + 2.1, "city: side streets stay off the race road", "%.1f m" % streets)
	var walks: Array = plan.walks.duplicate()
	walks.append_array(plan.boulevard)
	var pavement := _closest(walks, field)
	check.call(pavement > hw + 2.4, "city: pavements stay off the race road", "%.1f m" % pavement)
	check.call(plan.boulevard.size() > 600, "city: the boulevard has its pavements", "%d" % plan.boulevard.size())

	var buildings: Array = plan.buildings
	check.call(buildings.size() > 300, "city: blocks are built up", "%d buildings" % buildings.size())
	var nearest := 1.0e9
	var outside := 0
	var overlaps := 0
	var unsupported := 0
	var floating := 0
	var districts := {}
	for i in range(buildings.size()):
		var building: Dictionary = buildings[i]
		var area: Rect2 = building.footprint
		districts[building.district] = true
		var corners := PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)])
		nearest = minf(nearest, _closest([corners], field))
		if not Grid.block_interior(building.block).encloses(area):
			outside += 1
		for j in range(i + 1, buildings.size()):
			if area.intersects(buildings[j].footprint):
				overlaps += 1
		var parts := Facades.build(building)
		var grounded := false
		var top := -1.0e9
		for part in parts:
			if part.kind == "body":
				grounded = grounded or part.center.y - part.size.y * 0.5 <= Grid.GROUND
				top = maxf(top, part.center.y + part.size.y * 0.5)
		if not grounded:
			unsupported += 1
		for part in parts:
			if part.center.y - part.size.y * 0.5 > top:
				floating += 1
	check.call(nearest > hw + 7.5, "city: no wall crowds the circuit", "%.1f m" % nearest)
	check.call(outside == 0, "city: buildings stay off streets and pavements", "%d outside their block" % outside)
	check.call(overlaps == 0, "city: buildings do not overlap", "%d" % overlaps)
	check.call(unsupported == 0 and floating == 0, "city: buildings stand on the ground", "%d without footing, %d floating parts" % [unsupported, floating])
	check.call(districts.size() == 4, "city: four districts", str(districts.keys()))
	check.call(plan.furniture.lamps.size() > 100 and plan.furniture.barriers.size() > 20, "city: lamps and street barriers",
		"%d lamps, %d barriers" % [plan.furniture.lamps.size(), plan.furniture.barriers.size()])
	city.free()
