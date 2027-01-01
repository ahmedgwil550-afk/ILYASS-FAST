extends Node3D
## 2 x 2 km of landscape around the circuit, drawn with Terrain3D (with a plain
## mesh fallback). Heights, texture layers and baked ambient occlusion are all
## computed here, so there are no terrain files to ship.

const Textures := preload("res://scripts/textures.gd")
const CityGrid := preload("res://scripts/city/city_grid.gd")
const Guard := preload("res://scripts/terrain_guard.gd")
const SIZE := 512
const SPACING := 4.0
const ORIGIN := -1024.0
const SEA_LEVEL := -7.6
static var use_terrain3d := true   # test-only switch
const LAYERS := {
	"rain": ["grass", "dirt", "gravel", "rock"],
	"atlas": ["snow", "rock", "gravel", "ice"],
	"coast": ["beach", "grass", "rock", "dirt"],
	"neon": ["concrete", "asphalt", "rock", "dirt"],
	"desert": ["sand", "redrock", "gravel", "dirt"],
}
## average colour of each layer, used by the fallback mesh
const FLAT := {"snow": Color(0.86, 0.9, 0.96), "rock": Color(0.33, 0.31, 0.3), "gravel": Color(0.42, 0.4, 0.37),
	"ice": Color(0.52, 0.7, 0.8), "beach": Color(0.86, 0.77, 0.58), "grass": Color(0.18, 0.31, 0.07),
	"dirt": Color(0.31, 0.23, 0.15), "concrete": Color(0.24, 0.24, 0.26), "asphalt": Color(0.09, 0.09, 0.1),
	"sand": Color(0.82, 0.64, 0.41), "redrock": Color(0.55, 0.26, 0.13)}

const WATER_FLAG := 1
const ICE_FLAG := 2
const CANYON_FLAG := 4

var track
var map_def: Dictionary
var heights := PackedFloat32Array()
var road_distance := PackedFloat32Array()
var terrain: Node3D
var _control := PackedInt32Array()
var _color := PackedByteArray()
var _road_y := PackedFloat32Array()
var _flags := PackedByteArray()
var _frames_shown := 0

func build(track_ref, definition: Dictionary) -> void:
	track = track_ref
	map_def = definition
	_stamp_road()
	_compute_heights()
	_paint()
	var control := _control
	var color := _color
	_collision()
	set_process(false)
	if use_terrain3d and ClassDB.class_exists("Terrain3D") and Guard.allow():
		_build_terrain3d(control, color)
		print("ground: Terrain3D")
		set_process(true)
	else:
		_build_fallback(control, color)
		print("ground: plain meshes")

func _process(_delta: float) -> void:
	_frames_shown += 1
	if _frames_shown >= 90:
		Guard.survived()
		set_process(false)

func _exit_tree() -> void:
	Guard.forget()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		Guard.forget()

func set_camera(camera: Camera3D) -> void:
	if terrain and terrain.has_method("set_camera"):
		terrain.call("set_camera", camera)

func height_at(x: float, z: float) -> float:
	var fx := clampf((x - ORIGIN) / SPACING, 0.0, SIZE - 1.001)
	var fz := clampf((z - ORIGIN) / SPACING, 0.0, SIZE - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var k := iz * SIZE + ix
	return lerpf(lerpf(heights[k], heights[k + 1], tx), lerpf(heights[k + SIZE], heights[k + SIZE + 1], tx), tz)

func distance_to_road(x: float, z: float) -> float:
	var ix := clampi(int((x - ORIGIN) / SPACING), 0, SIZE - 1)
	var iz := clampi(int((z - ORIGIN) / SPACING), 0, SIZE - 1)
	return road_distance[iz * SIZE + ix]

func _in_any(s: float, ranges: Array) -> bool:
	for r in ranges:
		if track.in_range(s, r):
			return true
	return false

func _stamp_road() -> void:
	var total := SIZE * SIZE
	road_distance.resize(total)
	road_distance.fill(1.0e12)
	_road_y.resize(total)
	_flags.resize(total)
	var reach := 20
	for i in range(0, track.count(), 2):
		var p: Vector3 = track.points[i]
		var s: float = i * track.step
		var flag := 0
		if _in_any(s, map_def.water):
			flag |= WATER_FLAG
		if track.in_range(s, map_def.ice):
			flag |= ICE_FLAG
		if _in_any(s, map_def.canyon):
			flag |= CANYON_FLAG
		var cx := int((p.x - ORIGIN) / SPACING)
		var cz := int((p.z - ORIGIN) / SPACING)
		for z in range(maxi(cz - reach, 0), mini(cz + reach + 1, SIZE)):
			var dz := ORIGIN + z * SPACING - p.z
			var row := z * SIZE
			for x in range(maxi(cx - reach, 0), mini(cx + reach + 1, SIZE)):
				var dx := ORIGIN + x * SPACING - p.x
				var d := dx * dx + dz * dz
				if d < road_distance[row + x]:
					road_distance[row + x] = d
					_road_y[row + x] = p.y
					_flags[row + x] = flag
	for k in range(total):
		road_distance[k] = sqrt(road_distance[k])

func _compute_heights() -> void:
	var ridge := FastNoiseLite.new()
	ridge.seed = 11
	ridge.frequency = 0.0024
	ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridge.fractal_octaves = 5
	var hills := FastNoiseLite.new()
	hills.seed = 23
	hills.frequency = 0.0085
	hills.fractal_octaves = 4
	var radius: float = map_def.radius
	var harmonics: Array = map_def.harmonics
	var mountain: float = map_def.mountain
	var road_hills: float = map_def.hills
	var id: String = map_def.id
	var roll: float = {"rain": 5.0, "atlas": 14.0, "coast": 9.0, "neon": 0.0, "desert": 8.0}[id]
	heights.resize(SIZE * SIZE)
	for z in range(SIZE):
		var wz := ORIGIN + z * SPACING
		for x in range(SIZE):
			var wx := ORIGIN + x * SPACING
			var k := z * SIZE + x
			var a := atan2(wz, wx)
			var rho := sqrt(wx * wx + wz * wz)
			var r := radius
			for h in harmonics:
				r += radius * float(h[1]) * sin(float(h[0]) * a + float(h[2]))
			var dr := absf(rho - r)
			var base := road_hills * (sin(2.0 * a + 1.3) * 0.65 + sin(3.0 * a + 0.2) * 0.35)
			var natural := base - 0.6 + hills.get_noise_2d(wx, wz) * roll * smoothstep(14.0, 80.0, dr)
			if mountain > 0.0:
				var peak := clampf(ridge.get_noise_2d(wx, wz) * 0.5 + 0.5, 0.0, 1.0)
				if id == "desert":
					# flat-topped mesas with stepped sides
					var m := smoothstep(0.55, 0.8, peak)
					peak = (floorf(m * 4.0) + smoothstep(0.6, 1.0, fposmod(m * 4.0, 1.0))) / 4.0 * 0.75
				else:
					peak = peak * peak
				natural += peak * mountain * smoothstep(55.0, 280.0, dr)
			var height := natural
			var d := road_distance[k]
			if id == "neon":
				# a city stands on flat land; only the ford keeps its trench
				heights[k] = CityGrid.GROUND
				if d < 11.0 and _flags[k] & WATER_FLAG:
					heights[k] = _road_y[k] - 0.85
				continue
			if d < 80.0:
				var ry := _road_y[k]
				var flags := _flags[k]
				var bed := ry - 0.48
				var w := smoothstep(11.0, 78.0, d)
				if flags & WATER_FLAG:
					bed = ry - 0.85
					if d > 11.0:
						bed = ry + 0.12
						w = smoothstep(15.0, 78.0, d)
				if flags & CANYON_FLAG:
					var wall := ry + 30.0 + hills.get_noise_2d(wx * 3.0, wz * 3.0) * 16.0
					if flags & WATER_FLAG == 0:
						w = smoothstep(14.0, 32.0, d)
					natural = lerpf(maxf(natural, wall), natural, smoothstep(58.0, 80.0, d))
				height = lerpf(bed, natural, w)
			if id == "coast" and rho > r:
				var sector := smoothstep(-1.5, -1.1, a) * (1.0 - smoothstep(1.2, 1.6, a))
				if sector > 0.0:
					var sink := sector * smoothstep(20.0, 75.0, minf(d, dr) if d < 80.0 else dr)
					height = lerpf(height, -13.0, sink)
			heights[k] = height

func _paint() -> void:
	var total := SIZE * SIZE
	_control.resize(total)
	_color.resize(total * 4)
	# ambient occlusion: how far a point sits below its surroundings
	var half := SIZE / 2
	var ao := PackedFloat32Array()
	ao.resize(half * half)
	var ring := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]
	for z in range(half):
		for x in range(half):
			var h := heights[z * 2 * SIZE + x * 2]
			var occlusion := 0.0
			for radius in [3, 10]:
				var sum := 0.0
				for o in ring:
					var sx := clampi(x * 2 + o.x * radius, 0, SIZE - 1)
					var sz := clampi(z * 2 + o.y * radius, 0, SIZE - 1)
					sum += heights[sz * SIZE + sx]
				occlusion += maxf(sum / 8.0 - h, 0.0) / (radius * SPACING)
			ao[z * half + x] = 1.0 - clampf(occlusion * 1.5, 0.0, 0.55)
	var noise := FastNoiseLite.new()
	noise.seed = 41
	noise.frequency = 0.02
	noise.fractal_octaves = 3
	var id: String = map_def.id
	for z in range(SIZE):
		for x in range(SIZE):
			var k := z * SIZE + x
			var h := heights[k]
			var dx := heights[z * SIZE + mini(x + 1, SIZE - 1)] - heights[z * SIZE + maxi(x - 1, 0)]
			var dz := heights[mini(z + 1, SIZE - 1) * SIZE + x] - heights[maxi(z - 1, 0) * SIZE + x]
			var slope := sqrt(dx * dx + dz * dz) / (2.0 * SPACING)
			var d := road_distance[k]
			var wx := ORIGIN + x * SPACING
			var wz := ORIGIN + z * SPACING
			var v := noise.get_noise_2d(wx, wz)
			var base := 0
			var over := 1
			var blend := smoothstep(0.45, 0.95, slope + v * 0.25)
			var tint := Color(1, 1, 1) * (1.0 + v * 0.18)
			var rough := 0.5
			match id:
				"rain":
					# sodden grass, muddy patches, a gravel trap beside the road
					blend = clampf(v * 1.3, 0.0, 0.65)
					rough = 0.42 + v * 0.2
					tint *= 0.86
					if d < 15.0:
						over = 2
						blend = clampf(0.55 - v, 0.0, 0.9)
				"atlas":
					if d < 15.0 and blend < 0.3:
						over = 2
						blend = clampf(0.45 - v, 0.0, 0.85)
					if d < 48.0 and _flags[k] & ICE_FLAG:
						base = 3
						over = 0
						blend = smoothstep(0.1, 0.5, v)
				"coast":
					base = 1
					over = 2
					if h < SEA_LEVEL + 4.5 or d < 22.0 + v * 14.0:
						base = 0
					if d < 12.0:
						over = 3
						blend = clampf(0.35 + v, 0.0, 0.8)
					if h < SEA_LEVEL + 0.6:
						tint *= Color(0.62, 0.66, 0.68)
						rough = 0.15
				"neon":
					base = 0
					over = 1
					blend = smoothstep(0.05, 0.35, v)
					rough = 0.32 + v * 0.2
				"desert":
					if d < 14.0:
						over = 2
						blend = clampf(0.4 + v, 0.0, 0.8)
					elif h > _road_y[k] + 6.0 and d < 80.0 or h > 14.0:
						base = 1
					if base == 1 or over == 1 and blend > 0.4:
						# sedimentary bands in the rock faces
						var band := 1.0 + sin(h * 0.62 + v * 2.0) * 0.22 + sin(h * 1.9) * 0.08
						tint *= Color(band, band * 0.96, band * 0.92)
			_control[k] = (base << 27) | (over << 22) | (int(clampf(blend, 0.0, 1.0) * 255.0) << 14)
			var shade := ao[mini(z / 2, half - 1) * half + mini(x / 2, half - 1)]
			var j := k * 4
			_color[j] = int(clampf(tint.r * shade * 0.92, 0.0, 1.0) * 255.0)
			_color[j + 1] = int(clampf(tint.g * shade * 0.92, 0.0, 1.0) * 255.0)
			_color[j + 2] = int(clampf(tint.b * shade * 0.92, 0.0, 1.0) * 255.0)
			_color[j + 3] = int(clampf(rough, 0.0, 1.0) * 255.0)

func _collision() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var map := HeightMapShape3D.new()
	map.map_width = SIZE
	map.map_depth = SIZE
	var scaled := heights.duplicate()
	for i in range(scaled.size()):
		scaled[i] /= SPACING
	map.map_data = scaled
	shape.shape = map
	shape.scale = Vector3.ONE * SPACING
	var centre := ORIGIN + (SIZE - 1) * SPACING * 0.5
	shape.position = Vector3(centre, 0, centre)
	body.add_child(shape)
	add_child(body)

func _build_terrain3d(control: PackedInt32Array, color: PackedByteArray) -> void:
	terrain = ClassDB.instantiate("Terrain3D") as Node3D
	var assets = ClassDB.instantiate("Terrain3DAssets")
	var layers: Array = LAYERS[map_def.id]
	for i in range(layers.size()):
		var tex := Textures.pbr(layers[i])
		var asset = ClassDB.instantiate("Terrain3DTextureAsset")
		asset.set("name", layers[i])
		asset.set("albedo_texture", tex.albedo)
		asset.set("normal_texture", tex.normal)
		asset.set("uv_scale", 0.16)
		asset.set("detiling_rotation", 0.25)
		asset.set("ao_strength", 0.7)
		assets.call("set_texture_asset", i, asset)
	var material = ClassDB.instantiate("Terrain3DMaterial")
	material.set("auto_shader_enabled", false)
	material.set("world_background", 0)
	terrain.set("region_size", 256)
	terrain.set("vertex_spacing", SPACING)
	terrain.set("assets", assets)
	terrain.set("material", material)
	terrain.set("collision_mode", 0)
	terrain.set("free_editor_textures", false)
	add_child(terrain)
	var height_image := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, heights.to_byte_array())
	var control_image := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, control.to_byte_array())
	var color_image := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, color)
	var data = terrain.get("data")
	data.call("import_images", [height_image, control_image, color_image], Vector3(ORIGIN, 0, ORIGIN), 0.0, 1.0)

func _build_fallback(control: PackedInt32Array, color: PackedByteArray) -> void:
	var layers: Array = LAYERS[map_def.id]
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.85
	var detail := Textures.pbr(layers[0])
	material.normal_enabled = true
	material.normal_texture = detail.normal
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * 0.12
	var cells := 64
	for cz in range(0, SIZE - 1, cells):
		for cx in range(0, SIZE - 1, cells):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var cols := mini(cells, SIZE - 1 - cx) + 1
			var rows := mini(cells, SIZE - 1 - cz) + 1
			for r in range(rows):
				for c in range(cols):
					var x := cx + c
					var z := cz + r
					var k := z * SIZE + x
					var bits := control[k]
					var base: Color = FLAT[layers[(bits >> 27) & 31]]
					var over: Color = FLAT[layers[(bits >> 22) & 31]]
					var mixed := base.lerp(over, float((bits >> 14) & 255) / 255.0)
					var tint := Color(color[k * 4] / 255.0, color[k * 4 + 1] / 255.0, color[k * 4 + 2] / 255.0)
					st.set_color((mixed * tint).srgb_to_linear())
					st.add_vertex(Vector3(ORIGIN + x * SPACING, heights[k], ORIGIN + z * SPACING))
			for r in range(rows - 1):
				for c in range(cols - 1):
					var a := r * cols + c
					for index in [a, a + 1, a + cols + 1, a, a + cols + 1, a + cols]:
						st.add_index(index)
			st.generate_normals()
			st.generate_tangents()
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = material
			add_child(mi)
