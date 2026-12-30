extends RefCounted
## The one coordinate system of the city. Street centre lines lie on multiples
## of BLOCK, so any world position maps straight to a block and a street.
## Vector2(x, y) here always means the world's (x, z).

const BLOCK := 88.0
const HALF := 8             # blocks from the centre to the edge of the city
const STREET := 14.0        # kerb to kerb
const SIDEWALK := 3.5
const GROUND := -0.12       # the flat land under the city
const STREET_Y := -0.06
const PAINT_Y := -0.045
const WALK_Y := 0.09
const CHUNK := 264.0        # three blocks: the unit of culling
const MARGIN := 2.6         # streets stop this far outside the race road

static func node_position(node: Vector2i) -> Vector2:
	return Vector2(node) * BLOCK

static func block_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / BLOCK), floori(p.y / BLOCK))

## the land a block owns, without the streets and sidewalks around it
static func block_interior(block: Vector2i) -> Rect2:
	var pad := STREET * 0.5 + SIDEWALK
	return Rect2(Vector2(block) * BLOCK + Vector2(pad, pad), Vector2.ONE * (BLOCK - pad * 2.0))

static func chunk_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CHUNK), floori(z / CHUNK))

## four corners of a rectangle running along `dir` from `origin`, `from`..`to`
## metres ahead and `near`..`far` metres to the side
static func strip(origin: Vector2, dir: Vector2, from: float, to: float, near: float, far: float) -> PackedVector2Array:
	var side := Vector2(-dir.y, dir.x)
	return PackedVector2Array([
		origin + dir * from + side * near, origin + dir * to + side * near,
		origin + dir * to + side * far, origin + dir * from + side * far])
