extends CanvasLayer

signal return_to_menu_requested
signal camera_toggle_requested
signal pause_requested
signal gear_up_requested
signal gear_down_requested

var speed_label: Label
var info_label: Label
var status_label: Label
var progress_bar: ProgressBar
var finish_panel: PanelContainer
var steer_active := false
var steering_center := 0.0

class BottleIcon:
	extends Control
	func _draw() -> void:
		var white := Color(0.94, 0.98, 1.0, 0.96)
		draw_rect(Rect2(Vector2(27, 8), Vector2(18, 7)), white)
		draw_rect(Rect2(Vector2(29, 14), Vector2(14, 8)), white)
		draw_rect(Rect2(Vector2(23, 21), Vector2(26, 43)), white)
		draw_rect(Rect2(Vector2(25, 25), Vector2(22, 35)), white)
		draw_circle(Vector2(36, 64), 13, white)

func _ready() -> void:
	layer = 20
	_build_ui()

func _exit_tree() -> void:
	_release_all_inputs()

func _build_ui() -> void:
	var root := Control.new()
	root.name = "Race_HUD"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(root)

	speed_label = _make_label(root, "000", Vector2(0.5, 0.0), Vector2(0.5, 0.0), Vector2(-95, 8), Vector2(190, 58), 42, Color(1.0, 0.94, 0.80))
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_label = _make_label(root, "GEAR 1  ·  RPM 1200", Vector2(0.5, 0.0), Vector2(0.5, 0.0), Vector2(-145, 62), Vector2(290, 24), 14, Color(0.83, 0.91, 1.0))
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label = _make_label(root, "DAY  ·  LAP 1/2  ·  00:00", Vector2(1.0, 0.0), Vector2(1.0, 0.0), Vector2(-270, 10), Vector2(250, 28), 13, Color(0.74, 0.88, 1.0))
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	progress_bar = ProgressBar.new()
	progress_bar.anchor_left = 0.5
	progress_bar.anchor_right = 0.5
	progress_bar.offset_left = -115
	progress_bar.offset_right = 115
	progress_bar.offset_top = 92
	progress_bar.offset_bottom = 100
	progress_bar.show_percentage = false
	root.add_child(progress_bar)

	# Compact translucent steering wheel.
	var wheel := PanelContainer.new()
	wheel.name = "Virtual_Steering_Wheel"
	wheel.anchor_left = 0.0
	wheel.anchor_top = 1.0
	wheel.anchor_bottom = 1.0
	wheel.offset_left = 18
	wheel.offset_top = -138
	wheel.offset_right = 138
	wheel.offset_bottom = -18
	var wheel_style := StyleBoxFlat.new()
	wheel_style.bg_color = Color(0.035, 0.055, 0.075, 0.28)
	wheel_style.border_color = Color(0.82, 0.9, 1.0, 0.5)
	wheel_style.set_border_width_all(2)
	wheel_style.set_corner_radius_all(60)
	wheel.add_theme_stylebox_override("panel", wheel_style)
	var wheel_label := Label.new()
	wheel_label.text = "◉"
	wheel_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wheel_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wheel_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wheel_label.add_theme_font_size_override("font_size", 36)
	wheel_label.add_theme_color_override("font_color", Color(0.94, 0.97, 1.0, 0.82))
	wheel.add_child(wheel_label)
	wheel.gui_input.connect(_on_wheel_input)
	root.add_child(wheel)

	# Nitro: circular glass-like button with a white bottle silhouette.
	var nitro := Button.new()
	nitro.name = "NITRO"
	nitro.anchor_left = 0.0
	nitro.anchor_top = 1.0
	nitro.anchor_bottom = 1.0
	nitro.offset_left = 150
	nitro.offset_top = -94
	nitro.offset_right = 208
	nitro.offset_bottom = -36
	nitro.text = ""
	var nitro_style := StyleBoxFlat.new()
	nitro_style.bg_color = Color(0.08, 0.16, 0.23, 0.34)
	nitro_style.border_color = Color(0.88, 0.96, 1.0, 0.68)
	nitro_style.set_border_width_all(2)
	nitro_style.set_corner_radius_all(36)
	nitro.add_theme_stylebox_override("normal", nitro_style)
	var nitro_pressed := nitro_style.duplicate() as StyleBoxFlat
	nitro_pressed.bg_color = Color(0.18, 0.42, 0.62, 0.55)
	nitro.add_theme_stylebox_override("pressed", nitro_pressed)
	var bottle := BottleIcon.new()
	bottle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bottle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nitro.add_child(bottle)
	nitro.button_down.connect(func(): Input.action_press("nitro"))
	nitro.button_up.connect(func(): Input.action_release("nitro"))
	root.add_child(nitro)

	# Small translucent pedals and clutch, grouped at the right edge.
	_add_hold_button(root, "BRAKE", "brake", Vector2(-144, -88), Vector2(54, 72), Color(0.75, 0.28, 0.24))
	_add_hold_button(root, "GAS", "accelerate", Vector2(-76, -104), Vector2(58, 88), Color(0.22, 0.72, 0.42))
	_add_hold_button(root, "CLUTCH", "clutch", Vector2(-212, -58), Vector2(54, 44), Color(0.42, 0.58, 0.78))
	_add_hold_button(root, "HANDBRAKE", "handbrake", Vector2(-144, -150), Vector2(54, 40), Color(0.72, 0.42, 0.24))
	_add_action_button(root, "+", Vector2(-212, -108), Vector2(46, 40), func(): gear_up_requested.emit())
	_add_action_button(root, "−", Vector2(-212, -154), Vector2(46, 40), func(): gear_down_requested.emit())

	_add_top_button(root, "CAM", Vector2(-88, 12), func(): camera_toggle_requested.emit())
	_add_top_button(root, "II", Vector2(-154, 12), func(): pause_requested.emit())
	_build_finish_panel(root)

func _make_label(parent: Control, text_value: String, anchor_a: Vector2, anchor_b: Vector2, offset: Vector2, size: Vector2, font_size: int, tint: Color) -> Label:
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
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.88))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(label)
	return label

func _add_hold_button(parent: Control, caption: String, action: String, pos: Vector2, button_size: Vector2, tint: Color) -> void:
	var button := Button.new()
	button.text = caption
	button.size = button_size
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	button.position = pos
	button.add_theme_font_size_override("font_size", 11)
	button.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 0.92))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(tint.r, tint.g, tint.b, 0.25)
	normal.border_color = Color(0.88, 0.94, 1.0, 0.48)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(13)
	button.add_theme_stylebox_override("normal", normal)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(tint.r, tint.g, tint.b, 0.48)
	button.add_theme_stylebox_override("pressed", pressed)
	button.button_down.connect(func(): Input.action_press(action))
	button.button_up.connect(func(): Input.action_release(action))
	parent.add_child(button)

func _add_action_button(parent: Control, caption: String, pos: Vector2, button_size: Vector2, callback: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.size = button_size
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	button.position = pos
	button.add_theme_font_size_override("font_size", 21)
	button.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 0.94))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.14, 0.2, 0.3)
	style.border_color = Color(0.88, 0.94, 1.0, 0.5)
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	button.add_theme_stylebox_override("normal", style)
	var pressed := style.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.2, 0.4, 0.56, 0.55)
	button.add_theme_stylebox_override("pressed", pressed)
	button.pressed.connect(callback)
	parent.add_child(button)

func _add_top_button(parent: Control, caption: String, pos: Vector2, callback: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.size = Vector2(62, 38)
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.position = pos
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 0.9))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.07, 0.1, 0.3)
	style.border_color = Color(0.85, 0.92, 1.0, 0.35)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	button.add_theme_stylebox_override("normal", style)
	button.pressed.connect(callback)
	parent.add_child(button)

func _on_wheel_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			steer_active = true
			steering_center = 78.0
			_set_steering((event.position.x - steering_center) / 44.0)
		else:
			steer_active = false
			_set_steering(0.0)
	elif event is InputEventScreenDrag and steer_active:
		_set_steering((event.position.x - steering_center) / 44.0)
	elif event is InputEventMouseButton:
		if event.pressed:
			steer_active = true
			steering_center = 90.0
			_set_steering((event.position.x - steering_center) / 44.0)
		else:
			steer_active = false
			_set_steering(0.0)
	elif event is InputEventMouseMotion and steer_active:
		_set_steering((event.position.x - steering_center) / 44.0)

func _set_steering(value: float) -> void:
	var steer := clampf(value, -1.0, 1.0)
	if steer < -0.04:
		Input.action_release("steer_right")
		Input.action_press("steer_left", absf(steer))
	elif steer > 0.04:
		Input.action_release("steer_left")
		Input.action_press("steer_right", absf(steer))
	else:
		Input.action_release("steer_left")
		Input.action_release("steer_right")

func _build_finish_panel(parent: Control) -> void:
	finish_panel = PanelContainer.new()
	finish_panel.visible = false
	finish_panel.anchor_left = 0.5
	finish_panel.anchor_top = 0.5
	finish_panel.anchor_right = 0.5
	finish_panel.anchor_bottom = 0.5
	finish_panel.offset_left = -190
	finish_panel.offset_top = -110
	finish_panel.offset_right = 190
	finish_panel.offset_bottom = 110
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.045, 0.07, 0.96)
	style.border_color = Color(0.18, 0.72, 0.96)
	style.set_border_width_all(2)
	style.set_corner_radius_all(22)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	finish_panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	finish_panel.add_child(box)
	var title := Label.new()
	title.text = "RACE COMPLETE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)
	var result := Label.new()
	result.name = "Finish_Time"
	result.text = "TIME  00:00"
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.add_theme_font_size_override("font_size", 18)
	box.add_child(result)
	var menu_button := Button.new()
	menu_button.text = "العودة إلى القائمة"
	menu_button.custom_minimum_size = Vector2(0, 48)
	menu_button.pressed.connect(func(): return_to_menu_requested.emit())
	box.add_child(menu_button)
	parent.add_child(finish_panel)

func set_start_countdown(value: String) -> void:
	if status_label != null:
		status_label.text = "RACE STARTS  ·  " + value if not value.is_empty() else "DAY  ·  LAP 1/2  ·  00:00"

func update_race(speed_kmh: float, rpm: int, gear: int, progress: float, lap: int, total_laps: int, race_time: float, night: bool, cockpit: bool, drifting: bool, finished: bool = false) -> void:
	if speed_label != null:
		speed_label.text = "%03d" % int(speed_kmh)
	if info_label != null:
		info_label.text = "GEAR %d  ·  RPM %04d" % [gear, rpm]
	if status_label != null:
		var status := "NIGHT" if night else "DAY"
		if drifting:
			status += "  ·  DRIFT"
		if cockpit:
			status += "  ·  COCKPIT"
		status += "  ·  LAP %d/%d  ·  %s" % [mini(lap, total_laps), total_laps, _format_time(race_time)]
		status_label.text = status
	if progress_bar != null:
		progress_bar.value = clampf(progress, 0.0, 1.0) * 100.0
	if finish_panel != null:
		finish_panel.visible = finished
		if finished:
			var result_label := finish_panel.find_child("Finish_Time", true, false) as Label
			if result_label != null:
				result_label.text = "FINAL TIME  " + _format_time(race_time)

func _format_time(seconds: float) -> String:
	var whole := int(seconds)
	return "%02d:%02d" % [int(whole / 60), whole % 60]

func _release_all_inputs() -> void:
	for action in ["steer_left", "steer_right", "accelerate", "brake", "nitro", "clutch", "handbrake"]:
		Input.action_release(action)

func reset_controls() -> void:
	steer_active = false
	_set_steering(0.0)
	_release_all_inputs()

func set_paused(paused: bool) -> void:
	if status_label != null and paused:
		status_label.text = "PAUSED  ·  اضغط PAUSE للمتابعة"
