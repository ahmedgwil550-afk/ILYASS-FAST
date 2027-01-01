extends Node3D
## Water surfaces plus one planar reflection camera that follows whichever
## surface is closest to the viewer. On wet maps the same camera mirrors the
## whole road, which is flat there.

const WaterShader := preload("res://shaders/water.gdshader")
const WATER_LAYER := 4
const RANGE := 190.0
const ROAD_LEVEL := 0.03

var surfaces: Array = []
var viewport: SubViewport
var mirror: Camera3D
var reflections := true
var scale_factor := 0.34
var active := false
var road_material: ShaderMaterial   # set on wet maps
var reach := 600.0
var _normal: ImageTexture

func _ready() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(426, 200)
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.positional_shadow_atlas_size = 0
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.mesh_lod_threshold = 6.0
	add_child(viewport)
	mirror = Camera3D.new()
	mirror.cull_mask = 0xFFFFF & ~WATER_LAYER
	mirror.far = 600.0
	viewport.add_child(mirror)

func set_environment(env: Environment) -> void:
	mirror.environment = env

## lets a wet road borrow the mirror; the road itself is never in it, because
## seen from below its faces are culled
func set_road(material: ShaderMaterial) -> void:
	road_material = material
	material.set_shader_parameter("mirror_tex", viewport.get_texture())

func _normal_texture() -> ImageTexture:
	if _normal:
		return _normal
	var noise := FastNoiseLite.new()
	noise.seed = 57
	noise.frequency = 0.028
	noise.fractal_octaves = 4
	var img := noise.get_seamless_image(256, 256)
	img.bump_map_to_normal_map(9.0)
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps(true)
	_normal = ImageTexture.create_from_image(img)
	return _normal

func _material(swell: float, ripple: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WaterShader
	m.set_shader_parameter("normal_tex", _normal_texture())
	m.set_shader_parameter("swell", swell)
	m.set_shader_parameter("ripple", ripple)
	m.set_shader_parameter("reflection_tex", viewport.get_texture())
	return m

func _register(mi: MeshInstance3D, mat: ShaderMaterial, level: float, centre: Vector3, radius: float) -> void:
	mi.layers = WATER_LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = mat
	add_child(mi)
	surfaces.append({"node": mi, "material": mat, "level": level, "centre": centre, "radius": radius})

## a ford: a strip of shallow water across the road between two lap fractions
func add_ford(track, range_def: Array) -> void:
	var a: float = float(range_def[0]) * track.length
	var b: float = float(range_def[1]) * track.length
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var rows := maxi(2, int((b - a) / 4.0) + 1)
	var level: float = track.at((a + b) * 0.5).y - 0.045
	for r in range(rows):
		var s := lerpf(a - 2.0, b + 2.0, float(r) / (rows - 1))
		var p: Vector3 = track.at(s)
		var right: Vector3 = track.rights[track.index_of(s)]
		for d in [-11.0, -5.5, 0.0, 5.5, 11.0]:
			var v: Vector3 = p + right * d
			v.y = level
			verts.append(v)
			normals.append(Vector3.UP)
	for r in range(rows - 1):
		for c in range(4):
			var l0 := r * 5 + c
			var l1 := l0 + 5
			indices.append_array([l0, l1, l1 + 1, l0, l1 + 1, l0 + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := _material(0.0, 0.22)
	if track.def.get("wet", false):
		# on a road already awash, a ford is only a deeper, clearer sheet
		mat.set_shader_parameter("ripple", 0.07)
		mat.set_shader_parameter("foam_amount", 0.05)
		mat.set_shader_parameter("opacity", 0.4)
	_register(mi, mat, level, track.at((a + b) * 0.5), (b - a) * 0.5 + 11.0)

func add_sea(level: float, size: float) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	plane.subdivide_width = 120
	plane.subdivide_depth = 120
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.position = Vector3(0, level, 0)
	var mat := _material(0.12, 0.3)
	mat.set_shader_parameter("shallow", Color(0.05, 0.55, 0.55))
	mat.set_shader_parameter("deep", Color(0.0, 0.1, 0.22))
	_register(mi, mat, level, Vector3.ZERO, size)

func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or (surfaces.is_empty() and road_material == null):
		return
	var eye := cam.global_position
	var best = null
	var best_d := RANGE
	for s in surfaces:
		var d: float = maxf(Vector2(eye.x - s.centre.x, eye.z - s.centre.z).length() - s.radius, 0.0)
		if d < best_d:
			best_d = d
			best = s
	for s in surfaces:
		s.material.set_shader_parameter("use_reflection", 1.0 if reflections and s == best else 0.0)
	var wet := road_material != null
	if wet:
		road_material.set_shader_parameter("mirror_on", 1.0 if reflections else 0.0)
	active = reflections and (wet or best != null)
	if not active:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	# a mirror across the whole road needs more pixels than a short ford
	var share := minf(scale_factor * (1.45 if wet else 1.0), 0.5)
	var size := Vector2i(Vector2(get_viewport().size) * share)
	if absi(size.x - viewport.size.x) > 8 or absi(size.y - viewport.size.y) > 8:
		viewport.size = size.max(Vector2i(64, 64))
	# the fords of a wet map lie within centimetres of the road
	var level: float = ROAD_LEVEL if wet else float(best.level)
	var t := cam.get_camera_transform()
	var b := t.basis
	var mirrored := Basis(Vector3(b.x.x, -b.x.y, b.x.z), Vector3(-b.y.x, b.y.y, -b.y.z), Vector3(b.z.x, -b.z.y, b.z.z))
	var origin := t.origin
	origin.y = 2.0 * level - origin.y
	mirror.global_transform = Transform3D(mirrored, origin)
	mirror.fov = cam.fov
	mirror.far = reach
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
