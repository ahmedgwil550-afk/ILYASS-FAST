extends RefCounted
class_name VehicleTireModel

const MIN_NORMAL_LOAD := 80.0
const REFERENCE_LOAD := 4200.0

static func evaluate(
	normal_load: float,
	slip_ratio: float,
	slip_angle_rad: float,
	surface_mu: float,
	wetness: float = 0.0,
	camber_rad: float = 0.0
) -> Dictionary:
	if normal_load < MIN_NORMAL_LOAD:
		return {"longitudinal": 0.0, "lateral": 0.0, "combined_grip": 0.0}

	var load := clampf(normal_load, 0.0, 26000.0)
	var moisture := clampf(wetness, 0.0, 1.0)
	var mu := maxf(0.08, surface_mu * (1.0 - moisture * 0.58))
	# Mild load sensitivity: peak friction coefficient decreases as load rises.
	var load_factor := pow(maxf(load / REFERENCE_LOAD, 0.12), -0.075)
	var peak := mu * load * load_factor

	var kappa := clampf(slip_ratio, -2.5, 2.5)
	var alpha := clampf(slip_angle_rad, -1.1, 1.1)
	var fx := _magic_formula(kappa, 10.8, 1.72, peak, 0.96)
	var fy := _magic_formula(alpha, 7.4, 1.34, peak, -1.55)
	fy += clampf(camber_rad, -0.16, 0.16) * load * 0.075

	# Combined-slip friction ellipse. Braking/drive cannot use all grip
	# while the tire is simultaneously generating cornering force.
	var utilisation := sqrt((fx * fx + fy * fy) / maxf(peak * peak, 1.0))
	if utilisation > 1.0:
		fx /= utilisation
		fy /= utilisation
	return {
		"longitudinal": fx,
		"lateral": fy,
		"combined_grip": clampf(1.0 - utilisation, 0.0, 1.0)
	}

static func slip_ratio(wheel_angular_speed: float, wheel_radius: float, longitudinal_speed: float) -> float:
	var circumferential_speed := wheel_angular_speed * wheel_radius
	return clampf(
		(circumferential_speed - longitudinal_speed) / maxf(absf(longitudinal_speed), 2.2),
		-2.5,
		2.5
	)

static func _magic_formula(slip: float, stiffness: float, shape: float, peak: float, curvature: float) -> float:
	var bx := stiffness * slip
	return peak * sin(shape * atan(bx - curvature * (bx - atan(bx))))
