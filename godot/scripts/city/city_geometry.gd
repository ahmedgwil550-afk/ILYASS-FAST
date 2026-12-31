extends Node3D
## CityGeometryManager: collects flat quads and boxes, then commits them as
## chunked meshes and MultiMeshes with visibility ranges, colliders and
## occluders, so the city costs little when it is far or hidden.

const Grid := preload("res://scripts/city/city_grid.gd")

class Surface:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()

class Batch:
	var transforms: Array[Transform3D] = []
	var data := PackedColorArray()

var mesh_count := 0
var instance_count := 0
var collider_count := 0
var occluder_count := 0

var _surfaces := {}   # [material, chunk] -> Surface
var _batches := {}    # [kind, chunk] -> Batch
var _body: StaticBody3D

func _surface(material: String, x: float, z: float) -> Surface:
	var key := [material, Grid.chunk_of(x, z)]
	if not _surfaces.has(key):
		_surfaces[key] = Surface.new()
	return _surfaces[key]

## any four corners in order; winding is chosen so the face looks along `normal`
func quad(material: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	var surface := _surface(material, a.x, a.z)
	var base := surface.vertices.size()
	var flip := (c - a).cross(b - a).dot(normal) < 0.0
	for p in ([a, d, c, b] if flip else [a, b, c, d]):
		surface.vertices.append(p)
		surface.normals.append(normal)
	for index in [0, 1, 2, 0, 2, 3]:
		surface.indices.append(base + index)

func ground(material: String, corners: PackedVector2Array, y: float) -> void:
	quad(material, Vector3(corners[0].x, y, corners[0].y), Vector3(corners[1].x, y, corners[1].y),
		Vector3(corners[2].x, y, corners[2].y), Vector3(corners[3].x, y, corners[3].y), Vector3.UP)

## a raised slab: its top and a kerb face on every side
func slab(top: String, kerb: String, corners: PackedVector2Array, low: float, high: float) -> void:
	ground(top, corners, high)
	var middle := (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25
	for i in range(4):
		var p := corners[i]
		var q := corners[(i + 1) % 4]
		var out := (p + q) * 0.5 - middle
		var edge := (q - p).normalized()
		var normal := Vector2(-edge.y, edge.x)
		if normal.dot(out) < 0.0:
			normal = -normal
		quad(kerb, Vector3(p.x, low, p.y), Vector3(q.x, low, q.y), Vector3(q.x, high, q.y), Vector3(p.x, high, p.y), Vector3(normal.x, 0, normal.y))

## an instance of a shared mesh of kind `kind`
func instance(kind: String, at: Transform3D, data: Color = Color.WHITE) -> void:
	var key := [kind, Grid.chunk_of(at.origin.x, at.origin.z)]
	if not _batches.has(key):
		_batches[key] = Batch.new()
	var batch: Batch = _batches[key]
	batch.transforms.append(at)
	batch.data.append(data)

func collider(size: Vector3, at: Transform3D) -> void:
	if not _body:
		_body = StaticBody3D.new()
		_body.collision_layer = 1
		_body.collision_mask = 0
		add_child(_body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = at
	_body.add_child(shape)
	collider_count += 1

func occluder(size: Vector3, centre: Vector3) -> void:
	var node := OccluderInstance3D.new()
	var box := BoxOccluder3D.new()
	box.size = size
	node.occluder = box
	node.position = centre
	add_child(node)
	occluder_count += 1

## materials and ranges are keyed by the names used above
func commit(materials: Dictionary, meshes: Dictionary, ranges: Dictionary, shadowed: Array) -> void:
	for key in _surfaces:
		var surface: Surface = _surfaces[key]
		var chunk: Vector2i = key[1]
		var origin := Vector3((chunk.x + 0.5) * Grid.CHUNK, 0, (chunk.y + 0.5) * Grid.CHUNK)
		var local := surface.vertices.duplicate()
		for i in range(local.size()):
			local[i] -= origin
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = local
		arrays[Mesh.ARRAY_NORMAL] = surface.normals
		arrays[Mesh.ARRAY_INDEX] = surface.indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, materials[key[0]])
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.position = origin
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = ranges.get(key[0], 0.0)
		add_child(node)
		mesh_count += 1
	for key in _batches:
		var batch: Batch = _batches[key]
		var chunk: Vector2i = key[1]
		var origin := Vector3((chunk.x + 0.5) * Grid.CHUNK, 0, (chunk.y + 0.5) * Grid.CHUNK)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_custom_data = true
		multi.mesh = meshes[key[0]]
		multi.instance_count = batch.transforms.size()
		for i in range(batch.transforms.size()):
			var t := batch.transforms[i]
			t.origin -= origin
			multi.set_instance_transform(i, t)
			multi.set_instance_custom_data(i, batch.data[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.position = origin
		node.visibility_range_end = ranges.get(key[0], 0.0)
		if not shadowed.has(key[0]):
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		mesh_count += 1
		instance_count += batch.transforms.size()
	_surfaces.clear()
	_batches.clear()
