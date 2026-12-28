extends RefCounted

const ROAD_HALF_WIDTH := 7.5
const ROAD_LIFT := 0.12

func build(parent: Node3D) -> Dictionary:
	var anchors := PackedVector3Array([
		Vector3(0, 0.0, 310), Vector3(145, 3.0, 278), Vector3(270, 8.0, 180),
		Vector3(318, 10.0, 42), Vector3(284, 6.0, -112), Vector3(178, 2.0, -255),
		Vector3(35, 0.0, -318), Vector3(-125, 4.0, -285), Vector3(-265, 9.0, -180),
		Vector3(-320, 14.0, -28), Vector3(-286, 10.0, 126), Vector3(-182, 3.0, 258),
		Vector3(-45, 0.0, 328)
	])
	var path: Array[Vector3] = []
	for i in range(anchors.size()):
		var p0: Vector3 = anchors[(i - 1 + anchors.size()) % anchors.size()]
		var p1: Vector3 = anchors[i]
		var p2: Vector3 = anchors[(i + 1) % anchors.size()]
		var p3: Vector3 = anchors[(i + 2) % anchors.size()]
		for j in range(18):
			path.append(_catmull(p0, p1, p2, p3, float(j) / 18.0))

	var road := _make_ribbon(path, ROAD_HALF_WIDTH, ROAD_LIFT)
	road.name = "Long_Atlas_Circuit"
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color(0.105, 0.115, 0.12)
	asphalt.roughness = 0.92
	asphalt.metallic = 0.02
	asphalt.cull_mode = BaseMaterial3D.CULL_DISABLED
	asphalt.detail_enabled = true
	asphalt.detail_albedo = _make_road_grain()
	asphalt.detail_blend_mode = BaseMaterial3D.DETAIL_BLEND_MODE_ADD
	asphalt.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
	asphalt.detail_uv1_scale = Vector3(38, 38, 1)
	road.surface_set_material(0, asphalt)
	var road_node := MeshInstance3D.new()
	road_node.name = "Asphalt_Ribbon"
	road_node.mesh = road
	road_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(road_node)

	var road_body := StaticBody3D.new()
	road_body.name = "Road_Collision"
	var road_shape := ConcavePolygonShape3D.new()
	road_shape.set_faces(road.get_faces())
	var road_collision := CollisionShape3D.new()
	road_collision.shape = road_shape
	road_body.add_child(road_collision)
	parent.add_child(road_body)
	_add_edge_markings(parent, path)
	return {"points": path, "length": _path_length(path), "road": road_node}

func _catmull(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * b) + (-a + c) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t2 + (-a + 3.0 * b - 3.0 * c + d) * t3)

func _make_ribbon(path: Array[Vector3], half_width: float, lift: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var count := path.size()
	var distance := 0.0
	for i in range(count):
		var prev: Vector3 = path[(i - 1 + count) % count]
		var next: Vector3 = path[(i + 1) % count]
		var tangent := (next - prev).normalized()
		var right := Vector3(tangent.z, 0.0, -tangent.x).normalized()
		var center := path[i] + Vector3.UP * lift
		vertices.append(center - right * half_width)
		vertices.append(center + right * half_width)
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
		uvs.append(Vector2(0, distance / 12.0))
		uvs.append(Vector2(1, distance / 12.0))
		distance += path[i].distance_to(next)
	for i in range(count):
		var a := i * 2
		var b := ((i + 1) % count) * 2
		indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _path_length(path: Array[Vector3]) -> float:
	var length := 0.0
	for i in range(path.size()):
		length += path[i].distance_to(path[(i + 1) % path.size()])
	return length

func _make_road_grain() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.seed = 48129
	noise.frequency = 0.11
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var image := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for y in range(256):
		for x in range(256):
			var n := noise.get_noise_2d(float(x), float(y))
			var v := clampf(0.42 + n * 0.22, 0.0, 1.0)
			image.set_pixel(x, y, Color(v, v, v))
	var texture := ImageTexture.create_from_image(image)
	texture.resource_name = "Procedural_Asphalt_Roughness_Grain"
	return texture

func _add_edge_markings(parent: Node3D, path: Array[Vector3]) -> void:
	var marker_material := StandardMaterial3D.new()
	marker_material.albedo_color = Color(0.86, 0.83, 0.72)
	marker_material.roughness = 0.8
	var marker_mesh := BoxMesh.new()
	marker_mesh.size = Vector3(0.18, 0.025, 4.0)
	for i in range(0, path.size(), 9):
		var p: Vector3 = path[i]
		var next: Vector3 = path[(i + 1) % path.size()]
		var tangent := (next - p).normalized()
		var marking := MeshInstance3D.new()
		marking.mesh = marker_mesh
		marking.material_override = marker_material
		marking.position = p + Vector3.UP * (ROAD_LIFT + 0.025)
		marking.rotation.y = atan2(-tangent.x, -tangent.z)
		parent.add_child(marking)
