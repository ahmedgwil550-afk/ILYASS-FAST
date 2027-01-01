extends RefCounted
## Procedural PBR textures: albedo with height in alpha, and a normal map with
## roughness in alpha. Everything comes from seamless noise, so no image files.

const SIZE := 256

## big/fine/cell are height weights, strength drives the normal map
const KINDS := {
	"snow": {"c1": Color(0.78, 0.82, 0.9), "c2": Color(0.97, 0.98, 1.0), "r": 0.62, "rv": 0.45, "big": 0.8, "fine": 0.2, "cell": 0.0, "ripple": 0.0, "freq": 0.012, "strength": 3.0},
	"ice": {"c1": Color(0.34, 0.55, 0.68), "c2": Color(0.72, 0.86, 0.93), "r": 0.07, "rv": 0.35, "big": 0.3, "fine": 0.05, "cell": 0.65, "ripple": 0.0, "freq": 0.018, "strength": 1.1},
	"rock": {"c1": Color(0.17, 0.17, 0.18), "c2": Color(0.5, 0.47, 0.44), "r": 0.82, "rv": 0.3, "big": 0.5, "fine": 0.15, "cell": 0.35, "ripple": 0.0, "freq": 0.02, "strength": 7.0},
	"redrock": {"c1": Color(0.36, 0.13, 0.07), "c2": Color(0.78, 0.43, 0.22), "r": 0.84, "rv": 0.25, "big": 0.45, "fine": 0.15, "cell": 0.2, "ripple": 0.2, "freq": 0.018, "strength": 6.0},
	"sand": {"c1": Color(0.72, 0.53, 0.32), "c2": Color(0.93, 0.77, 0.52), "r": 0.9, "rv": 0.2, "big": 0.25, "fine": 0.25, "cell": 0.0, "ripple": 0.5, "freq": 0.012, "strength": 3.4},
	"beach": {"c1": Color(0.79, 0.68, 0.49), "c2": Color(0.96, 0.89, 0.72), "r": 0.88, "rv": 0.25, "big": 0.35, "fine": 0.4, "cell": 0.0, "ripple": 0.25, "freq": 0.016, "strength": 2.6},
	"grass": {"c1": Color(0.07, 0.17, 0.03), "c2": Color(0.34, 0.5, 0.12), "r": 0.86, "rv": 0.2, "big": 0.35, "fine": 0.65, "cell": 0.0, "ripple": 0.0, "freq": 0.03, "strength": 5.0},
	"dirt": {"c1": Color(0.19, 0.13, 0.08), "c2": Color(0.46, 0.35, 0.23), "r": 0.88, "rv": 0.3, "big": 0.45, "fine": 0.35, "cell": 0.2, "ripple": 0.0, "freq": 0.025, "strength": 5.0},
	"gravel": {"c1": Color(0.24, 0.22, 0.2), "c2": Color(0.62, 0.59, 0.55), "r": 0.85, "rv": 0.3, "big": 0.1, "fine": 0.2, "cell": 0.7, "ripple": 0.0, "freq": 0.07, "strength": 6.0},
	"asphalt": {"c1": Color(0.035, 0.036, 0.04), "c2": Color(0.17, 0.17, 0.175), "r": 0.72, "rv": 0.5, "big": 0.15, "fine": 0.55, "cell": 0.3, "ripple": 0.0, "freq": 0.09, "strength": 3.0},
	# the race road gets twice the detail of the ground around it
	"tarmac": {"c1": Color(0.035, 0.036, 0.04), "c2": Color(0.17, 0.17, 0.175), "r": 0.72, "rv": 0.5, "big": 0.15, "fine": 0.55, "cell": 0.3, "ripple": 0.0, "freq": 0.09, "strength": 3.0, "size": 512},
	"concrete": {"c1": Color(0.15, 0.15, 0.17), "c2": Color(0.36, 0.36, 0.38), "r": 0.7, "rv": 0.45, "big": 0.5, "fine": 0.3, "cell": 0.2, "ripple": 0.0, "freq": 0.02, "strength": 2.0},
	"bark": {"c1": Color(0.07, 0.045, 0.03), "c2": Color(0.36, 0.27, 0.18), "r": 0.9, "rv": 0.15, "big": 0.25, "fine": 0.15, "cell": 0.6, "ripple": 0.0, "freq": 0.035, "strength": 9.0},
}

static var _cache := {}

static func pbr(kind: String) -> Dictionary:
	if _cache.has(kind):
		return _cache[kind]
	var k: Dictionary = KINDS[kind]
	var seed_value := kind.hash() & 0xffff
	var side: int = k.get("size", SIZE)
	# frequencies are per pixel: scale them so features keep their size
	var freq: float = float(k.freq) * SIZE / side
	var big := _noise(seed_value, freq, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 4, side)
	# the grain stays one texel wide, so a bigger texture is a finer one
	var fine := _noise(seed_value + 1, float(k.freq) * 7.0, FastNoiseLite.TYPE_VALUE, 3, side)
	var cell := _noise(seed_value + 2, freq * 2.5, FastNoiseLite.TYPE_CELLULAR, 1, side)
	var tone := _noise(seed_value + 3, freq * 0.8, FastNoiseLite.TYPE_PERLIN, 3, side)
	var n := side * side
	var height := PackedFloat32Array()
	height.resize(n)
	var wb: float = k.big
	var wf: float = k.fine
	var wc: float = k.cell
	var wr: float = k.ripple
	for i in range(n):
		var h := (big[i] * wb + fine[i] * wf + cell[i] * wc) / 255.0
		if wr > 0.0:
			var x := float(i % side) / side
			h += wr * (0.5 + 0.5 * sin(TAU * x * 9.0 + big[i] / 255.0 * 7.0))
		height[i] = h
	var albedo := PackedByteArray()
	albedo.resize(n * 4)
	var normal := PackedByteArray()
	normal.resize(n * 4)
	var c1: Color = k.c1
	var c2: Color = k.c2
	var rough: float = k.r
	var rough_var: float = k.rv
	var strength: float = k.strength
	for y in range(side):
		for x in range(side):
			var i := y * side + x
			var h := height[i]
			var t := clampf(h * 0.65 + tone[i] / 255.0 * 0.7 - 0.18, 0.0, 1.0)
			var grain := (fine[i] / 255.0 - 0.5) * 0.16
			# cavities are darker: baked ambient occlusion
			var ao := clampf(0.62 + h * 0.62, 0.55, 1.0)
			var j := i * 4
			albedo[j] = int(clampf((lerpf(c1.r, c2.r, t) + grain) * ao, 0.0, 1.0) * 255.0)
			albedo[j + 1] = int(clampf((lerpf(c1.g, c2.g, t) + grain) * ao, 0.0, 1.0) * 255.0)
			albedo[j + 2] = int(clampf((lerpf(c1.b, c2.b, t) + grain) * ao, 0.0, 1.0) * 255.0)
			albedo[j + 3] = int(clampf(h, 0.0, 1.0) * 255.0)
			var dx := height[y * side + (x + 1) % side] - height[y * side + (x + side - 1) % side]
			var dy := height[((y + 1) % side) * side + x] - height[((y + side - 1) % side) * side + x]
			var nv := Vector3(-dx * strength, dy * strength, 1.0).normalized()
			normal[j] = int((nv.x * 0.5 + 0.5) * 255.0)
			normal[j + 1] = int((nv.y * 0.5 + 0.5) * 255.0)
			normal[j + 2] = int((nv.z * 0.5 + 0.5) * 255.0)
			var rv := rough + (tone[i] / 255.0 - 0.5) * rough_var
			normal[j + 3] = int(clampf(rv, 0.02, 1.0) * 255.0)
	var out := {"albedo": _texture(albedo, false, side), "normal": _texture(normal, true, side)}
	_cache[kind] = out
	return out

static func _noise(seed_value: int, frequency: float, type: int, octaves: int, side := SIZE) -> PackedByteArray:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = type
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	if type == FastNoiseLite.TYPE_CELLULAR:
		noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var img := noise.get_seamless_image(side, side)
	img.convert(Image.FORMAT_L8)
	return img.get_data()

static func _texture(data: PackedByteArray, is_normal: bool, side := SIZE) -> ImageTexture:
	var img := Image.create_from_data(side, side, false, Image.FORMAT_RGBA8, data)
	img.generate_mipmaps(is_normal)
	return ImageTexture.create_from_image(img)

## soft round sprite for dust, smoke and spray
static func puff() -> ImageTexture:
	if _cache.has("puff"):
		return _cache.puff
	var noise := _noise(99, 0.02, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 4)
	var data := PackedByteArray()
	data.resize(SIZE * SIZE * 4)
	for y in range(SIZE):
		for x in range(SIZE):
			var i := y * SIZE + x
			var d := Vector2(x - SIZE * 0.5, y - SIZE * 0.5).length() / (SIZE * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (0.35 + noise[i] / 255.0)
			data[i * 4] = 255
			data[i * 4 + 1] = 255
			data[i * 4 + 2] = 255
			data[i * 4 + 3] = int(clampf(a * 1.4, 0.0, 1.0) * 255.0)
	_cache.puff = _texture(data, false)
	return _cache.puff
