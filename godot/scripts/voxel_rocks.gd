extends RefCounted
## Boulders, pillars and rock arches carved as signed distance fields and meshed
## with Voxel Tools' Transvoxel mesher (noisy spheres if the addon is absent).

static func available() -> bool:
	return ClassDB.class_exists("VoxelBuffer") and ClassDB.class_exists("VoxelMesherTransvoxel")

static func _noise(seed_value: int, frequency: float) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 4
	return noise

## shape: Callable(Vector3 metres) -> signed distance in metres
static func _mesh(low: Vector3, high: Vector3, voxel: float, shape: Callable, material: Material) -> ArrayMesh:
	var nx := int((high.x - low.x) / voxel) + 4
	var ny := int((high.y - low.y) / voxel) + 4
	var nz := int((high.z - low.z) / voxel) + 4
	var buffer = ClassDB.instantiate("VoxelBuffer")
	buffer.call("create", nx, ny, nz)
	var channel := 1  # VoxelBuffer.CHANNEL_SDF
	buffer.call("set_channel_depth", channel, 1)  # 16 bit
	for z in range(nz):
		for y in range(ny):
			for x in range(nx):
				var p := low + Vector3(x - 1, y - 1, z - 1) * voxel
				var d: float = shape.call(p)
				# closed borders keep the surface watertight
				if x <= 1 or y <= 0 or z <= 1 or x >= nx - 3 or y >= ny - 3 or z >= nz - 3:
					d = maxf(d, voxel)
				buffer.call("set_voxel_f", clampf(d / voxel, -4.0, 4.0), x, y, z, channel)
	var mesher = ClassDB.instantiate("VoxelMesherTransvoxel")
	var built: Mesh = mesher.call("build_mesh", buffer, [material], {})
	var out := ArrayMesh.new()
	if built == null or built.get_surface_count() == 0:
		return out
	var source := built.surface_get_arrays(0)
	var verts: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var moved := PackedVector3Array()
	moved.resize(verts.size())
	for i in range(verts.size()):
		moved[i] = low + verts[i] * voxel
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = moved
	arrays[Mesh.ARRAY_NORMAL] = source[Mesh.ARRAY_NORMAL]
	arrays[Mesh.ARRAY_INDEX] = source[Mesh.ARRAY_INDEX]
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, material, "rock")
	importer.generate_lods(30.0, 60.0, [])
	return importer.get_mesh()

## lumpy sphere used when the voxel addon is not available
static func _lump(radius: Vector3, centre: Vector3, seed_value: int, material: Material) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 18
	sphere.rings = 10
	var arrays := sphere.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var noise := _noise(seed_value, 0.9)
	for i in range(verts.size()):
		var v := verts[i]
		verts[i] = v * radius * (1.0 + noise.get_noise_3dv(v) * 0.35) + centre
	arrays[Mesh.ARRAY_VERTEX] = verts
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for index in indices:
		st.add_vertex(verts[index])
	st.index()
	st.generate_normals()
	st.set_material(material)
	return st.commit()

static func boulder(seed_value: int, material: Material) -> ArrayMesh:
	if not available():
		return _lump(Vector3(2.4, 1.7, 2.2), Vector3(0, 0.8, 0), seed_value, material)
	var noise := _noise(seed_value, 0.34)
	var shape := func(p: Vector3) -> float:
		var q := (p - Vector3(0, 0.7, 0)) * Vector3(1.0, 1.35, 1.1)
		return q.length() - 2.3 + noise.get_noise_3dv(p) * 1.1
	return _mesh(Vector3(-3.6, -1.8, -3.6), Vector3(3.6, 3.6, 3.6), 0.28, shape, material)

## tall layered column: desert hoodoo or sea stack
static func pillar(seed_value: int, height: float, material: Material) -> ArrayMesh:
	if not available():
		return _lump(Vector3(3.5, height * 0.55, 3.5), Vector3(0, height * 0.45, 0), seed_value, material)
	var noise := _noise(seed_value, 0.2)
	var shape := func(p: Vector3) -> float:
		var t := clampf(p.y / height, 0.0, 1.0)
		var radius := lerpf(4.2, 2.2, t) + sin(p.y * 1.7) * 0.35 + (1.4 if t > 0.8 else 0.0)
		var side := Vector2(p.x, p.z).length() - radius
		return maxf(side, p.y - height) + noise.get_noise_3dv(p * Vector3(1.0, 0.55, 1.0)) * 1.5
	return _mesh(Vector3(-7, -2, -7), Vector3(7, height + 2.0, 7), 0.55, shape, material)

## natural arch spanning the road
static func arch(seed_value: int, half_width: float, height: float, material: Material) -> ArrayMesh:
	var noise := _noise(seed_value, 0.16)
	if not available():
		var st := SurfaceTool.new()
		var steps := 14
		for i in range(steps + 1):
			var a := PI * i / steps
			var part := _lump(Vector3(3.0, 3.0, 3.0), Vector3(cos(a) * half_width, sin(a) * height, 0), seed_value + i, material)
			st.append_from(part, 0, Transform3D.IDENTITY)
		st.set_material(material)
		return st.commit()
	var shape := func(p: Vector3) -> float:
		var q := Vector2(p.x / half_width, p.y / height)
		var ring := absf(q.length() - 1.0) * minf(half_width, height)
		var body := Vector2(ring, p.z * 0.85).length() - 2.7 - maxf(0.0, 1.0 - p.y / 4.0) * 1.8
		return body + noise.get_noise_3dv(p) * 1.5
	return _mesh(Vector3(-half_width - 8.0, -3, -7), Vector3(half_width + 8.0, height + 7.0, 7), 0.62, shape, material)
