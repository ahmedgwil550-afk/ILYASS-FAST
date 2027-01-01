extends RigidBody3D
## Raycast car on a Jolt rigid body: spring suspension, slip-curve tyres,
## sequential gearbox with a clutch, true reverse, drifting and nitro.

const Drive := preload("res://scripts/drive_math.gd")

const SUSP_REST := 0.55
const SUSP_K := 33000.0
const SUSP_C := 4600.0
const ANCHORS := [Vector3(-0.82, 0.0, -1.38), Vector3(0.82, 0.0, -1.38), Vector3(-0.82, 0.0, 1.38), Vector3(0.82, 0.0, 1.38)]
const BRAKE_FORCE := 15000.0

var track
var spec: Dictionary
var is_player := false
var manual_gearbox := false
var frozen_start := true

var steer_input := 0.0
var throttle_input := 0.0
var brake_input := 0.0
var clutch_input := false
var handbrake_input := false
var nitro_input := false

var gear := 1
var rpm := Drive.IDLE
var clutch_engaged := 1.0
var forward_speed := 0.0
var speed := 0.0
var steer_angle := 0.0
var nitro := 0.6
var nitro_active := false
var drifting := false
var drift_time := 0.0
var drift_score := 0.0
var slip_angle := 0.0
var grounded := 0
var surface := "road"
var hint := -1
var progress_s := 0.0
var lateral := 0.0
var braking := false
var reversing := false
var kick_time := 0.0
var launch_time := 0.0
var events: Array[String] = []

var _shift_cooldown := 0.0
var _reverse_hold := 0.0
var _flip_time := 0.0
var _stuck_time := 0.0
var _clutch_was := false
var _was_water := false
var contact_points: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _query := PhysicsRayQueryParameters3D.new()

# visuals filled by the car loader
var wheel_pivots: Array = []
var wheel_spin := 0.0
var brake_material: StandardMaterial3D
var rain_light := false   # tail lamps stay bright in the rain
var reverse_lamps: Node3D
var headlamps: Array = []

func setup(car_spec: Dictionary, track_ref, player: bool) -> void:
	spec = car_spec
	track = track_ref
	is_player = player
	mass = 1300.0
	can_sleep = false
	continuous_cd = true
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.35
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.12, 0.05)
	collision_layer = 2
	collision_mask = 1 | 2
	contact_monitor = true
	max_contacts_reported = 4
	var mat := PhysicsMaterial.new()
	mat.friction = 0.15
	mat.bounce = 0.12
	physics_material_override = mat
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 0.55, 4.4)
	shape.shape = box
	shape.position = Vector3(0, 0.38, 0)
	add_child(shape)

func _ready() -> void:
	_query.collision_mask = 1
	_query.exclude = [get_rid()]
	body_entered.connect(_on_hit)

func _on_hit(_body: Node) -> void:
	if speed > 6.0:
		events.append("hit")

func place(s: float, d: float) -> void:
	var p: Vector3 = track.at(s, d)
	var t: Vector3 = track.tangent_at(s)
	global_transform = Transform3D(Basis.looking_at(t, Vector3.UP), p + Vector3(0, 0.52, 0))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()
	var proj: Dictionary = track.project(global_position, -1)
	hint = proj.index
	progress_s = proj.s
	lateral = proj.d

func surface_grip() -> float:
	match surface:
		"ice":
			return 0.48
		"water":
			return 0.78
		"off":
			return 0.72
	return 1.0

func _physics_process(delta: float) -> void:
	var xf := global_transform
	var forward := -xf.basis.z
	var up := xf.basis.y
	var right := xf.basis.x
	var vel := linear_velocity
	forward_speed = vel.dot(forward)
	speed = vel.length()

	var proj: Dictionary = track.project(global_position, hint)
	hint = proj.index
	progress_s = proj.s
	lateral = proj.d
	surface = track.surface_at(progress_s, lateral)
	if surface == "water" and not _was_water and speed > 8.0:
		events.append("splash")
	_was_water = surface == "water"

	_update_powertrain(delta)
	if frozen_start:
		return

	var drive := throttle_input
	var braking_amount := brake_input
	if gear == -1:
		drive = brake_input
		braking_amount = throttle_input
	braking = braking_amount > 0.1
	reversing = gear == -1

	# steering: quick, and less lock as speed rises; more lock while sliding
	var max_angle := lerpf(0.62, 0.17, clampf(speed / 62.0, 0.0, 1.0))
	if drifting:
		max_angle = maxf(max_angle, 0.52)
	steer_angle = move_toward(steer_angle, steer_input * max_angle, delta * 4.5)

	var drive_force := 0.0
	if gear != 0 and clutch_engaged > 0.05:
		drive_force = Drive.torque(rpm, spec.torque) * absf(Drive.gear_ratio(gear)) * Drive.FINAL / Drive.WHEEL_RADIUS * drive * clutch_engaged
		if gear == -1:
			drive_force = -minf(drive_force, 6500.0)
			if forward_speed < -11.0:
				drive_force = 0.0
	if forward_speed * 3.6 > spec.top:
		drive_force = 0.0
	if launch_time > 0.0:
		drive_force *= 1.35
	if kick_time > 0.0:
		drive_force *= 1.3

	grounded = 0
	var space := get_world_3d().direct_space_state
	var com := xf * center_of_mass
	var grip_base: float = spec.grip * surface_grip()
	for i in range(4):
		var anchor: Vector3 = xf * ANCHORS[i]
		_query.from = anchor + up * 0.2
		_query.to = anchor - up * SUSP_REST
		var hit := space.intersect_ray(_query)
		if hit.is_empty():
			continue
		grounded += 1
		var point: Vector3 = hit.position
		var normal: Vector3 = hit.normal
		contact_points[i] = point
		var dist := (anchor - point).dot(up)
		var compression := clampf(SUSP_REST - dist, 0.0, 0.4)
		var point_velocity := linear_velocity + angular_velocity.cross(point - com)
		var fz := clampf(SUSP_K * compression - SUSP_C * point_velocity.dot(normal), 0.0, 24000.0)
		apply_force(normal * fz, anchor - global_position)

		var front := i < 2
		var w_forward := forward
		var w_right := right
		if front:
			w_forward = forward.rotated(up, -steer_angle)
			w_right = right.rotated(up, -steer_angle)
		w_forward = (w_forward - normal * w_forward.dot(normal)).normalized()
		w_right = (w_right - normal * w_right.dot(normal)).normalized()
		var v_long := point_velocity.dot(w_forward)
		var v_lat := point_velocity.dot(w_right)

		var grip := grip_base * (1.06 if front else 1.0)
		if not front:
			if handbrake_input:
				grip *= 0.46
			if kick_time > 0.0:
				grip *= 0.55
			if drifting and drive > 0.5 and absf(steer_input) > 0.25:
				grip *= 0.8
		var slip := atan2(v_lat, maxf(absf(v_long), 5.0))
		var f_lat := -Drive.tire_curve(slip) * grip * fz
		if speed < 3.0:
			f_lat = clampf(-v_lat * mass * 2.5, -grip * fz, grip * fz)
		var f_long := 0.0
		if not front:
			f_long = drive_force * 0.5
		if braking_amount > 0.05 and absf(v_long) > 0.2:
			f_long -= signf(v_long) * BRAKE_FORCE * braking_amount * (0.31 if front else 0.19)
		if handbrake_input and not front and absf(v_long) > 0.2:
			f_long -= signf(v_long) * fz * 0.45
		# friction circle: power and side grip share one budget
		var limit := maxf(grip * fz * 1.15, 1.0)
		f_long = clampf(f_long, -limit, limit)
		var lat_limit := maxf(sqrt(maxf(limit * limit - f_long * f_long, 0.0)), limit * 0.5)
		f_lat = clampf(f_lat, -lat_limit, lat_limit)
		var offset := point - global_position
		offset += up * ((com - point).dot(up) * 0.7)
		apply_force(w_forward * f_long + w_right * f_lat, offset)

	_update_drift(delta, forward, right, vel)
	_apply_body_forces(delta, forward, up, vel)
	_check_stuck(delta)

func _update_powertrain(delta: float) -> void:
	_shift_cooldown -= delta
	kick_time -= delta
	launch_time -= delta
	if clutch_input:
		clutch_engaged = 0.0
	else:
		clutch_engaged = move_toward(clutch_engaged, 1.0, delta * 4.0)
	if _clutch_was and not clutch_input and not frozen_start and rpm > 5000.0 and throttle_input > 0.5 and gear > 0:
		# clutch kick: the rear tyres break loose
		if speed > 8.0:
			kick_time = 0.75
			events.append("kick")
		elif rpm < 7000.0:
			launch_time = 1.4
			events.append("launch")
	_clutch_was = clutch_input

	var rev := Drive.reverse_logic(gear, forward_speed, throttle_input, brake_input, _reverse_hold)
	if not frozen_start:
		if rev.gear != gear:
			events.append("reverse" if rev.gear == -1 else "shift")
		gear = rev.gear
		_reverse_hold = rev.hold

	var target := Drive.IDLE
	if clutch_engaged < 0.5 or frozen_start:
		var pedal := brake_input if gear == -1 else throttle_input
		target = Drive.IDLE + pedal * (Drive.REDLINE - Drive.IDLE - 200.0)
		rpm = move_toward(rpm, target, delta * 9000.0)
	else:
		target = maxf(Drive.IDLE + throttle_input * 700.0, Drive.wheel_rpm(forward_speed, gear))
		if kick_time > 0.0:
			target = maxf(target, 6800.0)
		rpm = lerpf(rpm, minf(target, Drive.REDLINE), minf(1.0, delta * 14.0))

	if not manual_gearbox and not frozen_start and gear >= 1 and _shift_cooldown <= 0.0 and clutch_engaged > 0.9 and not drifting:
		var next := Drive.auto_shift(gear, Drive.wheel_rpm(forward_speed, gear))
		if next != gear:
			gear = next
			_shift_cooldown = 0.35
			events.append("shift")

func shift(direction: int) -> void:
	if gear < 1 or _shift_cooldown > 0.0:
		return
	var next := clampi(gear + direction, 1, Drive.GEARS.size())
	if next != gear:
		gear = next
		_shift_cooldown = 0.2
		events.append("shift")

func _update_drift(delta: float, forward: Vector3, right: Vector3, vel: Vector3) -> void:
	slip_angle = atan2(vel.dot(right), maxf(absf(vel.dot(forward)), 1.0))
	var sliding := grounded >= 2 and speed > 11.0 and absf(slip_angle) > (0.12 if drifting else 0.2)
	if sliding:
		if not drifting:
			events.append("drift")
		drift_time += delta
		drift_score += speed * absf(slip_angle) * delta * 6.0
		nitro = minf(1.0, nitro + delta * 0.14)
	elif drifting and drift_time > 0.7:
		events.append("drift_end")
	if not sliding:
		drift_time = 0.0
	drifting = sliding

func _apply_body_forces(delta: float, forward: Vector3, up: Vector3, vel: Vector3) -> void:
	nitro_active = nitro_input and nitro > 0.01 and throttle_input > 0.1 and gear >= 1
	if nitro_active:
		apply_central_force(forward * 7000.0 * float(spec.nitro))
		nitro = maxf(0.0, nitro - delta * 0.24)
	else:
		nitro = minf(1.0, nitro + delta * 0.018)
	var drag := 0.5
	var rolling := 14.0
	if surface == "water":
		rolling += 190.0
	elif surface == "off":
		rolling += 70.0
	apply_central_force(-vel * vel.length() * drag - vel * rolling)
	if grounded > 0:
		apply_central_force(-up * speed * speed * 1.3)
		# the driver keeps a slide going with the handbrake, a clutch kick or the
		# wheel; with all three released the tyres settle the car straight
		var holding := handbrake_input or kick_time > 0.0 or absf(steer_input) > 0.25
		var damping := 2600.0 if not drifting else (700.0 if holding else 5200.0)
		apply_torque(up * (-angular_velocity.dot(up) * damping))
		if speed > 8.0 and not holding:
			apply_torque(up * (-slip_angle * 9000.0))
		# hold a big slide instead of letting it become a spin: past about 37
		# degrees, bleed off the rotation that keeps widening it and pull the
		# nose back towards the direction of travel
		var over := absf(slip_angle) - 0.65
		if speed > 8.0 and over > 0.0:
			var yaw_rate := angular_velocity.dot(up)
			if yaw_rate * slip_angle > 0.0:
				angular_velocity -= up * yaw_rate * clampf(over / 0.35, 0.0, 1.0) * minf(1.0, delta * 30.0)
			apply_torque(up * (-signf(slip_angle) * 14000.0 * over))
	else:
		var tilt := up.cross(Vector3.UP)
		apply_torque(tilt * 5000.0 - angular_velocity * 900.0)

func _check_stuck(delta: float) -> void:
	_flip_time = _flip_time + delta if global_transform.basis.y.y < 0.3 else 0.0
	var trying := throttle_input > 0.5 or brake_input > 0.5
	_stuck_time = _stuck_time + delta if trying and speed < 0.8 else 0.0
	var road: Vector3 = track.at(progress_s)
	if _flip_time > 1.5 or _stuck_time > 3.5 or global_position.y < road.y - 14.0 or absf(lateral) > 60.0:
		_flip_time = 0.0
		_stuck_time = 0.0
		place(progress_s, clampf(lateral, -4.0, 4.0))
		gear = 1
		events.append("reset")

func _process(delta: float) -> void:
	wheel_spin = fposmod(wheel_spin - forward_speed / Drive.WHEEL_RADIUS * delta, TAU)
	for i in range(wheel_pivots.size()):
		var pivot: Node3D = wheel_pivots[i]
		if pivot == null:
			continue
		if i < 2:
			pivot.rotation.y = -steer_angle
		if pivot.get_child_count() > 0:
			(pivot.get_child(0) as Node3D).rotation.x = wheel_spin
	if brake_material:
		var idle := 3.4 if rain_light else 0.9
		brake_material.emission_energy_multiplier = (9.0 if rain_light else 7.0) if braking or handbrake_input else idle
	if reverse_lamps:
		reverse_lamps.visible = reversing

func set_headlights(on: bool) -> void:
	for lamp in headlamps:
		lamp.visible = on

func take_events() -> Array[String]:
	var out: Array[String] = []
	out.assign(events)
	events.clear()
	return out
