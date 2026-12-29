extends Node3D

const SurfaceDatabase = preload("res://scripts/vehicle_surface_database.gd")

var terrain_noise := FastNoiseLite.new()
var theme_id := "coast"

func build(track_points: Array[Vector3], theme: String = "coast") -> void:
	theme_id = theme
	terrain_noise.seed = 72519
	terrain_noise.frequency = 0.0018
	terrain_noise.fractal_octaves = 4
	terrain_noise.fractal_gain = 0.48
	_build_ground(track_points)
	if theme_id == "coast":
		_build_water()
		_build_palms()
	elif theme_id == "neon":
		_build_neon_city()
	elif theme_id == "atlas":
		_build_pine_forest()
	else:
		_build_desert_rocks()
	_build_mountains()

func _build_ground(track_points: Array[Vector3]) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var divisions := 160
	var world_size := 1900.0
	var stride := divisions + 1
	for z_index in range(stride):
		for x_index in range(stride):
			var x := (float(x_index) / divisions - 0.5) * world_size
			var z := (float(z_index) / divisions - 0.5) * world_size
			var nearest_track := INF
			for point in track_points:
				var dx := x - point.x
				var dz := z - point.z
				var distance_sq := dx * dx + dz * dz
				if distance_sq < nearest_track:
					nearest_track = distance_sq
			var distance := sqrt(nearest_track)
			var flatten_factor := 1.0 - smoothstep(42.0, 188.0, distance)
			var elevation := terrain_noise.get_noise_2d(x, z) * 20.0
			elevation += terrain_noise.get_noise_2d(x * 2.6, z * 2.6) * 4.5
			if theme_id == "atlas":
				elevation += terrain_noise.get_noise_2d(x * 0.001, z * 0.001) * 9.0
			elif theme_id == "desert":
				elevation += absf(terrain_noise.get_noise_2d(x * 0.0017, z * 0.0017)) * 11.0
			elevation *= 1.0 - flatten_factor
			vertices.append(Vector3(x, -1.18 + elevation, z))
			uvs.append(Vector2(float(x_index) / divisions, float(z_index) / divisions) * 26.0)
	var cell_size := world_size / float(divisions)
	for z_index in range(stride):
		for x_index in range(stride):
			var left_index := z_index * stride + maxi(0, x_index - 1)
			var right_index := z_index * stride + mini(divisions, x_index + 1)
			var back_index := maxi(0, z_index - 1) * stride + x_index
			var front_index := mini(divisions, z_index + 1) * stride + x_index
			var left_y := vertices[left_index].y
			var right_y := vertices[right_index].y
			var back_y := vertices[back_index].y
			var front_y := vertices[front_index].y
			normals.append(Vector3(left_y - right_y, 2.0 * cell_size, back_y - front_y).normalized())
	for z_index in range(divisions):
		for x_index in range(divisions):
			var a := z_index * stride + x_index
			var b := a + 1
			var c := a + stride
			var d := c + 1
			indices.append_array(PackedInt32Array([a, c, b, b, c, d]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var terrain_mesh := ArrayMesh.new()
	terrain_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var ground := MeshInstance3D.new()
	ground.name = "Procedural_Noise_Terrain"
	ground.mesh = terrain_mesh
	ground.material_override = _make_ground_material()
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	var terrain_body := StaticBody3D.new()
	terrain_body.name = "Terrain_Height_Collision"
	var terrain_surface := "grass"
	match theme_id:
		"atlas":
			terrain_surface = "snow"
		"neon":
			terrain_surface = "concrete"
		"desert":
			terrain_surface = "sand"
		_:
			terrain_surface = "grass"
	SurfaceDatabase.apply_surface_metadata(terrain_body, terrain_surface)
	var terrain_shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.set_faces(terrain_mesh.get_faces())
	terrain_shape.shape = concave
	terrain_body.add_child(terrain_shape)
	add_child(terrain_body)

func _make_ground_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	match theme_id:
		"atlas":
			material.albedo_color = Color(0.72, 0.77, 0.79)
		"neon":
			material.albedo_color = Color(0.105, 0.12, 0.15)
		"desert":
			material.albedo_color = Color(0.48, 0.34, 0.20)
		_:
			material.albedo_color = Color(0.34, 0.38, 0.26)
	material.albedo_texture = _make_soil_texture()
	material.normal_enabled = true
	material.normal_texture = _make_normal_texture()
	material.normal_scale = 0.62
	material.roughness = 0.96
	material.uv1_scale = Vector3(38, 38, 1)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

func _make_soil_texture() -> Texture2D:
	var detail := FastNoiseLite.new()
	detail.seed = 19283
	detail.frequency = 0.075
	detail.fractal_octaves = 3
	var image := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for y in range(256):
		for x in range(256):
			var noise_value := detail.get_noise_2d(float(x), float(y))
			var grain := clampf(0.62 + noise_value * 0.28, 0.12, 0.95)
			image.set_pixel(x, y, Color(grain * 1.04, grain, grain * 0.88))
	return ImageTexture.create_from_image(image)

func _make_normal_texture() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.seed = 81021
	noise.frequency = 0.09
	var image := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for y in range(128):
		for x in range(128):
			var dx := noise.get_noise_2d(float(x + 1), float(y)) - noise.get_noise_2d(float(x - 1), float(y))
			var dy := noise.get_noise_2d(float(x), float(y + 1)) - noise.get_noise_2d(float(x), float(y - 1))
			var n := Vector3(-dx * 2.8, -dy * 2.8, 1.0).normalized()
			image.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	return ImageTexture.create_from_image(image)

func _build_water() -> void:
	var water := MeshInstance3D.new()
	water.name = "Coastal_Water"
	var plane := PlaneMesh.new()
	plane.size = Vector2(500, 560)
	plane.subdivide_width = 90
	plane.subdivide_depth = 90
	water.mesh = plane
	water.position = Vector3(630, -0.50, 0)
	var shader_material := ShaderMaterial.new()
	shader_material.shader = load("res://shaders/water.gdshader")
	water.material_override = shader_material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	var water_area := Area3D.new()
	water_area.name = "Coastal_Water_Physics_Area"
	water_area.collision_layer = 2
	water_area.collision_mask = 0
	water_area.monitoring = false
	water_area.monitorable = true
	water_area.set_meta("water_surface", true)
	water_area.set_meta("water_surface_y", -0.50)
	water_area.set_meta("water_origin", Vector3(630.0, -0.50, 0.0))
	SurfaceDatabase.apply_surface_metadata(water_area, "water")
	var water_volume := CollisionShape3D.new()
	var water_shape := BoxShape3D.new()
	water_shape.size = Vector3(500.0, 2.2, 560.0)
	water_volume.shape = water_shape
	water_volume.position = Vector3(630.0, -1.60, 0.0)
	water_area.add_child(water_volume)
	add_child(water_area)

func _build_palms() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 220412
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.12
	trunk_mesh.bottom_radius = 0.25
	trunk_mesh.height = 5.4
	var trunk_material := StandardMaterial3D.new()
	trunk_material.albedo_color = Color(0.23, 0.16, 0.105)
	trunk_material.roughness = 0.98
	trunk_mesh.material = trunk_material
	var crown_mesh := _make_palm_fronds()
	var crown_material := StandardMaterial3D.new()
	crown_material.albedo_color = Color(0.13, 0.34, 0.15)
	crown_material.roughness = 0.9
	crown_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	crown_material.emission_enabled = true
	crown_material.emission = Color(0.025, 0.065, 0.02)
	crown_mesh.surface_set_material(0, crown_material)
	var trunks := _new_multimesh(trunk_mesh, 220)
	var crowns := _new_multimesh(crown_mesh, 220)
	trunks.visibility_range_end = 820.0
	crowns.visibility_range_end = 820.0
	for i in range(220):
		var x := rng.randf_range(405.0, 880.0)
		var z := rng.randf_range(-520.0, 520.0)
		var height_scale := rng.randf_range(0.78, 1.28)
		var yaw := rng.randf_range(-PI, PI)
		var base := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(1.0, height_scale, 1.0)), Vector3(x, 1.7 * height_scale, z))
		trunks.multimesh.set_instance_transform(i, base)
		var crown_transform := base
		crown_transform.origin.y += 2.8 * height_scale
		crowns.multimesh.set_instance_transform(i, crown_transform)
	add_child(trunks)
	add_child(crowns)
	var palm_collisions := StaticBody3D.new()
	palm_collisions.name = "Palm_Trunk_Collisions"
	var palm_shape := CylinderShape3D.new()
	palm_shape.radius = 0.22
	palm_shape.height = 5.4
	for i in range(220):
		var transform: Transform3D = trunks.multimesh.get_instance_transform(i)
		var collision := CollisionShape3D.new()
		collision.shape = palm_shape
		collision.transform = transform
		palm_collisions.add_child(collision)
	SurfaceDatabase.apply_surface_metadata(palm_collisions, "wood")
	add_child(palm_collisions)

func _make_palm_fronds() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for frond in range(9):
		var angle := TAU * float(frond) / 9.0
		var direction := Vector3(cos(angle), 0, sin(angle))
		var across := Vector3(-direction.z, 0, direction.x)
		var base_index := vertices.size()
		for segment in range(7):
			var t := float(segment) / 6.0
			var center := direction * (t * 3.75) + Vector3(0, 0.38 + sin(t * PI) * 0.34 - t * t * 1.55, 0)
			var width := sin(t * PI) * 0.31 * (1.0 - 0.22 * t)
			vertices.append(center - across * width)
			vertices.append(center + across * width)
			normals.append(Vector3.UP)
			normals.append(Vector3.UP)
			uvs.append(Vector2(0, t))
			uvs.append(Vector2(1, t))
		for segment in range(6):
			var a := base_index + segment * 2
			indices.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _build_pine_forest() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4391
	var pine_mesh := CylinderMesh.new()
	pine_mesh.bottom_radius = 1.45
	pine_mesh.top_radius = 0.03
	pine_mesh.height = 5.8
	pine_mesh.radial_segments = 7
	pine_mesh.rings = 4
	var pine_material := StandardMaterial3D.new()
	pine_material.albedo_color = Color(0.10, 0.22, 0.24)
	pine_material.roughness = 0.92
	pine_mesh.material = pine_material
	var forest := _new_multimesh(pine_mesh, 260)
	forest.visibility_range_end = 720.0
	for i in range(260):
		var angle := rng.randf_range(0, TAU)
		var radius := rng.randf_range(410, 850)
		var scale_factor := rng.randf_range(0.7, 1.55)
		var position := Vector3(cos(angle) * radius, 1.6 * scale_factor, sin(angle) * radius)
		forest.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(scale_factor, scale_factor, scale_factor)), position))
	add_child(forest)
	var pine_collisions := StaticBody3D.new()
	pine_collisions.name = "Pine_Trunk_Collisions"
	var pine_shape := CylinderShape3D.new()
	pine_shape.radius = 0.42
	pine_shape.height = 5.8
	for i in range(260):
		var transform: Transform3D = forest.multimesh.get_instance_transform(i)
		var collision := CollisionShape3D.new()
		collision.shape = pine_shape
		collision.transform = transform
		pine_collisions.add_child(collision)
	SurfaceDatabase.apply_surface_metadata(pine_collisions, "wood")
	add_child(pine_collisions)

func _build_desert_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11882
	var rock_mesh := SphereMesh.new()
	rock_mesh.radial_segments = 7
	rock_mesh.rings = 4
	var rock_material := StandardMaterial3D.new()
	rock_material.albedo_color = Color(0.37, 0.22, 0.12)
	rock_material.roughness = 1.0
	rock_mesh.material = rock_material
	var rocks := _new_multimesh(rock_mesh, 190)
	rocks.visibility_range_end = 650.0
	for i in range(190):
		var angle := rng.randf_range(0, TAU)
		var radius := rng.randf_range(430, 890)
		var size := rng.randf_range(2.0, 9.5)
		var pos := Vector3(cos(angle) * radius, -0.5 + size * 0.3, sin(angle) * radius)
		var basis := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(size * 1.4, size * 0.8, size))
		rocks.multimesh.set_instance_transform(i, Transform3D(basis, pos))
	add_child(rocks)
	var rock_collisions := StaticBody3D.new()
	rock_collisions.name = "Desert_Rock_Collisions"
	for i in range(190):
		var transform: Transform3D = rocks.multimesh.get_instance_transform(i)
		var scale := transform.basis.get_scale()
		var collision := CollisionShape3D.new()
		var rock_shape := SphereShape3D.new()
		rock_shape.radius = maxf(scale.x, maxf(scale.y, scale.z)) * 0.82
		collision.shape = rock_shape
		collision.position = transform.origin
		rock_collisions.add_child(collision)
	SurfaceDatabase.apply_surface_metadata(rock_collisions, "rock")
	add_child(rock_collisions)

func _build_neon_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6791
	var building_mesh := BoxMesh.new()
	building_mesh.size = Vector3(1, 1, 1)
	var building_material := StandardMaterial3D.new()
	building_material.albedo_color = Color(0.025, 0.045, 0.075)
	building_material.metallic = 0.46
	building_material.roughness = 0.3
	var buildings := _new_multimesh(building_mesh, 120)
	buildings.material_override = building_material
	buildings.visibility_range_end = 900.0
	for i in range(120):
		var angle := rng.randf_range(0, TAU)
		var radius := rng.randf_range(465, 900)
		var height := rng.randf_range(24, 125)
		var width := rng.randf_range(12, 34)
		var pos := Vector3(cos(angle) * radius, height * 0.5 - 1.0, sin(angle) * radius)
		var basis := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(width, height, width))
		buildings.multimesh.set_instance_transform(i, Transform3D(basis, pos))
	add_child(buildings)
	var building_collisions := StaticBody3D.new()
	building_collisions.name = "Neon_Building_Collisions"
	for i in range(120):
		var transform: Transform3D = buildings.multimesh.get_instance_transform(i)
		var collision := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		var scale := transform.basis.get_scale()
		box_shape.size = scale
		collision.shape = box_shape
		collision.position = transform.origin
		collision.rotation = transform.basis.orthonormalized().get_euler()
		building_collisions.add_child(collision)
	SurfaceDatabase.apply_surface_metadata(building_collisions, "concrete")
	add_child(building_collisions)
	var glow_material := StandardMaterial3D.new()
	glow_material.albedo_color = Color(0.03, 0.55, 0.95)
	glow_material.emission_enabled = true
	glow_material.emission = Color(0.02, 0.38, 0.85)
	glow_material.emission_energy_multiplier = 2.1
	for i in range(22):
		var a := TAU * float(i) / 22.0
		var pole := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.23, 11.0, 0.23)
		pole.mesh = box
		pole.material_override = glow_material
		pole.position = Vector3(cos(a) * 422.0, 4.5, sin(a) * 422.0)
		add_child(pole)

func _new_multimesh(mesh: Mesh, count: int) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = count
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return instance

func _build_mountains() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11072
	var rock_material := StandardMaterial3D.new()
	match theme_id:
		"atlas": rock_material.albedo_color = Color(0.54, 0.61, 0.67)
		"neon": rock_material.albedo_color = Color(0.08, 0.11, 0.16)
		"desert": rock_material.albedo_color = Color(0.43, 0.25, 0.14)
		_: rock_material.albedo_color = Color(0.37, 0.35, 0.29)
	rock_material.roughness = 1.0
	for i in range(42):
		var mountain := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.bottom_radius = rng.randf_range(26, 66)
		cone.top_radius = rng.randf_range(0, 4)
		cone.height = rng.randf_range(58, 158)
		cone.radial_segments = 7
		cone.rings = 5
		mountain.mesh = cone
		mountain.material_override = rock_material
		var angle := TAU * float(i) / 42.0
		var radius := rng.randf_range(650, 980)
		mountain.position = Vector3(cos(angle) * radius, cone.height * 0.5 - 1.0, sin(angle) * radius)
		mountain.rotation.y = rng.randf_range(0, TAU)
		mountain.scale = Vector3(rng.randf_range(0.7, 1.6), 1.0, rng.randf_range(0.7, 1.6))
		mountain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var mountain_body := StaticBody3D.new()
		mountain_body.name = "Mountain_Collision_%02d" % i
		var mountain_shape := CollisionShape3D.new()
		var cylinder_shape := CylinderShape3D.new()
		cylinder_shape.radius = cone.bottom_radius * (mountain.scale.x + mountain.scale.z) * 0.5
		cylinder_shape.height = cone.height * mountain.scale.y
		mountain_shape.shape = cylinder_shape
		mountain_body.position = mountain.position
		mountain_body.rotation = mountain.rotation
		mountain_body.add_child(mountain_shape)
		SurfaceDatabase.apply_surface_metadata(mountain_body, "rock")
		add_child(mountain_body)
		mountain.visibility_range_begin = 360.0
		mountain.visibility_range_begin_margin = 80.0
		add_child(mountain)

func smoothstep(edge0: float, edge1: float, value: float) -> float:
	var x := clampf((value - edge0) / (edge1 - edge0), 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
