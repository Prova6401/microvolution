class_name WaterBackground
extends ColorRect
## Fondale animato, usato dai menu e dal mondo di gioco. Interpola da solo tra biomi.

var cam := Vector2.ZERO
var zoom := 1.0
var brightness := 1.0
var drift := 8.0                  ## scorrimento automatico nei menu
var world_radius := 0.0
var _t := randf() * 100.0
var _now := {}
var _target := {}


func _init() -> void:
	material = ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/water.gdshader")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	if _target.is_empty():
		set_biomes([["surface", 1.0]], true)
	SettingsManager.changed.connect(func(_k: String) -> void: _settings())
	_settings()


func _settings() -> void:
	material.set_shader_parameter("quality", int(SettingsManager.read("q_water")))


## blend: [[id bioma, peso], ...]
func set_biomes(blend: Array, instant: bool = false) -> void:
	var mix := {"deep": Color(0, 0, 0), "mid": Color(0, 0, 0), "light": Color(0, 0, 0), "fog": Color(0, 0, 0), "caustics": 0.0, "rays": 0.0, "particles": 0.0, "floor": Color(0, 0, 0), "patch": Color(0, 0, 0), "floor_amt": 0.0}
	for b: Array in blend:
		var d: Dictionary = Catalog.biomes[b[0]]
		for key: String in mix:
			var value: Variant = d.get(key, "#8a9a7a" if mix[key] is Color else 0.0)
			mix[key] += (Color(value) if mix[key] is Color else float(value)) * float(b[1])
	_target = mix
	if instant or _now.is_empty():
		_now = mix.duplicate()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var still := UI.reduced_motion()
	_t += delta * (0.35 if still else 1.0)
	if drift > 0.0 and not still:
		cam.x += drift * delta
	var k := 1.0 - exp(-1.6 * delta)
	for key: String in _now:
		_now[key] = lerp(_now[key], _target[key], k)
		if key != "particles":
			material.set_shader_parameter({"floor": "floor_col", "patch": "patch_col"}.get(key, key), _now[key])
	material.set_shader_parameter("specks", _now.particles * (0.35 if SettingsManager.read("reduced_particles") else 1.0) * minf(float(SettingsManager.read("q_particles")), 1.2))
	material.set_shader_parameter("view", size)
	material.set_shader_parameter("cam", cam)
	material.set_shader_parameter("zoom", zoom)
	material.set_shader_parameter("t", _t)
	material.set_shader_parameter("brightness", brightness)
	material.set_shader_parameter("edge_radius", world_radius)
