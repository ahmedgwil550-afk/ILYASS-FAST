extends CompositorEffect
## Per-pixel motion blur in a compute pass. Its own GPU time is measured with
## timestamps so it can be held to a budget.

var strength := 0.0
var samples := 8
var gpu_ms := 0.0

var _rd: RenderingDevice
var _shader := RID()
var _pipeline := RID()
var _sampler := RID()
var _temp := RID()
var _temp_size := Vector2i.ZERO
var _previous_view := Transform3D.IDENTITY
var _previous_projection := Projection.IDENTITY

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	needs_motion_vectors = true
	_rd = RenderingServer.get_rendering_device()
	if _rd:
		RenderingServer.call_on_render_thread(_setup)

func _setup() -> void:
	var file := load("res://shaders/motion_blur.glsl") as RDShaderFile
	if file == null:
		return
	var spirv := file.get_spirv()
	_shader = _rd.shader_create_from_spirv(spirv)
	if not _shader.is_valid():
		return
	_pipeline = _rd.compute_pipeline_create(_shader)
	var state := RDSamplerState.new()
	state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	state.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	state.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	_sampler = _rd.sampler_create(state)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		if _shader.is_valid():
			_rd.free_rid(_shader)
		if _sampler.is_valid():
			_rd.free_rid(_sampler)
		if _temp.is_valid():
			_rd.free_rid(_temp)

func _uniform(binding: int, type: int, ids: Array) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type
	u.binding = binding
	for id in ids:
		u.add_id(id)
	return u

func _read_timing() -> void:
	var begin := 0
	var end := 0
	for i in range(_rd.get_captured_timestamps_count()):
		var label := _rd.get_captured_timestamp_name(i)
		if label == "mb_begin":
			begin = _rd.get_captured_timestamp_gpu_time(i)
		elif label == "mb_end":
			end = _rd.get_captured_timestamp_gpu_time(i)
	if end > begin:
		gpu_ms = lerpf(gpu_ms, (end - begin) / 1000000.0, 0.1)

func _render_callback(_type: int, render_data: RenderData) -> void:
	if _rd == null or not _pipeline.is_valid():
		return
	var buffers := render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene := render_data.get_render_scene_data()
	if buffers == null or scene == null:
		return
	var size := buffers.get_internal_size()
	if size.x < 8 or size.y < 8:
		return
	var view := scene.get_cam_transform()
	var projection := scene.get_cam_projection()
	var reproject := _previous_projection * Projection(_previous_view.affine_inverse() * view) * projection.inverse()
	_previous_view = view
	_previous_projection = projection
	_read_timing()
	if strength <= 0.01 or samples < 2:
		return
	if size != _temp_size:
		if _temp.is_valid():
			_rd.free_rid(_temp)
		var format := RDTextureFormat.new()
		format.width = size.x
		format.height = size.y
		format.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
		format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		_temp = _rd.texture_create(format, RDTextureView.new())
		_temp_size = size
	var color := buffers.get_color_layer(0, false)
	var depth := buffers.get_depth_layer(0, false)
	var velocity := buffers.get_velocity_layer(0, false)
	if not color.is_valid() or not depth.is_valid() or not velocity.is_valid():
		return
	var push := PackedFloat32Array()
	for c in range(4):
		var column: Vector4 = reproject[c]
		push.append_array([column.x, column.y, column.z, column.w])
	push.append_array([size.x, size.y, strength, float(samples), 0.0, 0.0, 0.0, 0.0])
	_rd.capture_timestamp("mb_begin")
	_dispatch(_temp, color, depth, velocity, push, size)
	push[20] = 1.0
	_dispatch(color, _temp, depth, velocity, push, size)
	_rd.capture_timestamp("mb_end")

func _dispatch(target: RID, source: RID, depth: RID, velocity: RID, push: PackedFloat32Array, size: Vector2i) -> void:
	var uniforms := [
		_uniform(0, RenderingDevice.UNIFORM_TYPE_IMAGE, [target]),
		_uniform(1, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, [_sampler, source]),
		_uniform(2, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, [_sampler, depth]),
		_uniform(3, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, [_sampler, velocity]),
	]
	var set_rid := UniformSetCacheRD.get_cache(_shader, 0, uniforms)
	var bytes := push.to_byte_array()
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, set_rid, 0)
	_rd.compute_list_set_push_constant(list, bytes, bytes.size())
	_rd.compute_list_dispatch(list, (size.x + 7) / 8, (size.y + 7) / 8, 1)
	_rd.compute_list_end()
