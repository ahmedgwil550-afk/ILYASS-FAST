extends RefCounted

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
	elif "rim" in label or "brake" in label or "caliper" in label or "steel" in label or "metal" in label or "cromium" in label or "chrom" in label:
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
			_apply_finish(material, label)
			mesh_instance.set_surface_override_material(surface_index, material)
