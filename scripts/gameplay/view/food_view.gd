class_name FoodView
extends MultiMeshInstance2D
## Tutto il cibo visibile in un'unica chiamata di disegno. Gli slot liberi vengono riutilizzati.

const CAPACITY := 2600

var _slot := {}                        ## id cibo -> indice
var _free: PackedInt32Array = []
var _birth := {}                       ## slot in comparsa -> [id, tempo]
var _colors: Array[Color] = []
var _radii: PackedFloat32Array = []


func _init() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = WorldDecor.quad()
	mm.instance_count = CAPACITY
	multimesh = mm
	material = ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/food.gdshader")
	material.set_shader_parameter("glow", 0.45 if SettingsManager.read("reduced_glow") else 1.0)
	for i in range(CAPACITY - 1, -1, -1):
		_free.append(i)
		mm.set_instance_transform_2d(i, Transform2D(0.0, Vector2.ZERO, 0.0, Vector2.ZERO))
	for id in Catalog.food_ids:
		_colors.append(Color(Catalog.foods[id].color))
		_radii.append(float(Catalog.foods[id].radius))


func add(id: int, p: Vector2, type: int) -> void:
	if _free.is_empty() or _slot.has(id):
		return
	var i := _free[-1]
	_free.remove_at(_free.size() - 1)
	_slot[id] = i
	var r := _radii[type] * 1.75
	multimesh.set_instance_transform_2d(i, Transform2D(0.0, Vector2(r, r), 0.0, p))
	multimesh.set_instance_color(i, _colors[type])
	_birth[i] = [type, fmod(id * 0.6180339, 1.0), 0.0]
	multimesh.set_instance_custom_data(i, Color(type, _birth[i][1], 0.0, 0.0))


func remove(id: int) -> void:
	if not _slot.has(id):
		return
	var i: int = _slot[id]
	_slot.erase(id)
	_birth.erase(i)
	_free.append(i)
	multimesh.set_instance_transform_2d(i, Transform2D(0.0, Vector2.ZERO, 0.0, Vector2.ZERO))


## Chi è diventato immenso vede da lontanissimo: i bocconi si ingrandiscono un poco per restare riconoscibili.
func set_grow(k: float) -> void:
	material.set_shader_parameter("grow", k)


func color_of(type: int) -> Color:
	return _colors[type]


func _process(delta: float) -> void:
	for i: int in _birth.keys():
		var b: Array = _birth[i]
		b[2] = minf(b[2] + delta * 3.5, 1.0)
		multimesh.set_instance_custom_data(i, Color(b[0], b[1], 1.0 - pow(1.0 - b[2], 3.0), 0.0))
		if b[2] >= 1.0:
			_birth.erase(i)
