extends SceneTree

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
		for mesh_node in meshes:
			var mesh_instance := mesh_node as MeshInstance3D
			if mesh_instance != null and mesh_instance.mesh != null:
				valid_surface_count += mesh_instance.mesh.get_surface_count()
		instance.free()
		if valid_surface_count == 0:
			push_error("Vehicle imported but contains no renderable mesh surfaces: " + model_path)
			quit(1)
			return
		print("Vehicle scene OK: ", model_path, " (", valid_surface_count, " mesh surfaces)")
	quit(0)
