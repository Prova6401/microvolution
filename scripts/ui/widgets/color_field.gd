class_name ColorField
extends VBoxContainer
## Selettore colore: quadrato saturazione/luminosità, tinta, valori RGB ed esadecimale.

signal picked(color: Color)
signal finished

var color := Color.WHITE
var _h := 0.0
var _s := 0.0
var _v := 1.0
var _square := Control.new()
var _hue: GlassSlider
var _hex: LineEdit
var _rgb: Array[GlassSlider] = []
var _swatch := ColorRect.new()
var _drag := false

static var _hue_tex: GradientTexture2D


func _init(c: Color = Color.WHITE) -> void:
	add_theme_constant_override("separation", 8)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _hue_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0, 0.167, 0.333, 0.5, 0.667, 0.833, 1])
		g.colors = PackedColorArray([Color.RED, Color.YELLOW, Color.GREEN, Color.CYAN, Color.BLUE, Color.MAGENTA, Color.RED])
		_hue_tex = GradientTexture2D.new()
		_hue_tex.gradient = g
		_hue_tex.width = 256
		_hue_tex.height = 4
	_square.custom_minimum_size = Vector2(0, 128)
	_square.focus_mode = Control.FOCUS_ALL
	_square.clip_contents = true
	_square.draw.connect(_draw_square)
	_square.gui_input.connect(_on_square)
	add_child(_square)
	_hue = GlassSlider.make(0, 1, 0, 0.002)
	_hue.track_texture = _hue_tex
	_hue.value_changed.connect(func(v: float) -> void:
		_h = v
		_emit())
	_hue.drag_ended.connect(finished.emit)
	add_child(_hue)
	for ch: String in ["R", "G", "B"]:
		var s := GlassSlider.make(0, 255, 0, 1)
		s.value_changed.connect(func(_x: float) -> void:
			set_color(Color8(int(_rgb[0].value), int(_rgb[1].value), int(_rgb[2].value)))
			picked.emit(color))
		s.drag_ended.connect(finished.emit)
		_rgb.append(s)
		add_child(UI.hbox(8, [UI.label(ch, "small", UI.MUTED), s]))
	_hex = UI.field("#RRGGBB")
	_hex.max_length = 7
	_hex.text_submitted.connect(_on_hex)
	_hex.focus_exited.connect(func() -> void: _on_hex(_hex.text))
	_swatch.custom_minimum_size = Vector2(48, 40)
	add_child(UI.hbox(8, [_swatch, _hex]))
	set_color(c)


func set_color(c: Color) -> void:
	color = Color(c.r, c.g, c.b)
	if c.s > 0.001 and c.v > 0.001:
		_h = c.h
	if c.v > 0.001:
		_s = c.s
	_v = c.v
	_sync()


func _sync() -> void:
	_hue.set_value(_h)
	for i in 3:
		_rgb[i].value = roundf(color[i] * 255.0)
		_rgb[i].queue_redraw()
	if not _hex.has_focus():
		_hex.text = "#" + color.to_html(false)
	_swatch.color = color
	_square.queue_redraw()


func _emit() -> void:
	color = Color.from_hsv(_h, _s, _v)
	_sync()
	picked.emit(color)


func _on_hex(text: String) -> void:
	var t := text.strip_edges().trim_prefix("#")
	if t.length() == 6 and t.is_valid_hex_number() and Color(t) != color:
		set_color(Color(t))
		picked.emit(color)
		finished.emit()


func _on_square(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_drag = e.pressed
		if not e.pressed:
			finished.emit()
	if (e is InputEventMouseButton and e.pressed) or (e is InputEventMouseMotion and _drag):
		_s = clampf(e.position.x / _square.size.x, 0.0, 1.0)
		_v = clampf(1.0 - e.position.y / _square.size.y, 0.0, 1.0)
		_emit()
		_square.accept_event()
	for pair: Array in [["ui_left", Vector2(-0.03, 0)], ["ui_right", Vector2(0.03, 0)], ["ui_up", Vector2(0, 0.03)], ["ui_down", Vector2(0, -0.03)]]:
		if e.is_action_pressed(pair[0], true) and e is not InputEventMouse:
			_s = clampf(_s + pair[1].x, 0.0, 1.0)
			_v = clampf(_v + pair[1].y, 0.0, 1.0)
			_emit()
			_square.accept_event()


func _draw_square() -> void:
	var r := Rect2(Vector2.ZERO, _square.size)
	var hue := Color.from_hsv(_h, 1, 1)
	_square.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, 0), r.end, Vector2(0, r.end.y)]), PackedColorArray([Color.WHITE, hue, hue, Color.WHITE]))
	_square.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, 0), r.end, Vector2(0, r.end.y)]), PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color.BLACK, Color.BLACK]))
	var p := Vector2(_s * r.size.x, (1.0 - _v) * r.size.y)
	_square.draw_circle(p, 9.0, Color(0, 0, 0, 0.5), false, 4.0, true)
	_square.draw_circle(p, 9.0, UI.ACCENT if _square.has_focus(true) else Color.WHITE, false, 2.0, true)
