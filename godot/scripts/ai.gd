extends RefCounted
## Rival driver: follows a lane, brakes for corners and uses nitro on straights.

var car
var track
var lane := 0.0
var skill := 1.0
var _clock := 0.0

func setup(vehicle, track_ref, lane_offset: float, skill_factor: float) -> void:
	car = vehicle
	track = track_ref
	lane = lane_offset
	skill = skill_factor

func drive(delta: float, player_progress: float, own_progress: float) -> void:
	_clock += delta
	var speed: float = car.speed
	var look: float = 9.0 + speed * 0.55
	var wander := sin(_clock * 0.31 + lane) * 1.2
	var target: Vector3 = track.at(car.progress_s + look, clampf(lane + wander, -5.5, 5.5))
	var local: Vector3 = car.global_transform.affine_inverse() * target
	var angle := atan2(local.x, -local.z)
	var max_angle := lerpf(0.62, 0.17, clampf(speed / 62.0, 0.0, 1.0))
	car.steer_input = clampf(angle * 1.35 / max_angle, -1.0, 1.0)

	# slowest speed required by any corner within braking distance
	var limit := 120.0
	var reach := 20.0 + speed * speed / 16.0
	var s := 6.0
	while s < reach:
		var k := absf(track.curvature[track.index_of(car.progress_s + s)])
		if k > 0.0012:
			var corner := sqrt(12.5 * skill / k)
			limit = minf(limit, sqrt(corner * corner + 2.0 * 9.5 * maxf(s - 6.0, 0.0)))
		s += 8.0
	# gentle catch-up keeps the field together
	var gap := player_progress - own_progress
	var pace := skill * (1.0 + clampf(gap / 900.0, -0.06, 0.09))
	limit *= pace
	car.throttle_input = 1.0 if speed < limit else 0.0
	car.brake_input = clampf((speed - limit) / 6.0, 0.0, 1.0) if speed > limit + 1.5 else 0.0
	car.nitro_input = limit > 85.0 and speed > 25.0 and gap > 40.0
	car.handbrake_input = false
	car.clutch_input = false
