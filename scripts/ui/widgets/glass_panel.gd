class_name GlassPanel
extends PanelContainer
## Contenitore con materiale vetro. Aggiorna da solo la sagoma e il profilo di qualità.

var kind: UI.Glass
var radius := 26.0


func _init(p_kind: UI.Glass = UI.Glass.DEEP, padding: float = 24.0, p_radius: float = 26.0) -> void:
	kind = p_kind
	radius = p_radius
	material = UI.glass_material(kind, radius)
	set_padding(Vector4(padding, padding, padding, padding))
	resized.connect(_shape)


func _ready() -> void:
	SettingsManager.changed.connect(_on_setting)
	if UI.touch() and mouse_filter == Control.MOUSE_FILTER_STOP:
		mouse_filter = Control.MOUSE_FILTER_PASS
	_shape()


func set_padding(p: Vector4) -> void:
	add_theme_stylebox_override("panel", UI.glass_box(p))


func set_kind(k: UI.Glass) -> void:
	kind = k
	UI.style_glass(material, k)


func set_accent(c: Color, amount: float) -> void:
	material.set_shader_parameter("accent", c)
	material.set_shader_parameter("active_mix", amount)


func _on_setting(key: String) -> void:
	if key in ["quality", "q_glass", "high_contrast"]:
		UI.style_glass(material, kind)


func _shape() -> void:
	material.set_shader_parameter("rect_size", size)
	material.set_shader_parameter("radius", minf(radius, minf(size.x, size.y) * 0.5))
