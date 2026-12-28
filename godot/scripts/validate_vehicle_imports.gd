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
		print("Imported vehicle OK: ", model_path)
	quit(0)
