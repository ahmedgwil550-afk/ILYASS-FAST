extends Control
## Menus drawn over the 3D showroom: home, maps, garage, settings, pause,
## results and the loading screen.

signal action(name: String, value)

const Data := preload("res://scripts/data.gd")
const Touch := preload("res://scripts/touch.gd")
const GOLD := Color(1.0, 0.78, 0.2)

var career
var screen := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Geeza Pro", "Noto Sans Arabic", "DejaVu Sans", "sans-serif"])
	font.font_weight = 700
	var theme_res := Theme.new()
	theme_res.default_font = font
	theme_res.default_font_size = 22
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.04, 0.06, 0.11, 0.84)
		box.border_color = Color(1, 1, 1, 0.22)
		if state == "pressed":
			box.bg_color = Color(0.62, 0.09, 0.07, 0.95)
			box.border_color = GOLD
		elif state == "disabled":
			box.bg_color = Color(0.04, 0.05, 0.08, 0.55)
		elif state == "focus":
			box.bg_color = Color(0, 0, 0, 0)
		box.set_border_width_all(2)
		box.set_corner_radius_all(12)
		box.content_margin_left = 18
		box.content_margin_right = 18
		box.content_margin_top = 8
		box.content_margin_bottom = 8
		theme_res.set_stylebox(state, "Button", box)
	theme = theme_res

func close() -> void:
	screen = ""
	for child in get_children():
		remove_child(child)
		child.queue_free()

func _column(x: float, width: float, separation := 10) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.anchor_left = x
	box.anchor_right = x
	box.anchor_top = 0.0
	box.anchor_bottom = 1.0
	# columns on the left start to the right of the notch
	var inset := Touch.safe_inset(size).x if x < 0.4 else 0.0
	box.offset_left = inset
	box.offset_right = inset + width
	box.offset_top = 16
	box.offset_bottom = -16
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", separation)
	add_child(box)
	return box

func _label(parent: Node, text: String, size_px := 22, color := Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	label.add_theme_constant_override("outline_size", 6)
	parent.add_child(label)
	return label

func _button(parent: Node, text: String, name_: String, value = null, height := 52) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, height)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func(): action.emit(name_, value))
	parent.add_child(button)
	return button

func home() -> void:
	close()
	screen = "home"
	var box := _column(0.05, 340, 12)
	_label(box, "ILYASS FAST", 56, GOLD)
	_label(box, "العملات: %d" % career.state.coins, 20)
	_button(box, "سباق سريع", "maps", null, 62)
	var cup: Dictionary = career.state.championship
	var round_index: int = int(cup.round) + 1
	_button(box, "متابعة البطولة (%d/%d)" % [round_index, Data.MAPS.size()] if cup.active else "البطولة", "championship", null, 56)
	_button(box, "الكراج", "garage")
	_button(box, "الإعدادات", "settings")
	_label(box, "Mercedes-AMG GT3 model by vecarz (CC BY 4.0)", 12, Color(0.8, 0.85, 0.9))

func maps() -> void:
	close()
	screen = "maps"
	var box := _column(0.05, 430, 6)
	_label(box, "اختر الحلبة", 30, GOLD)
	for m in Data.MAPS:
		var best: float = career.state.best.get(m.id, 0.0)
		var record := "" if best <= 0.0 else "  •  " + Touch.clock(best)
		_button(box, "%s\n%s%s" % [m.name, m.about, record], "race", m.id, 68)
	_button(box, "رجوع", "home", null, 44)

func garage(shown: String) -> void:
	close()
	screen = "garage"
	var spec := Data.car(shown)
	var box := _column(0.03, 390, 8)
	_label(box, spec.name, 30, GOLD)
	_label(box, "العملات: %d" % career.state.coins, 18)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	for c in Data.CARS:
		var button := _button(row, c.name.split(" ")[0].split("-")[0], "show_car", c.id, 46)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.button_pressed = c.id == shown
	var tuned: Dictionary = career.tuned(shown)
	_label(box, "السرعة %d كم/س   العزم %d   الثبات %.2f" % [tuned.top, tuned.torque, tuned.grip], 17)
	if not career.owns(shown):
		var buy := _button(box, "شراء بـ %d" % spec.price, "buy", shown)
		buy.disabled = career.state.coins < spec.price
	else:
		var names := {"engine": "المحرك", "tyres": "الإطارات", "nitro": "النيترو"}
		for part in career.UPGRADES:
			var current: int = career.level(shown, part)
			var maxed: bool = current >= career.UPGRADE_PRICE.size()
			var text: String = "%s  %s  %s" % [names[part], "●".repeat(current) + "○".repeat(3 - current), "أقصى" if maxed else str(career.UPGRADE_PRICE[current])]
			var button := _button(box, text, "upgrade", [shown, part], 46)
			button.disabled = maxed or career.state.coins < career.UPGRADE_PRICE[mini(current, 2)]
		var paints := HBoxContainer.new()
		paints.add_theme_constant_override("separation", 10)
		paints.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_child(paints)
		for i in range(Data.PAINTS.size()):
			var swatch := Button.new()
			swatch.custom_minimum_size = Vector2(48, 40)
			swatch.focus_mode = Control.FOCUS_NONE
			var style := StyleBoxFlat.new()
			style.bg_color = Color(0.8, 0.1, 0.1) if i == 0 else Data.PAINTS[i]
			style.set_corner_radius_all(10)
			style.set_border_width_all(4 if int(career.state.paint) == i else 1)
			style.border_color = Color.WHITE
			for state in ["normal", "hover", "pressed"]:
				swatch.add_theme_stylebox_override(state, style)
			swatch.text = "★" if i == 0 else ""
			swatch.pressed.connect(func(): action.emit("paint", i))
			paints.add_child(swatch)
		if career.state.car != shown:
			_button(box, "استعمل هذه السيارة", "use_car", shown)
	_button(box, "رجوع", "home", null, 44)

func settings() -> void:
	close()
	screen = "settings"
	var options: Dictionary = career.state.settings
	var box := _column(0.05, 420, 8)
	_label(box, "الإعدادات", 34, GOLD)
	_label(box, "حساسية المقود", 18)
	var slider := HSlider.new()
	slider.min_value = 0.6
	slider.max_value = 1.8
	slider.step = 0.1
	slider.value = options.sensitivity
	slider.custom_minimum_size = Vector2(0, 34)
	slider.value_changed.connect(func(v): action.emit("sensitivity", v))
	box.add_child(slider)
	_button(box, "ناقل الحركة: " + ("يدوي" if options.manual else "أوتوماتيكي"), "toggle", "manual", 44)
	_button(box, "الموسيقى: " + ("نعم" if options.music else "لا"), "toggle", "music", 44)
	_button(box, "الأصوات: " + ("نعم" if options.sound else "لا"), "toggle", "sound", 44)
	_button(box, "الجودة: " + ["عالية", "متوازنة", "توفير"][int(options.quality)], "quality", null, 44)
	_button(box, "معدل الإطارات: %d" % int(options.fps), "fps", null, 44)
	_button(box, "ضبابية الحركة: " + ("نعم" if options.blur else "لا"), "toggle", "blur", 44)
	_button(box, "عرض الأداء: " + ("نعم" if options.stats else "لا"), "toggle", "stats", 44)
	_button(box, "رجوع", "home", null, 44)

func pause() -> void:
	close()
	screen = "pause"
	var box := _column(0.5, 320, 12)
	box.offset_left = -160
	box.offset_right = 160
	_label(box, "توقف مؤقت", 40, GOLD)
	_button(box, "متابعة", "resume", null, 60)
	_button(box, "إعادة السباق", "restart")
	_button(box, "القائمة الرئيسية", "quit_race")

func results(table: Array, place: int, reward: int, best_lap: float, total: float, next_label: String) -> void:
	close()
	screen = "results"
	var box := _column(0.5, 460, 6)
	box.offset_left = -230
	box.offset_right = 230
	_label(box, "المركز %d" % place, 44, GOLD)
	_label(box, "الزمن %s   أفضل لفة %s" % [Touch.clock(total), Touch.clock(best_lap)], 18)
	for line in table:
		_label(box, line, 20)
	_label(box, "ربحت %d عملة" % reward, 24, Color(0.5, 1.0, 0.6))
	if next_label != "":
		_button(box, next_label, "next_round", null, 52)
	_button(box, "القائمة الرئيسية", "quit_race", null, 46)

func loading(text: String) -> void:
	close()
	screen = "loading"
	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.02, 0.04, 1.0)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var box := _column(0.5, 600, 14)
	box.offset_left = -300
	box.offset_right = 300
	_label(box, "ILYASS FAST", 60, GOLD)
	_label(box, text, 24)
