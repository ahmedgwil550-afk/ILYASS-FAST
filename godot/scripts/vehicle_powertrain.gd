extends RefCounted
class_name VehiclePowertrain

const IDLE_RPM := 950.0
const REDLINE_RPM := 7600.0
const DRIVETRAIN_EFFICIENCY := 0.91
const ENGINE_INERTIA := 0.32
const SHIFT_CUT_SECONDS := 0.22

var final_drive := 3.55
var gear_ratios: Array = [3.18, 2.12, 1.58, 1.27, 1.04, 0.86]
var torque_rpm: Array = [950.0, 1600.0, 2400.0, 3200.0, 4200.0, 5200.0, 6200.0, 7000.0, 7600.0]
var torque_nm: Array = [285.0, 390.0, 490.0, 565.0, 625.0, 640.0, 610.0, 555.0, 470.0]
var front_drive_share := 0.0

var gear := 1
var engine_rpm := IDLE_RPM
var shift_cut_timer := 0.0
var clutch_temperature := 0.0

func configure(profile: Dictionary) -> void:
	final_drive = float(profile.get("final_drive", 3.55))
	gear_ratios = profile.get("gear_ratios", gear_ratios).duplicate()
	torque_rpm = profile.get("torque_rpm", torque_rpm).duplicate()
	torque_nm = profile.get("torque_nm", torque_nm).duplicate()
	front_drive_share = clampf(float(profile.get("front_drive_share", 0.0)), 0.0, 1.0)

func shift_gear(direction: int) -> bool:
	if direction == 0:
		return false
	var next_gear := clampi(gear + signi(direction), 1, gear_ratios.size())
	if next_gear == gear:
		return false
	gear = next_gear
	shift_cut_timer = SHIFT_CUT_SECONDS
	return true

func simulate(
	delta: float,
	average_driven_wheel_rpm: float,
	throttle: float,
	clutch_pressed: bool
) -> Dictionary:
	shift_cut_timer = maxf(0.0, shift_cut_timer - delta)
	var pedal := clampf(throttle, 0.0, 1.0)
	var ratio: float = float(gear_ratios[gear - 1])
	var coupled_rpm := absf(average_driven_wheel_rpm) * ratio * final_drive
	var target_rpm := IDLE_RPM + pedal * 3300.0 if clutch_pressed else maxf(IDLE_RPM, coupled_rpm)
	target_rpm = minf(target_rpm, REDLINE_RPM)
	var response := 5.5 if not clutch_pressed else 3.2
	engine_rpm = move_toward(engine_rpm, target_rpm, (REDLINE_RPM / ENGINE_INERTIA) * delta * response * 0.075)
	engine_rpm = clampf(engine_rpm, IDLE_RPM, REDLINE_RPM)

	var engine_torque := _torque_at_rpm(engine_rpm) * pedal
	# Closed-throttle engine braking is transferred through the selected gear.
	# The torque increases with RPM and disappears when the clutch is disengaged.
	var engine_brake_torque := 0.0
	if not clutch_pressed and pedal < 0.03:
		engine_brake_torque = lerpf(24.0, 118.0, clampf((engine_rpm - IDLE_RPM) / (REDLINE_RPM - IDLE_RPM), 0.0, 1.0))
	var clutch_engagement := 0.0 if clutch_pressed or shift_cut_timer > 0.0 else 1.0
	if clutch_temperature > 0.0:
		clutch_engagement *= clampf(1.0 - clutch_temperature * 0.0015, 0.55, 1.0)
	var wheel_torque := (engine_torque - engine_brake_torque) * ratio * final_drive * DRIVETRAIN_EFFICIENCY * clutch_engagement
	clutch_temperature = move_toward(clutch_temperature, 0.0, delta * 2.5)
	if clutch_pressed and pedal > 0.45:
		clutch_temperature = minf(260.0, clutch_temperature + pedal * delta * 13.0)
	return {
		"engine_rpm": engine_rpm,
		"gear": gear,
		"engine_torque": engine_torque,
		"engine_brake_torque": engine_brake_torque,
		"axle_torque": wheel_torque,
		"front_axle_torque": wheel_torque * front_drive_share,
		"rear_axle_torque": wheel_torque * (1.0 - front_drive_share),
		"clutch_engagement": clutch_engagement,
		"shift_cut": shift_cut_timer > 0.0
	}

func _torque_at_rpm(rpm: float) -> float:
	for i in range(torque_rpm.size() - 1):
		if rpm <= float(torque_rpm[i + 1]):
			var amount := inverse_lerp(float(torque_rpm[i]), float(torque_rpm[i + 1]), rpm)
			return lerpf(float(torque_nm[i]), float(torque_nm[i + 1]), amount)
	return float(torque_nm[torque_nm.size() - 1])
