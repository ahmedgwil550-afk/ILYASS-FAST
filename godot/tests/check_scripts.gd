extends SceneTree
## Loads every script by itself so CI reports all parse errors at once,
## not only the first one on the main scene's dependency chain.

func _initialize() -> void:
	var broken := 0
	for folder in ["res://scripts", "res://tests"]:
		for file in DirAccess.get_files_at(folder):
			if not file.ends_with(".gd"):
				continue
			var path: String = folder + "/" + file
			var script: GDScript = load(path)
			if script == null or not script.can_instantiate():
				broken += 1
				print("BROKEN  ", path)
	print("SCRIPT CHECK: %d broken" % broken)
	quit(1 if broken > 0 else 0)
