class_name GlassButton
extends Button
## Pulsante di vetro: icona e testo opzionali, stati animati, focus visibile da tastiera e controller.

var kind := "normal"
var radius := UI.CAPSULE
var row: HBoxContainer
var caption: Label
var glyph: TextureRect
var _state := {"hover": 0.0, "press": 0.0, "focus": 0.0, "on": 0.0}
var _pad := Vector4(20, 10, 22, 10)


func setup(p_text: String, icon_name: String = "", p_kind: String = "normal") -> void:
	kind = p_kind
	row = UI.hbox(10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_name != "":
		glyph = UI.icon(icon_name, 22)
		row.add_child(glyph)
	if p_text != "":
		caption = UI.label(p_text, "body")
		caption.add_theme_font_override("font", UI.font("medium"))
		caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(caption)
	else:
		_pad = Vector4(10, 10, 10, 10)
	add_child(row)
	row.minimum_size_changed.connect(_fit)
	_restyle()


func _ready() -> void:
	if row == null:
		setup("")
	focus_mode = Control.FOCUS_ALL
	if UI.touch():
		mouse_filter = Control.MOUSE_FILTER_PASS      # la lista che lo contiene deve poter scorrere partendo da qui
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	resized.connect(_layout)
	SettingsManager.changed.connect(_on_setting)
	button_down.connect(func() -> void: AudioManager.ui("press"))
	mouse_entered.connect(func() -> void:
		if not disabled and not UI.touch():
			AudioManager.ui("hover"))
	_fit()
	_layout()


## Pulsante a colonna: icona sopra il testo, oppure contenuto personalizzato.
func set_content(content: Control, padding: Vector4 = Vector4(14, 12, 14, 12), p_radius: float = UI.R_MEDIUM) -> void:
	UI.clear(row)
	caption = null
	glyph = null
	_pad = padding
	radius = p_radius
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.expand(content, true)
	row.add_child(content)
	_fit()
	_layout()


func set_padding(p: Vector4) -> void:
	_pad = p
	_fit()


func set_text_key(t: String) -> void:
	if caption:
		caption.text = t


func set_icon_name(n: String) -> void:
	if glyph:
		glyph.texture = UI.icon_texture(n)


func _restyle() -> void:
	material = UI.glass_material(UI.Glass.ACTIVE if kind == "primary" else UI.Glass.CLEAR, radius)
	if kind == "ghost":
		material.set_shader_parameter("tint", Color(0.05, 0.2, 0.27, 0.1))
		material.set_shader_parameter("shadow", 0.0)
		material.set_shader_parameter("edge", 0.35)
	if kind == "danger":
		material.set_shader_parameter("accent", UI.bad())
		material.set_shader_parameter("active_mix", 0.55)
	var b := UI.glass_box(Vector4.ZERO)
	for s: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(s, b)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_layout()


func _on_setting(key: String) -> void:
	if key in ["quality", "q_glass", "high_contrast"]:
		_restyle()


func _fit() -> void:
	if row == null:
		return
	var m := row.get_combined_minimum_size()
	var want := Vector2(m.x + _pad.x + _pad.z, maxf(m.y + _pad.y + _pad.w, UI.TOUCH if caption or glyph else 0.0))
	custom_minimum_size = Vector2(maxf(want.x, get_meta("min_w", 0.0)), maxf(want.y, get_meta("min_h", 0.0)))


func min_size(w: float, h: float = 0.0) -> GlassButton:
	set_meta("min_w", w)
	set_meta("min_h", h)
	_fit()
	return self


func _layout() -> void:
	if row == null or material == null:
		return
	row.position = Vector2(_pad.x, _pad.y)
	row.size = size - Vector2(_pad.x + _pad.z, _pad.y + _pad.w)
	material.set_shader_parameter("rect_size", size)
	material.set_shader_parameter("radius", minf(radius, minf(size.x, size.y) * 0.5))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var k := 1.0 if UI.reduced_motion() else 1.0 - exp(-16.0 * delta)
	var target := {"hover": 1.0 if is_hovered() and not disabled and not UI.touch() else 0.0, "press": 1.0 if is_pressed() and not toggle_mode else 0.0, "focus": 1.0 if has_focus(true) else 0.0, "on": 1.0 if toggle_mode and button_pressed else 0.0}
	var moved := false
	for key: String in _state:
		if absf(_state[key] - target[key]) > 0.002:
			_state[key] = lerpf(_state[key], target[key], k)
			moved = true
			if key != "on" or toggle_mode:
				material.set_shader_parameter({"hover": "hover", "press": "press", "focus": "focus", "on": "active_mix"}[key], _state[key])
			if key == "on" and kind == "ghost":
				material.set_shader_parameter("tint", Color(0.05, 0.2, 0.27, 0.1).lerp(Color(0.08, 0.46, 0.5, 0.75), _state.on))
				material.set_shader_parameter("edge", 0.35 + 0.65 * _state.on)
	if moved and not UI.reduced_motion():
		pivot_offset = size * 0.5
		scale = Vector2.ONE * (1.0 - (0.05 if UI.touch() else 0.025) * _state.press)
	var a := 0.42 if disabled else 1.0
	if row.modulate.a != a:
		row.modulate.a = a
		material.set_shader_parameter("dim", 0.6 if disabled else 0.0)
