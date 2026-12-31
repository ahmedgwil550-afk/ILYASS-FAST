extends RefCounted
## Closed circuit: evenly spaced samples, arc length queries and projection.

const STEP := 4.0
const HALF_WIDTH := 8.0
const CELL := 40.0

var def: Dictionary
var points := PackedVector3Array()
var tangents := PackedVector3Array()
var rights := PackedVector3Array()
var curvature := PackedFloat32Array()
var length := 0.0
var step := STEP
var _grid := {}

func build(map_def: Dictionary) -> void:
	def = map_def
	var raw := PackedVector3Array()
	var n := 1440
	for i in range(n):
		var a := TAU * i / n
		var r: float = def.radius
		for h in def.harmonics:
			r += def.radius * float(h[1]) * sin(float(h[0]) * a + float(h[2]))
		var hills: float = def.hills
		var y := hills * (sin(2.0 * a + 1.3) * 0.65 + sin(3.0 * a + 0.2) * 0.35)
		raw.append(Vector3(cos(a) * r, y, sin(a) * r))
	# resample to equal spacing
	var total := 0.0
	for i in range(n):
		total += raw[i].distance_to(raw[(i + 1) % n])
	var count := int(total / STEP)
	step = total / count
	var acc := 0.0
	var seg := 0
	for k in range(count):
		var want := k * step
		while acc + raw[seg].distance_to(raw[(seg + 1) % n]) < want:
			acc += raw[seg].distance_to(raw[(seg + 1) % n])
			seg += 1
		var seg_len := raw[seg % n].distance_to(raw[(seg + 1) % n])
		points.append(raw[seg % n].lerp(raw[(seg + 1) % n], (want - acc) / seg_len))
	length = total
	# ice lake and fords are flat
	var flats: Array = []
	if not def.ice.is_empty():
		flats.append(def.ice)
	flats.append_array(def.water)
	for f in flats:
		_flatten(float(f[0]), float(f[1]))
	for i in range(count):
		var t := (points[(i + 1) % count] - points[(i - 1 + count) % count]).normalized()
		tangents.append(t)
		var flat := Vector3(t.x, 0, t.z).normalized()
		rights.append(Vector3(-flat.z, 0, flat.x))
	for i in range(count):
		var a := Vector2(tangents[(i - 3 + count) % count].x, tangents[(i - 3 + count) % count].z)
		var b := Vector2(tangents[(i + 3) % count].x, tangents[(i + 3) % count].z)
		curvature.append(a.angle_to(b) / (6.0 * step))
		var key := _key(points[i])
		if not _grid.has(key):
			_grid[key] = []
		_grid[key].append(i)

func _flatten(from: float, to: float) -> void:
	var count := points.size()
	var i0 := int(from * count)
	var i1 := int(to * count)
	var mid := points[(i0 + i1) / 2].y
	var ramp := 40
	for i in range(i0 - ramp, i1 + ramp + 1):
		var j := posmod(i, count)
		var w := 1.0
		if i < i0:
			w = smoothstep(0.0, 1.0, float(i - (i0 - ramp)) / ramp)
		elif i > i1:
			w = smoothstep(0.0, 1.0, float((i1 + ramp) - i) / ramp)
		var p := points[j]
		p.y = lerpf(p.y, mid, w)
		points[j] = p

func _key(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))

func count() -> int:
	return points.size()

func index_of(s: float) -> int:
	return posmod(int(floorf(s / step)), points.size())

## position on the centre line at distance s, offset sideways by d
func at(s: float, d: float = 0.0) -> Vector3:
	var f := fposmod(s, length) / step
	var i := int(f) % points.size()
	var j := (i + 1) % points.size()
	var p := points[i].lerp(points[j], f - floorf(f))
	return p + rights[i] * d

func tangent_at(s: float) -> Vector3:
	return tangents[index_of(s)]

## returns {"index", "s", "d", "dist"}; hint speeds up the search for a moving car
func project(p: Vector3, hint: int = -1) -> Dictionary:
	var best := -1
	var best_d := INF
	var n := points.size()
	if hint >= 0:
		for o in range(-14, 15):
			var i := posmod(hint + o, n)
			var q := points[i]
			var dd := (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z)
			if dd < best_d:
				best_d = dd
				best = i
	if best < 0 or best_d > 900.0:
		var c := _key(p)
		for ring in range(0, 30):
			for gx in range(c.x - ring, c.x + ring + 1):
				for gz in range(c.y - ring, c.y + ring + 1):
					if ring > 0 and absi(gx - c.x) != ring and absi(gz - c.y) != ring:
						continue
					for i in _grid.get(Vector2i(gx, gz), []):
						var q: Vector3 = points[i]
						var dd := (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z)
						if dd < best_d:
							best_d = dd
							best = i
			if best >= 0 and best_d < pow(ring * CELL, 2.0):
				break
	if best < 0:
		best = 0
	var rel := p - points[best]
	var along := rel.dot(tangents[best])
	return {"index": best, "s": fposmod(best * step + along, length), "d": rel.dot(rights[best]), "dist": sqrt(best_d)}

func in_range(s: float, range_def: Array) -> bool:
	if range_def.is_empty():
		return false
	var f := fposmod(s, length) / length
	return f >= float(range_def[0]) and f <= float(range_def[1])

func surface_at(s: float, d: float) -> String:
	if absf(d) > HALF_WIDTH + 0.8:
		return "off"
	for w in def.water:
		if in_range(s, w):
			return "water"
	if in_range(s, def.ice):
		return "ice"
	return "road"
