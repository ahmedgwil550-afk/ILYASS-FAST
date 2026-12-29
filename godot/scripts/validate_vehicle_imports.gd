extends SceneTree

const VehicleMaterials = preload("res://scripts/vehicle_materials.gd")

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
			"|color=", pbr.albedo_color,
			"|metallic=", pbr.metallic,
			"|roughness=", pbr.roughness,
			"|clearcoat_enabled=", pbr.clearcoat_enabled,
			"|clearcoat=", pbr.clearcoat,
			"|transparency=", pbr.transparency,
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

		VehicleMaterials.apply_to(instance, model_path)

		var meshes := instance.find_children("*", "MeshInstance3D", true, false)
		var valid_surface_count := 0
		var seen_materials: Dictionary = {}
		var has_vehicle_paint_finish := false
		var has_ford_used_metal_maps := false
		var has_ford_rubber_maps := false
		var has_bugatti_tyre_normal := false
		var procedural_pbr_map_count := 0

		for mesh_node in meshes:
			var mesh_instance := mesh_node as MeshInstance3D
			if mesh_instance == null or mesh_instance.mesh == null:
				continue
			var surface_count: int = mesh_instance.mesh.get_surface_count()
			valid_surface_count += surface_count
			for surface_index in range(surface_count):
				var material: Material = mesh_instance.get_active_material(surface_index)
				if material is StandardMaterial3D:
					var pbr: StandardMaterial3D = material as StandardMaterial3D
					for texture in [pbr.albedo_texture, pbr.normal_texture, pbr.roughness_texture]:
						if texture != null and str(texture.resource_name).begins_with("Generated PBR "):
							procedural_pbr_map_count += 1
					var label := pbr.resource_name.to_lower()
					if label.is_empty():
						label = mesh_instance.mesh.surface_get_name(surface_index).to_lower()

					if ("paint" in label or "body" in label or "livery" in label) and pbr.clearcoat_enabled and pbr.metallic >= 0.7 and pbr.roughness <= 0.24:
						has_vehicle_paint_finish = true
					if "ford" in model_path.to_lower() and ("old metal" in label or "used metal" in label):
						has_ford_used_metal_maps = pbr.albedo_texture != null and pbr.normal_texture != null
					if "ford" in model_path.to_lower() and "rubber tile" in label:
						has_ford_rubber_maps = pbr.albedo_texture != null and pbr.normal_texture != null
					if "bugatti" in model_path.to_lower() and ("tyre" in label or "tire" in label):
						has_bugatti_tyre_normal = pbr.normal_texture != null

				_print_material_report(model_path, mesh_instance, surface_index, seen_materials)

		instance.free()
		if valid_surface_count == 0:
			push_error("Vehicle imported but contains no renderable mesh surfaces: " + model_path)
			quit(1)
			return

		var lower_path: String = model_path.to_lower()
		if ("mercedes" in lower_path or "bugatti" in lower_path or "ford" in lower_path) and not has_vehicle_paint_finish:
			push_error("Vehicle paint material did not receive the expected metallic clearcoat finish: " + model_path)
			quit(1)
			return
		if "ford" in lower_path and not has_ford_used_metal_maps:
			push_error("Ford Used Metal material is missing its base-color or normal map.")
			quit(1)
			return
		if "ford" in lower_path and not has_ford_rubber_maps:
			push_error("Ford Rubber Tile material is missing its base-color or normal map.")
			quit(1)
			return
		if "bugatti" in lower_path and not has_bugatti_tyre_normal:
			push_error("Bugatti tyre material is missing its normal map.")
			quit(1)
			return
		if ("bugatti" in lower_path or "ford" in lower_path) and procedural_pbr_map_count == 0:
			push_error("Vehicle has untextured source materials but no procedural PBR detail fallbacks were assigned: " + model_path)
			quit(1)
			return

		print("Vehicle PBR fallback maps applied: ", model_path, " (", procedural_pbr_map_count, " generated maps)")
		print("Vehicle material checks OK: ", model_path)
		print("Vehicle scene OK: ", model_path, " (", valid_surface_count, " mesh surfaces; ", seen_materials.size(), " unique materials)")
	quit(0)
