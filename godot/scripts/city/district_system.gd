extends RefCounted
## Splits the city into four districts by where a block lies.

const Grid := preload("res://scripts/city/city_grid.gd")

## split: lots per block side; height: range in metres; inset: gap inside a lot
const DISTRICTS := {
	"downtown": {"label": "وسط المدينة", "style": 0, "split": 1, "height": Vector2(44.0, 108.0), "inset": Vector2(6.0, 14.0)},
	"neon": {"label": "حي النيون", "style": 1, "split": 2, "height": Vector2(18.0, 46.0), "inset": Vector2(1.5, 4.0)},
	"residential": {"label": "الحي السكني", "style": 2, "split": 2, "height": Vector2(11.0, 27.0), "inset": Vector2(2.5, 5.0)},
	"industrial": {"label": "المنطقة الصناعية", "style": 3, "split": 1, "height": Vector2(7.0, 13.0), "inset": Vector2(3.0, 9.0)},
}

static func of_block(block: Vector2i) -> String:
	var centre := (Vector2(block) + Vector2(0.5, 0.5)) * Grid.BLOCK
	if centre.length() < 250.0:
		return "downtown"
	if centre.y > absf(centre.x) * 0.8 and centre.length() > 430.0:
		return "industrial"
	if centre.x < -absf(centre.y) * 0.8:
		return "residential"
	return "neon"
