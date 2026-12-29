extends RefCounted

const ROAD_HALF_WIDTH := 7.6
const ROAD_LIFT := 0.14
const SAMPLE_RATE := 16

const TRACKS := {
	"atlas": {
		"name": "قمم الأطلس", "subtitle": "ثلج ومنعطفات جبلية",
		"anchors": [Vector3(0, 1, 330), Vector3(145, 5, 290), Vector3(275, 16, 185), Vector3(320, 20, 35), Vector3(285, 12, -120), Vector3(175, 5, -270), Vector3(20, 1, -335), Vector3(-150, 7, -292), Vector3(-275, 19, -175), Vector3(-325, 23, -15), Vector3(-285, 14, 145), Vector3(-170, 4, 285)]
	},
	"coast": {
		"name": "ساحل اللؤلؤ", "subtitle": "طريق ساحلي ونخيل وماء",
		"anchors": [Vector3(-30, 1, 330), Vector3(140, 2, 300), Vector3(275, 8, 205), Vector3(370, 7, 65), Vector3(360, 4, -90), Vector3(260, 2, -240), Vector3(95, 1, -310), Vector3(-80, 2, -300), Vector3(-245, 5, -210), Vector3(-330, 8, -55), Vector3(-275, 5, 135), Vector3(-155, 2, 275)]
	},
	"neon": {
		"name": "مدينة النيون", "subtitle": "حلبة مدينة ليلية وأضواء",
		"anchors": [Vector3(0, 0, 360), Vector3(180, 0, 345), Vector3(330, 1, 250), Vector3(380, 0, 80), Vector3(350, 0, -100), Vector3(245, 0, -275), Vector3(75, 0, -350), Vector3(-105, 0, -335), Vector3(-285, 0, -250), Vector3(-385, 0, -80), Vector3(-350, 0, 115), Vector3(-235, 0, 285), Vector3(-65, 0, 355)]
	},
	"desert": {
		"name": "أخاديد الصحراء", "subtitle": "رمال وصخور وغروب",
		"anchors": [Vector3(0, 0, 350), Vector3(175, 3, 320), Vector3(310, 14, 230), Vector3(355, 21, 75), Vector3(310, 13, -90), Vector3(205, 5, -250), Vector3(30, 2, -340), Vector3(-135, 7, -315), Vector3(-295, 18, -210), Vector3(-360, 12, -35), Vector3(-285, 5, 160), Vector3(-165, 2, 300)]
	}
}

func build(parent: Node3D, track_id: String = "coast") -> Dictionary:
	var definition: Dictionary = TRACKS.get(track_id, TRACKS["coast"])
	var anchors: Array = definition.anchors
	var points: Array[Vector3] = []
	for i in range(anchors.size()):
		var p0: Vector3 = anchors[(i - 1 + anchors.size()) % anchors.size()]
		var p1: Vector3 = anchors[i]
		var p2: Vector3 = anchors[(i + 1) % anchors.size()]
		var p3: Vector3 = anchors[(i + 2) % anchors.size()]
		for j in range(SAMPLE_RATE):
			points.append(_catmull(p0, p1, p2, p3, float(j) / float(SAMPLE_RATE)))
	var road := _make_ribbon(points, ROAD_HALF_WIDTH, ROAD_LIFT)
	var road_material := _make_road_material(track_id)
	road.surface_set_material(0, road_material)
	var road_node := MeshInstance3D.new()
	road_node.name = "Asphalt_Ribbon"
	road_node.mesh = road
	road_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(road_node)
	var road_body := StaticBody3D.new()
	road_body.name = "Road_Collision"
	road_body.set_meta("surface_grip", 1.28)
	var asphalt_physics := PhysicsMaterial.new()
	asphalt_physics.friction = 1.25
	asphalt_physics.bounce = 0.0
	road_body.physics_material_override = asphalt_physics
	var road_shape := ConcavePolygonShape3D.new()
	road_shape.set_faces(road.get_faces())
	var road_collision := CollisionShape3D.new()
	road_collision.shape = road_shape
	road_body.add_child(road_collision)
	parent.add_child(road_body)
	_add_edge_lines(parent, points, road_material, track_id)
	_add_barrier_mesh(parent, points)
	return {"id": track_id, "name": definition.name, "subtitle": definition.subtitle, "points": points, "length": _path_length(points), "road": road_node}

func _catmull(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * b) + (-a + c) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t2 + (-a + 3.0 * b - 3.0 * c + d) * t3)

func _make_ribbon(points: Array[Vector3], half_width: float, lift: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var count := points.size()
	var distance := 0.0
	for i in range(count):
		var previous: Vector3 = points[(i - 1 + count) % count]
		var following: Vector3 = points[(i + 1) % count]
		var tangent: Vector3 = (following - previous).normalized()
		var right: Vector3 = tangent.cross(Vector3.UP).normalized()
		var center: Vector3 = points[i] + Vector3.UP * lift
		vertices.append(center - right * half_width)
		vertices.append(center + right * half_width)
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
		uvs.append(Vector2(0.0, distance / 10.0))
		uvs.append(Vector2(1.0, distance / 10.0))
		distance += points[i].distance_to(following)
	for i in range(count):
		var a := i * 2
		var b := ((i + 1) % count) * 2
		indices.append_array(PackedInt32Array([a, a + 1, b, a + 1, b + 1, b]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _make_road_material(track_id: String) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.11, 0.12, 0.13)
	material.roughness = 0.9
	material.metallic = 0.03
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.normal_enabled = true
	material.normal_texture = _make_noise_texture(144, 0.08, 0.9)
	material.normal_scale = 0.24
	material.ao_enabled = true
	material.ao_texture = _make_noise_texture(96, 0.035, 0.0)
	material.ao_light_affect = 0.35
	material.roughness_texture = _make_noise_texture(96, 0.06, 0.0)
	material.uv1_scale = Vector3(35, 35, 1)
	if track_id == "neon":
		material.albedo_color = Color(0.07, 0.085, 0.105)
	elif track_id == "atlas":
		material.albedo_color = Color(0.31, 0.34, 0.36)
	elif track_id == "desert":
		material.albedo_color = Color(0.20, 0.17, 0.13)
	return material

func _make_noise_texture(size: int, frequency: float, normal_mode: float) -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.seed = 48129 + int(frequency * 1000.0)
	noise.frequency = frequency
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		for x in range(size):
			var n := noise.get_noise_2d(float(x), float(y))
			if normal_mode > 0.0:
				var nx := noise.get_noise_2d(float(x + 1), float(y)) - noise.get_noise_2d(float(x - 1), float(y))
				var ny := noise.get_noise_2d(float(x), float(y + 1)) - noise.get_noise_2d(float(x), float(y - 1))
				var normal := Vector3(-nx * normal_mode * 3.5, -ny * normal_mode * 3.5, 1.0).normalized()
				image.set_pixel(x, y, Color(normal.x * 0.5 + 0.5, normal.y * 0.5 + 0.5, normal.z * 0.5 + 0.5))
			else:
				var rough := clampf(0.67 + n * 0.25, 0.2, 0.98)
				image.set_pixel(x, y, Color(rough, rough, rough))
	return ImageTexture.create_from_image(image)

func _add_edge_lines(parent: Node3D, points: Array[Vector3], road_material: Material, track_id: String) -> void:
	var edge_material := StandardMaterial3D.new()
	edge_material.albedo_color = Color(0.88, 0.84, 0.72)
	edge_material.roughness = 0.8
	if track_id == "neon":
		edge_material.albedo_color = Color(0.1, 0.78, 1.0)
		edge_material.emission_enabled = true
		edge_material.emission = Color(0.05, 0.38, 0.65)
		edge_material.emission_energy_multiplier = 1.2
	var curb_material := StandardMaterial3D.new()
	curb_material.albedo_color = Color(0.75, 0.08, 0.055)
	curb_material.roughness = 0.88
	var marker_mesh := BoxMesh.new()
	marker_mesh.size = Vector3(0.22, 0.032, 3.3)
	var curb_mesh := BoxMesh.new()
	curb_mesh.size = Vector3(0.48, 0.07, 3.3)
	for i in range(0, points.size(), 5):
		var p: Vector3 = points[i]
		var next: Vector3 = points[(i + 1) % points.size()]
		var tangent: Vector3 = (next - p).normalized()
		var angle := atan2(-tangent.x, -tangent.z)
		var right: Vector3 = tangent.cross(Vector3.UP).normalized()
		for side in [-1.0, 1.0]:
			var offset: Vector3 = right * (ROAD_HALF_WIDTH - 0.35) * side
			var curb := MeshInstance3D.new()
			curb.mesh = curb_mesh
			curb.material_override = curb_material if (i / 5) % 2 == 0 else edge_material
			curb.position = p + offset + Vector3.UP * (ROAD_LIFT + 0.055)
			curb.rotation.y = angle
			curb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(curb)
			if (i / 5) % 3 == 0:
				var line := MeshInstance3D.new()
				line.mesh = marker_mesh
				line.material_override = edge_material
				line.position = p + right * ROAD_HALF_WIDTH * side + Vector3.UP * (ROAD_LIFT + 0.036)
				line.rotation.y = angle
				line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(line)

func _add_barrier_mesh(parent: Node3D, points: Array[Vector3]) -> void:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var count := points.size()
	for side in [-1.0, 1.0]:
		var base_index := vertices.size()
		for i in range(count):
			var previous: Vector3 = points[(i - 1 + count) % count]
			var following: Vector3 = points[(i + 1) % count]
			var tangent: Vector3 = (following - previous).normalized()
			var right: Vector3 = tangent.cross(Vector3.UP).normalized() * side
			var low: Vector3 = points[i] + right * (ROAD_HALF_WIDTH + 1.0) + Vector3.UP * ROAD_LIFT
			var high: Vector3 = low + Vector3.UP * 0.62
			vertices.append(low)
			vertices.append(high)
		for i in range(count):
			var a := base_index + i * 2
			var b := base_index + ((i + 1) % count) * 2
			indices.append_array(PackedInt32Array([a, a + 1, b, a + 1, b + 1, b]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var rail_mesh := ArrayMesh.new()
	rail_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var rail_material := StandardMaterial3D.new()
	rail_material.albedo_color = Color(0.40, 0.44, 0.47)
	rail_material.metallic = 0.72
	rail_material.roughness = 0.36
	rail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rails := MeshInstance3D.new()
	rails.name = "Trackside_Safety_Barriers"
	rails.mesh = rail_mesh
	rails.material_override = rail_material
	parent.add_child(rails)
	var body := StaticBody3D.new()
	body.name = "Trackside_Barrier_Collision"
	body.set_meta("surface_grip", 0.62)
	var barrier_physics := PhysicsMaterial.new()
	barrier_physics.friction = 0.82
	barrier_physics.bounce = 0.08
	body.physics_material_override = barrier_physics
	var shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.set_faces(rail_mesh.get_faces())
	shape.shape = concave
	body.add_child(shape)
	parent.add_child(body)

func _path_length(points: Array[Vector3]) -> float:
	var length := 0.0
	for i in range(points.size()):
		length += points[i].distance_to(points[(i + 1) % points.size()])
	return length
