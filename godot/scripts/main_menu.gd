extends CanvasLayer

signal start_requested(track_id: String, vehicle_id: String)
signal vehicle_selected(vehicle_id: String)

var track_selector: OptionButton
var start_button: Button
var selected_vehicle_id := "mercedes"
var vehicle_cards: Dictionary = {}
var selected_vehicle_label: Label

const VEHICLES := [
	{"id":"mercedes","name":"MERCEDES-AMG GT3","detail":"GT3 · RED BULL RACING"},
	{"id":"bugatti","name":"BUGATTI VEYRON","detail":"HYPERCAR · AWD"},
	{"id":"ford","name":"FORD GT XRS","detail":"TRACK EDITION · TURBO"}
]

func _ready() -> void:
	layer = 30
	_build_interface()

func _build_interface() -> void:
	var root := Control.new()
	root.name = "Garage_Menu"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	# Keep the 3D showroom visible behind the interface.
	var tint := ColorRect.new()
	tint.color = Color(0.008, 0.018, 0.03, 0.36)
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tint)

	var panel := PanelContainer.new()
	panel.name = "Garage_Selection_Panel"
	panel.anchor_left = 0.035
	panel.anchor_top = 0.055
	panel.anchor_right = 0.405
	panel.anchor_bottom = 0.945
	var glass := StyleBoxFlat.new()
	glass.bg_color = Color(0.018, 0.035, 0.055, 0.91)
	glass.border_color = Color(0.25, 0.68, 0.9, 0.66)
	glass.set_border_width_all(1)
	glass.set_corner_radius_all(22)
	glass.content_margin_left = 22
	glass.content_margin_right = 22
	glass.content_margin_top = 20
	glass.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", glass)
	root.add_child(panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	panel.add_child(layout)

	var brand := Label.new()
	brand.text = "ILYASS  /  FAST"
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brand.add_theme_font_size_override("font_size", 16)
	brand.add_theme_color_override("font_color", Color(0.2, 0.78, 1.0))
	layout.add_child(brand)

	var title := Label.new()
	title.text = "RACING GARAGE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	layout.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "اختر سيارتك وجهّزها للانطلاق"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 15)
	subtitle.add_theme_color_override("font_color", Color(0.7, 0.82, 0.92))
	layout.add_child(subtitle)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 2)
	divider.color = Color(0.1, 0.55, 0.82, 0.9)
	layout.add_child(divider)

	var car_header := Label.new()
	car_header.text = "SELECT YOUR VEHICLE  /  اختيار السيارة"
	car_header.add_theme_font_size_override("font_size", 12)
	car_header.add_theme_color_override("font_color", Color(0.45, 0.77, 0.96))
	layout.add_child(car_header)

	for vehicle in VEHICLES:
		var id: String = vehicle.id
		var card := Button.new()
		card.name = "Vehicle_" + id
		card.custom_minimum_size = Vector2(0, 68)
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.text = "%s\n%s" % [vehicle.name, vehicle.detail]
		card.add_theme_font_size_override("font_size", 14)
		card.add_theme_color_override("font_color", Color(0.94, 0.97, 1.0))
		card.add_theme_color_override("font_pressed_color", Color.WHITE)
		card.pressed.connect(_select_vehicle.bind(id))
		layout.add_child(card)
		vehicle_cards[id] = card

	selected_vehicle_label = Label.new()
	selected_vehicle_label.text = "CURRENTLY SELECTED: MERCEDES-AMG GT3"
	selected_vehicle_label.add_theme_font_size_override("font_size", 11)
	selected_vehicle_label.add_theme_color_override("font_color", Color(0.28, 0.82, 1.0))
	layout.add_child(selected_vehicle_label)
	_update_vehicle_cards()

	var track_label := Label.new()
	track_label.text = "اختر الحلبة"
	track_label.add_theme_font_size_override("font_size", 16)
	track_label.add_theme_color_override("font_color", Color(0.9, 0.94, 1.0))
	layout.add_child(track_label)

	track_selector = OptionButton.new()
	track_selector.custom_minimum_size = Vector2(0, 46)
	track_selector.add_theme_font_size_override("font_size", 15)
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
	start_button.text = "دخول السباق   ▶"
	start_button.custom_minimum_size = Vector2(0, 58)
	start_button.add_theme_font_size_override("font_size", 21)
	var start_style := StyleBoxFlat.new()
	start_style.bg_color = Color(0.025, 0.38, 0.62, 1.0)
	start_style.set_corner_radius_all(13)
	start_button.add_theme_stylebox_override("normal", start_style)
	var hover_style := start_style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color(0.04, 0.54, 0.8, 1.0)
	start_button.add_theme_stylebox_override("hover", hover_style)
	start_button.pressed.connect(_on_start_pressed)
	layout.add_child(start_button)

	var showroom_hint := Label.new()
	showroom_hint.text = "3D SHOWROOM  ·  اختر سيارة لمعاينتها"
	showroom_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	showroom_hint.add_theme_font_size_override("font_size", 10)
	showroom_hint.add_theme_color_override("font_color", Color(0.65, 0.78, 0.9))
	showroom_hint.anchor_left = 0.43
	showroom_hint.anchor_right = 0.97
	showroom_hint.anchor_top = 0.88
	showroom_hint.anchor_bottom = 0.94
	root.add_child(showroom_hint)

func _select_vehicle(vehicle_id: String) -> void:
	selected_vehicle_id = vehicle_id
	_update_vehicle_cards()
	vehicle_selected.emit(vehicle_id)

func _update_vehicle_cards() -> void:
	for id in vehicle_cards:
		var card: Button = vehicle_cards[id]
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.035, 0.16, 0.23, 0.94) if id == selected_vehicle_id else Color(0.045, 0.075, 0.1, 0.86)
		style.border_color = Color(0.12, 0.72, 1.0, 0.95) if id == selected_vehicle_id else Color(0.55, 0.7, 0.82, 0.24)
		style.set_border_width_all(1)
		style.set_corner_radius_all(12)
		style.content_margin_left = 12
		card.add_theme_stylebox_override("normal", style)
	if selected_vehicle_label != null:
		for vehicle in VEHICLES:
			if vehicle.id == selected_vehicle_id:
				selected_vehicle_label.text = "CURRENTLY SELECTED: " + vehicle.name
				break

func _on_start_pressed() -> void:
	if track_selector == null or start_button == null:
		return
	start_button.disabled = true
	var track_id := str(track_selector.get_item_metadata(track_selector.selected))
	start_requested.emit(track_id, selected_vehicle_id)

func get_selected_vehicle_id() -> String:
	return selected_vehicle_id

func show_menu() -> void:
	visible = true
	if start_button != null:
		start_button.disabled = false
