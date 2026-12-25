class_name SpatialHash
extends RefCounted
## Griglia uniforme ricostruita a ogni tick per le query di prossimità tra creature.

var cell := 320.0
var _cells := {}


func clear() -> void:
	_cells.clear()


func insert(p: Vector2, item: SimCreature) -> void:
	var key := Vector2i(floori(p.x / cell), floori(p.y / cell))
	var list: Variant = _cells.get(key)
	if list == null:
		_cells[key] = [item]
	else:
		list.append(item)


func query(p: Vector2, r: float) -> Array:
	var out := []
	var x0 := floori((p.x - r) / cell)
	var x1 := floori((p.x + r) / cell)
	var y0 := floori((p.y - r) / cell)
	var y1 := floori((p.y + r) / cell)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var list: Variant = _cells.get(Vector2i(x, y))
			if list != null:
				out.append_array(list)
	return out
