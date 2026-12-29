extends Node
class_name RacingWeatherSystem

signal weather_changed(state: String, wetness: float)

enum WeatherState { CLEAR, CLOUDY, RAIN, HEAVY_RAIN }

var state: WeatherState = WeatherState.CLEAR
var wetness := 0.0
var rain_intensity := 0.0
var wind_direction := Vector3(1.0, 0.0, 0.0)
var wind_speed := 2.0
var air_temperature_c := 22.0
var elapsed := 0.0
var weather_seed := 1

func configure(seed_value: int, initial_state: WeatherState = WeatherState.CLEAR) -> void:
	weather_seed = seed_value
	state = initial_state
	match state:
		WeatherState.RAIN:
			rain_intensity = 0.48
		WeatherState.HEAVY_RAIN:
			rain_intensity = 0.88
		_:
			rain_intensity = 0.0
	wetness = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = weather_seed
	wind_direction = Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)).normalized()
	wind_speed = rng.randf_range(1.0, 8.0)

func set_state(next_state: WeatherState) -> void:
	if state == next_state:
		return
	state = next_state
	match state:
		WeatherState.CLEAR:
			rain_intensity = 0.0
		WeatherState.CLOUDY:
			rain_intensity = 0.0
		WeatherState.RAIN:
			rain_intensity = 0.48
		WeatherState.HEAVY_RAIN:
			rain_intensity = 0.88
	weather_changed.emit(state, wetness)

func _physics_process(delta: float) -> void:
	elapsed += delta
	if rain_intensity > 0.0:
		wetness = move_toward(wetness, 1.0, delta * rain_intensity * 0.022)
	else:
		var drying_rate := 0.0025 + maxf(air_temperature_c, 0.0) * 0.00022 + wind_speed * 0.00045
		wetness = move_toward(wetness, 0.0, delta * drying_rate)
