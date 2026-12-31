extends RefCounted
## Intersection plates, zebra crossings, stop lines and corner pavements.

const Grid := preload("res://scripts/city/city_grid.gd")
const Network := preload("res://scripts/city/road_network.gd")

## adds quads to `streets`, `walks` and `paint`; returns one entry per junction
static func build(network, streets: Array, walks: Array, paint: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var half := Grid.STREET * 0.5
	var walk := Grid.SIDEWALK
	for key in network.nodes:
		var node: Vector2i = key
		var at := Grid.node_position(node)
		var arms: Array[Vector2i] = []
		streets.append(Grid.strip(at, Vector2.RIGHT, -half, half, -half, half))
		for dir in Network.DIRS:
			var ahead := Vector2(dir)
			if network.has_arm(node, dir):
				arms.append(dir)
				for k in range(6):
					var across := -half + 1.3 + k * 2.2
					paint.append(Grid.strip(at, ahead, half + 0.6, half + 3.4, across - 0.35, across + 0.35))
				paint.append(Grid.strip(at, ahead, half + 4.1, half + 4.5, 0.2, half - 0.4))
			else:
				# no street this way: the pavement runs straight past
				walks.append(Grid.strip(at, ahead, half, half + walk, -half, half))
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var corner: Vector2 = at + Vector2(sx, sz) * (half + walk * 0.5)
				walks.append(Grid.strip(corner, Vector2.RIGHT, -walk * 0.5, walk * 0.5, -walk * 0.5, walk * 0.5))
		var kind: String = ["end", "end", "corner", "tee", "cross"][arms.size()]
		if arms.size() == 2 and arms[0] == -arms[1]:
			kind = "through"
		out.append({"node": node, "position": at, "arms": arms, "kind": kind})
	return out
