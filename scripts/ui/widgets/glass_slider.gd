class_name GlassSlider
extends Control
## Cursore orizzontale con area di trascinamento ampia, tastiera, controller e doppio clic per il valore iniziale.

signal value_changed(value: float)
signal drag_ended

var min_value := 0.0
var max_value := 1.0
var step := 0.01
var value := 0.0
var default_value := 0.0
var centered := false             ## riempie dal centro (valori negativi e positivi)
var track_texture: Texture2D      ## es. spettro dei colori
var _drag := false


static func make(lo: float, hi: float, v: float, p_step: float = 0.01) -> GlassSlider:
	var s := GlassSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = p_step
	s.value = v
	s.default_value = v
	s.centered = lo < 0.0 and hi > 0.0
	return s


func _init() -> void:
	custom_minimum_size = Vector2(120, 34)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	focus_mode = Control.FOCUS_ALL
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func set_value(v: float, emit: bool = false) -> void:
	v = clampf(snappedf(v, step), min_value, max_value)
	if is_equal_approx(v, value):
		return
	value = v
	queue_redraw()
	if emit:
		value_changed.emit(value)


func _x(v: float) -> float:
	return remap(v, min_value, max_value, 11.0, size.x - 11.0)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			grab_focus(true)
			if e.double_click:
				set_value(default_value, true)
				drag_ended.emit()
			else:
				_drag = true
				set_value(remap(e.position.x, 11.0, size.x - 11.0, min_value, max_value), true)
		elif _drag:
			_drag = false
			drag_ended.emit()
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		set_value(remap(e.position.x, 11.0, size.x - 11.0, min_value, max_value), true)
		accept_event()
	elif e.is_action_pressed("ui_left", true) or e.is_action_pressed("ui_right", true):
		var dir := -1.0 if e.is_action_pressed("ui_left", true) else 1.0
		set_value(value + dir * maxf(step, (max_value - min_value) / 40.0), true)
		drag_ended.emit()
		accept_event()


func _draw() -> void:
	var y := size.y * 0.5
	var r := Rect2(5, y - 4, size.x - 10, 8)
	if track_texture:
		draw_style_box(UI.box(Color(0, 0, 0, 0.4), 6), r.grow(2))
		draw_texture_rect(track_texture, r, false)
	else:
		draw_style_box(UI.box(Color(0.35, 0.7, 0.8, 0.2), 4), r)
		var from := _x(clampf(0.0, min_value, max_value)) if centered else 5.0
		var to := _x(value)
		draw_style_box(UI.box(Color(UI.ACCENT, 0.85), 4), Rect2(minf(from, to), y - 4, absf(to - from), 8))
	var p := Vector2(_x(value), y)
	if has_focus(true):
		draw_arc(p, 14.5, 0, TAU, 32, UI.ACCENT, 2.0, true)
	draw_circle(p, 11.0, Color(0, 0.05, 0.08, 0.5), true, -1.0, true)
	draw_circle(p, 9.5, UI.TEXT, true, -1.0, true)
	draw_circle(p, 4.0, Color(UI.ACCENT.darkened(0.35)), true, -1.0, true)
