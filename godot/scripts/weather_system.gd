extends Node
class_name RacingWeatherSystem

signal weather_changed(state: String, wetness: float)

enum WeatherState { CLEAR, CLOUDY, RAIN, HEAVY_RAIN }

const WEATHER_SEQUENCE := [
	WeatherState.CLEAR,
	WeatherState.CLOUDY,
	WeatherState.RAIN,
	WeatherState.HEAVY_RAIN,
	WeatherState.RAIN,
	WeatherState.CLOUDY
]

var state: WeatherState = WeatherState.CLEAR
var wetness := 0.0
var rain_intensity := 0.0
var cloudiness := 0.08
var wind_direction := Vector3(1.0, 0.0, 0.0)
var wind_speed := 2.0
var air_temperature_c := 22.0
var elapsed := 0.0
var state_elapsed := 0.0
var state_duration := 170.0
var sequence_index := 0
var weather_seed := 1
var follow_target: Node3D
var rain_particles: GPUParticles3D

func _ready() -> void:
	_build_rain_particles()

func configure(seed_value: int, initial_state: WeatherState = WeatherState.CLEAR) -> void:
	weather_seed = seed_value
	sequence_index = int(abs(seed_value)) % WEATHER_SEQUENCE.size()
	state_elapsed = 0.0
	state = initial_state
	match state:
		WeatherState.CLOUDY:
			rain_intensity = 0.0
			cloudiness = 0.72
		WeatherState.RAIN:
			rain_intensity = 0.48
			cloudiness = 0.88
		WeatherState.HEAVY_RAIN:
			rain_intensity = 0.88
			cloudiness = 1.0
		_:
			rain_intensity = 0.0
			cloudiness = 0.08
	wetness = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = weather_seed
	wind_direction = Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)).normalized()
	wind_speed = rng.randf_range(1.0, 8.0)
	_update_rain_emitter()

func bind_follow_target(target: Node3D) -> void:
	follow_target = target

func set_state(next_state: WeatherState) -> void:
	if state == next_state:
		return
	state = next_state
	state_elapsed = 0.0
	match state:
		WeatherState.CLEAR:
			rain_intensity = 0.0
			cloudiness = 0.08
		WeatherState.CLOUDY:
			rain_intensity = 0.0
			cloudiness = 0.72
		WeatherState.RAIN:
			rain_intensity = 0.48
			cloudiness = 0.88
		WeatherState.HEAVY_RAIN:
			rain_intensity = 0.88
			cloudiness = 1.0
	_update_rain_emitter()
	weather_changed.emit(_state_name(), wetness)

func advance_weather() -> void:
	sequence_index = (sequence_index + 1) % WEATHER_SEQUENCE.size()
	set_state(WEATHER_SEQUENCE[sequence_index])

func get_wind_velocity() -> Vector3:
	return wind_direction * wind_speed

func _physics_process(delta: float) -> void:
	elapsed += delta
	state_elapsed += delta
	if state_elapsed >= state_duration:
		advance_weather()

	if rain_intensity > 0.0:
		wetness = move_toward(wetness, 1.0, delta * rain_intensity * 0.022)
	else:
		var drying_rate := 0.0025 + maxf(air_temperature_c, 0.0) * 0.00022 + wind_speed * 0.00045
		wetness = move_toward(wetness, 0.0, delta * drying_rate)

	if follow_target != null and is_instance_valid(follow_target) and rain_particles != null:
		rain_particles.global_position = follow_target.global_position + Vector3(0.0, 13.0, 0.0)
	if rain_particles != null and rain_particles.process_material is ParticleProcessMaterial:
		var process := rain_particles.process_material as ParticleProcessMaterial
		var direction := (wind_direction * 0.12 + Vector3(0.0, -1.0, 0.0)).normalized()
		process.direction = direction
		process.initial_velocity_min = 17.0 + wind_speed * 0.35
		process.initial_velocity_max = 24.0 + wind_speed * 0.7
		_update_rain_emitter()

func _build_rain_particles() -> void:
	rain_particles = GPUParticles3D.new()
	rain_particles.name = "Weather_Rain_Particles"
	rain_particles.amount = 360
	rain_particles.lifetime = 0.85
	rain_particles.preprocess = 0.9
	rain_particles.emitting = false
	rain_particles.local_coords = false
	rain_particles.visibility_aabb = AABB(Vector3(-28, -22, -28), Vector3(56, 42, 56))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(22.0, 9.0, 22.0)
	process.direction = Vector3(0.0, -1.0, 0.0)
	process.spread = 3.0
	process.initial_velocity_min = 18.0
	process.initial_velocity_max = 26.0
	process.gravity = Vector3.ZERO
	process.scale_min = 0.72
	process.scale_max = 1.28
	process.color = Color(0.68, 0.82, 0.96, 0.58)
	rain_particles.process_material = process
	var streak := QuadMesh.new()
	streak.size = Vector2(0.018, 0.62)
	var streak_material := StandardMaterial3D.new()
	streak_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak_material.albedo_color = Color(0.62, 0.78, 0.93, 0.58)
	streak.material = streak_material
	rain_particles.draw_pass_1 = streak
	rain_particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	add_child(rain_particles)

func _update_rain_emitter() -> void:
	if rain_particles == null:
		return
	rain_particles.emitting = rain_intensity > 0.01
	rain_particles.amount_ratio = clampf(rain_intensity, 0.0, 1.0)
	rain_particles.speed_scale = 0.85 + rain_intensity * 0.35

func _state_name() -> String:
	match state:
		WeatherState.CLOUDY:
			return "CLOUDY"
		WeatherState.RAIN:
			return "RAIN"
		WeatherState.HEAVY_RAIN:
			return "HEAVY_RAIN"
		_:
			return "CLEAR"
