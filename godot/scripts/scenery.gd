extends Node3D
## Everything standing around the road: forests (instanced, two levels of
## detail), rocks and arches, the night city, lamp posts and the start gantry.

const Textures := preload("res://scripts/textures.gd")
const TreeBuilder := preload("res://scripts/tree_builder.gd")
const Rocks := preload("res://scripts/voxel_rocks.gd")
const RockShader := preload("res://shaders/rock.gdshader")
const BuildingShader := preload("res://shaders/building.gdshader")

const CHUNK := 96.0
const LAMP_SPACING := 46.0
const LIGHT_POOL := 8

var track
var terrain
var map_def: Dictionary
var trees
var tree_count := 0
var rock_count := 0

var _foliage: Array[MultiMeshInstance3D] = []
var _details: Array[MultiMeshInstance3D] = []
var _lamps := PackedVector3Array()
var _lamp_pool: Array[OmniLight3D] = []
var _lamp_material: StandardMaterial3D
var _building_material: ShaderMaterial
var _night := 0.0
var _draw_scale := 1.0
var _pool_timer := 0.0
var _start_lamps: Array[StandardMaterial3D] = []
var _rng := RandomNumberGenerator.new()

func build(track_ref, terrain_ref, definition: Dictionary) -> void:
	track = track_ref
	terrain = terrain_ref
	map_def = definition
	_rng.seed = str(definition.id).hash()
	trees = TreeBuilder.new()
	trees.snow = 0.85 if definition.id == "atlas" else 0.0
	trees.moss = 0.15 if definition.id == "desert" else 0.6
	_forest()
	_ground_details()
	_rocks()
	if definition.id == "neon":
		_city()
	_lamp_posts()
	_gantry()
	_chevrons()
	_occluder()

func _multi(mesh: Mesh, transforms: Array, centre: Vector3, begin: float, end: float, shadows: bool) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in range(transforms.size()):
		var t: Transform3D = transforms[i]
		t.origin -= centre
		multi.set_instance_transform(i, t)
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.position = centre
	node.visibility_range_begin = begin
	node.visibility_range_end = end
	node.visibility_range_begin_margin = 6.0 if begin > 0.0 else 0.0
	node.visibility_range_end_margin = 6.0 if end > 0.0 else 0.0
	node.set_meta("begin", begin)
	node.set_meta("end", end)
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

## groups transforms into square chunks so whole groups can be culled
func _chunked(transforms: Array) -> Dictionary:
	var out := {}
	for t in transforms:
		var key := Vector2i(floori(t.origin.x / CHUNK), floori(t.origin.z / CHUNK))
		if not out.has(key):
			out[key] = []
		out[key].append(t)
	return out

func _chunk_centre(list: Array) -> Vector3:
	var sum := Vector3.ZERO
	for t in list:
		sum += t.origin
	return sum / list.size()

func _clear_of_road(p: Vector3, gap: float) -> bool:
	return terrain.distance_to_road(p.x, p.z) > gap

func _random_spot(near: float, far: float) -> Vector3:
	var i := _rng.randi_range(0, track.count() - 1)
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	var d := near + pow(_rng.randf(), 1.6) * (far - near)
	var p: Vector3 = track.points[i] + track.rights[i] * side * d + track.tangents[i] * _rng.randf_range(-3, 3)
	p.y = terrain.height_at(p.x, p.z)
	return p

func _plant(species: String, variant: int) -> Dictionary:
	match species:
		"pine":
			return trees.pine(101 + variant)
		"palm":
			return trees.palm(201 + variant)
		"cactus":
			return trees.cactus(301 + variant)
		"dead":
			return trees.broadleaf(401 + variant, false)
	return trees.broadleaf(501 + variant, true)

func _forest() -> void:
	var wanted: int = {"atlas": 1500, "coast": 1100, "neon": 160, "desert": 420}[map_def.id]
	var species: Array = map_def.species
	var cluster := FastNoiseLite.new()
	cluster.seed = 5
	cluster.frequency = 0.012
	var lists := {}
	var placed := 0
	var city: bool = map_def.id == "neon"
	for attempt in range(wanted * 5):
		if placed >= wanted:
			break
		var p: Vector3
		if city:
			# two tidy rows of palms along the boulevard
			var i := _rng.randi_range(0, track.count() - 1)
			var side := 1.0 if _rng.randf() < 0.5 else -1.0
			p = track.points[i] + track.rights[i] * side * (track.HALF_WIDTH + 4.6)
			p.y -= 0.45
		else:
			p = _random_spot(track.HALF_WIDTH + 6.0, 150.0)
			if cluster.get_noise_2d(p.x, p.z) < -0.05 and _rng.randf() < 0.85:
				continue
		if not _clear_of_road(p, track.HALF_WIDTH + 3.6):
			continue
		if p.y < -6.4 and map_def.id == "coast":
			continue
		var pick: int = _rng.randi_range(0, species.size() - 1)
		var key := "%s_%d" % [species[pick], _rng.randi_range(0, 1)]
		if not lists.has(key):
			lists[key] = []
		var size := _rng.randf_range(0.75, 1.3)
		var turned := Basis(Vector3.UP, _rng.randf_range(0, TAU)) * Basis.from_scale(Vector3(size, size * _rng.randf_range(0.9, 1.15), size))
		lists[key].append(Transform3D(turned, p))
		placed += 1
	tree_count = placed
	for key in lists:
		var parts: PackedStringArray = key.split("_")
		var meshes := _plant(parts[0], int(parts[1]))
		var chunks := _chunked(lists[key])
		for c in chunks:
			var centre := _chunk_centre(chunks[c])
			_foliage.append(_multi(meshes.high, chunks[c], centre, 0.0, 95.0, true))
			_foliage.append(_multi(meshes.low, chunks[c], centre, 95.0, 520.0, false))

## grass tufts, dry shrubs and pebbles hugging the road
func _ground_details() -> void:
	if map_def.id == "neon":
		return
	var tuft := _tuft_mesh({"atlas": Color(0.85, 0.8, 0.55), "coast": Color(1.0, 1.1, 0.8), "desert": Color(1.6, 1.15, 0.55)}[map_def.id])
	var stone := StandardMaterial3D.new()
	var tex := Textures.pbr("rock")
	stone.albedo_texture = tex.albedo
	stone.normal_enabled = true
	stone.normal_texture = tex.normal
	stone.roughness_texture = tex.normal
	stone.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
	stone.uv1_triplanar = true
	if map_def.id == "desert":
		stone.albedo_color = Color(1.5, 0.9, 0.6)
	var sphere := SphereMesh.new()
	sphere.radius = 0.24
	sphere.height = 0.3
	sphere.radial_segments = 7
	sphere.rings = 4
	sphere.material = stone
	for kind in [[tuft, 4200, 0.7, 1.6], [sphere, 1400, 0.4, 1.7]]:
		var list: Array = []
		for attempt in range(int(kind[1]) * 2):
			if list.size() >= int(kind[1]):
				break
			var p := _random_spot(track.HALF_WIDTH + 2.0, 34.0)
			if not _clear_of_road(p, track.HALF_WIDTH + 1.6) or (map_def.id == "coast" and p.y < -6.6):
				continue
			var size := _rng.randf_range(kind[2], kind[3])
			list.append(Transform3D(Basis(Vector3.UP, _rng.randf_range(0, TAU)) * Basis.from_scale(Vector3.ONE * size), p))
		var chunks := _chunked(list)
		for c in chunks:
			_details.append(_multi(kind[0], chunks[c], _chunk_centre(chunks[c]), 0.0, 85.0, false))

func _tuft_mesh(tint: Color) -> ArrayMesh:
	var material: ShaderMaterial = trees._leaves("needle", tint)
	var geo = TreeBuilder.Geo.new()
	for k in range(3):
		var a := PI * k / 3.0
		var facing := Vector3(cos(a), 0, sin(a))
		trees._card(geo, Vector3(0, 0.3, 0), facing, Vector3.UP, Vector2(0.75, 0.66), Vector3(0, -0.6, 0), Color.WHITE, 0.25)
	var mesh := ArrayMesh.new()
	geo.commit(mesh, material)
	return mesh

func _rock_material(tint: Color, strata: float, snow: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = RockShader
	var tex := Textures.pbr("redrock" if map_def.id == "desert" else "rock")
	m.set_shader_parameter("albedo_tex", tex.albedo)
	m.set_shader_parameter("normal_tex", tex.normal)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("strata", strata)
	m.set_shader_parameter("snow", snow)
	return m

func _solid(mesh: Mesh, at: Transform3D) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	var faces := mesh.get_faces()
	for i in range(faces.size()):
		faces[i] = at.basis * faces[i]
	concave.set_faces(faces)
	shape.shape = concave
	body.add_child(shape)
	body.position = at.origin
	add_child(body)

func _rocks() -> void:
	var id: String = map_def.id
	if id == "neon":
		return
	var desert := id == "desert"
	var material := _rock_material(Color(1.15, 0.95, 0.85) if desert else Color.WHITE, 1.0 if desert else 0.25, 0.95 if id == "atlas" else 0.0)
	var variants: Array = []
	for v in range(3):
		variants.append(Rocks.boulder(700 + v, material))
	var lists: Array = [[], [], []]
	for attempt in range(900):
		if rock_count >= 220:
			break
		var p := _random_spot(track.HALF_WIDTH + 6.0, 90.0)
		var size := _rng.randf_range(0.4, 1.9)
		if not _clear_of_road(p, track.HALF_WIDTH + 2.6 + size * 3.0):
			continue
		p.y -= 0.3 * size
		var turned := Basis(Vector3.UP, _rng.randf_range(0, TAU)) * Basis.from_scale(Vector3(size, size * _rng.randf_range(0.7, 1.3), size))
		lists[_rng.randi_range(0, 2)].append(Transform3D(turned, p))
		rock_count += 1
	for v in range(3):
		var chunks := _chunked(lists[v])
		for c in chunks:
			_details.append(_multi(variants[v], chunks[c], _chunk_centre(chunks[c]), 0.0, 380.0, true))
	if desert or id == "coast":
		var column := Rocks.pillar(811, 18.0, material)
		var list: Array = []
		for attempt in range(400):
			if list.size() >= (36 if desert else 16):
				break
			var p := _random_spot(30.0, 170.0)
			if not _clear_of_road(p, 26.0):
				continue
			if id == "coast":
				if p.y > -9.0:
					continue
				p.y = -10.0
			var size := _rng.randf_range(0.6, 1.5)
			list.append(Transform3D(Basis(Vector3.UP, _rng.randf_range(0, TAU)) * Basis.from_scale(Vector3.ONE * size), p - Vector3(0, 0.8, 0)))
		var chunks := _chunked(list)
		for c in chunks:
			_details.append(_multi(column, chunks[c], _chunk_centre(chunks[c]), 0.0, 700.0, true))
	if desert or id == "atlas":
		var arch := Rocks.arch(911, 17.0, 13.0, material)
		var spots: Array = [0.22, 0.79, 0.5] if desert else [0.4]
		for f in spots:
			var s: float = f * track.length
			var p: Vector3 = track.at(s)
			var t: Vector3 = track.tangent_at(s)
			t.y = 0.0
			var turned := Basis.looking_at(t.normalized(), Vector3.UP)
			var mi := MeshInstance3D.new()
			mi.mesh = arch
			mi.transform = Transform3D(turned, p)
			add_child(mi)
			if arch.get_surface_count() > 0:
				_solid(arch, mi.transform)

func _city() -> void:
	_building_material = ShaderMaterial.new()
	_building_material.shader = BuildingShader
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	box.material = _building_material
	var list: Array = []
	var taken: Array = []
	for attempt in range(2600):
		if list.size() >= 330:
			break
		var p := _random_spot(track.HALF_WIDTH + 14.0, 190.0)
		var width := _rng.randf_range(10.0, 24.0)
		if not _clear_of_road(p, track.HALF_WIDTH + 6.0 + width * 0.75):
			continue
		var overlap := false
		for other in taken:
			if Vector2(p.x - other.x, p.z - other.y).length() < (width + other.z) * 0.7:
				overlap = true
				break
		if overlap:
			continue
		var height := _rng.randf_range(12.0, 38.0) if _rng.randf() < 0.8 else _rng.randf_range(50.0, 95.0)
		taken.append(Vector3(p.x, p.z, width))
		var turned := Basis(Vector3.UP, _rng.randf_range(0, TAU)) * Basis.from_scale(Vector3(width, height, width))
		var t := Transform3D(turned, p + Vector3(0, height * 0.5 - 1.0, 0))
		list.append(t)
		var occluder := OccluderInstance3D.new()
		var solid := BoxOccluder3D.new()
		solid.size = Vector3(width * 0.92, height * 0.95, width * 0.92)
		occluder.occluder = solid
		occluder.transform = Transform3D(Basis(turned.get_rotation_quaternion()), t.origin)
		add_child(occluder)
		_box_collider(Vector3(width, height, width), occluder.transform)
	var chunks := _chunked(list)
	for c in chunks:
		_multi(box, chunks[c], _chunk_centre(chunks[c]), 0.0, 0.0, true)

func _box_collider(size: Vector3, at: Transform3D) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.transform = at
	add_child(body)

func _lamp_posts() -> void:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.2, 0.21, 0.23)
	metal.metallic = 0.85
	metal.roughness = 0.38
	_lamp_material = StandardMaterial3D.new()
	_lamp_material.albedo_color = Color(0.9, 0.9, 0.85)
	_lamp_material.emission_enabled = true
	_lamp_material.emission = Color(1.0, 0.82, 0.55) if map_def.id != "neon" else Color(0.75, 0.85, 1.0)
	_lamp_material.emission_energy_multiplier = 0.0
	var post := ArrayMesh.new()
	var parts := [[Vector3(0.16, 7.0, 0.16), Vector3(0, 3.3, 0), metal], [Vector3(2.0, 0.12, 0.14), Vector3(-0.95, 6.75, 0), metal], [Vector3(0.75, 0.13, 0.34), Vector3(-1.85, 6.66, 0), _lamp_material]]
	for part in parts:
		var box := BoxMesh.new()
		box.size = part[0]
		var st := SurfaceTool.new()
		st.append_from(box, 0, Transform3D(Basis(), part[1]))
		st.commit(post)
		post.surface_set_material(post.get_surface_count() - 1, part[2])
	var list: Array = []
	var side := 1.0
	var s := 20.0
	while s < track.length - 20.0:
		var i: int = track.index_of(s)
		var right: Vector3 = track.rights[i]
		var p: Vector3 = track.at(s, side * (track.HALF_WIDTH + 3.9))
		p.y -= 0.4
		if terrain.distance_to_road(p.x, p.z) > track.HALF_WIDTH + 1.5:
			# the arm (local -X) reaches back over the road
			var x := right * side
			list.append(Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP).normalized()), p))
			_lamps.append(p + Vector3(0, 6.4, 0) - x * 1.85)
		side = -side
		s += LAMP_SPACING
	var chunks := _chunked(list)
	for c in chunks:
		_multi(post, chunks[c], _chunk_centre(chunks[c]), 0.0, 420.0, false)
	for i in range(LIGHT_POOL):
		var light := OmniLight3D.new()
		light.omni_range = 19.0
		light.omni_attenuation = 1.1
		light.light_color = _lamp_material.emission
		light.light_energy = 0.0
		light.light_volumetric_fog_energy = 1.6
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		_lamp_pool.append(light)

func _gantry() -> void:
	var p: Vector3 = track.at(8.0)
	var t: Vector3 = track.tangent_at(8.0)
	t.y = 0.0
	var root := Node3D.new()
	root.transform = Transform3D(Basis.looking_at(t.normalized(), Vector3.UP), p)
	add_child(root)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.08, 0.09, 0.11)
	metal.metallic = 0.7
	metal.roughness = 0.3
	var w: float = track.HALF_WIDTH + 2.2
	for part in [[Vector3(0.6, 7.6, 0.6), Vector3(-w, 3.8, 0)], [Vector3(0.6, 7.6, 0.6), Vector3(w, 3.8, 0)], [Vector3(w * 2.0 + 0.6, 1.7, 0.5), Vector3(0, 7.2, 0)]]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		box.material = metal
		mi.mesh = box
		mi.position = part[1]
		root.add_child(mi)
	var banner := Label3D.new()
	banner.text = "ILYASS  FAST"
	banner.font_size = 150
	banner.pixel_size = 0.0085
	banner.outline_size = 24
	banner.modulate = Color(1.0, 0.86, 0.2)
	banner.outline_modulate = Color(0.55, 0.02, 0.02)
	banner.position = Vector3(0, 7.2, 0.3)
	root.add_child(banner)
	for k in range(5):
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.12, 0.02, 0.02)
		material.emission_enabled = true
		material.emission = Color(1.0, 0.05, 0.02)
		material.emission_energy_multiplier = 0.0
		var lamp := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.27
		sphere.height = 0.54
		sphere.material = material
		lamp.mesh = sphere
		lamp.position = Vector3((k - 2) * 0.9, 6.05, 0.3)
		root.add_child(lamp)
		_start_lamps.append(material)

## count 0..5 red lamps, or all green
func set_start_lights(count: int, green: bool) -> void:
	for k in range(_start_lamps.size()):
		var material := _start_lamps[k]
		material.emission = Color(0.05, 1.0, 0.2) if green else Color(1.0, 0.05, 0.02)
		material.emission_energy_multiplier = 4.0 if green or k < count else 0.0

func _chevrons() -> void:
	var img := Image.create(128, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(128):
			var shifted := fposmod(x - absf(y - 32.0), 42.0)
			img.set_pixel(x, y, Color(0.95, 0.75, 0.05) if shifted < 21.0 else Color(0.02, 0.02, 0.02))
	img.generate_mipmaps()
	var texture := ImageTexture.create_from_image(img)
	var boards: Array = [[], []]
	var n: int = track.count()
	for i in range(0, n, 5):
		var k: float = track.curvature[i]
		if absf(k) < 0.0125:
			continue
		var outside := -signf(k)
		var p: Vector3 = track.points[i] + track.rights[i] * outside * (track.HALF_WIDTH + 2.7)
		var facing: Vector3 = -track.tangents[i]
		facing.y = 0.0
		boards[0 if k > 0.0 else 1].append(Transform3D(Basis.looking_at(-facing.normalized(), Vector3.UP), p + Vector3(0, 1.3, 0)))
	for dir in range(2):
		if boards[dir].is_empty():
			continue
		var material := StandardMaterial3D.new()
		material.albedo_texture = texture
		material.emission_enabled = true
		material.emission_texture = texture
		material.emission_energy_multiplier = 0.5
		material.roughness = 0.3
		material.uv1_scale = Vector3(-1.0 if dir == 0 else 1.0, 1, 1)
		var quad := QuadMesh.new()
		quad.size = Vector2(2.4, 1.0)
		quad.material = material
		var chunks := _chunked(boards[dir])
		for c in chunks:
			_multi(quad, chunks[c], _chunk_centre(chunks[c]), 0.0, 320.0, false)

## hills hide whatever stands behind them, so the GPU can skip it
func _occluder() -> void:
	if map_def.id == "neon":
		return
	var step := 32.0
	var cells := 63
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	for z in range(cells + 1):
		for x in range(cells + 1):
			var wx := -1008.0 + x * step
			var wz := -1008.0 + z * step
			var low := 1.0e9
			for dz in [-16.0, -8.0, 0.0, 8.0, 16.0]:
				for dx in [-16.0, -8.0, 0.0, 8.0, 16.0]:
					low = minf(low, terrain.height_at(wx + dx, wz + dz))
			verts.append(Vector3(wx, low - 3.0, wz))
	for z in range(cells):
		for x in range(cells):
			var a := z * (cells + 1) + x
			var b := a + cells + 1
			indices.append_array([a, a + 1, b + 1, a, b + 1, b])
	var shape := ArrayOccluder3D.new()
	shape.set_arrays(verts, indices)
	var node := OccluderInstance3D.new()
	node.occluder = shape
	add_child(node)

func set_night(night: float) -> void:
	_night = night
	_lamp_material.emission_energy_multiplier = night * 7.0
	if _building_material:
		_building_material.set_shader_parameter("night", night)
	for material in trees.materials:
		material.set_shader_parameter("glow", smoothstep(0.45, 1.0, night))

## draw distance for plants and props, lowered only when the CPU/vertex load is the limit
func set_draw_scale(value: float) -> void:
	if is_equal_approx(value, _draw_scale):
		return
	_draw_scale = value
	for node in _foliage + _details:
		var begin: float = node.get_meta("begin")
		var end: float = node.get_meta("end")
		node.visibility_range_begin = begin * value
		node.visibility_range_end = end * value

func update_lights(focus: Vector3, delta: float) -> void:
	_pool_timer -= delta
	if _night <= 0.05:
		for light in _lamp_pool:
			light.visible = false
		return
	if _pool_timer > 0.0:
		return
	_pool_timer = 0.25
	var order: Array = []
	for i in range(_lamps.size()):
		var d := _lamps[i].distance_squared_to(focus)
		if d < 150.0 * 150.0:
			order.append(Vector2(d, i))
	order.sort()
	for k in range(_lamp_pool.size()):
		var light := _lamp_pool[k]
		if k < order.size():
			light.position = _lamps[int(order[k].y)]
			light.light_energy = _night * 5.0 * (1.0 - smoothstep(100.0, 150.0, sqrt(order[k].x)))
			light.visible = true
		else:
			light.visible = false
