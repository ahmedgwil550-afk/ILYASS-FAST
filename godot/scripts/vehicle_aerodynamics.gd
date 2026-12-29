extends RefCounted
class_name VehicleAerodynamics

const AIR_DENSITY := 1.225
const DRAG_COEFFICIENT := 0.36
const FRONTAL_AREA := 2.12
const DOWNFORCE_COEFFICIENT := 2.25
const DOWNFORCE_AREA := 2.05

static func apply_to(body: RigidBody3D, air_velocity: Vector3, forward: Vector3) -> void:
	var relative_speed := air_velocity.length()
	if relative_speed < 0.15:
		return
	var direction := air_velocity / relative_speed
	var drag_magnitude := 0.5 * AIR_DENSITY * DRAG_COEFFICIENT * FRONTAL_AREA * relative_speed * relative_speed
	body.apply_central_force(-direction * drag_magnitude)

	var forward_speed := absf(air_velocity.dot(forward))
	var downforce := 0.5 * AIR_DENSITY * DOWNFORCE_COEFFICIENT * DOWNFORCE_AREA * forward_speed * forward_speed
	body.apply_force(Vector3.DOWN * downforce, Vector3(0.0, 0.12, 0.18))

	var lateral_speed := air_velocity.dot(body.global_transform.basis.x)
	body.apply_central_force(-body.global_transform.basis.x * lateral_speed * relative_speed * 1.15)
