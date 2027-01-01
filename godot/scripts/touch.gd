extends Control
## The on-screen controls and dashboard, drawn by hand and tracked per finger:
## steering wheel, outline pedals (brake, gas, clutch), nitro bottle, handbrake
## and a tick-mark tachometer.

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
		"gas": Rect2(right - 104, bottom - 224, 104, 222),
		"brake": Rect2(right - 262, bottom - 112, 134, 110),
		"clutch": Rect2(left + 4, bottom - 388, 88, 124),
		"nitro": Rect2(right - 249, bottom - 240, 108, 108),
		"drift": Rect2(right - 376, bottom - 112, 92, 104),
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

## the outline of a pedal inside its button, open at the bottom
static func pedal_path(kind: String, r: Rect2) -> PackedVector2Array:
	var at := func(x: float, y: float) -> Vector2: return r.position + r.size * Vector2(x, y)
	var shape := PackedVector2Array()
	var radius := 11.0
	match kind:
		"gas":  # tall, stepped on its inner side
			shape = PackedVector2Array([at.call(0.0, 1.0), at.call(0.0, 0.42), at.call(0.19, 0.27),
				at.call(0.19, 0.0), at.call(0.97, 0.0), at.call(0.97, 1.0)])
		"clutch":  # the gas pedal mirrored
			shape = PackedVector2Array([at.call(0.03, 1.0), at.call(0.03, 0.0), at.call(0.81, 0.0),
				at.call(0.81, 0.27), at.call(1.0, 0.42), at.call(1.0, 1.0)])
		_:  # brake: short and wide
			shape = PackedVector2Array([at.call(0.0, 1.0), at.call(0.0, 0.0), at.call(1.0, 0.0), at.call(1.0, 1.0)])
			radius = 20.0
	return rounded(shape, radius)

## softens every corner of an open path
static func rounded(path: PackedVector2Array, radius: float, steps := 6) -> PackedVector2Array:
	var out := PackedVector2Array([path[0]])
	for i in range(1, path.size() - 1):
		var p := path[i]
		var r := minf(radius, minf(p.distance_to(path[i - 1]), p.distance_to(path[i + 1])) * 0.5)
		var from := p + (path[i - 1] - p).normalized() * r
		var to := p + (path[i + 1] - p).normalized() * r
		for k in range(steps + 1):
			var t := float(k) / steps
			out.append(from.lerp(p, t).lerp(p.lerp(to, t), t))
	out.append(path[path.size() - 1])
	return out

static func _shifted(path: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out := path.duplicate()
	for i in range(out.size()):
		out[i] += by
	return out

## see-through pedal: a white line only, filled faintly while it is held down
func _pedal(kind: String, rect: Rect2, pressed: bool) -> void:
	var r := rect
	if pressed:
		r = Rect2(r.position + Vector2(0, 6), r.size - Vector2(0, 6))
	var path := pedal_path(kind, r)
	draw_polyline(_shifted(path, Vector2(0, 2)), Color(0, 0, 0, 0.28), 7.0, true)
	if pressed:
		draw_colored_polygon(path, Color(1, 1, 1, 0.24))
	draw_polyline(path, Color(1, 1, 1, 0.95 if pressed else 0.62), 5.0, true)

## a plain bottle standing in a dim circle
static func bottle_shape(c: Vector2, radius: float) -> PackedVector2Array:
	# right half from the cap down, in units of the radius, then mirrored
	var half: Array = [Vector2(0.15, -0.86), Vector2(0.15, -0.68), Vector2(0.11, -0.64), Vector2(0.11, -0.58),
		Vector2(0.24, -0.47), Vector2(0.32, -0.36), Vector2(0.34, -0.24), Vector2(0.34, 0.66),
		Vector2(0.31, 0.75), Vector2(0.23, 0.80)]
	var out := PackedVector2Array()
	for p in half:
		out.append(c + p * radius)
	for i in range(half.size() - 1, -1, -1):
		out.append(c + half[i] * Vector2(-1, 1) * radius)
	return out

## the bottle empties from the top as the charge is used
func _nitro_button(rect: Rect2, charge: float, pressed: bool) -> void:
	var c := rect.get_center()
	var radius := minf(rect.size.x, rect.size.y) * 0.5
	draw_circle(c, radius, Color(0.25, 0.65, 1.0, 0.5) if pressed else Color(0.07, 0.08, 0.1, 0.4), true, -1.0, true)
	if pressed:
		draw_arc(c, radius, 0, TAU, 64, Color(0.6, 0.9, 1.0, 0.9), 3.0, true)
	var bottle := bottle_shape(c, radius * 0.82)
	draw_colored_polygon(bottle, Color(1, 1, 1, 0.24))
	var box := Rect2(c - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
	var level: float = lerpf(c.y + radius * 0.66, c.y - radius * 0.72, clampf(charge, 0.0, 1.0))
	if charge > 0.01:
		var liquid := PackedVector2Array([Vector2(box.position.x, level), Vector2(box.end.x, level), box.end, Vector2(box.position.x, box.end.y)])
		var tint := Color(0.86, 0.96, 1.0, 0.96) if pressed else Color(0.93, 0.94, 0.95, 0.82)
		if charge < 0.15:
			tint = Color(1.0, 0.45, 0.38, 0.85)
		for part in Geometry2D.intersect_polygons(bottle, liquid):
			draw_colored_polygon(part, tint)

## a handbrake lever on its mount, for drifting
func _handbrake_button(rect: Rect2, pressed: bool) -> void:
	var c := rect.get_center()
	var white := Color(1, 1, 1, 0.95 if pressed else 0.66)
	if pressed:
		draw_circle(c, 48.0, Color(1, 1, 1, 0.18), true, -1.0, true)
	var lift := 0.0 if not pressed else -8.0
	var pivot := c + Vector2(-8, 14)
	var grip := c + Vector2(22, -30 + lift)
	var along := (grip - pivot).normalized()
	for offset in [Vector2(0, 2), Vector2.ZERO]:
		var colour := Color(0, 0, 0, 0.28) if offset != Vector2.ZERO else white
		draw_colored_polygon(PackedVector2Array([c + Vector2(-32, 34) + offset, c + Vector2(-18, 16) + offset,
			c + Vector2(8, 16) + offset, c + Vector2(22, 34) + offset]), colour)
		draw_line(pivot + offset, grip + offset, colour, 7.0, true)
		draw_line(grip - along * 20.0 + offset, grip + along * 10.0 + offset, colour, 15.0, true)
	draw_circle(pivot, 5.0, Color(0, 0, 0, 0.4))

## a round translucent button, used by the small controls
func _disc(rect: Rect2) -> void:
	var c := rect.get_center()
	var radius := minf(rect.size.x, rect.size.y) * 0.5
	draw_circle(c, radius, Color(0.07, 0.08, 0.1, 0.4), true, -1.0, true)
	draw_arc(c, radius, 0, TAU, 40, Color(1, 1, 1, 0.5), 2.0, true)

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

## where a rev count (thousands) sits on the tachometer
static func rev_angle(thousands: float) -> float:
	return deg_to_rad(115.0 + 255.0 * clampf(thousands / 8.0, 0.0, 1.0))

const DIAL_R := 76.0

## between the wheel and the car, so the road and the car stay in view
func dial_rect() -> Rect2:
	var c := Vector2(_wheel.x + WHEEL_R + 106.0, size.y - 86.0 - _inset.y * 0.6)
	return Rect2(c - Vector2.ONE * DIAL_R, Vector2.ONE * DIAL_R * 2.0)

func _dashboard() -> void:
	var car = race.player
	var c := dial_rect().get_center()
	var radius := DIAL_R
	draw_circle(c, radius + 4.0, Color(0.05, 0.06, 0.08, 0.34), true, -1.0, true)
	for i in range(41):
		var dir := Vector2.from_angle(rev_angle(i * 0.2))
		var major := i % 5 == 0
		var colour := Color(0.95, 0.25, 0.2, 0.9) if i >= 35 else Color(1, 1, 1, 0.85 if major else 0.5)
		draw_line(c + dir * (radius - (11.0 if major else 6.0)), c + dir * radius, colour, 2.5 if major else 1.5, true)
	for i in range(9):
		var at := c + Vector2.from_angle(rev_angle(i)) * (radius - 21.0)
		_text(at + Vector2(0, 5), str(i), 13, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 24)
	var needle := Vector2.from_angle(rev_angle(car.rpm / 1000.0))
	draw_line(c + needle * (radius * 0.6), c + needle * (radius - 1.0), Color(1.0, 0.16, 0.12), 4.0, true)
	_text(c + Vector2(0, 8), str(int(absf(car.forward_speed) * 3.6)), 34, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 110)
	_text(c + Vector2(0, 27), "كم/س", 13, Color(0.82, 0.86, 0.92), HORIZONTAL_ALIGNMENT_CENTER, 80)
	var gear_name: String = "R" if car.gear < 0 else str(car.gear)
	var slot := Rect2(c + Vector2(-13, 45), Vector2(26, 27))
	_panel(slot, Color(0.05, 0.06, 0.08, 0.5), Color(1, 1, 1, 0.75), 7)
	_text(c + Vector2(0, 65), gear_name, 18, RED if car.gear < 0 else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 40)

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
	_pedal("gas", _rects.gas, gas)
	_pedal("brake", _rects.brake, brake)
	_pedal("clutch", _rects.clutch, clutch)
	_nitro_button(_rects.nitro, car.nitro, car.nitro_active)
	_handbrake_button(_rects.drift, drift)
	if _rects.has("up"):
		_panel(_rects.up, Color(0.07, 0.08, 0.1, 0.35), Color(1, 1, 1, 0.6))
		_text(_rects.up.get_center() + Vector2(0, 10), "▲ غيار", 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 90)
		_panel(_rects.down, Color(0.07, 0.08, 0.1, 0.35), Color(1, 1, 1, 0.6))
		_text(_rects.down.get_center() + Vector2(0, 10), "▼ غيار", 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 90)
	_disc(_rects.pause)
	var p: Vector2 = _rects.pause.get_center()
	draw_rect(Rect2(p + Vector2(-9, -11), Vector2(6, 22)), Color.WHITE)
	draw_rect(Rect2(p + Vector2(3, -11), Vector2(6, 22)), Color.WHITE)
	_disc(_rects.camera)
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
