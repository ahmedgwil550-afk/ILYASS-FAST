extends Node3D
## Dressing beside the road: catch fences and advertising boards on the rain
## circuit; billboards, footbridges and hologram whales over the neon city.
## The brands are made up.

const HologramShader := preload("res://shaders/hologram.gdshader")

const BRANDS := [["ILYASS FAST", Color(0.72, 0.05, 0.04)], ["أطلس تيربو", Color(0.04, 0.17, 0.55)],
	["NOVA OIL", Color(0.86, 0.6, 0.02)], ["RAPIDO", Color(0.03, 0.4, 0.22)],
	["ZENITH", Color(0.07, 0.07, 0.09)], ["برق", Color(0.35, 0.07, 0.5)]]
const SEGMENTS_PER_CHUNK := 24

var track
var city
var boards := 0
var bridges := 0
var holograms: Array[Node3D] = []
var _glow: Array[StandardMaterial3D] = []
var _homes: Array[Transform3D] = []
var _font: SystemFont
var _time := 0.0

func build(track_ref, map_def: Dictionary) -> void:
	track = track_ref
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Geeza Pro", "Noto Sans Arabic", "DejaVu Sans", "sans-serif"])
	_font.font_weight = 800
	match map_def.id:
		"rain":
			_fence()
			_adverts()
		"neon":
			_billboards()
			_bridges()
			_whales()

## emissive signs brighten as the night falls
func set_night(night: float) -> void:
	for material in _glow:
		material.emission_energy_multiplier = 0.35 + night * 1.15

func tick(delta: float) -> void:
	_time += delta
	for i in range(holograms.size()):
		var home := _homes[i]
		var drift := Vector3(sin(_time * 0.21 + i * 2.0) * 5.0, sin(_time * 0.33 + i) * 1.4, cos(_time * 0.17 + i * 3.0) * 5.0)
		holograms[i].global_position = home.origin + drift

func _plain(colour: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	material.metallic = metallic
	return material

func _neon(colour: Color, texture: Texture2D = null) -> StandardMaterial3D:
	var material := _plain(colour if texture == null else Color(0.1, 0.1, 0.1), 0.35)
	material.emission_enabled = true
	if texture:
		material.emission_texture = texture
		material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		material.emission = Color.WHITE
	else:
		material.emission = colour
	material.emission_energy_multiplier = 0.35
	_glow.append(material)
	return material

func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material, until := 500.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	mi.mesh = box
	mi.position = at
	mi.visibility_range_end = until
	parent.add_child(mi)
	return mi

func _label(parent: Node3D, text: String, at: Vector3, height: float, until: float, colour := Color.WHITE) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = _font
	label.font_size = 96
	label.pixel_size = height / 96.0
	label.outline_size = 10
	label.modulate = colour
	label.outline_modulate = Color(0, 0, 0, 0.6)
	label.double_sided = false
	label.position = at
	label.visibility_range_end = until
	parent.add_child(label)

## a frame on the road's centre line at `s`, its -Z looking along the track
func _frame(s: float) -> Transform3D:
	var t: Vector3 = track.tangent_at(s)
	t.y = 0.0
	return Transform3D(Basis.looking_at(t.normalized(), Vector3.UP), track.at(s))

# --- rain circuit -----------------------------------------------------------

func _wire_texture() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var line := (x + y) % 16 < 2 or posmod(x - y, 16) < 2
			img.set_pixel(x, y, Color(1, 1, 1, 0.9 if line else 0.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## one 4 m length of fence, running along local Z
func _fence_segment() -> ArrayMesh:
	var steel := _plain(Color(0.09, 0.1, 0.11), 0.45, 0.6)
	var wire := _plain(Color(0.2, 0.22, 0.24), 0.6, 0.3)
	wire.albedo_texture = _wire_texture()
	wire.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wire.cull_mode = BaseMaterial3D.CULL_DISABLED
	wire.uv1_scale = Vector3(5, 3, 1)
	var mesh := ArrayMesh.new()
	for part in [[Vector3(0.09, 3.0, 0.09), Vector3(0, 2.3, -2.0)], [Vector3(0.05, 0.05, 4.0), Vector3(0, 3.75, 0)],
			[Vector3(0.04, 0.04, 4.0), Vector3(0, 2.35, 0)]]:
		var box := BoxMesh.new()
		box.size = part[0]
		var st := SurfaceTool.new()
		st.append_from(box, 0, Transform3D(Basis(), part[1]))
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, steel)
	var panel := QuadMesh.new()
	panel.size = Vector2(4.0, 2.85)
	var turned := SurfaceTool.new()
	turned.append_from(panel, 0, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 2.33, 0)))
	turned.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, wire)
	return mesh

func _fence() -> void:
	var segment := _fence_segment()
	var n: int = track.count()
	for side in [-1.0, 1.0]:
		var offset: float = side * (track.HALF_WIDTH + 3.4)
		for first in range(0, n, SEGMENTS_PER_CHUNK):
			var count := mini(SEGMENTS_PER_CHUNK, n - first)
			var centre: Vector3 = track.points[(first + count / 2) % n]
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = segment
			multi.instance_count = count
			for k in range(count):
				var i := first + k
				var j := (i + 1) % n
				var a: Vector3 = track.points[i] + track.rights[i] * offset
				var b: Vector3 = track.points[j] + track.rights[j] * offset
				var turned := Basis.looking_at((b - a).normalized(), Vector3.UP) * Basis.from_scale(Vector3(1, 1, a.distance_to(b) / 4.0))
				multi.set_instance_transform(k, Transform3D(turned, (a + b) * 0.5 - centre))
			var node := MultiMeshInstance3D.new()
			node.multimesh = multi
			node.position = centre
			node.visibility_range_end = 420.0
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)

func _adverts() -> void:
	var panels: Array = []
	for brand in BRANDS:
		panels.append(_plain(brand[1], 0.22))
	var s := 30.0
	var pick := 0
	while s < track.length - 10.0:
		for side in [-1.0, 1.0]:
			var along: float = s + (18.0 if side > 0.0 else 0.0)
			var right: Vector3 = track.rights[track.index_of(along)]
			var at: Vector3 = track.at(along) + right * side * (track.HALF_WIDTH + 3.15) + Vector3(0, 0.5, 0)
			# the face (+Z) looks back at the road
			var root := Node3D.new()
			root.transform = Transform3D(Basis.looking_at(right * side, Vector3.UP), at)
			add_child(root)
			var brand: int = pick % BRANDS.size()
			_box(root, Vector3(5.6, 0.86, 0.05), Vector3.ZERO, panels[brand], 300.0)
			_label(root, BRANDS[brand][0], Vector3(0, 0, 0.05), 0.6, 170.0)
			boards += 1
			pick += 1
		s += 36.0

# --- neon city --------------------------------------------------------------

func _advert_texture(a: Color, b: Color) -> ImageTexture:
	var img := Image.create(128, 72, false, Image.FORMAT_RGBA8)
	for y in range(72):
		for x in range(128):
			var colour := a.lerp(b, (x + y * 1.4) / 229.0)
			var ring := absf(Vector2(x - 100, y - 20).length() - 24.0)
			if ring < 3.0 or (y > 60 and y < 64):
				colour = colour.lightened(0.6)
			img.set_pixel(x, y, colour)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _free_spot(p: Vector3, gap: float) -> bool:
	return city == null or not city.network.covers(Vector2(p.x, p.z), gap)

func _billboards() -> void:
	var faces: Array = []
	var hues := [0.93, 0.55, 0.09, 0.76, 0.35, 0.0]
	for i in range(BRANDS.size()):
		faces.append(_neon(Color.WHITE, _advert_texture(Color.from_hsv(hues[i], 0.85, 0.75), Color.from_hsv(fposmod(hues[i] + 0.22, 1.0), 0.9, 0.25))))
	var steel := _plain(Color(0.08, 0.09, 0.11), 0.4, 0.7)
	var s := 90.0
	var side := 1.0
	var pick := 0
	while s < track.length - 40.0:
		var right: Vector3 = track.rights[track.index_of(s)]
		var p: Vector3 = track.at(s) + right * side * (track.HALF_WIDTH + 5.4)
		if _free_spot(p, 7.0):
			# turned half way towards the drivers coming up the road
			var facing: Vector3 = (-track.tangent_at(s) * 0.8 - right * side * 0.6)
			facing.y = 0.0
			var root := Node3D.new()
			root.transform = Transform3D(Basis.looking_at(-facing.normalized(), Vector3.UP), Vector3(p.x, 0.0, p.z))
			add_child(root)
			var brand: int = pick % BRANDS.size()
			_box(root, Vector3(0.35, 5.6, 0.35), Vector3(0, 2.8, -0.1), steel)
			_box(root, Vector3(6.4, 3.6, 0.16), Vector3(0, 7.4, -0.1), steel)
			var face := QuadMesh.new()
			face.size = Vector2(6.1, 3.35)
			face.material = faces[brand]
			var mi := MeshInstance3D.new()
			mi.mesh = face
			mi.position = Vector3(0, 7.4, 0.01)
			mi.visibility_range_end = 500.0
			root.add_child(mi)
			_label(root, BRANDS[brand][0], Vector3(-0.3, 7.2, 0.06), 0.9, 260.0)
			boards += 1
			pick += 1
		side = -side
		s += 96.0

## footbridges over the road, lit along their edges
func _bridges() -> void:
	var steel := _plain(Color(0.07, 0.08, 0.1), 0.45, 0.6)
	var cyan := _neon(Color(0.1, 0.85, 1.0))
	var pink := _neon(Color(1.0, 0.15, 0.6))
	var reach: float = track.HALF_WIDTH + 3.2
	var s := 260.0
	while s < track.length - 120.0:
		var frame := _frame(s)
		var clear := true
		for side in [-1.0, 1.0]:
			clear = clear and _free_spot(frame * Vector3(side * reach, 0, 0), 2.0)
		if not clear:
			s += 28.0
			continue
		var root := Node3D.new()
		root.transform = frame
		add_child(root)
		for side in [-1.0, 1.0]:
			_box(root, Vector3(0.6, 8.2, 0.6), Vector3(side * reach, 4.0, 0), steel)
		_box(root, Vector3(reach * 2.0 + 0.6, 1.1, 2.6), Vector3(0, 8.4, 0), steel)
		_box(root, Vector3(reach * 2.0, 0.09, 0.07), Vector3(0, 7.86, 1.3), cyan)
		_box(root, Vector3(reach * 2.0, 0.09, 0.07), Vector3(0, 8.94, 1.3), pink)
		_box(root, Vector3(reach * 2.0, 0.09, 0.07), Vector3(0, 7.86, -1.3), pink)
		_label(root, BRANDS[bridges % BRANDS.size()][0], Vector3(0, 8.4, 1.34), 0.72, 260.0, Color(0.85, 0.97, 1.0))
		bridges += 1
		s += 430.0

## a body of rings along local X (head at -X), with flukes and two fins
static func whale_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 22
	var sides := 18
	for r in range(rings + 1):
		var t := float(r) / rings
		var girth := 2.3 * pow(sin(PI * clampf(t * 0.86 + 0.06, 0.0, 1.0)), 0.75) * (1.0 - t * 0.72) + 0.14
		for k in range(sides + 1):
			var a := TAU * k / sides
			var normal := Vector3(0, cos(a), sin(a))
			st.set_normal(normal)
			st.add_vertex(Vector3(-7.0 + t * 14.0, cos(a) * girth * 0.82, sin(a) * girth))
	for r in range(rings):
		for k in range(sides):
			var a := r * (sides + 1) + k
			var b := a + sides + 1
			for index in [a, b, b + 1, a, b + 1, a + 1]:
				st.add_index(index)
	var base := (rings + 1) * (sides + 1)
	var flat: Array = [
		[Vector3(6.6, 0, 0), Vector3(9.6, 0.1, 3.4), Vector3(8.2, 0, 0.1)],
		[Vector3(6.6, 0, 0), Vector3(8.2, 0, -0.1), Vector3(9.6, 0.1, -3.4)],
		[Vector3(-3.2, -0.6, 1.7), Vector3(0.6, -2.0, 4.6), Vector3(-0.9, -0.8, 1.9)],
		[Vector3(-3.2, -0.6, -1.7), Vector3(-0.9, -0.8, -1.9), Vector3(0.6, -2.0, -4.6)],
	]
	for triangle in flat:
		for corner in triangle:
			st.set_normal(Vector3.UP)
			st.add_vertex(corner)
		for index in [base, base + 1, base + 2]:
			st.add_index(index)
		base += 3
	return st.commit()

func _whales() -> void:
	var mesh := whale_mesh()
	var colours := [Color(0.2, 0.75, 1.0), Color(0.85, 0.35, 1.0), Color(0.2, 1.0, 0.75)]
	var spots := [0.035, 0.42, 0.74]
	for i in range(spots.size()):
		var frame := _frame(float(spots[i]) * track.length)
		var material := ShaderMaterial.new()
		material.shader = HologramShader
		material.set_shader_parameter("tint", colours[i])
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 600.0
		add_child(node)
		# swimming across the road, high above the traffic
		node.global_transform = Transform3D(frame.basis, frame.origin + Vector3(0, 19.0, 0))
		holograms.append(node)
		_homes.append(node.global_transform)
