extends RefCounted

static var _procedural_detail_cache: Dictionary = {}

static func _load_texture(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

static func _set_albedo_if_missing(material: StandardMaterial3D, path: String) -> void:
	if material.albedo_texture == null and not path.is_empty():
		var texture := _load_texture(path)
		if texture != null:
			material.albedo_texture = texture

static func _set_normal_if_missing(material: StandardMaterial3D, path: String) -> void:
	if material.normal_texture == null and not path.is_empty():
		var texture := _load_texture(path)
		if texture != null:
			material.normal_texture = texture
			material.normal_enabled = true

static func _apply_finish(material: StandardMaterial3D, label: String) -> void:
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	# Apply specialized surface types before the general exterior-paint rule.
	if "glass" in label or "window" in label:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		material.albedo_color = Color(0.08, 0.12, 0.15, 0.34)
		material.metallic = 0.22
		material.roughness = 0.055
	elif "tyre" in label or "tire" in label or "rubber" in label:
		material.metallic = 0.0
		material.roughness = maxf(material.roughness, 0.78)
	elif "carbon" in label:
		# Carbon fiber is a resin composite, not a fully metallic surface.
		material.metallic = 0.18
		material.roughness = clampf(material.roughness, 0.24, 0.4)
		material.clearcoat_enabled = true
		material.clearcoat = 0.62
		material.clearcoat_roughness = 0.17
	elif "rim" in label or "wheel" in label or "brake" in label or "caliper" in label or "steel" in label or "iron" in label or "metal" in label or "cromium" in label or "chrom" in label:
		material.metallic = maxf(material.metallic, 0.82)
		material.roughness = clampf(material.roughness, 0.18, 0.36)
	elif "paint" in label or "body" in label or "livery" in label or "exterior" in label:
		material.metallic = maxf(material.metallic, 0.72)
		material.roughness = minf(material.roughness, 0.24)
		material.clearcoat_enabled = true
		material.clearcoat = 0.92
		material.clearcoat_roughness = 0.12
	elif "redlight" in label or "yellowlight" in label or label == "light" or "interactive_lights" in label:
		material.emission_enabled = true
		material.emission = material.albedo_color
		material.emission_energy_multiplier = 1.6
		material.roughness = 0.24

static func _apply_external_maps(material: StandardMaterial3D, label: String, vehicle_id: String) -> void:
	if vehicle_id == "bugatti":
		if "logo" in label:
			_set_albedo_if_missing(material, "res://assets/vehicles/bugatti/textures/Logo.png")
		if "tyre" in label or "tire" in label:
			_set_normal_if_missing(material, "res://assets/vehicles/bugatti/textures/Tyre Bump Normal.jpeg")
	elif vehicle_id == "ford":
		if "old metal" in label or "used metal" in label:
			_set_albedo_if_missing(material, "res://assets/vehicles/ford/textures/Used Metal_basecolor.jpeg")
			_set_normal_if_missing(material, "res://assets/vehicles/ford/textures/Used Metal_normal.jpeg")
		# This archive texture is a patterned rubber-floor/tile map, not a tyre sidewall map.
		if "rubber tile" in label:
			_set_albedo_if_missing(material, "res://assets/vehicles/ford/textures/Rubber_Tile_CircularDesign_basecolor.png")
			_set_normal_if_missing(material, "res://assets/vehicles/ford/textures/Rubber_Tile_CircularDesign_normal.png")
		if "logo" in label:
			_set_albedo_if_missing(material, "res://assets/vehicles/ford/textures/sPEEDLINE-CORCE-LOGO2-.jpeg")

static func _make_procedural_detail_maps(kind: String) -> Dictionary:
	if _procedural_detail_cache.has(kind):
		return _procedural_detail_cache[kind]
	var size := 256
	var noise := FastNoiseLite.new()
	noise.seed = 77123 if kind == "paint" else (88231 if kind == "rubber" else (99109 if kind == "carbon" else (55117 if kind == "interior" else 66127)))
	noise.frequency = 0.12 if kind != "metal" else 0.06
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.48
	var fine := FastNoiseLite.new()
	fine.seed = noise.seed + 911
	fine.frequency = 0.62
	fine.fractal_octaves = 2

	var albedo_image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var normal_image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var roughness_image := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		for x in range(size):
			var n := noise.get_noise_2d(float(x), float(y))
			var grain := fine.get_noise_2d(float(x), float(y))
			var albedo_value := 1.0
			var roughness_value := 0.5
			var normal_strength := 1.0
			var dx_scale := 1.0
			var dy_scale := 1.0
			match kind:
				"paint":
					var flake_wave := sin(float(x) * 1.73 + grain * 8.0) * cos(float(y) * 1.91 + n * 7.0)
					var flake := 0.055 if flake_wave > 0.987 else 0.0
					albedo_value = clampf(0.978 + n * 0.012 + grain * 0.008 + flake, 0.91, 1.05)
					roughness_value = clampf(0.78 + n * 0.10 + grain * 0.035, 0.55, 0.94)
					normal_strength = 0.075
				"rubber":
					albedo_value = clampf(0.92 + n * 0.075 + grain * 0.035, 0.68, 1.0)
					roughness_value = clampf(0.91 + n * 0.055, 0.76, 1.0)
					normal_strength = 0.46
				"carbon":
					var weave_x := posmod(x, 8)
					var weave_y := posmod(y, 8)
					var strand := 0.0
					if (weave_x < 4 and weave_y < 4) or (weave_x >= 4 and weave_y >= 4):
						strand = 0.085
					albedo_value = clampf(0.78 + n * 0.035 + grain * 0.018 + strand, 0.65, 0.96)
					roughness_value = clampf(0.64 + n * 0.055, 0.48, 0.82)
					normal_strength = 0.23
					dx_scale = 1.5
					dy_scale = 0.75
				"metal":
					albedo_value = clampf(0.97 + n * 0.025 + grain * 0.012, 0.82, 1.02)
					roughness_value = clampf(0.59 + n * 0.11 + grain * 0.025, 0.34, 0.82)
					normal_strength = 0.19
					dx_scale = 2.2
					dy_scale = 0.35
				"interior":
					albedo_value = clampf(0.97 + n * 0.035 + grain * 0.015, 0.84, 1.0)
					roughness_value = clampf(0.84 + n * 0.045, 0.72, 0.96)
					normal_strength = 0.12
					dx_scale = 0.85
					dy_scale = 1.15
			var nx := noise.get_noise_2d(float(x + 1) * dx_scale, float(y) * dy_scale) - noise.get_noise_2d(float(x - 1) * dx_scale, float(y) * dy_scale)
			var ny := noise.get_noise_2d(float(x) * dx_scale, float(y + 1) * dy_scale) - noise.get_noise_2d(float(x) * dx_scale, float(y - 1) * dy_scale)
			var normal := Vector3(-nx * normal_strength * 3.0, -ny * normal_strength * 3.0, 1.0).normalized()
			albedo_image.set_pixel(x, y, Color(albedo_value, albedo_value, albedo_value))
			normal_image.set_pixel(x, y, Color(normal.x * 0.5 + 0.5, normal.y * 0.5 + 0.5, normal.z * 0.5 + 0.5))
			roughness_image.set_pixel(x, y, Color(roughness_value, roughness_value, roughness_value))
	var albedo_map := ImageTexture.create_from_image(albedo_image)
	var normal_map := ImageTexture.create_from_image(normal_image)
	var roughness_map := ImageTexture.create_from_image(roughness_image)
	albedo_map.resource_name = "Generated PBR " + kind + " albedo"
	normal_map.resource_name = "Generated PBR " + kind + " normal"
	roughness_map.resource_name = "Generated PBR " + kind + " roughness"
	var result := {
		"albedo": albedo_map,
		"normal": normal_map,
		"roughness": roughness_map
	}
	_procedural_detail_cache[kind] = result
	return result

static func _apply_procedural_detail(material: StandardMaterial3D, kind: String) -> void:
	var maps := _make_procedural_detail_maps(kind)
	if material.albedo_texture == null and kind != "metal":
		material.albedo_texture = maps["albedo"]
	if material.normal_texture == null:
		material.normal_texture = maps["normal"]
		material.normal_enabled = true
		material.normal_scale = 0.34 if kind == "rubber" else (0.14 if kind == "paint" else (0.10 if kind == "interior" else 0.22))
	if material.roughness_texture == null:
		material.roughness_texture = maps["roughness"]

static func _apply_missing_map_fallbacks(material: StandardMaterial3D, label: String) -> void:
	# Keep successfully imported maps. Generate only the missing micro-detail.
	if "tyre" in label or "tire" in label or "rubber" in label:
		_apply_procedural_detail(material, "rubber")
	elif "carbon" in label:
		_apply_procedural_detail(material, "carbon")
	elif "paint" in label or "bluebody" in label or "blackbody" in label or "body" in label:
		_apply_procedural_detail(material, "paint")
	elif "interior" in label or "internal" in label or "leather" in label or "fabric" in label:
		_apply_procedural_detail(material, "interior")
	elif "metal" in label or "steel" in label or "iron" in label or "cromium" in label or "chrom" in label or "wheel" in label or "rim" in label or material.metallic >= 0.58:
		if material.normal_texture == null or material.roughness_texture == null:
			_apply_procedural_detail(material, "metal")

static func apply_to(root: Node3D, model_path: String) -> void:
	var vehicle_id := "mercedes"
	var lower_path := model_path.to_lower()
	if "bugatti" in lower_path:
		vehicle_id = "bugatti"
	elif "ford" in lower_path:
		vehicle_id = "ford"

	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	for mesh_node in meshes:
		var mesh_instance := mesh_node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var source_material := mesh_instance.get_active_material(surface_index)
			if not (source_material is StandardMaterial3D):
				continue
			var material := (source_material as StandardMaterial3D).duplicate(true) as StandardMaterial3D
			if material == null:
				continue
			var label := material.resource_name.to_lower()
			if label.is_empty():
				label = mesh_instance.mesh.surface_get_name(surface_index).to_lower()
			_apply_external_maps(material, label, vehicle_id)
			_apply_missing_map_fallbacks(material, label)
			_apply_finish(material, label)
			mesh_instance.set_surface_override_material(surface_index, material)
