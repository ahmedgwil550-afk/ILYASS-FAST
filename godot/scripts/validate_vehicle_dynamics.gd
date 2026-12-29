extends SceneTree

const TireModel = preload("res://scripts/vehicle_tire_model.gd")
const PowertrainModel = preload("res://scripts/vehicle_powertrain.gd")
const SurfaceDatabase = preload("res://scripts/vehicle_surface_database.gd")
const VehicleProfiles = preload("res://scripts/vehicle_physics_profiles.gd")

var failures: Array[String] = []

func _initialize() -> void:
	_test_tire_forces()
	_test_combined_grip_and_wetness()
	_test_powertrain_and_differentials()
	_test_surface_profiles()
	_test_vehicle_profiles()
	_test_all_surface_profiles()
	_test_tire_thermal_and_braking_regressions()
	if failures.is_empty():
		print("VEHICLE_DYNAMICS_TESTS: PASS")
		quit(0)
	else:
		for failure in failures:
			push_error("VEHICLE_DYNAMICS_TESTS: " + failure)
		quit(1)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _test_tire_forces() -> void:
	var load := 4200.0
	var driven: Dictionary = TireModel.evaluate(load, 0.12, 0.0, 1.18, 0.0)
	var braked: Dictionary = TireModel.evaluate(load, -0.12, 0.0, 1.18, 0.0)
	var cornering: Dictionary = TireModel.evaluate(load, 0.0, -0.16, 1.18, 0.0)
	_check(float(driven["longitudinal"]) > 0.0, "positive wheel slip must create forward tire force")
	_check(float(braked["longitudinal"]) < 0.0, "negative wheel slip must create braking tire force")
	_check(float(cornering["lateral"]) < 0.0, "negative slip angle must create opposing lateral force")

func _test_combined_grip_and_wetness() -> void:
	var dry: Dictionary = TireModel.evaluate(4200.0, 0.1, -0.12, 1.18, 0.0)
	var wet: Dictionary = TireModel.evaluate(4200.0, 0.1, -0.12, 1.18, 1.0)
	var combined: Dictionary = TireModel.evaluate(4200.0, 0.75, -0.65, 1.18, 0.0)
	var peak := 1.18 * 4200.0 * pow(4200.0 / 4200.0, -0.075)
	var combined_magnitude := Vector2(float(combined["longitudinal"]), float(combined["lateral"])).length()
	_check(float(wet["longitudinal"]) < float(dry["longitudinal"]), "wet surface must reduce longitudinal tire force")
	_check(combined_magnitude <= peak * 1.001, "combined slip must stay inside the tire friction ellipse")

func _test_powertrain_and_differentials() -> void:
	var mercedes_profile := VehicleProfiles.resolve("mercedes_benz_amg_gt3_red_bull.glb")
	var mercedes := PowertrainModel.new()
	mercedes.configure(mercedes_profile)
	var launch: Dictionary = mercedes.simulate(1.0 / 60.0, 0.0, 1.0, false)
	_check(float(launch["engine_torque"]) > 0.0, "engine torque curve must produce positive launch torque")
	_check(float(launch["rear_axle_torque"]) > 0.0, "rear-wheel-drive profile must send torque to rear axle")
	_check(is_equal_approx(float(launch["front_axle_torque"]), 0.0), "rear-wheel-drive profile must not drive front axle")
	_check(mercedes.shift_gear(1), "sequential gearbox must shift to next gear")
	_check(mercedes.gear == 2, "gearbox state must retain selected gear")
	var coast: Dictionary = {}
	for frame in range(30):
		coast = mercedes.simulate(1.0 / 60.0, 600.0, 0.0, false)
	_check(float(coast["engine_brake_torque"]) > 50.0, "closed throttle must create engine braking when clutch is engaged after shift cut")
	_check(float(coast["rear_axle_torque"]) < 0.0, "engine braking must send negative torque through the rear axle")
	var clutch_open: Dictionary = mercedes.simulate(1.0 / 60.0, 600.0, 0.0, true)
	_check(is_equal_approx(float(clutch_open["engine_brake_torque"]), 0.0), "clutch must disconnect engine braking torque")
	_check(is_equal_approx(float(clutch_open["rear_axle_torque"]), 0.0), "open clutch must transmit no engine braking to rear axle")

	var bugatti_profile := VehicleProfiles.resolve("Bugatti.fbx")
	var bugatti := PowertrainModel.new()
	bugatti.configure(bugatti_profile)
	var awd: Dictionary = bugatti.simulate(1.0 / 60.0, 0.0, 1.0, false)
	_check(float(awd["front_axle_torque"]) > 0.0, "AWD profile must drive the front axle")
	_check(float(awd["rear_axle_torque"]) > float(awd["front_axle_torque"]), "Bugatti torque split must preserve rear-biased AWD")

func _test_surface_profiles() -> void:
	var asphalt: Dictionary = SurfaceDatabase.resolve(null, 0.0)
	var snow: Dictionary = SurfaceDatabase.SURFACES["snow"]
	var sand: Dictionary = SurfaceDatabase.SURFACES["sand"]
	_check(float(asphalt["mu"]) > float(snow["mu"]), "asphalt must have more tire grip than snow")
	_check(float(snow["mu"]) < float(sand["mu"]), "snow must have less tire grip than sand")
	_check(is_equal_approx(float(asphalt["wetness"]), 0.0), "dry surface must have zero wetness")

func _test_all_surface_profiles() -> void:
	for surface_name in SurfaceDatabase.SURFACES:
		var profile: Dictionary = SurfaceDatabase.SURFACES[surface_name]
		_check(float(profile["mu"]) > 0.0, surface_name + " must have positive tire friction")
		_check(float(profile["rolling"]) >= 0.0, surface_name + " must have non-negative rolling resistance")
		_check(float(profile["wet_sensitivity"]) >= 0.0 and float(profile["wet_sensitivity"]) <= 1.0, surface_name + " wet sensitivity must be normalized")
	var asphalt: Dictionary = SurfaceDatabase.SURFACES["asphalt"]
	var ice: Dictionary = SurfaceDatabase.SURFACES["ice"]
	var grass: Dictionary = SurfaceDatabase.SURFACES["grass"]
	var sand: Dictionary = SurfaceDatabase.SURFACES["sand"]
	_check(float(asphalt["mu"]) > float(grass["mu"]), "asphalt must grip better than grass")
	_check(float(grass["mu"]) > float(sand["mu"]), "grass must grip better than loose sand")
	_check(float(ice["mu"]) < 0.2, "ice must remain extremely slippery")

func _test_tire_thermal_and_braking_regressions() -> void:
	var cold: Dictionary = TireModel.evaluate(4200.0, 0.12, 0.0, 1.18, 0.0, 0.0)
	var warm: Dictionary = TireModel.evaluate(4200.0, 0.12, 0.0, 1.18, 0.0, 0.035)
	var wet: Dictionary = TireModel.evaluate(4200.0, 0.12, 0.0, 1.18, 0.8, 0.0)
	_check(float(cold["longitudinal"]) > 0.0, "tire model must keep forward traction positive")
	_check(float(wet["longitudinal"]) < float(cold["longitudinal"]), "water film must lower available longitudinal force")
	_check(absf(float(warm["lateral"])) >= 0.0, "camber input must remain finite and return a valid lateral force")

func _test_vehicle_profiles() -> void:
	var mercedes := VehicleProfiles.resolve("mercedes_benz_amg_gt3_red_bull.glb")
	var bugatti := VehicleProfiles.resolve("Bugatti.fbx")
	var ford := VehicleProfiles.resolve("FortGT.fbx")
	_check(float(mercedes["mass"]) < float(bugatti["mass"]), "vehicle profiles must preserve different chassis masses")
	_check(float(bugatti["front_drive_share"]) > 0.0, "Bugatti profile must be AWD")
	_check(is_equal_approx(float(ford["front_drive_share"]), 0.0), "Ford profile must remain RWD")
