class_name FoodField
extends RefCounted
## Alimenti in struttura ad array, indicizzati a celle. Le celle sono anche l'unità di
## interest management: il server invia il contenuto di una cella quando entra in vista.

const CELL := 300.0

var pos := PackedVector2Array()
var type := PackedByteArray()
var value := PackedFloat32Array()
var alive := PackedByteArray()
var source := PackedInt32Array()      ## carcassa da cui viene il pezzo (vedi Carcasses), 0 = nessuna
var count := 0
var cells := {}                       ## Vector2i -> PackedInt32Array di id
var added: Array[int] = []            ## modifiche dall'ultimo flush, per la rete
var removed: Array[Vector3i] = []     ## (id, cella.x, cella.y)
var _free: Array[int] = []


static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


func add(p: Vector2, type_index: int, amount: float = 1.0) -> int:
	var id: int
	if _free.is_empty():
		id = pos.size()
		if id >= 65535:
			return -1
		pos.append(p)
		type.append(type_index)
		value.append(amount)
		alive.append(1)
		source.append(0)
	else:
		id = _free.pop_back()
		pos[id] = p
		type[id] = type_index
		value[id] = amount
		alive[id] = 1
		source[id] = 0
	var key := cell_of(p)
	if not cells.has(key):
		cells[key] = PackedInt32Array()
	cells[key].append(id)
	count += 1
	added.append(id)
	return id


func remove(id: int) -> void:
	if alive[id] == 0:
		return
	alive[id] = 0
	count -= 1
	var key := cell_of(pos[id])
	var list: PackedInt32Array = cells[key]
	list.remove_at(list.find(id))
	cells[key] = list
	removed.append(Vector3i(id, key.x, key.y))


## Rende riutilizzabili gli id rimossi: va chiamato dopo aver comunicato le rimozioni ai client.
func flush() -> void:
	for r in removed:
		_free.append(r.x)
	added.clear()
	removed.clear()


func ids_near(p: Vector2, r: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for y in range(floori((p.y - r) / CELL), floori((p.y + r) / CELL) + 1):
		for x in range(floori((p.x - r) / CELL), floori((p.x + r) / CELL) + 1):
			var list: Variant = cells.get(Vector2i(x, y))
			if list != null:
				out.append_array(list)
	return out
