extends Node3D
## CityGenerator: runs the city systems in order and assembles the neon city
## around the race circuit. plan() is pure data, so tests can inspect it;
## build() turns the plan into nodes.

const Grid := preload("res://scripts/city/city_grid.gd")
const RoadField := preload("res://scripts/city/road_field.gd")
const Districts := preload("res://scripts/city/district_system.gd")
const RoadNetwork := preload("res://scripts/city/road_network.gd")
const Intersections := preload("res://scripts/city/intersection_system.gd")
const Sidewalks := preload("res://scripts/city/sidewalk_generator.gd")
const Buildings := preload("res://scripts/city/building_generator.gd")
const Facades := preload("res://scripts/city/facade_generator.gd")
const Furniture := preload("res://scripts/city/street_furniture.gd")
const Geometry := preload("res://scripts/city/city_geometry.gd")
const Textures := preload("res://scripts/textures.gd")
const BuildingShader := preload("res://shaders/building.gdshader")
const SignShader := preload("res://shaders/neon_sign.gdshader")

var network
var field
var geometry
var plan_data := {}
var stats := {}
var _building_material: ShaderMaterial
var _sign_material: ShaderMaterial
var _lamp_material: StandardMaterial3D

func plan(track, seed_value: int) -> Dictionary:
	field = RoadField.new(track)
	network = RoadNetwork.new()
	network.build(field)
	var streets: Array = []
	var walks: Array = []
	var boulevard: Array = []
	var paint: Array = []
	var junctions: Array[Dictionary] = Intersections.build(network, streets, walks, paint)
	Sidewalks.streets_and_walks(network, streets, walks, paint)
	Sidewalks.boulevard(track, field, network, boulevard)
	var buildings: Array[Dictionary] = Buildings.build(field, seed_value)
	var parts: Array[Dictionary] = []
	for building in buildings:
		parts.append_array(Facades.build(building))
	var furniture: Dictionary = Furniture.build(network, junctions)
	plan_data = {"streets": streets, "walks": walks, "boulevard": boulevard, "paint": paint,
		"junctions": junctions, "buildings": buildings, "parts": parts, "furniture": furniture}
	return plan_data

func _surface_material(kind: String, tint: Color, roughness: float, scale: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	var tex := Textures.pbr(kind)
	material.albedo_texture = tex.albedo
	material.albedo_color = tint
	material.normal_enabled = true
	material.normal_texture = tex.normal
	material.roughness_texture = tex.normal
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
	material.roughness = roughness
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * scale
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return material

func _plain(colour: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	material.metallic = metallic
	return material

func _box(material: Material, size: Vector3 = Vector3.ONE, offset: Vector3 = Vector3.ZERO) -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = size
	var st := SurfaceTool.new()
	st.append_from(box, 0, Transform3D(Basis(), offset))
	var mesh := st.commit()
	mesh.surface_set_material(0, material)
	return mesh

func _lamp_mesh(metal: Material) -> ArrayMesh:
	# post at the origin with its arm reaching towards local -Z (the street)
	var mesh := ArrayMesh.new()
	for part in [[Vector3(0.16, 6.2, 0.16), Vector3(0, 3.1, 0), metal], [Vector3(0.12, 0.1, 1.6), Vector3(0, 6.15, -0.75), metal], [Vector3(0.3, 0.12, 0.7), Vector3(0, 6.08, -1.55), _lamp_material]]:
		var box := BoxMesh.new()
		box.size = part[0]
		var st := SurfaceTool.new()
		st.append_from(box, 0, Transform3D(Basis(), part[1]))
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, part[2])
	return mesh

static func _at(centre: Vector3, size: Vector3, basis: Basis = Basis()) -> Transform3D:
	return Transform3D(basis * Basis.from_scale(size), centre)

func build(track, seed_value: int) -> void:
	var data := plan(track, seed_value)
	geometry = Geometry.new()
	add_child(geometry)

	_building_material = ShaderMaterial.new()
	_building_material.shader = BuildingShader
	_sign_material = ShaderMaterial.new()
	_sign_material.shader = SignShader
	_lamp_material = StandardMaterial3D.new()
	_lamp_material.albedo_color = Color(0.85, 0.9, 1.0)
	_lamp_material.emission_enabled = true
	_lamp_material.emission = Color(0.7, 0.82, 1.0)
	var metal := _plain(Color(0.16, 0.17, 0.2), 0.4, 0.8)
	var materials := {
		"street": _surface_material("asphalt", Color(0.85, 0.87, 0.95), 0.55, 0.16),
		"walk": _surface_material("concrete", Color(1.15, 1.12, 1.1), 0.8, 0.22),
		"kerb": _surface_material("concrete", Color(1.7, 1.66, 1.6), 0.7, 0.4),
		"paint": _plain(Color(0.78, 0.79, 0.8), 0.45),
	}
	for quad in data.streets:
		geometry.ground("street", quad, Grid.STREET_Y)
	for quad in data.paint:
		geometry.ground("paint", quad, Grid.PAINT_Y)
	for quad in data.walks:
		geometry.slab("walk", "kerb", quad, Grid.GROUND, Grid.WALK_Y)
	for quad in data.boulevard:
		geometry.slab("walk", "kerb", quad, Grid.GROUND, Grid.WALK_Y)

	for part in data.parts:
		var size: Vector3 = part.size
		var centre: Vector3 = part.center
		var kind: String = part.kind
		geometry.instance(kind, _at(centre, size), part.data)
	for building in data.buildings:
		var area: Rect2 = building.footprint
		var height: float = building.height
		var middle := area.get_center()
		var near: float = field.distance(middle, 200.0)
		var size := Vector3(area.size.x, height, area.size.y)
		# walls close to the race need collision; big ones nearby hide the rest
		if near < 70.0:
			geometry.collider(size, Transform3D(Basis(), Vector3(middle.x, height * 0.5, middle.y)))
		if near < 180.0 and height > 15.0:
			var inner := 0.6 if building.style == 0 else 0.92
			geometry.occluder(Vector3(size.x * inner, height * 0.94, size.z * inner), Vector3(middle.x, height * 0.47, middle.y))

	var furniture: Dictionary = data.furniture
	for lamp in furniture.lamps:
		var p: Vector2 = lamp.position
		var toward: Vector2 = lamp.toward
		geometry.instance("lamp", Transform3D(Basis.looking_at(Vector3(toward.x, 0, toward.y), Vector3.UP), Vector3(p.x, Grid.WALK_Y, p.y)))
	for p in furniture.bollards:
		geometry.instance("bollard", Transform3D(Basis(), Vector3(p.x, Grid.WALK_Y, p.y)))
	for barrier in furniture.barriers:
		var p: Vector2 = barrier.position
		var along: Vector2 = barrier.along
		var length: float = barrier.length
		var turned := Basis.looking_at(Vector3(along.x, 0, along.y), Vector3.UP)
		var at := Transform3D(turned, Vector3(p.x, Grid.STREET_Y, p.y))
		geometry.instance("barrier", at * Transform3D(Basis.from_scale(Vector3(1, 1, length)), Vector3.ZERO))
		geometry.collider(Vector3(0.6, 1.0, length), at.translated(Vector3(0, 0.5, 0)))

	var barrier_mesh := _box(_plain(Color(0.62, 0.6, 0.57), 0.75), Vector3(0.55, 0.85, 1.0), Vector3(0, 0.43, 0))
	var stripe := BoxMesh.new()
	stripe.size = Vector3(0.58, 0.16, 0.96)
	var st := SurfaceTool.new()
	st.append_from(stripe, 0, Transform3D(Basis(), Vector3(0, 0.64, 0)))
	st.commit(barrier_mesh)
	var warning := _plain(Color(0.9, 0.25, 0.05), 0.4)
	warning.emission_enabled = true
	warning.emission = Color(1.0, 0.3, 0.05)
	warning.emission_energy_multiplier = 0.8
	barrier_mesh.surface_set_material(1, warning)
	var meshes := {
		"body": _box(_building_material),
		"rim": _box(_plain(Color(0.09, 0.1, 0.13), 0.5, 0.4)),
		"roof": _box(_plain(Color(0.14, 0.14, 0.16), 0.75, 0.2)),
		"canopy": _box(metal),
		"sign": _box(_sign_material),
		"lamp": _lamp_mesh(metal),
		"bollard": _box(metal, Vector3(0.18, 0.75, 0.18), Vector3(0, 0.37, 0)),
		"barrier": barrier_mesh,
	}
	var ranges := {"paint": 320.0, "rim": 520.0, "roof": 620.0, "canopy": 240.0, "sign": 650.0, "lamp": 420.0, "bollard": 160.0, "barrier": 420.0}
	geometry.commit(materials, meshes, ranges, ["body", "rim"])

	var count := {}
	for building in data.buildings:
		count[building.district] = int(count.get(building.district, 0)) + 1
	stats = {"buildings": data.buildings.size(), "junctions": data.junctions.size(), "streets": network.segments.size(),
		"stubs": network.stubs.size(), "districts": count, "meshes": geometry.mesh_count,
		"colliders": geometry.collider_count, "occluders": geometry.occluder_count}
	set_night(0.0)

func set_night(night: float) -> void:
	_building_material.set_shader_parameter("night", night)
	_sign_material.set_shader_parameter("night", night)
	_lamp_material.emission_energy_multiplier = night * 6.0
