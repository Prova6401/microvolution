class_name GlassToggle
extends Button
## Interruttore a capsula.

var _t := 0.0


func _init() -> void:
	toggle_mode = true
	custom_minimum_size = Vector2(58, 34)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for s: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(s, StyleBoxEmpty.new())
	pressed.connect(func() -> void: AudioManager.ui("press"))


func _ready() -> void:
	_t = 1.0 if button_pressed else 0.0
	if UI.touch():
		mouse_filter = Control.MOUSE_FILTER_PASS
		custom_minimum_size = Vector2(72, UI.TOUCH)


func _process(delta: float) -> void:
	var target := 1.0 if button_pressed else 0.0
	if absf(_t - target) > 0.003:
		_t = target if UI.reduced_motion() else lerpf(_t, target, 1.0 - exp(-18.0 * delta))
		queue_redraw()


func _draw() -> void:
	var k := 1.25 if UI.touch() else 1.0
	draw_set_transform(Vector2(0, size.y * 0.5 * (1.0 - k)), 0.0, Vector2(k, k))
	var r := Rect2(2, size.y * 0.5 - 14, 54, 28)
	draw_style_box(UI.box(Color(0.1, 0.3, 0.38, 0.6).lerp(Color(UI.ACCENT.darkened(0.3), 0.95), _t), 14, Color(0.6, 0.95, 1, 0.3), 1), r)
	if has_focus(true):
		draw_style_box(UI.box(Color.TRANSPARENT, 17, UI.ACCENT, 2), r.grow(3))
	draw_circle(Vector2(16.0 + 26.0 * _t, size.y * 0.5), 10.0, UI.TEXT if not disabled else UI.FAINT, true, -1.0, true)
