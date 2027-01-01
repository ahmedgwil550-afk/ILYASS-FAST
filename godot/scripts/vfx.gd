extends Node3D
## Particles, skid marks, weather and Effekseer effects for one race.
## Particle counts scale with `amount` (amount_ratio), so the sand stays cheap.

const Textures := preload("res://scripts/textures.gd")
const SKIDS := 700
static var effekseer_allowed := true

var map_id := ""
var effects_available := false
var _rigs: Array = []
var _skid: MultiMesh
var _skid_next := 0
var _weather: GPUParticles3D
var _splashes: Array[GPUParticles3D] = []
var _splash_next := 0
var _emitters := {}
var _ratio := 1.0

const MIRROR_HIDDEN := 4   # the water layer: not drawn in mirrors or probes

const EFFECTS := {
	"nitro": "res://effects/effect-materials/ef_fire02.efkefc",
	"hit": "res://effects/effect-materials/ef_parts_hit01.efkefc",
	"splash": "res://effects/effect-materials/ef_ice02.efkefc",
	"finish": "res://effects/effect-materials/ef_holy01.efkefc",
	"kick": "res://effects/effect-materials/ef_wind01.efkefc",
}

func build(id: String) -> void:
	map_id = id
	_build_skids()
	_build_weather()
	for i in range(6):
		var splash := _particles(110, 0.9, 0.95, _droplet_mesh(), Vector3(0, 1.0, 0), 65.0, Vector2(4.0, 10.0), Vector3(0, -14.0, 0), Vector2(0.4, 1.4))
		splash.one_shot = true
		splash.emitting = false
		var process: ParticleProcessMaterial = splash.process_material
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		process.emission_box_extents = Vector3(1.1, 0.1, 1.6)
		add_child(splash)
		_splashes.append(splash)
	_build_effekseer()

func _sprite(color: Color, additive: bool) -> QuadMesh:
	var material := StandardMaterial3D.new()
	material.albedo_texture = Textures.puff()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if additive else BaseMaterial3D.SHADING_MODE_PER_VERTEX
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	material.proximity_fade_enabled = not additive
	material.proximity_fade_distance = 0.5
	var quad := QuadMesh.new()
	quad.material = material
	return quad

func _droplet_mesh() -> QuadMesh:
	var quad := _sprite(Color(0.82, 0.92, 1.0, 0.75), false)
	quad.size = Vector2(0.28, 0.28)
	return quad

func _fade() -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.12, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture

func _grow(from: float, to: float) -> CurveTexture:
	var curve := Curve.new()
	curve.max_value = maxf(1.0, to)
	curve.add_point(Vector2(0, from))
	curve.add_point(Vector2(1, to))
	var texture := CurveTexture.new()
	texture.curve = curve
	return texture

func _particles(amount: int, lifetime: float, explosive: float, mesh: Mesh, direction: Vector3, spread: float, speed: Vector2, gravity: Vector3, size: Vector2) -> GPUParticles3D:
	var process := ParticleProcessMaterial.new()
	process.direction = direction
	process.spread = spread
	process.initial_velocity_min = speed.x
	process.initial_velocity_max = speed.y
	process.gravity = gravity
	process.scale_min = size.x
	process.scale_max = size.y
	process.color_ramp = _fade()
	process.angle_min = -180.0
	process.angle_max = 180.0
	var node := GPUParticles3D.new()
	node.amount = amount
	node.lifetime = lifetime
	node.explosiveness = explosive
	node.fixed_fps = 30
	node.interpolate = true
	node.local_coords = false
	node.process_material = process
	node.draw_pass_1 = mesh
	node.visibility_aabb = AABB(Vector3(-25, -8, -25), Vector3(50, 20, 50))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

## dust, smoke, spray and nitro flames that ride along with a car
func attach(car, full: bool) -> void:
	var wet := _wet()
	var dust_color: Color = {"rain": Color(0.84, 0.87, 0.91, 0.22), "atlas": Color(0.92, 0.95, 1.0, 0.55), "coast": Color(0.87, 0.78, 0.6, 0.45), "neon": Color(0.6, 0.66, 0.8, 0.15), "desert": Color(0.82, 0.6, 0.37, 0.55)}[map_id]
	var rig := {"car": car, "full": full}
	var dust := _particles(48 if full else 16, 1.1, 0.0, _sprite(dust_color, false), Vector3(0, 0.55, 1), 24.0, Vector2(1.0, 3.5), Vector3(0, 0.25, 0), Vector2(0.8, 1.7))
	(dust.process_material as ParticleProcessMaterial).scale_curve = _grow(0.4, 2.4)
	(dust.process_material as ParticleProcessMaterial).emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	(dust.process_material as ParticleProcessMaterial).emission_box_extents = Vector3(0.95, 0.05, 0.2)
	dust.position = Vector3(0, -0.25, 2.0)
	dust.emitting = false
	if wet:  # a wall of spray thrown up by the tyres
		dust.amount = 90 if full else 30
		dust.lifetime = 1.0
		var mist: ParticleProcessMaterial = dust.process_material
		mist.direction = Vector3(0, 0.42, 1)
		mist.initial_velocity_min = 2.0
		mist.initial_velocity_max = 6.5
		mist.gravity = Vector3(0, -0.9, 0)
		mist.scale_curve = _grow(0.35, 3.0)
	car.add_child(dust)
	rig.dust = dust
	var smoke := _particles(40 if full else 12, 0.9, 0.0, _sprite(Color(0.85, 0.85, 0.88, 0.4), false), Vector3(0, 1, 0.6), 35.0, Vector2(0.5, 2.0), Vector3(0, 0.9, 0), Vector2(0.5, 1.1))
	(smoke.process_material as ParticleProcessMaterial).scale_curve = _grow(0.5, 2.8)
	(smoke.process_material as ParticleProcessMaterial).emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	(smoke.process_material as ParticleProcessMaterial).emission_box_extents = Vector3(0.9, 0.05, 0.15)
	smoke.position = Vector3(0, -0.3, 1.5)
	smoke.emitting = false
	car.add_child(smoke)
	rig.smoke = smoke
	var spray := _particles(90 if full else 30, 0.7, 0.0, _droplet_mesh(), Vector3(0, 0.75, 1), 42.0, Vector2(4.0, 9.0), Vector3(0, -13.0, 0), Vector2(0.5, 1.5))
	(spray.process_material as ParticleProcessMaterial).emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	(spray.process_material as ParticleProcessMaterial).emission_box_extents = Vector3(1.15, 0.05, 1.5)
	spray.position = Vector3(0, -0.3, 0.4)
	spray.emitting = false
	car.add_child(spray)
	rig.spray = spray
	if wet:  # at speed the rain spray is a fine drizzle, not clumps
		var drizzle := _sprite(Color(0.8, 0.86, 0.95, 0.34), false)
		drizzle.size = Vector2(0.09, 0.09)
		spray.draw_pass_1 = drizzle
	var flames: Array = []
	for x in [-0.4, 0.4]:
		var flame := _particles(26, 0.2, 0.0, _sprite(Color(0.35, 0.65, 1.0, 0.9), true), Vector3(0, 0, 1), 7.0, Vector2(7.0, 11.0), Vector3.ZERO, Vector2(0.25, 0.5))
		flame.position = Vector3(x, -0.12, 2.35)
		flame.local_coords = true
		flame.emitting = false
		car.add_child(flame)
		flames.append(flame)
	rig.flames = flames
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.35, 0.6, 1.0)
	glow.omni_range = 7.0
	glow.light_energy = 3.0
	glow.position = Vector3(0, 0.1, 2.9)
	glow.visible = false
	car.add_child(glow)
	rig.glow = glow
	_rigs.append(rig)

func _build_skids() -> void:
	# a tread pattern as a normal map, pressed into snow, sand and asphalt alike
	var size := 64
	var normal := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var mask := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in range(size):
		for x in range(size):
			var u := float(x) / size
			var edge := smoothstep(0.0, 0.18, u) * smoothstep(1.0, 0.82, u)
			var tread := sin((float(y) / size + absf(u - 0.5) * 0.6) * TAU * 4.0)
			var n := Vector3(0.0, tread * 0.7 * edge, 1.0).normalized()
			normal.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
			mask.set_pixel(x, y, Color(1, 1, 1, edge * (0.75 + 0.25 * signf(tread))))
	normal.generate_mipmaps()
	mask.generate_mipmaps()
	var material := StandardMaterial3D.new()
	var tint: Color = {"rain": Color(0.02, 0.02, 0.025, 0.45), "atlas": Color(0.3, 0.38, 0.52, 0.6), "coast": Color(0.07, 0.05, 0.04, 0.55), "neon": Color(0.01, 0.01, 0.01, 0.6), "desert": Color(0.16, 0.08, 0.04, 0.6)}[map_id]
	material.albedo_color = tint
	material.albedo_texture = ImageTexture.create_from_image(mask)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.normal_enabled = true
	material.normal_texture = ImageTexture.create_from_image(normal)
	material.roughness = 0.55
	material.render_priority = -1
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.34, 1.0)
	plane.material = material
	_skid = MultiMesh.new()
	_skid.transform_format = MultiMesh.TRANSFORM_3D
	_skid.mesh = plane
	_skid.instance_count = SKIDS
	_skid.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = _skid
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-1100, -60, -1100), Vector3(2200, 200, 2200))
	add_child(node)

func _skid_mark(from: Vector3, to: Vector3) -> void:
	var along := to - from
	var length := along.length()
	if length < 0.25 or length > 4.0:
		return
	var forward := along / length
	var right := forward.cross(Vector3.UP).normalized()
	var up := right.cross(forward)
	var basis_ := Basis(right, up, -forward * (length * 1.08))
	_skid.set_instance_transform(_skid_next, Transform3D(basis_, (from + to) * 0.5 + up * 0.02))
	_skid_next = (_skid_next + 1) % SKIDS
	_skid.visible_instance_count = mini(SKIDS, maxi(_skid.visible_instance_count + 1, _skid_next))

func _build_weather() -> void:
	if map_id == "coast":
		return
	var mesh: QuadMesh
	if map_id == "atlas":
		mesh = _sprite(Color(1, 1, 1, 0.85), false)
		mesh.size = Vector2(0.09, 0.09)
		_weather = _particles(500, 5.0, 0.0, mesh, Vector3(0.3, -1, 0), 14.0, Vector2(1.0, 2.6), Vector3(0, -0.4, 0), Vector2(0.6, 1.6))
		(_weather.process_material as ParticleProcessMaterial).turbulence_enabled = true
	elif _wet():
		var day := map_id == "rain"
		mesh = _sprite(Color(0.9, 0.93, 0.98, 0.58) if day else Color(0.65, 0.75, 1.0, 0.48), not day)
		mesh.size = Vector2(0.022, 1.15)
		var drop := mesh.material as StandardMaterial3D
		drop.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		drop.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_weather = _particles(1300, 0.9, 0.0, mesh, Vector3(0.08, -1, 0), 2.0, Vector2(17.0, 22.0), Vector3.ZERO, Vector2(0.6, 1.4))
		var rain: ParticleProcessMaterial = _weather.process_material
		rain.angle_min = 0.0
		rain.angle_max = 0.0
	else:
		mesh = _sprite(Color(1.0, 0.82, 0.55, 0.22), false)
		mesh.size = Vector2(0.12, 0.12)
		_weather = _particles(220, 4.0, 0.0, mesh, Vector3(1, 0.1, 0.2), 25.0, Vector2(1.0, 3.0), Vector3.ZERO, Vector2(0.5, 1.8))
	var process: ParticleProcessMaterial = _weather.process_material
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(26, 8, 26)
	_weather.layers = MIRROR_HIDDEN
	_weather.visibility_aabb = AABB(Vector3(-40, -25, -40), Vector3(80, 50, 80))
	_weather.preprocess = 3.0
	add_child(_weather)

func _wet() -> bool:
	return map_id == "neon" or map_id == "rain"

func _build_effekseer() -> void:
	effects_available = effekseer_allowed and ClassDB.class_exists("EffekseerEmitter3D")
	if not effects_available:
		return
	for key in EFFECTS:
		if not ResourceLoader.exists(EFFECTS[key]):
			continue
		var effect = load(EFFECTS[key])
		if effect == null:
			continue
		var emitter = ClassDB.instantiate("EffekseerEmitter3D")
		emitter.set("effect", effect)
		emitter.set("autoplay", false)
		emitter.set("autofree", false)
		add_child(emitter)
		_emitters[key] = emitter

## one-shot Effekseer effect at a world position
func play(key: String, at: Vector3, size := 1.0) -> void:
	if not _emitters.has(key):
		return
	var emitter: Node3D = _emitters[key]
	emitter.global_position = at
	emitter.scale = Vector3.ONE * size
	emitter.call("stop")
	emitter.call("play")

func splash(at: Vector3) -> void:
	var node := _splashes[_splash_next]
	_splash_next = (_splash_next + 1) % _splashes.size()
	node.global_position = at
	node.restart()
	node.emitting = true
	play("splash", at, 0.45)

func set_amount(value: float) -> void:
	if is_equal_approx(value, _ratio):
		return
	_ratio = value
	for rig in _rigs:
		for node in [rig.dust, rig.smoke, rig.spray]:
			node.amount_ratio = value
	if _weather:
		_weather.amount_ratio = value

func update(focus: Vector3, forward: Vector3) -> void:
	if _weather:
		# rain is made well ahead, so a fast car never drives out of it
		_weather.global_position = focus + forward * (24.0 if _wet() else 16.0) + Vector3(0, 6, 0)
	for rig in _rigs:
		var car = rig.car
		var near: bool = car.global_position.distance_squared_to(focus) < 80.0 * 80.0
		var grounded: bool = car.grounded >= 2 and near
		var water: bool = car.surface == "water"
		var loose: bool = car.surface == "off" or map_id == "desert" or map_id == "atlas" or _wet()
		rig.dust.emitting = grounded and not water and car.speed > 9.0 and (loose or car.drifting)
		rig.smoke.emitting = grounded and not water and (car.drifting or car.kick_time > 0.0 or (car.handbrake_input and car.speed > 8.0))
		rig.spray.emitting = grounded and ((water and car.speed > 4.0) or (_wet() and car.speed > 18.0))
		for flame in rig.flames:
			flame.emitting = car.nitro_active
		rig.glow.visible = car.nitro_active and rig.full
		var marking: bool = grounded and not water and (car.drifting or car.kick_time > 0.0 or (car.braking and car.speed > 15.0) or car.surface == "off" or (map_id == "atlas" and rig.full))
		for k in [2, 3]:
			var key: String = "last%d" % k
			var point: Vector3 = car.contact_points[k]
			if marking:
				if rig.has(key):
					if rig[key].distance_to(point) > 0.55:
						_skid_mark(rig[key], point)
						rig[key] = point
				else:
					rig[key] = point
			else:
				rig.erase(key)
