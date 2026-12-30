extends RefCounted
## Turns an imported GLB/FBX car into a game car: normalised size and heading,
## glossy clear-coat paint, spinning wheels, brake / reverse / head lights.

const LENGTH := 4.6
const GROUND := -0.45
const CAR_LAYER := 2
## two brake lamps, two reverse lamps, two headlamps: x, y and which side
const LAMP_SPOTS := [Vector3(-0.66, 0.24, 1), Vector3(0.66, 0.24, 1), Vector3(-0.22, 0.02, 1),
	Vector3(0.22, 0.02, 1), Vector3(-0.68, 0.02, -1), Vector3(0.68, 0.02, -1)]

static var _cache := {}
static var _smudge: ImageTexture
static var _blob: ImageTexture

static func clear_cache() -> void:
	for key in _cache:
		_cache[key].root.free()
	_cache.clear()

## returns {"root", "wheel_pivots", "brake_material", "reverse_lamps", "headlamps"}
static func build(spec: Dictionary, paint: Color, player: bool) -> Dictionary:
	var proto := _prototype(spec)
	var root: Node3D = proto.root.duplicate()
	var pivots: Array = []
	for i in range(4):
		pivots.append(root.get_node_or_null("Wheel%d" % i))
	# paint is per car, so give each instance its own tinted materials
	var tinted := {}
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		for i in range(mesh.get_surface_count()):
			var mat := mi.get_surface_override_material(i) as Material
			if mat == null:
				mat = mesh.surface_get_material(i)
			if mat is BaseMaterial3D and proto.paint_names.has(mat.resource_name) and paint != Color.WHITE:
				if not tinted.has(mat):
					var copy: BaseMaterial3D = mat.duplicate()
					copy.albedo_color = copy.albedo_color * paint
					tinted[mat] = copy
				mi.set_surface_override_material(i, tinted[mat])
		if not player and mi.get_meta("interior", false):
			mi.visible = false

	var lamp_z: Array = proto.lamp_z
	var brake := _own_tail_lamps(root)
	if brake == null:
		brake = StandardMaterial3D.new()
		brake.albedo_color = Color(0.25, 0.0, 0.0)
		brake.roughness = 0.15
		brake.emission_enabled = true
		brake.emission = Color(1.0, 0.02, 0.01)
		brake.emission_energy_multiplier = 0.9
		for i in range(2):
			_lamp(root, Vector3(LAMP_SPOTS[i].x, LAMP_SPOTS[i].y, lamp_z[i] + 0.004), Vector3(0.3, 0.045, 0.03), brake)
	var half: float = proto.half_length

	var reverse := Node3D.new()
	reverse.name = "ReverseLamps"
	root.add_child(reverse)
	var white := _emissive(Color(0.95, 0.97, 1.0), 6.0)
	for i in range(2, 4):
		_lamp(reverse, Vector3(LAMP_SPOTS[i].x, LAMP_SPOTS[i].y, lamp_z[i] + 0.004), Vector3(0.14, 0.05, 0.03), white)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.9, 0.93, 1.0)
	glow.light_energy = 1.4
	glow.omni_range = 7.0
	glow.position = Vector3(0, 0.3, half + 0.5)
	reverse.add_child(glow)
	reverse.visible = false

	var headlamps: Array = []
	var lens := _emissive(Color(1.0, 0.95, 0.82), 9.0)
	var lens_group := Node3D.new()
	root.add_child(lens_group)
	for i in range(4, 6):
		_lamp(lens_group, Vector3(LAMP_SPOTS[i].x, LAMP_SPOTS[i].y, lamp_z[i] - 0.004), Vector3(0.24, 0.06, 0.03), lens)
	headlamps.append(lens_group)
	var beams: Array = [-0.62, 0.62] if player else [0.0]
	for x in beams:
		var beam := SpotLight3D.new()
		beam.light_color = Color(1.0, 0.93, 0.8)
		beam.light_energy = 26.0 if player else 10.0
		beam.spot_range = 85.0 if player else 40.0
		beam.spot_angle = 33.0
		beam.spot_attenuation = 0.6
		beam.light_volumetric_fog_energy = 1.6 if player else 0.0
		beam.shadow_enabled = player and x < 0.0
		beam.position = Vector3(x, 0.45, -half - 0.05)
		beam.rotation.x = -0.085
		beam.distance_fade_enabled = not player
		beam.distance_fade_begin = 120.0
		root.add_child(beam)
		headlamps.append(beam)
	if player:
		# a low lamp only grazes the road; this higher one, out of sight above
		# the roof, lays the light on the asphalt ahead
		var fill := SpotLight3D.new()
		fill.light_color = Color(1.0, 0.93, 0.82)
		fill.light_energy = 11.0
		fill.spot_range = 48.0
		fill.spot_angle = 44.0
		fill.spot_attenuation = 0.55
		fill.light_volumetric_fog_energy = 0.0
		fill.position = Vector3(0, 3.4, -1.6)
		fill.rotation.x = -0.3
		root.add_child(fill)
		headlamps.append(fill)
	for lamp in headlamps:
		lamp.visible = false

	# soft contact shadow: the ambient occlusion under the car
	var blob := Decal.new()
	blob.size = Vector3(2.7, 1.6, 5.2)
	blob.position = Vector3(0, -0.2, 0)
	blob.texture_albedo = _blob_texture()
	blob.modulate = Color(0, 0, 0, 0.72)
	blob.cull_mask = 1
	blob.upper_fade = 0.3
	blob.lower_fade = 0.3
	blob.distance_fade_enabled = true
	blob.distance_fade_begin = 90.0
	root.add_child(blob)

	return {"root": root, "wheel_pivots": pivots, "brake_material": brake,
		"reverse_lamps": reverse, "headlamps": headlamps}

## a model that already has red lamps uses them as its brake lights
static func _own_tail_lamps(root: Node3D) -> StandardMaterial3D:
	var own: StandardMaterial3D = null
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.mesh.surface_get_material(i)
			if not (mat is StandardMaterial3D) or not is_tail_lamp(mat.resource_name):
				continue
			if own == null:
				own = mat.duplicate()
				own.emission_enabled = true
				own.emission = Color(1.0, 0.02, 0.01)
				own.emission_energy_multiplier = 0.9
			mi.set_surface_override_material(i, own)
	return own

static func is_tail_lamp(material_name: String) -> bool:
	var n := material_name.to_lower().replace(" ", "").replace("_", "")
	for word in ["redlight", "taillight", "taillamp", "brakelight", "rearlight"]:
		if n.contains(word):
			return true
	return false

## Where the bodywork is at each lamp spot, so lamps sit on the skin of every
## model instead of hanging in the air beside it. z of the spot is the side:
## +1 behind, -1 in front.
static func lamp_depths(root: Node3D, instances: Array) -> Array:
	var best: Array = []
	for spot in LAMP_SPOTS:
		best.append(-INF)
	var near := LENGTH * 0.5 * 0.5
	for mi in instances:
		if mi.mesh == null or not mi.visible:
			continue
		var xf := _relative(mi, root)
		for i in range(mi.mesh.get_surface_count()):
			var verts: PackedVector3Array = mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			for v in verts:
				var p: Vector3 = xf * v
				if absf(p.z) < near:
					continue
				for k in range(LAMP_SPOTS.size()):
					var spot: Vector3 = LAMP_SPOTS[k]
					var depth := p.z * spot.z
					if depth > best[k] and absf(p.x - spot.x) < 0.1 and absf(p.y - spot.y) < 0.07:
						best[k] = depth
	var out: Array = []
	for k in range(LAMP_SPOTS.size()):
		var spot: Vector3 = LAMP_SPOTS[k]
		var depth: float = best[k]
		if depth == -INF:
			depth = LENGTH * 0.5 - 0.08
		out.append(depth * spot.z)
	return out

static func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

static func _lamp(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	mi.mesh = box
	mi.position = pos
	mi.layers = CAR_LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

static func _blob_texture() -> ImageTexture:
	if _blob:
		return _blob
	var img := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	for y in range(128):
		for x in range(64):
			var dx := maxf(absf(x - 31.5) / 31.5 - 0.45, 0.0) / 0.55
			var dy := maxf(absf(y - 63.5) / 63.5 - 0.6, 0.0) / 0.4
			var a := 1.0 - smoothstep(0.0, 1.0, sqrt(dx * dx + dy * dy))
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_blob = ImageTexture.create_from_image(img)
	return _blob

## faint smudges and dust so gloss is never perfectly uniform
static func _smudge_texture() -> ImageTexture:
	if _smudge:
		return _smudge
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.02
	noise.fractal_octaves = 5
	var img := noise.get_seamless_image(256, 256)
	img.convert(Image.FORMAT_L8)
	for y in range(256):
		for x in range(256):
			var v := img.get_pixel(x, y).r
			img.set_pixel(x, y, Color(1, 1, 1) * clampf(0.55 + v * 0.75, 0.0, 1.0))
	img.generate_mipmaps()
	_smudge = ImageTexture.create_from_image(img)
	return _smudge

static func _finish(mat: BaseMaterial3D, paint_names: Dictionary) -> void:
	var n := mat.resource_name.to_lower()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if n.contains("glass") or n.contains("window"):
		# dark tinted windows; lamp covers stay clear so the lamp shows through
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		mat.albedo_color = Color(0.05, 0.08, 0.11, 0.25 if n.contains("light") else 0.74)
		mat.metallic = 0.55
		mat.roughness = 0.03
	elif n.contains("tyre") or n.contains("tire") or n.contains("rubber"):
		mat.metallic = 0.0
		mat.roughness = maxf(mat.roughness, 0.82)
	elif n.contains("carbon"):
		mat.metallic = 0.18
		mat.roughness = clampf(mat.roughness, 0.24, 0.4)
		mat.clearcoat_enabled = true
		mat.clearcoat = 0.62
		mat.clearcoat_roughness = 0.14
	elif n.contains("light"):
		mat.roughness = 0.08
		mat.metallic = 0.4
	elif n.contains("rim") or n.contains("brake") or n.contains("caliper") or n.contains("steel") or n.contains("metal") or n.contains("chrom"):
		mat.metallic = maxf(mat.metallic, 0.85)
		mat.roughness = clampf(mat.roughness, 0.18, 0.36)
	if paint_names.has(mat.resource_name):
		mat.metallic = 0.5
		mat.roughness = 0.2
		mat.clearcoat_enabled = true
		mat.clearcoat = 1.0
		mat.clearcoat_roughness = 0.04
		if mat.roughness_texture == null:
			mat.roughness = 0.3
			mat.roughness_texture = _smudge_texture()
			mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED

static func _is_interior(n: String) -> bool:
	for word in ["interior", "cockpit", "engine", "steering", "pedals", "seat", "stitches", "net_share", "screws"]:
		if n.contains(word):
			return true
	return false

static func _is_wheel(n: String) -> bool:
	if n.contains("steering"):
		return false
	for word in ["tyre", "tire", "rim", "brake_disc", "brakedisc", "wheel", "rubber_tile"]:
		if n.contains(word):
			return true
	return false

## FBX cars name their wheel objects even when the materials are generic
## ("Chrome", "Logo"). Brake calipers do not spin, so they stay on the body.
static func _is_wheel_node(n: String) -> bool:
	if n.contains("steering") or n.contains("wheelbrake") or n.contains("caliper"):
		return false
	for found in RegEx.create_from_string("[a-z]+").search_all(n):
		var word: String = found.get_string()
		if word.begins_with("wheel") or word.begins_with("tyre") or word.begins_with("tire") or word == "rim" or word == "rims":
			return true
	return false

## some models pose the front wheels turned: give a single wheel back its straight axle
static func _straightened(xf: Transform3D, box: AABB) -> Transform3D:
	var size := box.size
	var thin := size.min_axis_index()
	if size[thin] > size[(thin + 1) % 3] * 0.75 or size[thin] > size[(thin + 2) % 3] * 0.75:
		return xf
	var local := Vector3.ZERO
	local[thin] = 1.0
	var axle := (xf.basis * local).normalized()
	if absf(axle.y) > 0.25:
		return xf
	var yaw := wrapf(atan2(axle.z, axle.x), -PI * 0.5, PI * 0.5)
	if absf(yaw) < 0.06 or absf(yaw) > 1.1:
		return xf
	var centre := xf * box.get_center()
	var turn := Basis(Vector3.UP, yaw)
	return Transform3D(turn * xf.basis, centre + turn * (xf.origin - centre))

static func _relative(node: Node3D, root: Node) -> Transform3D:
	var t := node.transform
	var p := node.get_parent()
	while p != null and p != root:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t

static func _bounds(model: Node3D, root: Node) -> AABB:
	var out := AABB()
	var first := true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var box: AABB = _relative(mi, root) * mi.mesh.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out

static func _prototype(spec: Dictionary) -> Dictionary:
	if _cache.has(spec.id):
		return _cache[spec.id]
	var root := Node3D.new()
	root.name = "Car"
	var model: Node3D
	if ResourceLoader.exists(spec.model):
		var scene := load(spec.model) as PackedScene
		if scene:
			model = scene.instantiate() as Node3D
	if model == null:
		push_warning("Car model missing: %s" % spec.model)
		model = _fallback_model()
	var holder := Node3D.new()
	holder.name = "Body"
	var turn := Node3D.new()
	turn.name = "Turn"
	turn.rotation.y = spec.yaw
	turn.add_child(model)
	holder.add_child(turn)
	root.add_child(holder)

	var box := _bounds(holder, root)
	if box.size.x > box.size.z * 1.2:
		turn.rotation.y += PI * 0.5
		box = _bounds(holder, root)
	var s := LENGTH / maxf(box.size.z, 0.001)
	holder.scale = Vector3.ONE * s
	var center := box.get_center()
	holder.position = Vector3(-center.x * s, GROUND - box.position.y * s, -center.z * s)

	var instances: Array = holder.find_children("*", "MeshInstance3D", true, false)
	var names := {}
	var vertex_count := {}
	for mi in instances:
		mi.layers = CAR_LAYER
		if mi.mesh == null:
			continue
		for i in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_surface_override_material(i)
			if mat == null:
				mat = mi.mesh.surface_get_material(i)
			if mat:
				var key: String = mat.resource_name
				names[key] = mat
				var count: int = mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX].size()
				vertex_count[key] = int(vertex_count.get(key, 0)) + count

	var paint_names := {}
	for key in names:
		var n: String = key.to_lower()
		if (n.contains("livery") or n.contains("paint") or n.contains("body")) and not n.contains("glass"):
			paint_names[key] = true
	if paint_names.is_empty():
		var best := ""
		var most := 0
		for key in vertex_count:
			var n: String = key.to_lower()
			if _is_wheel(n) or _is_interior(n) or n.contains("glass") or n.contains("window") or n.contains("light"):
				continue
			if vertex_count[key] > most:
				most = vertex_count[key]
				best = key
		if best != "":
			paint_names[best] = true
	for key in names:
		if names[key] is BaseMaterial3D:
			_finish(names[key], paint_names)

	_split_wheels(root, instances)
	for mi in instances:
		if mi.mesh == null or not mi.visible:
			continue
		var interior := true
		for i in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.mesh.surface_get_material(i)
			if mat == null or not _is_interior(mat.resource_name.to_lower()):
				interior = false
		if interior:
			mi.set_meta("interior", true)
			mi.visibility_range_end = 45.0

	var proto := {"root": root, "paint_names": paint_names, "half_length": LENGTH * 0.5,
		"lamp_z": lamp_depths(root, instances)}
	_cache[spec.id] = proto
	return proto

## Model files often merge all four wheels (and all tyres) into one mesh, so the
## triangles are sorted into quadrants and rebuilt around each wheel centre.
static func _split_wheels(root: Node3D, instances: Array) -> void:
	var chunks: Array = [{}, {}, {}, {}]  # material -> list of surface arrays
	var bounds: Array = [AABB(), AABB(), AABB(), AABB()]
	var has: Array = [false, false, false, false]
	var moved: Array = []
	for mi in instances:
		var mesh: Mesh = mi.mesh
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var wheel_mesh := true
		for i in range(mesh.get_surface_count()):
			var mat: Material = mesh.surface_get_material(i)
			if mat == null or not _is_wheel(mat.resource_name.to_lower()):
				wheel_mesh = false
		var label: String = String(mi.name).to_lower()
		if label.contains("wheelbrake") or label.contains("caliper"):
			continue
		if not wheel_mesh and not _is_wheel_node(label):
			continue
		var xf := _straightened(_relative(mi, root), mesh.get_aabb())
		var normal_basis := xf.basis.inverse().transposed()
		var flip := xf.basis.determinant() < 0.0
		for i in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(i)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uvs = arrays[Mesh.ARRAY_TEX_UV]
			var tangents = arrays[Mesh.ARRAY_TANGENT]
			var indices = arrays[Mesh.ARRAY_INDEX]
			if indices == null or indices.is_empty():
				indices = PackedInt32Array(range(verts.size()))
			var mat: Material = mesh.surface_get_material(i)
			var world := PackedVector3Array()
			world.resize(verts.size())
			for v in range(verts.size()):
				world[v] = xf * verts[v]
			var parts: Array = []
			for q in range(4):
				var remap := PackedInt32Array()
				remap.resize(verts.size())
				remap.fill(-1)
				parts.append({"remap": remap, "v": [], "n": [], "uv": [], "t": [], "i": []})
			for t in range(0, indices.size() - 2, 3):
				var a: int = indices[t]
				var b: int = indices[t + 1]
				var c: int = indices[t + 2]
				var mid := (world[a] + world[b] + world[c]) / 3.0
				var q := (0 if mid.z < 0.0 else 2) + (0 if mid.x < 0.0 else 1)
				var part: Dictionary = parts[q]
				var order: Array = [a, c, b] if flip else [a, b, c]
				for src in order:
					var dst: int = part.remap[src]
					if dst < 0:
						dst = part.v.size()
						part.remap[src] = dst
						part.v.append(world[src])
						part.n.append((normal_basis * normals[src]).normalized())
						if uvs != null and not uvs.is_empty():
							part.uv.append(uvs[src])
						if tangents != null and not tangents.is_empty():
							var tv := (xf.basis * Vector3(tangents[src * 4], tangents[src * 4 + 1], tangents[src * 4 + 2])).normalized()
							part.t.append_array([tv.x, tv.y, tv.z, -tangents[src * 4 + 3] if flip else tangents[src * 4 + 3]])
					part.i.append(dst)
			for q in range(4):
				var part: Dictionary = parts[q]
				if part.i.is_empty():
					continue
				if not chunks[q].has(mat):
					chunks[q][mat] = []
				var box := AABB(part.v[0], Vector3.ZERO)
				for p in part.v:
					box = box.expand(p)
				# straightening can stack a posed wheel on its twin: keep one
				var twin := false
				for other in chunks[q][mat]:
					var other_centre: Vector3 = other.centre
					twin = twin or (other.i.size() == part.i.size() and other_centre.distance_to(box.get_center()) < 0.1)
				if twin:
					continue
				part["centre"] = box.get_center()
				chunks[q][mat].append(part)
				bounds[q] = box if not has[q] else bounds[q].merge(box)
				has[q] = true
		moved.append(mi)
	# only accept a split that looks like four separate wheels
	for q in range(4):
		if not has[q] or bounds[q].size.z > 1.3 or bounds[q].size.y > 1.2:
			return
	for q in range(4):
		var center: Vector3 = bounds[q].get_center()
		var pivot := Node3D.new()
		pivot.name = "Wheel%d" % q
		pivot.position = center
		var spin := Node3D.new()
		spin.name = "Spin"
		pivot.add_child(spin)
		root.add_child(pivot)
		var importer := ImporterMesh.new()
		for mat in chunks[q]:
			for part in chunks[q][mat]:
				var verts := PackedVector3Array(part.v)
				for v in range(verts.size()):
					verts[v] -= center
				var arrays := []
				arrays.resize(Mesh.ARRAY_MAX)
				arrays[Mesh.ARRAY_VERTEX] = verts
				arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(part.n)
				if part.uv.size() == verts.size():
					arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(part.uv)
				if part.t.size() == verts.size() * 4:
					arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array(part.t)
				arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(part.i)
				importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mat, mat.resource_name)
		importer.generate_lods(25.0, 60.0, [])
		var mi := MeshInstance3D.new()
		mi.mesh = importer.get_mesh()
		mi.layers = CAR_LAYER
		spin.add_child(mi)
	for mi in moved:
		mi.get_parent().remove_child(mi)
		instances.erase(mi)
		mi.free()

## used only if a model file is missing, so the game still runs
static func _fallback_model() -> Node3D:
	var root := Node3D.new()
	var paint := StandardMaterial3D.new()
	paint.resource_name = "paint"
	paint.albedo_color = Color(0.8, 0.05, 0.05)
	var rubber := StandardMaterial3D.new()
	rubber.resource_name = "tyre"
	rubber.albedo_color = Color(0.02, 0.02, 0.02)
	for part in [[Vector3(1.9, 0.45, 4.6), Vector3(0, 0.55, 0)], [Vector3(1.5, 0.45, 2.0), Vector3(0, 1.0, 0.3)]]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		var st := SurfaceTool.new()
		st.create_from(box, 0)
		var mesh := st.commit()
		mesh.surface_set_material(0, paint)
		mi.mesh = mesh
		mi.position = part[1]
		root.add_child(mi)
	for x in [-0.85, 0.85]:
		for z in [-1.4, 1.4]:
			var mi := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.34
			cyl.bottom_radius = 0.34
			cyl.height = 0.3
			var st := SurfaceTool.new()
			st.create_from(cyl, 0)
			var mesh := st.commit()
			mesh.surface_set_material(0, rubber)
			mi.mesh = mesh
			mi.position = Vector3(x, 0.34, z)
			mi.rotation.z = PI * 0.5
			root.add_child(mi)
	return root
