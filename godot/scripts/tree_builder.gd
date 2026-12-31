extends RefCounted
## Grows plants branch by branch. One skeleton per variant is turned into a
## detailed mesh and a light one, so both levels of detail keep the same shape.

const Textures := preload("res://scripts/textures.gd")
const LeafShader := preload("res://shaders/leaf.gdshader")
const BarkShader := preload("res://shaders/bark.gdshader")

var materials: Array[ShaderMaterial] = []  # leaf materials, for night glow
var _cache := {}
var _leaf_textures := {}
var snow := 0.0
var moss := 0.55

class Geo:
	var v: Array = []
	var n: Array = []
	var uv: Array = []
	var uv2: Array = []
	var c: Array = []
	var i: Array = []

	func vertex(p: Vector3, normal: Vector3, tex: Vector2, color: Color, sway: float) -> int:
		v.append(p)
		n.append(normal)
		uv.append(tex)
		uv2.append(Vector2(sway, 0.0))
		c.append(color)
		return v.size() - 1

	func quad(a: int, b: int, cc: int, d: int) -> void:
		i.append_array([a, b, cc, a, cc, d])

	func commit(mesh: ArrayMesh, material: Material) -> void:
		if i.is_empty():
			return
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in range(v.size()):
			st.set_normal(n[k])
			st.set_uv(uv[k])
			st.set_uv2(uv2[k])
			st.set_color(c[k])
			st.add_vertex(v[k])
		for index in i:
			st.add_index(index)
		st.generate_tangents()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)

## tube through the points; radius per point
func _tube(geo: Geo, points: Array, radii: Array, sides: int, ao: float, sway: float, ridges := 0.0) -> void:
	var base := geo.v.size()
	var length := 0.0
	var side := Vector3.RIGHT
	for k in range(points.size()):
		if k > 0:
			length += points[k].distance_to(points[k - 1])
		var dir: Vector3 = (points[mini(k + 1, points.size() - 1)] - points[maxi(k - 1, 0)]).normalized()
		var helper := Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.FORWARD
		side = (side - dir * side.dot(dir))
		if side.length() < 0.1:
			side = helper - dir * helper.dot(dir)
		side = side.normalized()
		var other := dir.cross(side)
		for s in range(sides + 1):
			var a := TAU * s / sides
			var normal := side * cos(a) + other * sin(a)
			var r: float = radii[k] * (1.0 + ridges * cos(a * 10.0))
			var shade := ao * clampf(0.55 + points[k].y * 0.25, 0.55, 1.0)
			geo.vertex(points[k] + normal * r, normal, Vector2(float(s) / sides * maxf(1.0, roundf(radii[0] * 5.0)), length * 0.8), Color(shade, shade, shade), sway)
	var w := sides + 1
	for k in range(points.size() - 1):
		for s in range(sides):
			var a := base + k * w + s
			geo.quad(a, a + 1, a + w + 1, a + w)

## a flat card facing `facing`, its normal bent away from the crown centre
func _card(geo: Geo, centre: Vector3, facing: Vector3, up: Vector3, size: Vector2, crown: Vector3, color: Color, sway: float) -> void:
	var right := up.cross(facing).normalized()
	if right.length() < 0.5:
		right = facing.cross(Vector3.RIGHT).normalized()
	var top := facing.cross(right).normalized()
	var outward := (centre - crown).normalized()
	if outward.length() < 0.5:
		outward = Vector3.UP
	var ao := clampf(0.45 + centre.distance_to(crown) * 0.2 + (centre.y - crown.y) * 0.1, 0.4, 1.0)
	var tinted := Color(color.r, color.g, color.b, ao)
	var corners := [[-0.5, -0.5, 0.0, 1.0], [-0.5, 0.5, 0.0, 0.0], [0.5, 0.5, 1.0, 0.0], [0.5, -0.5, 1.0, 1.0]]
	var ids: Array = []
	for k in corners:
		var p: Vector3 = centre + right * (float(k[0]) * size.x) + top * (float(k[1]) * size.y)
		ids.append(geo.vertex(p, (outward + facing * 0.25).normalized(), Vector2(k[2], k[3]), tinted, sway))
	geo.quad(ids[0], ids[1], ids[2], ids[3])

func _random_dir(rng: RandomNumberGenerator) -> Vector3:
	return Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()

func _grow(rng: RandomNumberGenerator, branches: Array, tips: Array, start: Vector3, dir: Vector3, length: float, radius: float, depth: int) -> void:
	var points: Array = [start]
	var radii: Array = [radius]
	var p := start
	var d := dir
	for k in range(3):
		d = (d + _random_dir(rng) * 0.22 + Vector3.UP * 0.09).normalized()
		p += d * (length / 3.0)
		points.append(p)
		radii.append(radius * (1.0 - 0.14 * (k + 1)))
	branches.append({"points": points, "radii": radii, "depth": depth})
	if depth <= 0:
		tips.append(p)
		tips.append(points[2])
		return
	var children := rng.randi_range(3, 4)
	for c in range(children):
		var from: Vector3 = p if c < 2 else points[rng.randi_range(1, 2)]
		var axis := d.cross(_random_dir(rng)).normalized()
		if axis.length() < 0.5:
			axis = Vector3.RIGHT
		var child := d.rotated(axis, rng.randf_range(0.45, 0.95))
		child = (child + Vector3.UP * 0.18).normalized()
		_grow(rng, branches, tips, from, child, length * rng.randf_range(0.62, 0.8), radius * rng.randf_range(0.5, 0.62), depth - 1)

func broadleaf(seed_value: int, leafy: bool) -> Dictionary:
	var key := "oak%d%s" % [seed_value, leafy]
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var branches: Array = []
	var tips: Array = []
	_grow(rng, branches, tips, Vector3(0, -0.2, 0), Vector3.UP, 3.2, 0.34, 3 if leafy else 2)
	var crown := Vector3.ZERO
	for t in tips:
		crown += t
	crown /= tips.size()
	var bark := _bark(Color(1, 1, 1) if leafy else Color(1.35, 1.3, 1.25), moss if leafy else 0.0)
	var leaves := _leaves("broad", Color(1, 1, 1))
	var out := {}
	for level in ["high", "low"]:
		var high: bool = level == "high"
		var wood := Geo.new()
		var foliage := Geo.new()
		for b in branches:
			if not high and b.depth < (2 if leafy else 1):
				continue
			var sides := (9 if b.depth >= 2 else 5) if high else 4
			var pts: Array = b.points if high else [b.points[0], b.points[3]]
			var rad: Array = b.radii if high else [b.radii[0], b.radii[3]]
			_tube(wood, pts, rad, sides, 1.0, 0.0 if b.depth >= 2 else 0.15)
		if leafy:
			var card_rng := RandomNumberGenerator.new()
			card_rng.seed = seed_value + 5
			var stride := 1 if high else 4
			for t in range(0, tips.size(), stride):
				var count := 3 if high else 1
				for c in range(count):
					var centre: Vector3 = tips[t] + _random_dir(card_rng) * (0.42 if high else 0.3)
					var shade := card_rng.randf_range(0.78, 1.15)
					var size := card_rng.randf_range(0.65, 0.95) * (1.0 if high else 2.2)
					_card(foliage, centre, _random_dir(card_rng), Vector3.UP, Vector2(size, size), crown, Color(shade, shade, shade * 0.9), 0.7)
		var mesh := ArrayMesh.new()
		wood.commit(mesh, bark)
		foliage.commit(mesh, leaves)
		out[level] = mesh
	_cache[key] = out
	return out

func pine(seed_value: int) -> Dictionary:
	var key := "pine%d" % seed_value
	if _cache.has(key):
		return _cache[key]
	var bark := _bark(Color(0.85, 0.72, 0.6), moss * 0.7)
	var needles := _leaves("needle", Color(1, 1, 1))
	var out := {}
	for level in ["high", "low"]:
		var high: bool = level == "high"
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var height := rng.randf_range(8.5, 11.5)
		var wood := Geo.new()
		var foliage := Geo.new()
		var pts: Array = [Vector3(0, -0.2, 0), Vector3(0, height * 0.33, 0), Vector3(0, height * 0.66, 0), Vector3(0, height, 0)]
		_tube(wood, pts, [0.3, 0.21, 0.12, 0.02], 9 if high else 4, 1.0, 0.0)
		var y := 1.6
		var turn := 0.0
		while y < height - 0.3:
			var reach := lerpf(3.1, 0.55, (y - 1.6) / (height - 1.6))
			var count := 6 if high else 4
			turn += 0.9
			for b in range(count):
				var a := turn + TAU * b / count + rng.randf_range(-0.2, 0.2)
				var out_dir := Vector3(cos(a), -0.28, sin(a)).normalized()
				var centre := Vector3(0, y, 0) + out_dir * reach * 0.5
				var tilt := Vector3(0, 1, 0).cross(out_dir).normalized()
				var face := out_dir.cross(tilt).normalized()
				if face.y < 0.0:
					face = -face
				var shade := rng.randf_range(0.8, 1.12)
				_card(foliage, centre, face, out_dir, Vector2(reach * (0.62 if high else 0.9), reach * 1.1), Vector3(0, y - 0.5, 0), Color(shade, shade, shade), 0.35)
			y += 0.52 if high else 1.25
		_card(foliage, Vector3(0, height, 0), Vector3.BACK, Vector3.UP, Vector2(0.8, 1.3), Vector3(0, height - 1.0, 0), Color.WHITE, 0.4)
		_card(foliage, Vector3(0, height, 0), Vector3.RIGHT, Vector3.UP, Vector2(0.8, 1.3), Vector3(0, height - 1.0, 0), Color.WHITE, 0.4)
		var mesh := ArrayMesh.new()
		wood.commit(mesh, bark)
		foliage.commit(mesh, needles)
		out[level] = mesh
	_cache[key] = out
	return out

func palm(seed_value: int) -> Dictionary:
	var key := "palm%d" % seed_value
	if _cache.has(key):
		return _cache[key]
	var bark := _bark(Color(1.5, 1.25, 0.95), 0.15)
	var fronds := _leaves("frond", Color(1, 1, 1))
	var nut := StandardMaterial3D.new()
	nut.albedo_color = Color(0.25, 0.15, 0.06)
	nut.roughness = 0.6
	var out := {}
	for level in ["high", "low"]:
		var high: bool = level == "high"
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var height := rng.randf_range(7.0, 10.0)
		var bend := rng.randf_range(0.8, 2.2)
		var wood := Geo.new()
		var foliage := Geo.new()
		var pts: Array = []
		var rad: Array = []
		var segments := 26 if high else 5
		for k in range(segments + 1):
			var t := float(k) / segments
			pts.append(Vector3(bend * t * t, height * t - 0.2, 0))
			var ring := (1.13 if k % 2 == 0 else 0.93) if high else 1.0
			rad.append(lerpf(0.3, 0.17, t) * ring + (0.14 * maxf(0.0, 1.0 - t * 9.0)))
		_tube(wood, pts, rad, 10 if high else 5, 1.0, 0.0)
		var top := Vector3(bend, height - 0.2, 0)
		var count := 13 if high else 8
		for f in range(count):
			var a := TAU * f / count + rng.randf_range(-0.25, 0.25)
			var rise := rng.randf_range(0.1, 1.0)
			var reach := rng.randf_range(3.1, 4.2)
			var spine_dir := Vector3(cos(a), 0, sin(a))
			var side := Vector3(-spine_dir.z, 0, spine_dir.x)
			var pairs := 20 if high else 5
			var previous := top
			var shade := rng.randf_range(0.8, 1.12)
			for k in range(1, pairs + 1):
				var t := float(k) / pairs
				var p := top + spine_dir * (reach * t) + Vector3(0, reach * (rise * t - (0.45 + rise * 0.55) * t * t), 0)
				var along := (p - previous).normalized()
				var width := sin(PI * clampf(t * 0.92 + 0.06, 0.0, 1.0)) * reach * 0.27
				var thick := (p - previous).length() * (0.85 if high else 1.1)
				for s in [-1.0, 1.0]:
					var leaf_dir: Vector3 = (side * s + along * 0.75 + Vector3(0, -0.45, 0)).normalized()
					var tip := previous + leaf_dir * width
					var normal := leaf_dir.cross(along).normalized()
					if normal.y < 0.0:
						normal = -normal
					var col := Color(shade, shade, shade * 0.9, clampf(0.55 + t * 0.6, 0.0, 1.0))
					var i0 := foliage.vertex(previous, normal, Vector2(0.0, 0.8), col, t * 0.6)
					var i1 := foliage.vertex(previous + along * thick, normal, Vector2(0.0, 0.2), col, t * 0.6)
					var i2 := foliage.vertex(tip + along * thick * 0.25, normal, Vector2(1.0, 0.45), col, t)
					var i3 := foliage.vertex(tip, normal, Vector2(1.0, 0.55), col, t)
					foliage.quad(i0, i1, i2, i3)
				previous = p
		if high:
			for c in range(4):
				var a := TAU * c / 4.0
				var centre := top + Vector3(cos(a) * 0.24, -0.25, sin(a) * 0.24)
				_tube(wood, [centre + Vector3(0, -0.18, 0), centre, centre + Vector3(0, 0.18, 0)], [0.07, 0.19, 0.07], 8, 0.8, 0.0)
		var mesh := ArrayMesh.new()
		wood.commit(mesh, bark)
		foliage.commit(mesh, fronds)
		out[level] = mesh
	_cache[key] = out
	return out

func cactus(seed_value: int) -> Dictionary:
	var key := "cactus%d" % seed_value
	if _cache.has(key):
		return _cache[key]
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.16, 0.34, 0.13)
	skin.roughness = 0.68
	skin.vertex_color_use_as_albedo = true
	var bark := Textures.pbr("grass")
	skin.normal_enabled = true
	skin.normal_texture = bark.normal
	skin.normal_scale = 0.4
	var out := {}
	for level in ["high", "low"]:
		var high: bool = level == "high"
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var geo := Geo.new()
		var h := rng.randf_range(3.5, 6.0)
		var sides := 20 if high else 6
		var ridges := 0.11 if high else 0.0
		_tube(geo, [Vector3(0, -0.2, 0), Vector3(0, h * 0.5, 0), Vector3(0, h - 0.25, 0), Vector3(0, h, 0)], [0.34, 0.33, 0.27, 0.05], sides, 1.0, 0.0, ridges)
		for arm in range(rng.randi_range(1, 3)):
			var a := rng.randf_range(0, TAU)
			var y := rng.randf_range(h * 0.3, h * 0.6)
			var out_dir := Vector3(cos(a), 0, sin(a))
			var elbow := Vector3(0, y, 0) + out_dir * 0.85
			var top := elbow + Vector3(0, rng.randf_range(1.0, 2.2), 0)
			_tube(geo, [Vector3(0, y - 0.2, 0), elbow + Vector3(0, -0.05, 0), elbow + out_dir * 0.1 + Vector3(0, 0.45, 0), top, top + Vector3(0, 0.2, 0)], [0.22, 0.23, 0.22, 0.18, 0.04], sides, 0.95, 0.0, ridges)
		var mesh := ArrayMesh.new()
		geo.commit(mesh, skin)
		out[level] = mesh
	_cache[key] = out
	return out

func _bark(tint: Color, moss_amount: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = BarkShader
	var tex := Textures.pbr("bark")
	m.set_shader_parameter("albedo_tex", tex.albedo)
	m.set_shader_parameter("normal_tex", tex.normal)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("moss", moss_amount)
	m.set_shader_parameter("snow", snow)
	return m

func _leaves(kind: String, tint: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = LeafShader
	m.set_shader_parameter("leaf_tex", _leaf_texture(kind))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("snow", snow * (0.85 if kind == "needle" else 0.6))
	materials.append(m)
	return m

## leaf clusters painted pixel by pixel: broad leaves, needle sprays or a solid
## blade with a midrib for palm leaflets
func _leaf_texture(kind: String) -> ImageTexture:
	if _leaf_textures.has(kind):
		return _leaf_textures[kind]
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var base := Color(0.18, 0.36, 0.07)
	if kind == "needle":
		base = Color(0.07, 0.2, 0.11)
	elif kind == "frond":
		base = Color(0.2, 0.42, 0.06)
	img.fill(Color(base.r, base.g, base.b, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = kind.hash()
	if kind == "frond":
		for y in range(size):
			for x in range(size):
				var mid := 1.0 - smoothstep(0.0, 9.0, absf(y - size * 0.5))
				var vein := 0.05 * sin(x * 0.11 + absf(y - size * 0.5) * 0.3)
				var c := base.lerp(Color(0.55, 0.62, 0.16), mid * 0.8)
				img.set_pixel(x, y, Color(c.r + vein, c.g + vein, c.b, 1.0))
	elif kind == "needle":
		# a twig with needles on both sides
		for k in range(190):
			var along := rng.randf_range(0.03, 0.98)
			var start := Vector2(size * 0.5, size * (1.0 - along))
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			var length := size * 0.46 * (1.0 - along * 0.7) * rng.randf_range(0.7, 1.0)
			var dir := Vector2(side, -rng.randf_range(0.35, 0.9)).normalized()
			var shade := rng.randf_range(0.7, 1.5)
			for t in range(int(length)):
				var p := start + dir * t
				for w in range(3):
					var x := int(p.x)
					var y := int(p.y) + w
					if x >= 0 and x < size and y >= 0 and y < size:
						img.set_pixel(x, y, Color(base.r * shade, base.g * shade, base.b * shade, 1.0))
		for y in range(size):
			for x in range(size / 2 - 2, size / 2 + 3):
				img.set_pixel(x, y, Color(0.2, 0.13, 0.07, 1.0))
	else:
		for k in range(46):
			var centre := Vector2(rng.randf_range(34, size - 34), rng.randf_range(34, size - 34))
			var angle := rng.randf_range(0, TAU)
			var long := rng.randf_range(20.0, 33.0)
			var wide := long * rng.randf_range(0.45, 0.6)
			var shade := rng.randf_range(0.65, 1.45)
			var ca := cos(angle)
			var sa := sin(angle)
			for y in range(int(centre.y - long), int(centre.y + long) + 1):
				for x in range(int(centre.x - long), int(centre.x + long) + 1):
					if x < 0 or y < 0 or x >= size or y >= size:
						continue
					var rx := (x - centre.x) * ca + (y - centre.y) * sa
					var ry := -(x - centre.x) * sa + (y - centre.y) * ca
					var taper := 1.0 - maxf(0.0, rx / long) * 0.55
					var q := pow(rx / long, 2.0) + pow(ry / (wide * taper), 2.0)
					if q <= 1.0:
						var rib := 0.12 if absf(ry) < 1.2 else 0.0
						img.set_pixel(x, y, Color(base.r * shade + rib, base.g * shade + rib, base.b * shade, 1.0))
	img.generate_mipmaps(false, true, 0.42)
	var tex := ImageTexture.create_from_image(img)
	_leaf_textures[kind] = tex
	return tex
