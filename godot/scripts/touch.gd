extends Control
## The on-screen controls and dashboard, drawn by hand and tracked per finger:
## steering wheel, pedals (brake, gas, clutch), nitro bottle, drift lever.

signal pause_pressed
signal camera_pressed

const WHEEL_R := 112.0
const MAP_R := 62.0
const RED := Color(0.93, 0.18, 0.14)
const AMBER := Color(1.0, 0.76, 0.2)

var race
var perf
var settings: Dictionary = {}
var active := false
var font: Font

var steer := 0.0
var gas := false
var brake := false
var clutch := false
var nitro := false
var drift := false

var _fingers := {}  # finger index -> {"key", "pos", "start"}
var _rects := {}
var _wheel := Vector2(180, 440)
var _hold_wheel := 0.0
var _message := ""
var _message_time := 0.0
var _drift_show := 0.0
var _inset := Vector2.ZERO
var _map_points := PackedVector2Array()
var _map_scale := 1.0

func _ready() -> void:
	# anchors alone would keep the empty starting rect, and the whole HUD would
	# be laid out around the top-left corner
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var system := SystemFont.new()
	system.font_names = PackedStringArray(["Geeza Pro", "Noto Sans Arabic", "DejaVu Sans", "sans-serif"])
	system.font_weight = 700
	font = system
	resized.connect(_layout)
	_layout()

func begin(race_ref) -> void:
	race = race_ref
	active = race != null
	visible = active
	_fingers.clear()
	steer = 0.0
	gas = false
	brake = false
	clutch = false
	nitro = false
	drift = false
	_message_time = 0.0
	_map_points.clear()
	if race:
		var points: PackedVector3Array = race.world.track.points
		var reach := 1.0
		for p in points:
			reach = maxf(reach, maxf(absf(p.x), absf(p.z)))
		_map_scale = MAP_R * 0.86 / reach
		for i in range(0, points.size(), 8):
			_map_points.append(Vector2(points[i].x, points[i].z) * _map_scale)
		_map_points.append(_map_points[0])
	_layout()

func flash(text: String, seconds := 1.6) -> void:
	_message = text
	_message_time = seconds

func _layout() -> void:
	var view := size
	if view.x < 100:
		view = Vector2(1280, 592)
	_inset = safe_inset(view)
	var left := 18.0 + _inset.x
	var right := view.x - 18.0 - _inset.x
	var bottom := view.y - 12.0 - _inset.y * 0.6
	_wheel = Vector2(left + 148.0, bottom - 128.0)
	var manual: bool = settings.get("manual", false)
	_rects = {
		"gas": Rect2(right - 96, bottom - 218, 96, 214),
		"brake": Rect2(right - 240, bottom - 142, 122, 138),
		"clutch": Rect2(left + 4, bottom - 372, 92, 108),
		"nitro": Rect2(right - 228, bottom - 278, 104, 116),
		"drift": Rect2(right - 352, bottom - 118, 92, 108),
		"pause": Rect2(right - 58, 14, 56, 48),
		"camera": Rect2(right - 126, 14, 56, 48),
	}
	if manual:
		_rects.up = Rect2(right - 96, bottom - 372, 96, 66)
		_rects.down = Rect2(right - 96, bottom - 298, 96, 66)

## how far to keep controls out from under the notch and the home bar
static func safe_inset(view: Vector2) -> Vector2:
	var window := Vector2(DisplayServer.window_get_size())
	if not OS.has_feature("mobile") or window.x <= 0.0:
		return Vector2.ZERO
	var safe := DisplayServer.get_display_safe_area()
	var ratio := view / window
	return Vector2(maxf(safe.position.x, window.x - safe.end.x) * ratio.x, (window.y - safe.end.y) * ratio.y)

## the map sits under the camera and pause buttons, clear of the pedals
func minimap_centre() -> Vector2:
	return Vector2(size.x - 86.0 - _inset.x, 136.0)

func _key_at(pos: Vector2) -> String:
	for key in _rects:
		if _rects[key].grow(10.0).has_point(pos):
			return key
	if pos.distance_to(_wheel) < WHEEL_R * 1.55:
		return "wheel"
	return ""

func _input(event: InputEvent) -> void:
	if not active or not visible:
		return
	if event is InputEventScreenTouch:
		var pos: Vector2 = event.position
		if event.pressed:
			var key := _key_at(pos)
			if key == "pause":
				pause_pressed.emit()
			elif key == "camera":
				camera_pressed.emit()
			elif key == "up" and race and race.player:
				race.player.shift(1)
			elif key == "down" and race and race.player:
				race.player.shift(-1)
			_fingers[event.index] = {"key": key, "pos": pos, "start": pos}
		else:
			_fingers.erase(event.index)
		_refresh()
	elif event is InputEventScreenDrag:
		if not _fingers.has(event.index):
			return
		var finger: Dictionary = _fingers[event.index]
		finger.pos = event.position
		# a thumb may slide from one pedal to another, the wheel keeps its finger
		if finger.key != "wheel":
			var key := _key_at(event.position)
			if key in ["gas", "brake", "nitro", "drift", "clutch"]:
				finger.key = key
		_refresh()

func _refresh() -> void:
	gas = false
	brake = false
	clutch = false
	nitro = false
	drift = false
	for finger in _fingers.values():
		match finger.key:
			"gas":
				gas = true
			"brake":
				brake = true
			"clutch":
				clutch = true
			"nitro":
				nitro = true
				gas = true  # nitro keeps the throttle open
			"drift":
				drift = true

## steering follows the thumb's position across the wheel, and rolling it
## around the rim adds to it
func wheel_target(start: Vector2, pos: Vector2) -> float:
	var sensitivity: float = settings.get("sensitivity", 1.0)
	var value := (pos.x - _wheel.x) / (WHEEL_R * 0.78)
	if absf(start.x - _wheel.x) > WHEEL_R * 0.45:
		value += signf(start.x - _wheel.x) * (pos.y - start.y) / WHEEL_R
	var out := clampf(value * sensitivity, -1.0, 1.0)
	return 0.0 if absf(out) < 0.04 else out

func _process(delta: float) -> void:
	if not visible:
		return
	_message_time -= delta
	var held := false
	for finger in _fingers.values():
		if finger.key == "wheel":
			held = true
			steer = move_toward(steer, wheel_target(finger.start, finger.pos), delta * 9.0)
	if clutch:
		_hold_wheel = 0.45
	_hold_wheel -= delta
	if not held:
		var keys := Input.get_axis("ui_left", "ui_right")
		# the wheel stays put for a moment after a clutch tap, for drift kicks
		if keys != 0.0:
			steer = move_toward(steer, keys, delta * 5.0)
		elif _hold_wheel <= 0.0:
			steer = move_toward(steer, 0.0, delta * 7.0)
	if race and race.player:
		var car = race.player
		car.steer_input = steer
		car.throttle_input = 1.0 if gas or Input.is_action_pressed("ui_up") else 0.0
		car.brake_input = 1.0 if brake or Input.is_action_pressed("ui_down") else 0.0
		car.clutch_input = clutch
		car.nitro_input = nitro
		car.handbrake_input = drift or Input.is_action_pressed("ui_accept")
		_drift_show = 1.2 if car.drifting else _drift_show - delta
	queue_redraw()

func _text(pos: Vector2, text: String, size_px: int, color := Color.WHITE, align := HORIZONTAL_ALIGNMENT_CENTER, width := 300.0) -> void:
	var at := pos
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		at.x -= width * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		at.x -= width
	draw_string_outline(font, at, text, align, width, size_px, 6, Color(0, 0, 0, 0.55))
	draw_string(font, at, text, align, width, size_px, color)

func _panel(rect: Rect2, fill: Color, border: Color, radius := 16) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(radius)
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 6
	draw_style_box(box, rect)

## a drilled aluminium racing pedal on its arm; it tips down when pressed
func _pedal(rect: Rect2, pressed: bool, accent: Color, label: String, holes: Vector2i) -> void:
	var r := rect
	if pressed:
		r = Rect2(r.position + Vector2(3, 9), r.size - Vector2(6, 11))
	draw_rect(Rect2(r.position + Vector2(r.size.x * 0.42, r.size.y - 4), Vector2(r.size.x * 0.16, 16)), Color(0.16, 0.16, 0.18))
	_panel(r, Color(0.62, 0.65, 0.7, 0.92) if not pressed else Color(0.45, 0.47, 0.52, 0.97), accent if pressed else Color(0.86, 0.89, 0.93), 14)
	draw_rect(Rect2(r.position + Vector2(8, 5), Vector2(r.size.x - 16, 4)), Color(1, 1, 1, 0.55))
	var step := Vector2(r.size.x / (holes.x + 1), (r.size.y - 30) / (holes.y + 1))
	for x in range(holes.x):
		for y in range(holes.y):
			var c := r.position + Vector2(step.x * (x + 1), step.y * (y + 1) + 2)
			draw_circle(c, 7.0, Color(0.13, 0.13, 0.15))
			draw_arc(c, 8.0, PI * 0.1, PI * 0.9, 10, Color(1, 1, 1, 0.45), 2.0)
	_text(Vector2(r.position.x + r.size.x * 0.5, r.end.y - 9), label, 17, accent if pressed else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)

## nitrous bottle with a charge ring around it
func _nitro_button(rect: Rect2, charge: float, pressed: bool) -> void:
	var c := rect.get_center()
	var blue := Color(0.2, 0.72, 1.0)
	var hex := PackedVector2Array()
	for i in range(6):
		hex.append(c + Vector2.from_angle(TAU * i / 6.0 - PI * 0.5) * 60.0)
	draw_colored_polygon(hex, Color(0.02, 0.09, 0.2, 0.85) if not pressed else Color(0.1, 0.45, 0.75, 0.95))
	hex.append(hex[0])
	draw_polyline(hex, blue.darkened(0.2), 2.5, true)
	draw_arc(c, 45.0, -PI * 0.5, -PI * 0.5 + TAU * charge, 48, blue if charge > 0.15 else RED, 7.0, true)
	var body := Rect2(c + Vector2(-12, -18), Vector2(24, 42))
	_panel(body, Color(0.14, 0.5, 0.95), Color(0.75, 0.9, 1.0), 9)
	draw_rect(Rect2(c + Vector2(-5, -28), Vector2(10, 10)), Color(0.8, 0.83, 0.88))
	draw_rect(Rect2(c + Vector2(-9, -31), Vector2(18, 4)), RED)
	_text(c + Vector2(0, 9), "N₂O", 15, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 40)

func _drift_button(rect: Rect2, pressed: bool) -> void:
	var c := rect.get_center()
	_panel(rect, Color(0.3, 0.06, 0.05, 0.85) if not pressed else Color(0.85, 0.18, 0.12, 0.95), RED, 22)
	var top := c + Vector2(14, -34) if not pressed else c + Vector2(2, -38)
	draw_line(c + Vector2(-8, 14), top, Color(0.85, 0.87, 0.9), 8.0, true)
	draw_circle(top, 11.0, Color(0.95, 0.96, 0.98))
	draw_rect(Rect2(c + Vector2(-26, 12), Vector2(36, 9)), Color(0.55, 0.57, 0.62))
	_text(c + Vector2(0, 45), "دريفت", 17, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x)

func _steering_wheel() -> void:
	var angle := steer * 1.75
	draw_circle(_wheel, WHEEL_R + 8, Color(0, 0, 0, 0.22))
	draw_arc(_wheel, WHEEL_R - 9, 0, TAU, 80, Color(0.07, 0.07, 0.08, 0.95), 25.0, true)
	draw_arc(_wheel, WHEEL_R + 4, 0, TAU, 80, Color(0.55, 0.58, 0.64), 2.0, true)
	draw_arc(_wheel, WHEEL_R - 22, 0, TAU, 80, Color(0.3, 0.32, 0.36), 2.0, true)
	for spoke in [0.0, PI, PI * 0.5]:
		var dir := Vector2.from_angle(spoke + angle)
		draw_line(_wheel + dir * 26.0, _wheel + dir * (WHEEL_R - 18), Color(0.55, 0.58, 0.64), 17.0, true)
		draw_line(_wheel + dir * 26.0, _wheel + dir * (WHEEL_R - 18), Color(0.16, 0.17, 0.2), 9.0, true)
	# red marker at twelve o'clock shows the angle at a glance
	draw_arc(_wheel, WHEEL_R - 9, angle - PI * 0.5 - 0.13, angle - PI * 0.5 + 0.13, 8, RED, 25.0, true)
	draw_circle(_wheel, 34, Color(0.09, 0.09, 0.11))
	draw_arc(_wheel, 34, 0, TAU, 40, AMBER, 2.5, true)
	_text(_wheel + Vector2(0, 7), "IF", 20, AMBER, HORIZONTAL_ALIGNMENT_CENTER, 60)

func _dashboard() -> void:
	var car = race.player
	var c := Vector2(size.x * 0.5, size.y - 66 - _inset.y * 0.6)
	draw_circle(c, 62, Color(0.03, 0.04, 0.06, 0.78))
	var share := clampf((car.rpm - 900.0) / 7100.0, 0.0, 1.0)
	draw_arc(c, 54, PI * 0.75, PI * 2.25, 48, Color(1, 1, 1, 0.14), 8.0, true)
	draw_arc(c, 54, PI * 0.75, PI * (0.75 + 1.5 * share), 48, RED if share > 0.86 else AMBER, 8.0, true)
	_text(c + Vector2(0, 8), str(int(absf(car.forward_speed) * 3.6)), 36, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 110)
	_text(c + Vector2(0, 27), "كم/س", 14, Color(0.75, 0.8, 0.88), HORIZONTAL_ALIGNMENT_CENTER, 80)
	var gear_name: String = "R" if car.gear < 0 else str(car.gear)
	_text(c + Vector2(0, 50), gear_name, 19, RED if car.gear < 0 else AMBER, HORIZONTAL_ALIGNMENT_CENTER, 40)

func _minimap() -> void:
	var centre := minimap_centre()
	draw_circle(centre, MAP_R, Color(0.02, 0.03, 0.06, 0.55))
	var shifted := PackedVector2Array()
	for p in _map_points:
		shifted.append(centre + p)
	draw_polyline(shifted, Color(1, 1, 1, 0.75), 3.0, true)
	for car in race.cars:
		var at: Vector3 = car.global_position
		var me: bool = car == race.player
		draw_circle(centre + Vector2(at.x, at.z) * _map_scale, 5.5 if me else 3.8, AMBER if me else RED)

static func clock(seconds: float) -> String:
	return "%d:%05.2f" % [int(seconds) / 60, fmod(seconds, 60.0)]

func _draw() -> void:
	if not active or race == null or race.player == null:
		return
	var car = race.player
	_steering_wheel()
	_pedal(_rects.gas, gas, Color(0.3, 1.0, 0.45), "بنزين", Vector2i(2, 4))
	_pedal(_rects.brake, brake, RED, "فرامل", Vector2i(3, 2))
	_pedal(_rects.clutch, clutch, AMBER, "كلتش", Vector2i(2, 2))
	_nitro_button(_rects.nitro, car.nitro, car.nitro_active)
	_drift_button(_rects.drift, drift)
	if _rects.has("up"):
		_panel(_rects.up, Color(0.1, 0.12, 0.18, 0.85), AMBER)
		_text(_rects.up.get_center() + Vector2(0, 10), "▲ غيار", 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 90)
		_panel(_rects.down, Color(0.1, 0.12, 0.18, 0.85), AMBER)
		_text(_rects.down.get_center() + Vector2(0, 10), "▼ غيار", 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 90)
	_panel(_rects.pause, Color(0.05, 0.07, 0.11, 0.75), Color(1, 1, 1, 0.5), 12)
	var p: Vector2 = _rects.pause.get_center()
	draw_rect(Rect2(p + Vector2(-9, -11), Vector2(6, 22)), Color.WHITE)
	draw_rect(Rect2(p + Vector2(3, -11), Vector2(6, 22)), Color.WHITE)
	_panel(_rects.camera, Color(0.05, 0.07, 0.11, 0.75), Color(1, 1, 1, 0.5), 12)
	var q: Vector2 = _rects.camera.get_center()
	draw_rect(Rect2(q + Vector2(-14, -8), Vector2(28, 19)), Color.WHITE)
	draw_circle(q + Vector2(0, 2), 6.0, Color(0.1, 0.12, 0.18))
	draw_rect(Rect2(q + Vector2(-7, -13), Vector2(12, 6)), Color.WHITE)
	_dashboard()
	_minimap()

	var left := 18.0 + _inset.x
	_text(Vector2(left, 38), "المركز %d/%d" % [race.player_place(), race.cars.size()], 27, AMBER, HORIZONTAL_ALIGNMENT_LEFT)
	_text(Vector2(left, 66), "اللفة %d/%d" % [race.player_lap(), race.laps], 21, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_text(Vector2(size.x * 0.5, 36), clock(race.time), 26)
	if race.best_lap > 0.0:
		_text(Vector2(size.x * 0.5, 60), "أفضل لفة " + clock(race.best_lap), 15, Color(0.7, 0.9, 1.0))
	if _drift_show > 0.0:
		_text(Vector2(size.x * 0.5, 134), "دريفت  %d" % int(car.drift_score), 30, AMBER)
	if race.countdown > 0.0:
		var number := ceili(race.countdown / race.COUNTDOWN * 3.0)
		_text(Vector2(size.x * 0.5, size.y * 0.4), str(clampi(number, 1, 3)), 96, AMBER)
	elif race.time < 0.9:
		_text(Vector2(size.x * 0.5, size.y * 0.4), "انطلق!", 74, Color(0.35, 1.0, 0.45), HORIZONTAL_ALIGNMENT_CENTER, 500)
	elif _message_time > 0.0:
		_text(Vector2(size.x * 0.5, size.y * 0.34), _message, 36, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 700)
	if settings.get("stats", false) and perf:
		_text(Vector2(size.x * 0.5, 82), perf.report(), 14, Color(0.6, 1.0, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 620)
