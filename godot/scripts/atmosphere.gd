extends Node3D
## Sky, sun, mist and grading. The race starts in daylight, passes through a
## sunset and ends in the dark; this node blends every value along the way.

const SkyShader := preload("res://shaders/sky.gdshader")

const LOOKS := {
	"rain": {"top": Color(0.5, 0.55, 0.62), "horizon": Color(0.72, 0.75, 0.78), "sun": Color(0.8, 0.85, 0.93), "fog": Color(0.66, 0.7, 0.74),
		"density": 0.0034, "height": 6.0, "height_density": 0.02, "cloud": 0.85, "sat": 0.96, "contrast": 1.1, "ground": Color(0.3, 0.32, 0.33), "azimuth": 0.9, "overcast": 0.96},
	"atlas": {"top": Color(0.14, 0.34, 0.74), "horizon": Color(0.68, 0.8, 0.93), "sun": Color(1.0, 0.95, 0.88), "fog": Color(0.66, 0.76, 0.9),
		"density": 0.0011, "height": 4.0, "height_density": 0.018, "cloud": 0.48, "sat": 1.05, "contrast": 1.08, "ground": Color(0.55, 0.58, 0.64), "azimuth": 0.7},
	"coast": {"top": Color(0.05, 0.36, 0.82), "horizon": Color(0.66, 0.87, 0.96), "sun": Color(1.0, 0.93, 0.8), "fog": Color(0.66, 0.83, 0.92),
		"density": 0.0008, "height": -4.0, "height_density": 0.03, "cloud": 0.4, "sat": 1.14, "contrast": 1.06, "ground": Color(0.3, 0.36, 0.36), "azimuth": 2.3},
	"neon": {"top": Color(0.05, 0.04, 0.2), "horizon": Color(0.45, 0.16, 0.42), "sun": Color(1.0, 0.55, 0.45), "fog": Color(0.2, 0.14, 0.3),
		"density": 0.0038, "height": 6.0, "height_density": 0.025, "night_fog": Color(0.085, 0.095, 0.16), "cloud": 0.52, "sat": 1.12, "contrast": 1.1, "ground": Color(0.06, 0.05, 0.08), "azimuth": 4.1},
	"desert": {"top": Color(0.2, 0.42, 0.74), "horizon": Color(0.95, 0.77, 0.56), "sun": Color(1.0, 0.86, 0.66), "fog": Color(0.9, 0.7, 0.5),
		"density": 0.001, "height": 0.0, "height_density": 0.012, "cloud": 0.24, "sat": 1.08, "contrast": 1.1, "ground": Color(0.5, 0.34, 0.2), "azimuth": 5.4},
}

var look: Dictionary
var env: Environment
var mirror_env: Environment
var sun: DirectionalLight3D
var sky_material: ShaderMaterial
var night := 0.0
var _applied := -1.0
var _drift := 0.0
var _timer := 0.0

## Some GPUs (Apple A12 and older, and virtual Macs) cannot write textures
## atomically. Godot's volumetric fog still tries on Metal and then draws the
## whole world black (godotengine/godot#126694), so they keep the plain mist.
static func volumetric_fog_supported() -> bool:
	var device := RenderingServer.get_rendering_device()
	if device == null:
		return false
	return device.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_R32_UINT,
		RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_ATOMIC_BIT)

func build(map_id: String) -> void:
	look = LOOKS[map_id]
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 0.012
	noise.fractal_octaves = 5
	var img := noise.get_seamless_image(512, 512)
	img.generate_mipmaps()
	sky_material = ShaderMaterial.new()
	sky_material.shader = SkyShader
	sky_material.set_shader_parameter("noise_tex", ImageTexture.create_from_image(img))
	sky_material.set_shader_parameter("top_day", look.top)
	sky_material.set_shader_parameter("horizon_day", look.horizon)
	sky_material.set_shader_parameter("cloudiness", look.cloud)
	sky_material.set_shader_parameter("ground", look.ground)
	sky_material.set_shader_parameter("overcast", look.get("overcast", 0.0))
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_agx_contrast = 1.35
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.4
	env.ssao_power = 1.6
	env.ssao_light_affect = 0.15
	env.ssao_ao_channel_affect = 0.3
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_density = look.density
	env.fog_height = look.height
	env.fog_height_density = look.height_density
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.12
	env.fog_sun_scatter = 0.25
	env.volumetric_fog_enabled = volumetric_fog_supported()
	env.volumetric_fog_length = 130.0
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_sky_affect = 0.15
	env.volumetric_fog_ambient_inject = 0.35
	env.adjustment_enabled = true
	env.adjustment_saturation = look.sat
	env.adjustment_contrast = look.contrast
	# wet maps mirror the road with a real second camera (water.gd), which
	# looks far better than screen space reflections and replaces them
	env.ssr_enabled = false
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	mirror_env = Environment.new()
	mirror_env.background_mode = Environment.BG_SKY
	mirror_env.sky = sky
	mirror_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	mirror_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	mirror_env.fog_enabled = true
	mirror_env.fog_density = look.density
	mirror_env.fog_height = look.height
	mirror_env.fog_height_density = look.height_density
	mirror_env.fog_sky_affect = 0.12

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 120.0
	sun.directional_shadow_split_1 = 0.22
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.8
	sun.light_angular_distance = 0.6
	sun.shadow_blur = 1.4
	add_child(sun)
	set_night(0.0, true)

## night 0 = day, 0.55 = sunset, 1 = night
func set_night(value: float, force := false) -> void:
	night = clampf(value, 0.0, 1.0)
	if not force and absf(night - _applied) < 0.015:
		return
	_applied = night
	var dusk := smoothstep(0.0, 0.55, night)
	var dark := smoothstep(0.5, 1.0, night)
	var elevation := lerpf(lerpf(0.62, 0.09, dusk), 0.7, dark)
	var azimuth: float = float(look.azimuth) + dusk * 0.5 - dark * 1.3
	var toward := Vector3(cos(azimuth) * cos(elevation), sin(elevation), sin(azimuth) * cos(elevation))
	sun.look_at_from_position(toward * 100.0, Vector3.ZERO, Vector3.UP)
	# under a rain cloud there is no orange sunset and hardly any direct sun
	var overcast: float = look.get("overcast", 0.0)
	var warm := dusk * (1.0 - overcast)
	var day_color: Color = look.sun
	sun.light_color = day_color.lerp(Color(1.0, 0.5, 0.22), warm).lerp(Color(0.5, 0.64, 1.0), dark)
	sun.light_energy = lerpf(lerpf(1.75, 1.15, dusk), 0.55, dark) * lerpf(1.0, 0.4, overcast)
	sun.light_volumetric_fog_energy = lerpf(1.2, 2.4, dusk)
	sky_material.set_shader_parameter("night", night)
	# a night sky gives almost no light of its own: lift the shadows with
	# moonlight blue so the road and the cars can still be read
	env.ambient_light_color = Color(0.2, 0.27, 0.45)
	env.ambient_light_sky_contribution = lerpf(1.0, 0.25, dark)
	env.ambient_light_energy = lerpf(1.0, 0.9, dark)
	env.tonemap_exposure = lerpf(lerpf(1.0, 1.05, dusk), 1.3, dark)
	var fog: Color = look.fog
	fog = fog.lerp(Color(0.82, 0.45, 0.3), warm * 0.7).lerp(look.get("night_fog", Color(0.025, 0.04, 0.085)), dark)
	env.fog_light_color = fog
	env.fog_light_energy = lerpf(1.0, 0.8, dark)
	mirror_env.fog_light_color = fog
	mirror_env.fog_light_energy = env.fog_light_energy
	mirror_env.ambient_light_energy = lerpf(1.0, 0.7, dark)
	env.volumetric_fog_density = lerpf(0.0025, 0.009, maxf(dusk, dark))
	env.volumetric_fog_albedo = fog.lerp(Color.WHITE, 0.5)

func tick(delta: float) -> void:
	# clouds creep; updating the sky a few times a second keeps reflections cheap
	_timer -= delta
	if _timer <= 0.0:
		_timer = 1.5
		_drift += 0.0022
		sky_material.set_shader_parameter("drift", _drift)
