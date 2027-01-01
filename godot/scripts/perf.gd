extends Node
## Frame-time governor. Every effect has a GPU budget in milliseconds. Quality
## only changes when a frame is late, and only for whatever is the bottleneck:
## an effect over its budget, then render resolution (GPU bound), or draw
## distance and particle counts (CPU bound). It is restored when there is room.

const Atmosphere := preload("res://scripts/atmosphere.gd")
const RESOLUTION := [1.0, 0.85, 0.75, 0.67, 0.59]
const BUDGET := {"reflection": 2.2, "volumetric": 1.8, "ssao": 1.4, "shadows": 3.0, "motion_blur": 0.9}
## relative cost of each level of an effect
const WEIGHT := [1.0, 0.55, 0.0]
const PRESETS := [
	{"resolution": 0, "reflection": 0, "volumetric": 0, "ssao": 0, "shadows": 0, "motion_blur": 0, "distance": 0, "particles": 0},
	{"resolution": 2, "reflection": 1, "volumetric": 1, "ssao": 1, "shadows": 1, "motion_blur": 1, "distance": 0, "particles": 1},
	{"resolution": 3, "reflection": 2, "volumetric": 2, "ssao": 1, "shadows": 2, "motion_blur": 2, "distance": 1, "particles": 2},
]

var enabled := true
var disabled := PackedStringArray()   # test-only: effects switched off by name
var target_fps := 60
var preset := 0
var blur_allowed := true
var levels := {}
var cost := {"reflection": 1.8, "volumetric": 1.6, "ssao": 1.3, "shadows": 2.6, "motion_blur": 0.7}
var frame_ms := 16.6
var gpu_ms := 0.0
var cpu_ms := 0.0
var bottleneck := "-"
var upscaler := "-"
var world
var blur

var _history: Array[String] = []
var _timer := 0.0
var _cooldown := 2.0
var _steady := 0.0
var _retry_after := 0.0
var _probe := {}
var _frames := 0
var _frame_sum := 0.0

func _ready() -> void:
	levels = PRESETS[0].duplicate()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)

func attach(world_ref, blur_effect) -> void:
	world = world_ref
	blur = blur_effect
	if world and world.water:
		RenderingServer.viewport_set_measure_render_time(world.water.viewport.get_viewport_rid(), true)
	apply_all()
	_cooldown = 3.0

func set_preset(index: int, fps: int) -> void:
	preset = clampi(index, 0, PRESETS.size() - 1)
	target_fps = fps
	Engine.max_fps = fps
	levels = PRESETS[preset].duplicate()
	# nothing to save on an effect this GPU cannot draw
	if not Atmosphere.volumetric_fog_supported():
		levels.volumetric = 2
	_history.clear()
	apply_all()

func apply_all() -> void:
	for key in levels:
		_apply(key)

func _apply(key: String) -> void:
	var i: int = levels[key]
	var viewport := get_viewport()
	match key:
		"resolution":
			var scale_value: float = RESOLUTION[i]
			var device := RenderingServer.get_rendering_device()
			viewport.scaling_3d_scale = scale_value
			viewport.use_taa = false
			if device == null:
				viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				upscaler = "bilinear"
			elif disabled.has("upscale"):
				viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				upscaler = "bilinear"
			elif device.has_feature(RenderingDevice.SUPPORTS_METALFX_TEMPORAL):
				viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
				upscaler = "MetalFX"
			else:
				viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
				upscaler = "FSR2"
		"particles":
			if world and world.vfx:
				world.vfx.set_amount([1.0, 0.65, 0.4][i])
		"distance":
			if world and world.scenery:
				world.scenery.set_draw_scale([1.0, 0.8, 0.62][i])
			viewport.mesh_lod_threshold = [1.5, 2.6, 4.0][i]
		"reflection":
			if world and world.water:
				# a wet road keeps its mirror at the lowest level, just smaller
				# and seeing less far
				var wet: bool = world.water.road_material != null
				world.water.reflections = (i < 2 or wet) and not disabled.has("mirror")
				world.water.scale_factor = [0.34, 0.24, 0.16 if wet else 0.2][i]
				world.water.reach = [600.0, 420.0, 220.0][i]
		"volumetric":
			if world and world.atmosphere:
				world.atmosphere.env.volumetric_fog_enabled = i < 2 and not disabled.has("volumetric") \
					and Atmosphere.volumetric_fog_supported()
			RenderingServer.environment_set_volumetric_fog_volume_size([64, 48, 32][i], [48, 40, 32][i])
		"ssao":
			if world and world.atmosphere:
				world.atmosphere.env.ssao_enabled = i < 2 and not disabled.has("ssao")
			RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM if i == 0 else RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 1, 50.0, 300.0)
		"shadows":
			RenderingServer.directional_shadow_atlas_set_size([2048, 1536, 1024][i], true)
			if world and world.atmosphere:
				world.atmosphere.sun.directional_shadow_max_distance = [120.0, 90.0, 60.0][i]
				world.atmosphere.sun.light_angular_distance = 0.6 if i == 0 else 0.0
		"motion_blur":
			if blur:
				blur.samples = [8, 5, 0][i] if blur_allowed else 0

func _measure() -> void:
	var rid := get_viewport().get_viewport_rid()
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
	cpu += (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0 * 0.5
	if world and world.water and world.water.active:
		var mirror: RID = world.water.viewport.get_viewport_rid()
		var mirror_gpu := RenderingServer.viewport_get_measured_render_time_gpu(mirror)
		gpu += mirror_gpu
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(mirror)
		# the mirror pass is measured directly, so this cost is exact
		if mirror_gpu > 0.0:
			cost.reflection = lerpf(cost.reflection, mirror_gpu / maxf(WEIGHT[levels.reflection], 0.3), 0.1)
	if blur and blur.gpu_ms > 0.0 and levels.motion_blur < 2:
		cost.motion_blur = lerpf(cost.motion_blur, blur.gpu_ms / maxf(WEIGHT[levels.motion_blur], 0.3), 0.1)
	gpu_ms = lerpf(gpu_ms, gpu, 0.2)
	cpu_ms = lerpf(cpu_ms, cpu, 0.2)

func _process(delta: float) -> void:
	_frames += 1
	_frame_sum += delta
	_timer += delta
	_measure()
	if _timer < 0.75:
		return
	_timer = 0.0
	frame_ms = _frame_sum / maxi(_frames, 1) * 1000.0
	_frames = 0
	_frame_sum = 0.0
	_cooldown -= 0.75
	_retry_after -= 0.75
	if not enabled or world == null or _cooldown > 0.0:
		return
	_learn()
	decide()

## after a change, compare the GPU time with before to learn what the effect costs
func _learn() -> void:
	if _probe.is_empty() or gpu_ms <= 0.0:
		_probe = {}
		return
	var key: String = _probe.key
	var weight_change: float = WEIGHT[_probe.from] - WEIGHT[_probe.to]
	var saved: float = _probe.gpu - gpu_ms
	if absf(weight_change) > 0.1 and saved / weight_change > 0.05:
		cost[key] = lerpf(cost[key], clampf(saved / weight_change, 0.05, 8.0), 0.4)
	_probe = {}

func current_cost(key: String) -> float:
	return cost[key] * WEIGHT[levels[key]]

func _max_level(key: String) -> int:
	if key == "resolution":
		return RESOLUTION.size() - 1
	return 2

func _change(key: String, step: int) -> void:
	var from: int = levels[key]
	var to := clampi(from + step, 0, _max_level(key))
	if to == from:
		return
	levels[key] = to
	if BUDGET.has(key):
		_probe = {"key": key, "from": from, "to": to, "gpu": gpu_ms}
	_apply(key)
	_cooldown = 1.5

func decide() -> void:
	var target := 1000.0 / target_fps
	if frame_ms > target * 1.12:
		_steady = 0.0
		# without GPU timers, a light CPU load means the GPU is the limit
		var gpu_bound := gpu_ms > cpu_ms and gpu_ms > target * 0.75 if gpu_ms > 0.05 else cpu_ms < target * 0.75
		bottleneck = "GPU" if gpu_bound else "CPU"
		var key := _pick_gpu() if gpu_bound else _pick_cpu()
		if key != "":
			_change(key, 1)
			_history.append(key)
			_retry_after = 8.0
		return
	bottleneck = "-"
	if frame_ms < target * 1.04:
		_steady += 0.75
	var headroom := gpu_ms > 0.05 and gpu_ms < target * 0.62
	if _retry_after <= 0.0 and not _history.is_empty() and (headroom and _steady > 2.0 or _steady > 9.0):
		_change(_history.pop_back(), -1)
		_steady = 0.0

## the effect furthest over its budget, else resolution, else the dearest effect
func _pick_gpu() -> String:
	var worst := ""
	var excess := 0.0
	for key in BUDGET:
		var over: float = current_cost(key) - BUDGET[key]
		if over > excess and levels[key] < 2:
			excess = over
			worst = key
	if worst != "":
		return worst
	if levels.resolution < RESOLUTION.size() - 1:
		return "resolution"
	var dearest := ""
	var most := 0.0
	for key in BUDGET:
		if levels[key] < 2 and current_cost(key) > most:
			most = current_cost(key)
			dearest = key
	return dearest

func _pick_cpu() -> String:
	for key in ["distance", "particles", "reflection"]:
		if levels[key] < 2:
			return key
	return ""

func report() -> String:
	return "%d FPS  GPU %.1f  CPU %.1f  %s  دقة %d%%  %s" % [Engine.get_frames_per_second(), gpu_ms, cpu_ms, upscaler, int(RESOLUTION[levels.resolution] * 100), bottleneck]
