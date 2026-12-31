extends Camera3D
## Chase, close and bonnet views, with speed-dependent field of view and shake.

const VIEWS := [[6.4, 2.1, 62.0], [4.8, 1.45, 66.0], [0.0, 0.0, 74.0]]

var view := 0
var target
var terrain
var _heading := Vector3.FORWARD
var _shake := 0.0
var _noise := FastNoiseLite.new()
var _time := 0.0

func _ready() -> void:
	near = 0.2
	far = 2600.0
	_noise.frequency = 6.0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func follow(car, ground) -> void:
	target = car
	terrain = ground
	if car:
		_heading = -car.global_transform.basis.z
		_place(1.0)

func next_view() -> void:
	view = (view + 1) % VIEWS.size()
	if target:
		_place(1.0)

func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)

func _process(delta: float) -> void:
	if target:
		_place(delta)

func _place(delta: float) -> void:
	_time += delta
	var xf: Transform3D = target.get_global_transform_interpolated()
	var forward := -xf.basis.z
	var velocity: Vector3 = target.linear_velocity
	var speed := velocity.length()
	var wanted := forward
	if speed > 7.0 and velocity.dot(forward) > 0.0:
		# in a drift the camera looks between the nose and the direction of travel
		wanted = forward.lerp(velocity / speed, 0.55)
	wanted.y *= 0.5
	_heading = _heading.lerp(wanted.normalized(), minf(1.0, delta * 5.5)).normalized()
	var spec: Array = VIEWS[view]
	var eye: Vector3
	var look: Vector3
	if view == 2:
		eye = xf * Vector3(0, 0.66, -0.55)
		look = eye + forward * 10.0
	else:
		eye = xf.origin - _heading * float(spec[0]) + Vector3(0, spec[1], 0)
		look = xf.origin + _heading * 5.0 + Vector3(0, 0.55, 0)
		if terrain:
			eye.y = maxf(eye.y, terrain.height_at(eye.x, eye.z) + 0.6)
	_shake = maxf(0.0, _shake - delta * 1.6)
	var trembling := _shake + (0.035 if target.nitro_active else 0.0) + clampf((speed - 60.0) / 900.0, 0.0, 0.025)
	if trembling > 0.0:
		eye += Vector3(_noise.get_noise_1d(_time * 9.0), _noise.get_noise_1d(_time * 9.0 + 50.0), 0) * trembling * 0.6
	look_at_from_position(eye, look, Vector3.UP)
	var wide: float = float(spec[2]) + clampf(speed / 85.0, 0.0, 1.0) * 14.0 + (7.0 if target.nitro_active else 0.0)
	fov = lerpf(fov, wide, minf(1.0, delta * 5.0))
