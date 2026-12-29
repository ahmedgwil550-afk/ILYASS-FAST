extends RefCounted
## Pure driving formulas, shared by the vehicle and the tests.

const GEARS := [3.15, 2.18, 1.65, 1.32, 1.08, 0.90]
const REVERSE := 3.0
const FINAL := 3.6
const WHEEL_RADIUS := 0.34
const IDLE := 900.0
const REDLINE := 8000.0

## Tyre side force as a share of grip for a slip angle in radians.
## Peaks near 9 degrees then falls away, which is what lets the car drift.
static func tire_curve(slip: float) -> float:
	return sin(1.4 * atan(11.0 * slip))

static func torque(rpm: float, peak: float) -> float:
	if rpm >= REDLINE:
		return 0.0
	var x := (rpm - 5500.0) / 6200.0
	return peak * clampf(1.0 - x * x, 0.45, 1.0)

static func gear_ratio(gear: int) -> float:
	if gear < 0:
		return -REVERSE
	if gear == 0:
		return 0.0
	return GEARS[mini(gear, GEARS.size()) - 1]

static func wheel_rpm(speed: float, gear: int) -> float:
	return absf(speed) / WHEEL_RADIUS * absf(gear_ratio(gear)) * FINAL * 60.0 / TAU

static func auto_shift(gear: int, rpm: float) -> int:
	if gear >= 1 and rpm > 7500.0 and gear < GEARS.size():
		return gear + 1
	if gear > 1 and rpm < 4200.0:
		return gear - 1
	return gear

## Reverse is only engaged by holding the brake while stopped, and left with the gas pedal.
static func reverse_logic(gear: int, forward_speed: float, throttle: float, brake: float, hold: float) -> Dictionary:
	var g := gear
	var h := hold
	if g >= 1:
		if brake > 0.5 and throttle < 0.1 and forward_speed < 0.8:
			h += 1.0
		else:
			h = 0.0
		if h > 30.0:
			g = -1
			h = 0.0
	elif g == -1 and throttle > 0.1 and forward_speed > -1.0:
		g = 1
		h = 0.0
	return {"gear": g, "hold": h}
