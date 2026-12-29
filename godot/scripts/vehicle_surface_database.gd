extends RefCounted
class_name VehicleSurfaceDatabase

const SURFACES := {
	"asphalt": {"mu": 1.18, "rolling": 0.014, "roughness": 0.12, "wet_sensitivity": 0.58},
	"concrete": {"mu": 1.02, "rolling": 0.017, "roughness": 0.16, "wet_sensitivity": 0.52},
	"gravel": {"mu": 0.72, "rolling": 0.038, "roughness": 0.48, "wet_sensitivity": 0.34},
	"dirt": {"mu": 0.66, "rolling": 0.052, "roughness": 0.62, "wet_sensitivity": 0.28},
	"grass": {"mu": 0.48, "rolling": 0.075, "roughness": 0.72, "wet_sensitivity": 0.22},
	"sand": {"mu": 0.42, "rolling": 0.115, "roughness": 0.82, "wet_sensitivity": 0.18},
	"snow": {"mu": 0.34, "rolling": 0.062, "roughness": 0.38, "wet_sensitivity": 0.08},
	"ice": {"mu": 0.12, "rolling": 0.009, "roughness": 0.05, "wet_sensitivity": 0.0},
	"metal": {"mu": 0.58, "rolling": 0.02, "roughness": 0.08, "wet_sensitivity": 0.66},
	"wood": {"mu": 0.52, "rolling": 0.045, "roughness": 0.52, "wet_sensitivity": 0.3},
	"rock": {"mu": 0.76, "rolling": 0.05, "roughness": 0.88, "wet_sensitivity": 0.24},
	"water": {"mu": 0.08, "rolling": 0.18, "roughness": 0.0, "wet_sensitivity": 1.0}
}

static func resolve(collider: Object, world_wetness: float = 0.0) -> Dictionary:
	var surface_name := "asphalt"
	var custom_grip := -1.0
	var custom_rolling := -1.0
	if collider is Node:
		if collider.has_meta("surface_type"):
			surface_name = str(collider.get_meta("surface_type"))
		if collider.has_meta("surface_grip"):
			custom_grip = float(collider.get_meta("surface_grip"))
		if collider.has_meta("rolling_resistance"):
			custom_rolling = float(collider.get_meta("rolling_resistance"))
	var profile: Dictionary = SURFACES.get(surface_name, SURFACES["asphalt"]).duplicate(true)
	if custom_grip > 0.0:
		profile["mu"] = custom_grip
	if custom_rolling >= 0.0:
		profile["rolling"] = custom_rolling
	profile["name"] = surface_name
	profile["wetness"] = clampf(world_wetness, 0.0, 1.0)
	return profile

static func apply_surface_metadata(body: CollisionObject3D, surface_name: String) -> void:
	var profile: Dictionary = SURFACES.get(surface_name, SURFACES["asphalt"])
	body.set_meta("surface_type", surface_name)
	body.set_meta("surface_grip", float(profile["mu"]))
	body.set_meta("rolling_resistance", float(profile["rolling"]))
	if body is PhysicsBody3D:
		var physics := PhysicsMaterial.new()
		physics.friction = clampf(float(profile["mu"]), 0.05, 1.4)
		physics.bounce = 0.0
		(body as PhysicsBody3D).physics_material_override = physics
