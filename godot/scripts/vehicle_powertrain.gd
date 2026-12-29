extends RefCounted
class_name VehiclePowertrain

const IDLE_RPM := 950.0
const REDLINE_RPM := 7600.0
const FINAL_DRIVE := 3.55
const GEAR_RATIOS := [3.18, 2.12, 1.58, 1.27, 1.04, 0.86]
const DRIVETRAIN_EFFICIENCY := 0.91
const ENGINE_INERTIA := 0.32
const SHIFT_CUT_SECONDS := 0.22
const TORQUE_RPM := [950.0, 1600.0, 2400.0, 3200.0, 4200.0, 5200.0, 6200.0, 7000.0, 7600.0]
const TORQUE_NM := [285.0, 390.0, 490.0, 565.0, 625.0, 640.0, 610.0, 555.0, 470.0]

var gear := 1
var engine_rpm := IDLE_RPM
var shift_cut_timer := 0.0
var clutch_temperature := 0.0

func shift_gear(direction: int) -> bool:
	if direction == 0:
		return false
	var next_gear := clampi(gear + signi(direction), 1, GEAR_RATIOS.size())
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
	var ratio: float = GEAR_RATIOS[gear - 1]
	var coupled_rpm := absf(average_driven_wheel_rpm) * ratio * FINAL_DRIVE
	var target_rpm := IDLE_RPM + pedal * 3300.0 if clutch_pressed else maxf(IDLE_RPM, coupled_rpm)
	target_rpm = minf(target_rpm, REDLINE_RPM)
	var response := 5.5 if not clutch_pressed else 3.2
	engine_rpm = move_toward(engine_rpm, target_rpm, (REDLINE_RPM / ENGINE_INERTIA) * delta * response * 0.075)
	engine_rpm = clampf(engine_rpm, IDLE_RPM, REDLINE_RPM)

	var engine_torque := _torque_at_rpm(engine_rpm) * pedal
	var clutch_engagement := 0.0 if clutch_pressed or shift_cut_timer > 0.0 else 1.0
	if clutch_temperature > 0.0:
		clutch_engagement *= clampf(1.0 - clutch_temperature * 0.0015, 0.55, 1.0)
	var wheel_torque := engine_torque * ratio * FINAL_DRIVE * DRIVETRAIN_EFFICIENCY * clutch_engagement
	clutch_temperature = move_toward(clutch_temperature, 0.0, delta * 2.5)
	if clutch_pressed and pedal > 0.45:
		clutch_temperature = minf(260.0, clutch_temperature + pedal * delta * 13.0)
	return {
		"engine_rpm": engine_rpm,
		"gear": gear,
		"engine_torque": engine_torque,
		"axle_torque": wheel_torque,
		"clutch_engagement": clutch_engagement,
		"shift_cut": shift_cut_timer > 0.0
	}

func _torque_at_rpm(rpm: float) -> float:
	for i in range(TORQUE_RPM.size() - 1):
		if rpm <= TORQUE_RPM[i + 1]:
			var amount := inverse_lerp(TORQUE_RPM[i], TORQUE_RPM[i + 1], rpm)
			return lerpf(TORQUE_NM[i], TORQUE_NM[i + 1], amount)
	return TORQUE_NM[TORQUE_NM.size() - 1]
