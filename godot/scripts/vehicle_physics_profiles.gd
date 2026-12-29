extends RefCounted
class_name VehiclePhysicsProfiles

const PROFILES := {
	"mercedes": {
		"mass": 1320.0, "chassis_size": Vector3(1.94, 0.48, 4.18),
		"center_of_mass": Vector3(0.0, -0.16, 0.05), "wheel_radius": 0.355,
		"wheelbase": 2.78, "track_width": 1.92,
		"spring_rate": 36000.0, "damper_rate": 4600.0,
		"front_anti_roll": 9200.0, "rear_anti_roll": 7600.0,
		"front_drive_share": 0.0, "final_drive": 3.82,
		"gear_ratios": [2.85, 2.05, 1.60, 1.32, 1.13, 0.96],
		"torque_rpm": [950.0, 1600.0, 2400.0, 3200.0, 4200.0, 5200.0, 6200.0, 7000.0, 7600.0],
		"torque_nm": [285.0, 390.0, 490.0, 565.0, 625.0, 640.0, 610.0, 555.0, 470.0],
		"brake_front_bias": 0.67, "brake_torque_max": 3950.0, "max_steer": 0.55,
		"drag_coefficient": 0.37, "frontal_area": 2.05, "downforce_coefficient": 2.7, "downforce_area": 2.35
	},
	"bugatti": {
		"mass": 1888.0, "chassis_size": Vector3(2.05, 0.58, 4.46),
		"center_of_mass": Vector3(0.0, -0.13, 0.08), "wheel_radius": 0.365,
		"wheelbase": 2.71, "track_width": 1.72,
		"spring_rate": 44000.0, "damper_rate": 5200.0,
		"front_anti_roll": 10800.0, "rear_anti_roll": 9000.0,
		"front_drive_share": 0.38, "final_drive": 3.42,
		"gear_ratios": [3.13, 2.19, 1.63, 1.29, 1.03, 0.84],
		"torque_rpm": [1000.0, 1600.0, 2200.0, 3000.0, 4000.0, 5000.0, 6000.0, 6500.0],
		"torque_nm": [650.0, 850.0, 1050.0, 1250.0, 1250.0, 1200.0, 1050.0, 850.0],
		"brake_front_bias": 0.64, "brake_torque_max": 4650.0, "max_steer": 0.50,
		"drag_coefficient": 0.39, "frontal_area": 2.16, "downforce_coefficient": 1.55, "downforce_area": 1.9
	},
	"ford": {
		"mass": 1385.0, "chassis_size": Vector3(1.98, 0.50, 4.25),
		"center_of_mass": Vector3(0.0, -0.15, 0.04), "wheel_radius": 0.355,
		"wheelbase": 2.71, "track_width": 1.91,
		"spring_rate": 38000.0, "damper_rate": 4800.0,
		"front_anti_roll": 9400.0, "rear_anti_roll": 7900.0,
		"front_drive_share": 0.0, "final_drive": 3.65,
		"gear_ratios": [2.95, 2.10, 1.58, 1.30, 1.08, 0.91],
		"torque_rpm": [900.0, 1600.0, 2500.0, 3400.0, 4500.0, 5600.0, 6500.0, 7200.0],
		"torque_nm": [300.0, 410.0, 520.0, 610.0, 675.0, 690.0, 640.0, 540.0],
		"brake_front_bias": 0.66, "brake_torque_max": 4100.0, "max_steer": 0.54,
		"drag_coefficient": 0.36, "frontal_area": 2.12, "downforce_coefficient": 2.1, "downforce_area": 2.25
	}
}

static func resolve(model_path: String) -> Dictionary:
	var path := model_path.to_lower()
	if path.contains("bugatti"):
		return PROFILES["bugatti"].duplicate(true)
	if path.contains("ford") or path.contains("fortgt"):
		return PROFILES["ford"].duplicate(true)
	return PROFILES["mercedes"].duplicate(true)
