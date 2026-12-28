extends CanvasLayer

var speed_label: Label
var state_label: Label
var progress_label: Label
var buttons: Array[Button] = []

func _ready() -> void:
	layer = 20
	_build_ui()

func _build_ui() -> void:
	var root := Control.new()
	root.name = "Racing_HUD"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(root)
	speed_label = _label(root, "000", Vector2(0.5, 0.0), Vector2(0.5, 0.0), Vector2(-95, 16), Vector2(190, 72), 48, Color(1.0, 0.91, 0.72))
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	progress_label = _label(root, "LAP 01  ·  00:00", Vector2(0.5, 0.0), Vector2(0.5, 0.0), Vector2(-120, 88), Vector2(240, 28), 17, Color(0.86, 0.91, 0.97))
	progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	state_label = _label(root, "DAY RACE", Vector2(1.0, 0.0), Vector2(1.0, 0.0), Vector2(-190, 18), Vector2(170, 32), 15, Color(0.72, 0.87, 0.98))
	state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_add_hold_button(root, "◀", "steer_left", Vector2(28, -116), Vector2(104, 84), false)
	_add_hold_button(root, "▶", "steer_right", Vector2(144, -116), Vector2(104, 84), false)
	_add_hold_button(root, "BRAKE", "brake", Vector2(-270, -116), Vector2(112, 80), true)
	_add_hold_button(root, "THROTTLE", "accelerate", Vector2(-142, -116), Vector2(124, 98), true)
	_add_hold_button(root, "BOOST", "nitro", Vector2(-270, -222), Vector2(112, 70), true, Color(0.91, 0.40, 0.12))
	_add_hold_button(root, "CLUTCH", "clutch", Vector2(-142, -222), Vector2(124, 66), true, Color(0.29, 0.37, 0.46))
	_add_hold_button(root, "HANDBRAKE", "handbrake", Vector2(28, -220), Vector2(120, 60), false, Color(0.45, 0.25, 0.17))
	var camera_button := Button.new()
	camera_button.text = "CAM"
	camera_button.position = Vector2(-90, 20)
	camera_button.size = Vector2(68, 42)
	camera_button.anchor_left = 1.0
	camera_button.anchor_right = 1.0
	camera_button.add_theme_font_size_override("font_size", 15)
	camera_button.button_down.connect(func(): Input.action_press("camera_toggle"))
	camera_button.button_up.connect(func(): Input.action_release("camera_toggle"))
	root.add_child(camera_button)
	buttons.append(camera_button)

func _label(parent: Control, text_value: String, anchor_a: Vector2, anchor_b: Vector2, offset: Vector2, size: Vector2, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.anchor_left = anchor_a.x
	label.anchor_top = anchor_a.y
	label.anchor_right = anchor_b.x
	label.anchor_bottom = anchor_b.y
	label.offset_left = offset.x
	label.offset_top = offset.y
	label.offset_right = offset.x + size.x
	label.offset_bottom = offset.y + size.y
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(label)
	return label

func _add_hold_button(parent: Control, caption: String, action: String, pos: Vector2, button_size: Vector2, from_right: bool, tint: Color = Color(0.12, 0.18, 0.25)) -> void:
	var button := Button.new()
	button.text = caption
	button.size = button_size
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", Color(0.94, 0.96, 1.0))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(tint.r, tint.g, tint.b, 0.78)
	style.corner_radius_top_left = 18
	style.corner_radius_top_right = 18
	style.corner_radius_bottom_left = 18
	style.corner_radius_bottom_right = 18
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.85, 0.91, 1.0, 0.35)
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_stylebox_override("pressed", style)
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	if from_right:
		button.anchor_left = 1.0
		button.anchor_right = 1.0
	else:
		button.anchor_left = 0.0
		button.anchor_right = 0.0
	button.position = pos
	button.button_down.connect(func(): Input.action_press(action))
	button.button_up.connect(func(): Input.action_release(action))
	parent.add_child(button)
	buttons.append(button)

func update_race(speed_kmh: float, drifting: bool, progress: float, _track_length: float, night: bool, cockpit: bool) -> void:
	if speed_label != null:
		speed_label.text = "%03d" % int(speed_kmh)
	if progress_label != null:
		progress_label.text = "TRACK  %02d%%" % int(progress * 100.0)
	if state_label != null:
		var tags: Array[String] = []
		tags.append("NIGHT" if night else "DAY")
		if drifting:
			tags.append("DRIFT")
		if cockpit:
			tags.append("COCKPIT")
		state_label.text = "  ·  ".join(tags)
