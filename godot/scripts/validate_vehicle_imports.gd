extends SceneTree

func _texture_label(texture: Texture2D) -> String:
	if texture == null:
		return "NONE"
	if not texture.resource_path.is_empty():
		return texture.resource_path
	return "embedded:" + texture.resource_name

func _print_material_report(
	model_path: String,
	mesh_instance: MeshInstance3D,
	surface_index: int,
	seen_materials: Dictionary
) -> void:
	var material: Material = mesh_instance.get_active_material(surface_index)
	if material == null:
		print("PBR_MATERIAL|vehicle=", model_path, "|mesh=", mesh_instance.name, "|surface=", surface_index, "|material=NONE")
		return

	var material_id: int = material.get_instance_id()
	if seen_materials.has(material_id):
		return
	seen_materials[material_id] = true

	if material is BaseMaterial3D:
		var pbr: BaseMaterial3D = material as BaseMaterial3D
		print(
			"PBR_MATERIAL|vehicle=", model_path,
			"|mesh=", mesh_instance.name,
			"|surface=", surface_index,
			"|name=", pbr.resource_name,
			"|class=", pbr.get_class(),
			"|albedo=", _texture_label(pbr.albedo_texture),
			"|normal=", _texture_label(pbr.normal_texture),
			"|roughness_map=", _texture_label(pbr.roughness_texture),
			"|metallic_map=", _texture_label(pbr.metallic_texture),
			"|ao=", _texture_label(pbr.ao_texture),
			"|metallic=", pbr.metallic,
			"|roughness=", pbr.roughness,
			"|normal_enabled=", pbr.normal_enabled
		)
	else:
		print(
			"PBR_MATERIAL|vehicle=", model_path,
			"|mesh=", mesh_instance.name,
			"|surface=", surface_index,
			"|name=", material.resource_name,
			"|class=", material.get_class()
		)

func _initialize() -> void:
	var model_paths := [
		"res://assets/vehicles/mercedes_benz_amg_gt3_red_bull.glb",
		"res://assets/vehicles/bugatti/source/Bugatti.fbx",
		"res://assets/vehicles/ford/source/FortGT.fbx"
	]
	for model_path in model_paths:
		if not ResourceLoader.exists(model_path):
			push_error("Vehicle source is missing: " + model_path)
			quit(1)
			return
		var imported: Resource = load(model_path)
		if not (imported is PackedScene):
			push_error("Vehicle did not import as a PackedScene: " + model_path)
			quit(1)
			return
		var instance := (imported as PackedScene).instantiate()
		if not (instance is Node3D):
			push_error("Vehicle root is not Node3D: " + model_path)
			instance.free()
			quit(1)
			return
		var meshes := instance.find_children("*", "MeshInstance3D", true, false)
		var valid_surface_count := 0
		var seen_materials: Dictionary = {}
		for mesh_node in meshes:
			var mesh_instance := mesh_node as MeshInstance3D
			if mesh_instance != null and mesh_instance.mesh != null:
				var surface_count: int = mesh_instance.mesh.get_surface_count()
				valid_surface_count += surface_count
				for surface_index in range(surface_count):
					_print_material_report(model_path, mesh_instance, surface_index, seen_materials)
		instance.free()
		if valid_surface_count == 0:
			push_error("Vehicle imported but contains no renderable mesh surfaces: " + model_path)
			quit(1)
			return
		print("Vehicle scene OK: ", model_path, " (", valid_surface_count, " mesh surfaces; ", seen_materials.size(), " unique materials)")
	quit(0)
