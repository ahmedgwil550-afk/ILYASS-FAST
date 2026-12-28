extends CanvasLayer

signal start_requested(track_id: String, vehicle_id: String)
signal vehicle_selected(vehicle_id: String)

var track_selector: OptionButton
var vehicle_selector: OptionButton
var start_button: Button

func _ready() -> void:
	layer = 30
	_build_interface()

func _build_interface() -> void:
	var root := Control.new()
	root.name = "Main_Menu"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.018, 0.028, 0.043, 0.94)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)
	var gradient_panel := PanelContainer.new()
	gradient_panel.anchor_left = 0.5
	gradient_panel.anchor_top = 0.5
	gradient_panel.anchor_right = 0.5
	gradient_panel.anchor_bottom = 0.5
	gradient_panel.offset_left = -265
	gradient_panel.offset_top = -255
	gradient_panel.offset_right = 265
	gradient_panel.offset_bottom = 255
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.045, 0.075, 0.105, 0.97)
	panel_style.border_color = Color(0.18, 0.65, 0.88, 0.72)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(24)
	panel_style.content_margin_left = 28
	panel_style.content_margin_right = 28
	panel_style.content_margin_top = 26
	panel_style.content_margin_bottom = 26
	gradient_panel.add_theme_stylebox_override("panel", panel_style)
	root.add_child(gradient_panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 15)
	gradient_panel.add_child(layout)
	var brand := Label.new()
	brand.text = "ILYASS  /  FAST"
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brand.add_theme_font_size_override("font_size", 17)
	brand.add_theme_color_override("font_color", Color(0.28, 0.78, 1.0))
	layout.add_child(brand)
	var title := Label.new()
	title.text = "GT3 RACING"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	layout.add_child(title)
	var car_title := Label.new()
	car_title.text = "MERCEDES-AMG GT3  ·  RED BULL"
	car_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	car_title.add_theme_font_size_override("font_size", 13)
	car_title.add_theme_color_override("font_color", Color(0.70, 0.78, 0.86))
	layout.add_child(car_title)
	var vehicle_label := Label.new()
	vehicle_label.text = "اختر السيارة"
	vehicle_label.add_theme_font_size_override("font_size", 18)
	vehicle_label.add_theme_color_override("font_color", Color(0.9, 0.94, 1.0))
	layout.add_child(vehicle_label)
	vehicle_selector = OptionButton.new()
	vehicle_selector.custom_minimum_size = Vector2(0, 50)
	vehicle_selector.add_theme_font_size_override("font_size", 17)
	vehicle_selector.add_item("Mercedes-AMG GT3 · GLB", 0)
	vehicle_selector.set_item_metadata(0, "mercedes")
	vehicle_selector.add_item("Bugatti Veyron · FBX", 1)
	vehicle_selector.set_item_metadata(1, "bugatti")
	vehicle_selector.add_item("Ford GT XRS · FBX", 2)
	vehicle_selector.set_item_metadata(2, "ford")
	vehicle_selector.select(0)
	vehicle_selector.item_selected.connect(_on_vehicle_selected)
	layout.add_child(vehicle_selector)
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0, 2)
	line.color = Color(0.12, 0.54, 0.77, 0.85)
	layout.add_child(line)
	var map_label := Label.new()
	map_label.text = "اختر الحلبة"
	map_label.add_theme_font_size_override("font_size", 18)
	map_label.add_theme_color_override("font_color", Color(0.9, 0.94, 1.0))
	layout.add_child(map_label)
	track_selector = OptionButton.new()
	track_selector.custom_minimum_size = Vector2(0, 50)
	track_selector.add_theme_font_size_override("font_size", 17)
	track_selector.add_item("ساحل اللؤلؤ — ساحلي", 0)
	track_selector.set_item_metadata(0, "coast")
	track_selector.add_item("قمم الأطلس — جبلي", 1)
	track_selector.set_item_metadata(1, "atlas")
	track_selector.add_item("مدينة النيون — ليلي", 2)
	track_selector.set_item_metadata(2, "neon")
	track_selector.add_item("أخاديد الصحراء — صحراوي", 3)
	track_selector.set_item_metadata(3, "desert")
	track_selector.select(0)
	layout.add_child(track_selector)
	start_button = Button.new()
	start_button.text = "ابدأ السباق  ▶"
	start_button.custom_minimum_size = Vector2(0, 62)
	start_button.add_theme_font_size_override("font_size", 22)
	var start_style := StyleBoxFlat.new()
	start_style.bg_color = Color(0.045, 0.42, 0.66)
	start_style.set_corner_radius_all(14)
	start_style.content_margin_top = 12
	start_style.content_margin_bottom = 12
	start_button.add_theme_stylebox_override("normal", start_style)
	var hover_style := start_style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color(0.06, 0.56, 0.82)
	start_button.add_theme_stylebox_override("hover", hover_style)
	start_button.pressed.connect(_on_start_pressed)
	layout.add_child(start_button)
	var hints := Label.new()
	hints.text = "WASD / الأسهم · Shift القابض · Ctrl فرامل اليد · Space Boost\nعلى الهاتف: المقود والدواسات على الشاشة"
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hints.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hints.add_theme_font_size_override("font_size", 13)
	hints.add_theme_color_override("font_color", Color(0.64, 0.72, 0.82))
	layout.add_child(hints)
	var footer := Label.new()
	footer.text = "GODOT 4.8  ·  MOBILE RENDERER  ·  JOLT PHYSICS"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 10)
	footer.add_theme_color_override("font_color", Color(0.34, 0.46, 0.57))
	layout.add_child(footer)

func _on_start_pressed() -> void:
	if track_selector == null or start_button == null:
		return
	start_button.disabled = true
	var selected_id: String = str(track_selector.get_item_metadata(track_selector.selected))
	var vehicle_id: String = str(vehicle_selector.get_item_metadata(vehicle_selector.selected))
	start_requested.emit(selected_id, vehicle_id)

func _on_vehicle_selected(index: int) -> void:
	if vehicle_selector != null:
		vehicle_selected.emit(str(vehicle_selector.get_item_metadata(index)))

func get_selected_vehicle_id() -> String:
	if vehicle_selector == null:
		return "mercedes"
	return str(vehicle_selector.get_item_metadata(vehicle_selector.selected))

func show_menu() -> void:
	visible = true
	if start_button != null:
		start_button.disabled = false
