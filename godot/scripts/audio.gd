extends Node
## All sounds and the music are synthesised at start-up into looping buffers.

const RATE := 22050

var enabled := true
var music_on := true
var _streams := {}
var _players := {}
var _oneshots: Array[AudioStreamPlayer] = []
var _next := 0

func _ready() -> void:
	_streams.engine = _engine_loop(55.0)
	_streams.whine = _engine_loop(165.0)
	_streams.skid = _noise_loop(1.0, 0.55, 1350.0)
	_streams.wind = _noise_loop(1.5, 0.06, 0.0)
	_streams.water = _noise_loop(1.0, 0.25, 0.0)
	_streams.nitro = _noise_loop(1.0, 0.16, 90.0)
	_streams.beep = _tone(660.0, 0.16)
	_streams.go = _tone(990.0, 0.42)
	_streams.shift = _burst(0.07, 0.3)
	_streams.hit = _burst(0.3, 0.1)
	_streams.splash = _burst(0.55, 0.45)
	_streams.coin = _tone(1320.0, 0.2)
	_streams.music = _music()
	for key in ["engine", "whine", "skid", "wind", "water", "nitro", "music"]:
		var player := AudioStreamPlayer.new()
		player.stream = _streams[key]
		player.volume_db = -60.0
		add_child(player)
		_players[key] = player
	for i in range(5):
		var player := AudioStreamPlayer.new()
		add_child(player)
		_oneshots.append(player)

func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = samples.size()
	return wav

## firing pulses plus harmonics; a whole number of cycles keeps the loop seamless
func _engine_loop(base: float) -> AudioStreamWAV:
	var n := RATE
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / RATE
		var p := TAU * base * t
		var v := sin(p) * 0.5 + sin(p * 2.0 + 0.6) * 0.34 + sin(p * 3.0 + 1.1) * 0.2 + sin(p * 0.5) * 0.3 + sin(p * 6.0) * 0.08
		v *= 0.78 + 0.22 * sin(p * 4.0)
		out[i] = tanh(v * 1.7) * 0.6
	return _wav(out, true)

func _noise_loop(seconds: float, smooth: float, tone: float) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(tone) + int(smooth * 1000.0)
	var v := 0.0
	for i in range(n):
		v += (rng.randf_range(-1.0, 1.0) - v) * smooth
		var s := v
		if tone > 0.0:
			s = v * 0.6 + sin(TAU * tone * i / RATE + v * 2.0) * 0.28
		var edge := minf(1.0, minf(i, n - 1 - i) / 600.0)
		out[i] = s * 0.8 * edge
	return _wav(out, true)

func _tone(frequency: float, seconds: float) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / RATE
		out[i] = (sin(TAU * frequency * t) + sin(TAU * frequency * 2.0 * t) * 0.3) * 0.4 * minf(1.0, (n - i) / 2000.0) * minf(1.0, i / 100.0)
	return _wav(out, false)

func _burst(seconds: float, smooth: float) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = n
	var v := 0.0
	for i in range(n):
		v += (rng.randf_range(-1.0, 1.0) - v) * smooth
		out[i] = v * pow(1.0 - float(i) / n, 2.0) * 0.9
	return _wav(out, false)

## a four-bar synth loop: kick, hat, bass line and an arpeggio
func _music() -> AudioStreamWAV:
	var beat := 60.0 / 128.0
	var n := int(beat * 16.0 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var roots := [55.0, 43.65, 65.41, 49.0]
	var steps := [1.0, 1.5, 2.0, 2.4, 3.0, 2.4, 2.0, 1.5]
	var rng := RandomNumberGenerator.new()
	rng.seed = 128
	for i in range(n):
		var t := float(i) / RATE
		var b := t / beat
		var root: float = roots[int(b / 4.0) % 4]
		var in_beat := fposmod(b, 1.0) * beat
		var kick := sin(TAU * (48.0 + 90.0 * exp(-in_beat * 30.0)) * in_beat) * exp(-in_beat * 9.0)
		var hat := rng.randf_range(-1.0, 1.0) * exp(-fposmod(b + 0.5, 1.0) * beat * 55.0) * 0.22
		var eighth := fposmod(b * 2.0, 1.0)
		var bass := signf(sin(TAU * root * t)) * 0.16 * (1.0 - eighth * 0.7)
		var note: float = root * 4.0 * steps[int(b * 4.0) % 8]
		var arp := sin(TAU * note * t) * exp(-fposmod(b * 4.0, 1.0) * 3.5) * 0.11
		out[i] = (kick * 0.55 + hat + bass + arp) * 0.75
	return _wav(out, true)

func _loop(key: String, level: float, pitch := 1.0) -> void:
	var player: AudioStreamPlayer = _players[key]
	var audible := level > 0.01
	if audible and not player.playing:
		player.play()
	elif not audible and player.playing:
		player.stop()
	if audible:
		player.volume_db = linear_to_db(level)
		player.pitch_scale = clampf(pitch, 0.05, 4.0)

func play(key: String, level := 1.0) -> void:
	if not enabled:
		return
	var player := _oneshots[_next]
	_next = (_next + 1) % _oneshots.size()
	player.stream = _streams[key]
	player.volume_db = linear_to_db(level)
	player.play()

func drive(car, throttle: float) -> void:
	if not enabled or car == null:
		silence()
		return
	var rpm: float = car.rpm
	_loop("engine", 0.3 + 0.45 * throttle, rpm / 2300.0)
	_loop("whine", 0.04 + 0.16 * throttle * (rpm / 8000.0), rpm / 4200.0)
	_loop("skid", 0.45 if car.drifting and car.grounded > 1 else 0.0, 0.85 + minf(car.speed / 120.0, 0.4))
	_loop("wind", clampf(car.speed / 90.0, 0.0, 1.0) * 0.55)
	_loop("water", 0.6 if car.surface == "water" and car.speed > 4.0 else 0.0)
	_loop("nitro", 0.6 if car.nitro_active else 0.0, 1.3)

func silence() -> void:
	for key in ["engine", "whine", "skid", "wind", "water", "nitro"]:
		_loop(key, 0.0)

func music(level: float) -> void:
	_loop("music", level if music_on and enabled else 0.0)
