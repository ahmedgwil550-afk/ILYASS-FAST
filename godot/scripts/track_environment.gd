extends Node3D

var terrain_noise := FastNoiseLite.new()

func build(track_points: Array[Vector3]) -> void:
	terrain_noise.seed = 72519
	terrain_noise.frequency = 0.0018
	terrain_noise.fractal_octaves = 4
	terrain_noise.fractal_gain = 0.48
	_build_ground(track_points)
	_build_water()
	_build_vegetation()
	_build_mountains()

func _build_ground(track_points: Array[Vector3]) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var divisions := 120
	var world_size := 2100.0
	for z_index in range(divisions + 1):
		for x_index in range(divisions + 1):
			var x := (float(x_index) / divisions - 0.5) * world_size
			var z := (float(z_index) / divisions - 0.5) * world_size
			var nearest_track := INF
			for point in track_points:
				nearest_track = minf(nearest_track, Vector2(x - point.x, z - point.z).length())
			var blend := clampf((nearest_track - 55.0) / 135.0, 0.0, 1.0)
			var flatten := 1.0 - blend * blend * (3.0 - 2.0 * blend)
			var elevation := terrain_noise.get_noise_2d(x, z) * 20.0
			elevation += terrain_noise.get_noise_2d(x * 2.8, z * 2.8) * 4.2
			elevation *= (1.0 - flatten)
			var y := -1.18 + elevation
			vertices.append(Vector3(x, y, z))
			uvs.append(Vector2(float(x_index) / divisions, float(z_index) / divisions) * 24.0)
	var cell_size := world_size / float(divisions)
	for z_index in range(divisions + 1):
		for x_index in range(divisions + 1):
			var left_index := z_index * (divisions + 1) + maxi(0, x_index - 1)
			var right_index := z_index * (divisions + 1) + mini(divisions, x_index + 1)
			var back_index := maxi(0, z_index - 1) * (divisions + 1) + x_index
			var front_index := mini(divisions, z_index + 1) * (divisions + 1) + x_index
			var left_y := vertices[left_index].y
			var right_y := vertices[right_index].y
			var back_y := vertices[back_index].y
			var front_y := vertices[front_index].y
			normals.append(Vector3(left_y - right_y, 2.0 * cell_size, back_y - front_y).normalized())
	for z_index in range(divisions):
		for x_index in range(divisions):
			var a := z_index * (divisions + 1) + x_index
			var b := a + 1
			var c := a + divisions + 1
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
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.36, 0.31, 0.22)
	material.albedo_texture = _make_soil_texture()
	material.roughness = 1.0
	material.uv1_scale = Vector3(34, 34, 1)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	ground.material_override = material
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	var terrain_body := StaticBody3D.new()
	terrain_body.name = "Terrain_Height_Collision"
	var terrain_shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.set_faces(terrain_mesh.get_faces())
	terrain_shape.shape = concave
	terrain_body.add_child(terrain_shape)
	add_child(terrain_body)

func _make_soil_texture() -> Texture2D:
	var detail := FastNoiseLite.new()
	detail.seed = 19283
	detail.frequency = 0.075
	detail.fractal_octaves = 3
	var image := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for y in range(256):
		for x in range(256):
			var n := detail.get_noise_2d(float(x), float(y))
			var grain := clampf(0.62 + n * 0.28, 0.12, 0.95)
			image.set_pixel(x, y, Color(grain * 1.05, grain, grain * 0.86))
	return ImageTexture.create_from_image(image)

func _build_water() -> void:
	var water := MeshInstance3D.new()
	water.name = "Coastal_Water"
	var plane := PlaneMesh.new()
	plane.size = Vector2(520, 440)
	plane.subdivide_width = 90
	plane.subdivide_depth = 90
	water.mesh = plane
	water.position = Vector3(610, -0.25, -5)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader")
	water.material_override = mat
	add_child(water)

func _build_vegetation() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 220412
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.12
	trunk_mesh.bottom_radius = 0.26
	trunk_mesh.height = 5.3
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.22, 0.16, 0.10)
	trunk_mat.roughness = 0.96
	trunk_mesh.material = trunk_mat
	var crown_mesh := _make_palm_fronds()
	var crown_mat := StandardMaterial3D.new()
	crown_mat.albedo_color = Color(0.18, 0.34, 0.16)
	crown_mat.roughness = 0.88
	crown_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	crown_mesh.surface_set_material(0, crown_mat)
	var trunks := _new_multimesh(trunk_mesh, 230)
	var crowns := _new_multimesh(crown_mesh, 230)
	trunks.visibility_range_end = 850.0
	trunks.visibility_range_end_margin = 70.0
	crowns.visibility_range_end = 850.0
	crowns.visibility_range_end_margin = 70.0
	for i in range(230):
		var angle := rng.randf_range(0.0, TAU)
		var radius := rng.randf_range(390.0, 820.0)
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		var height_scale := rng.randf_range(0.78, 1.35)
		var yaw := rng.randf_range(-PI, PI)
		var base := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(1, height_scale, 1)), Vector3(x, -1.0 + 2.65 * height_scale, z))
		trunks.multimesh.set_instance_transform(i, base)
		var crown_transform := base
		crown_transform.origin.y += 3.0 * height_scale
		crown_transform.basis = crown_transform.basis.scaled(Vector3(1.0, 0.82, 1.0))
		crowns.multimesh.set_instance_transform(i, crown_transform)
	add_child(trunks)
	add_child(crowns)

func _make_palm_fronds() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for frond in range(9):
		var angle := TAU * float(frond) / 9.0
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var across := Vector3(-direction.z, 0.0, direction.x)
		var base_index := vertices.size()
		for segment in range(7):
			var t := float(segment) / 6.0
			var center := direction * (t * 3.65) + Vector3(0.0, 0.38 + sin(t * PI) * 0.36 - t * t * 1.65, 0.0)
			var width := sin(t * PI) * 0.31 * (1.0 - 0.24 * t)
			vertices.append(center - across * width)
			vertices.append(center + across * width)
			normals.append(Vector3.UP)
			normals.append(Vector3.UP)
			uvs.append(Vector2(0.0, t))
			uvs.append(Vector2(1.0, t))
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
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color(0.34, 0.30, 0.25)
	rock.roughness = 1.0
	for i in range(40):
		var mountain := MeshInstance3D.new()
		var cone := ConeMesh.new()
		cone.bottom_radius = rng.randf_range(24.0, 62.0)
		cone.top_radius = rng.randf_range(0.0, 5.0)
		cone.height = rng.randf_range(55.0, 150.0)
		cone.radial_segments = 7
		cone.rings = 5
		mountain.mesh = cone
		mountain.material_override = rock
		var a := TAU * float(i) / 40.0
		var r := rng.randf_range(620.0, 940.0)
		mountain.position = Vector3(cos(a) * r, cone.height * 0.5 - 1.0, sin(a) * r)
		mountain.rotation.y = rng.randf_range(0.0, TAU)
		mountain.scale = Vector3(rng.randf_range(0.7, 1.6), 1.0, rng.randf_range(0.7, 1.6))
		mountain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mountain.visibility_range_begin = 360.0
		mountain.visibility_range_begin_margin = 80.0
		add_child(mountain)
