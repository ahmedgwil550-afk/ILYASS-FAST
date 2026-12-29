extends RefCounted
class_name VehicleAerodynamics

const AIR_DENSITY := 1.225

static func apply_to(body: RigidBody3D, air_velocity: Vector3, forward: Vector3, profile: Dictionary = {}) -> void:
	var relative_speed := air_velocity.length()
	if relative_speed < 0.15:
		return
	var drag_coefficient := float(profile.get("drag_coefficient", 0.36))
	var frontal_area := float(profile.get("frontal_area", 2.12))
	var downforce_coefficient := float(profile.get("downforce_coefficient", 2.25))
	var downforce_area := float(profile.get("downforce_area", 2.05))
	var direction := air_velocity / relative_speed

	# Quadratic aerodynamic resistance based on relative air speed.
	var drag_magnitude := 0.5 * AIR_DENSITY * drag_coefficient * frontal_area * relative_speed * relative_speed
	body.apply_central_force(-direction * drag_magnitude)

	# Underbody/wing load increases with the square of forward speed.
	var forward_speed := absf(air_velocity.dot(forward))
	var downforce := 0.5 * AIR_DENSITY * downforce_coefficient * downforce_area * forward_speed * forward_speed
	body.apply_force(Vector3.DOWN * downforce, Vector3(0.0, 0.12, 0.18))

	# Side-slip stabilisation models the aerodynamic side force of the body.
	var lateral_speed := air_velocity.dot(body.global_transform.basis.x)
	var side_force := -body.global_transform.basis.x * lateral_speed * relative_speed * 1.15
	body.apply_central_force(side_force)
