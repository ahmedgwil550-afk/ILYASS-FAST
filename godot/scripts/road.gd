extends Node3D
## Road ribbon with kerbs and shoulders, its collision, and the guard rails.

const Textures := preload("res://scripts/textures.gd")
const RoadShader := preload("res://shaders/road.gdshader")
const CHUNK := 48
const FORD_DEPTH := 0.24
const OCCLUDER_LAYER := 1

var track
var material: ShaderMaterial

func build(track_ref, map_def: Dictionary) -> void:
	track = track_ref
	material = ShaderMaterial.new()
	material.shader = RoadShader
	var asphalt := Textures.pbr("tarmac")
	var ice := Textures.pbr("ice")
	material.set_shader_parameter("albedo_tex", asphalt.albedo)
	material.set_shader_parameter("normal_tex", asphalt.normal)
	material.set_shader_parameter("ice_albedo", ice.albedo)
	material.set_shader_parameter("ice_normal", ice.normal)
	material.set_shader_parameter("noise_tex", _noise_texture())
	material.set_shader_parameter("half_width", track.HALF_WIDTH)
	var wet: bool = map_def.get("wet", false)
	material.set_shader_parameter("wetness", 0.95 if wet else 0.0)
	material.set_shader_parameter("rain", 1.0 if wet else 0.0)
	material.set_shader_parameter("snow", 0.95 if map_def.id == "atlas" else 0.0)
	material.set_shader_parameter("dust", 0.9 if map_def.id == "desert" else (0.45 if map_def.id == "coast" else 0.0))

	var shoulder_kind: String = {"rain": "grass", "atlas": "snow", "coast": "beach", "neon": "concrete", "desert": "sand"}[map_def.id]
	var shoulder := StandardMaterial3D.new()
	var tex := Textures.pbr(shoulder_kind)
	shoulder.albedo_texture = tex.albedo
	shoulder.normal_enabled = true
	shoulder.normal_texture = tex.normal
	shoulder.roughness_texture = tex.normal
	shoulder.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
	shoulder.uv1_scale = Vector3(0.2, 0.2, 1.0)
	shoulder.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	var n: int = track.count()
	var start := 0
	while start < n:
		_chunk(start, mini(CHUNK, n - start), shoulder)
		start += CHUNK
	_rails(map_def)

static func _noise_texture() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = 31
	noise.frequency = 0.016
	noise.fractal_octaves = 5
	var img := noise.get_seamless_image(512, 512)
	img.convert(Image.FORMAT_L8)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## fords are shallow dips in the road
func dip(s: float) -> float:
	for w in track.def.water:
		var a: float = float(w[0]) * track.length
		var b: float = float(w[1]) * track.length
		if s > a - 8.0 and s < b + 8.0:
			return FORD_DEPTH * smoothstep(a - 8.0, a + 4.0, s) * (1.0 - smoothstep(b - 4.0, b + 8.0, s))
	return 0.0

func _vertex_color(s: float, kerb: float) -> Color:
	var ice := 0.0
	var wet := 0.0
	if not track.def.ice.is_empty():
		var a: float = float(track.def.ice[0]) * track.length
		var b: float = float(track.def.ice[1]) * track.length
		ice = smoothstep(a - 6.0, a + 6.0, s) * (1.0 - smoothstep(b - 6.0, b + 6.0, s))
	for w in track.def.water:
		var a: float = float(w[0]) * track.length
		var b: float = float(w[1]) * track.length
		wet = maxf(wet, smoothstep(a - 40.0, a, s) * (1.0 - smoothstep(b, b + 60.0, s)))
	var line := 1.0 if s > 2.0 and s < 6.0 else 0.0
	return Color(ice, wet, line, kerb)

func _chunk(first: int, rows: int, shoulder: Material) -> void:
	var hw: float = track.HALF_WIDTH
	# [offset, height, kerb]; separate strips keep the kerb colour crisp
	var road_strips := [
		[[-hw - 1.1, 0.075, 1.0], [-hw, 0.025, 1.0]],
		[[-hw, 0.025, 0.0], [-hw * 0.5, 0.03, 0.0], [0.0, 0.035, 0.0], [hw * 0.5, 0.03, 0.0], [hw, 0.025, 0.0]],
		[[hw, 0.025, 1.0], [hw + 1.1, 0.075, 1.0]],
	]
	# the city is flat, so its shoulders only dip just under the pavement
	var verge := -0.14 if track.def.id == "neon" else -0.56
	var side_strips := [
		[[-hw - 3.0, verge, 0.0], [-hw - 1.1, 0.075, 0.0]],
		[[hw + 1.1, 0.075, 0.0], [hw + 3.0, verge, 0.0]],
	]
	var mesh := ArrayMesh.new()
	var faces: Array = []
	_add_surface(mesh, faces, road_strips, first, rows, material)
	_add_surface(mesh, faces, side_strips, first, rows, shoulder)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(PackedVector3Array(faces))
	shape.shape = concave
	body.add_child(shape)
	add_child(body)

func _add_surface(mesh: ArrayMesh, faces: Array, strips: Array, first: int, rows: int, mat: Material) -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var n: int = track.count()
	for strip in strips:
		var base := verts.size()
		var cols: int = strip.size()
		for r in range(rows + 1):
			var i := (first + r) % n
			var s: float = (first + r) * track.step
			var p: Vector3 = track.points[i]
			var right: Vector3 = track.rights[i]
			var drop := dip(s)
			for c in strip:
				verts.append(p + right * float(c[0]) + Vector3(0, float(c[1]) - drop, 0))
				normals.append(Vector3.UP)
				tangents.append_array([right.x, right.y, right.z, 1.0])
				uvs.append(Vector2(c[0], s))
				colors.append(_vertex_color(s, c[2]))
		for r in range(rows):
			for c in range(cols - 1):
				var l0 := base + r * cols + c
				var l1 := l0 + cols
				for index in [l0, l1, l1 + 1, l0, l1 + 1, l0 + 1]:
					indices.append(index)
					faces.append(verts[index])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

## Rails guard the outside of tight corners; the city and the rain circuit are
## walled on both sides.
func _rails(map_def: Dictionary) -> void:
	var city: bool = map_def.id == "neon"
	var circuit: bool = map_def.id == "rain"
	var n: int = track.count()
	var transforms: Array[Transform3D] = []
	var faces := PackedVector3Array()
	for side in [-1.0, 1.0]:
		var offset: float = side * (track.HALF_WIDTH + (2.4 if city else 3.4))
		for i in range(n):
			var j := (i + 1) % n
			var k: float = track.curvature[i]
			if not city and not circuit and (absf(k) < 0.0085 or signf(k) == side):
				continue
			var a: Vector3 = track.points[i] + track.rights[i] * offset
			var b: Vector3 = track.points[j] + track.rights[j] * offset
			var forward := (b - a).normalized()
			transforms.append(Transform3D(Basis.looking_at(forward, Vector3.UP) * Basis.from_scale(Vector3(1, 1, a.distance_to(b) / 4.0)), (a + b) * 0.5))
			var h := Vector3(0, 1.1, 0)
			var low := Vector3(0, -0.6, 0)
			faces.append_array([a + low, b + low, b + h, a + low, b + h, a + h])
	if transforms.is_empty():
		return
	var rail := ArrayMesh.new()
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.55, 0.57, 0.6) if not city else Color(0.3, 0.31, 0.34)
	metal.metallic = 0.85 if not city else 0.0
	metal.roughness = 0.34 if not city else 0.75
	if circuit:
		metal.albedo_color = Color(0.5, 0.52, 0.54)
		metal.metallic = 0.0
		metal.roughness = 0.6
	metal.roughness_texture = _noise_texture()
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.1, 0.9, 1.0)
	glow.emission_enabled = true
	glow.emission = Color(0.1, 0.85, 1.0)
	glow.emission_energy_multiplier = 3.0
	var boxes := [[Vector3(0.12, 0.34, 4.0), Vector3(0, 0.62, 0), metal], [Vector3(0.1, 0.85, 0.14), Vector3(0, 0.32, -1.9), metal]]
	if city:
		boxes = [[Vector3(0.5, 0.9, 4.0), Vector3(0, 0.45, 0), metal], [Vector3(0.53, 0.07, 3.7), Vector3(0, 0.72, 0), glow]]
	elif circuit:  # a low concrete wall; the catch fence stands on top
		boxes = [[Vector3(0.4, 0.95, 4.0), Vector3(0, 0.42, 0), metal]]
	for part in boxes:
		var box := BoxMesh.new()
		box.size = part[0]
		var st := SurfaceTool.new()
		st.append_from(box, 0, Transform3D(Basis(), part[1]))
		st.commit(rail)
		rail.surface_set_material(rail.get_surface_count() - 1, part[2])
	var per_chunk := 40
	for start in range(0, transforms.size(), per_chunk):
		var count := mini(per_chunk, transforms.size() - start)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = rail
		multi.instance_count = count
		for i in range(count):
			multi.set_instance_transform(i, transforms[start + i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = multi
		mmi.visibility_range_end = 420.0
		add_child(mmi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(faces)
	shape.shape = concave
	body.add_child(shape)
	add_child(body)
