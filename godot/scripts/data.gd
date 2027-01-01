extends RefCounted
## Cars and maps. Long closed circuits are generated from radial harmonics,
## which keeps every loop free of self crossings.

const CARS := [
	{"id": "mercedes", "name": "Mercedes-AMG GT3", "model": "res://assets/vehicles/mercedes_benz_amg_gt3_red_bull.glb",
		"yaw": PI * 0.5, "price": 0, "torque": 520.0, "grip": 1.45, "top": 300.0, "nitro": 1.0},
	{"id": "ford", "name": "Ford GT XRS", "model": "res://assets/vehicles/ford/source/FortGT.fbx",
		"yaw": PI, "price": 3500, "torque": 560.0, "grip": 1.42, "top": 320.0, "nitro": 1.1},
	{"id": "bugatti", "name": "Bugatti Veyron", "model": "res://assets/vehicles/bugatti/source/Bugatti.fbx",
		"yaw": PI, "price": 9000, "torque": 640.0, "grip": 1.48, "top": 345.0, "nitro": 1.2},
]

const PAINTS := [Color(1, 1, 1), Color(1.0, 0.45, 0.4), Color(0.45, 0.65, 1.0), Color(1.0, 0.82, 0.35), Color(0.35, 0.35, 0.4)]

## harmonics: [order, amplitude as fraction of radius, phase]
## "wet" maps get rain, spray and a road that mirrors the world
const MAPS := [
	{"id": "rain", "name": "حلبة المطر", "about": "مطر وأسفلت كالمرآة وغابة وسياج", "radius": 600.0,
		"harmonics": [[2, 0.13, 1.9], [3, 0.07, 0.5], [5, 0.028, 2.6]], "hills": 0.0, "mountain": 45.0,
		"ice": [], "water": [[0.41, 0.42]], "species": ["pine", "oak", "oak"], "laps": 2, "canyon": [], "wet": true},
	{"id": "atlas", "name": "قمم الأطلس", "about": "ثلج وبحيرة جليدية ومعابر ماء", "radius": 620.0,
		"harmonics": [[2, 0.14, 0.4], [3, 0.09, 2.1], [5, 0.045, 0.9]], "hills": 16.0, "mountain": 190.0,
		"ice": [0.55, 0.66], "water": [[0.18, 0.200], [0.80, 0.822]], "species": ["pine", "pine", "oak"], "laps": 2, "canyon": [[0.36, 0.45]]},
	{"id": "coast", "name": "ساحل اللؤلؤ", "about": "بحر وشاطئ ونخيل ومعابر ماء", "radius": 680.0,
		"harmonics": [[2, 0.18, 2.8], [3, 0.06, 0.3], [6, 0.03, 1.7]], "hills": 6.0, "mountain": 110.0,
		"ice": [], "water": [[0.12, 0.138], [0.47, 0.486], [0.74, 0.756]], "species": ["palm", "palm", "oak"], "laps": 2, "canyon": []},
	{"id": "neon", "name": "مدينة النيون", "about": "ليل وأبراج وشوارع مبتلة", "radius": 560.0,
		"harmonics": [[4, 0.11, 0.8], [2, 0.08, 1.2]], "hills": 0.0, "mountain": 0.0,
		"ice": [], "water": [[0.31, 0.325]], "species": ["palm"], "laps": 2, "canyon": [], "wet": true},
	{"id": "desert", "name": "أخاديد الصحراء", "about": "جروف صخرية ورمال وواحة", "radius": 700.0,
		"harmonics": [[3, 0.12, 5.1], [2, 0.09, 3.3], [7, 0.022, 0.2]], "hills": 10.0, "mountain": 120.0,
		"ice": [], "water": [[0.63, 0.648]], "species": ["cactus", "dead", "palm"], "laps": 2, "canyon": [[0.14, 0.32], [0.7, 0.88]]},
]

static func car(id: String) -> Dictionary:
	for c in CARS:
		if c.id == id:
			return c
	return CARS[0]

static func map(id: String) -> Dictionary:
	for m in MAPS:
		if m.id == id:
			return m
	return MAPS[0]
