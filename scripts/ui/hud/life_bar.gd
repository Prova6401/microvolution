class_name LifeBar
extends Meter
## Barra piena di liquido: quando si perde qualcosa, il pezzo perso resta chiaro un istante e poi scivola via.

var _ghost := 1.0
var _wait := 0.0


static func create(c: Color, h: float) -> LifeBar:
	var m := LifeBar.new()
	m.value = 1.0
	m._shown = 1.0
	m.color = c
	m.thickness = h
	m.custom_minimum_size = Vector2(60, h + 2)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return m


func _process(delta: float) -> void:
	super(delta)
	if value < _ghost - 0.004:
		_wait += delta
		if _wait > 0.45:
			_ghost = move_toward(_ghost, value, delta * 0.9)
			queue_redraw()
	else:
		_ghost = value
		_wait = 0.0


func _draw() -> void:
	var y := (size.y - thickness) * 0.5
	var r := thickness * 0.5
	draw_style_box(UI.box(Color(0.0, 0.045, 0.075, 0.62), r, Color(1, 1, 1, 0.2), 1), Rect2(0, y, size.x, thickness))
	var inner := Rect2(2, y + 2, size.x - 4, thickness - 4)
	var ir := inner.size.y * 0.5
	if _ghost > _shown + 0.005:
		draw_style_box(UI.box(Color(1, 1, 1, 0.75), ir), Rect2(inner.position, Vector2(maxf(inner.size.x * clampf(_ghost, 0.0, 1.0), inner.size.y), inner.size.y)))
	var w := inner.size.x * clampf(_shown, 0.0, 1.0)
	if w < 0.5:
		return
	w = maxf(w, inner.size.y)
	draw_style_box(UI.box(color.darkened(0.28), ir), Rect2(inner.position, Vector2(w, inner.size.y)))
	draw_style_box(UI.box(color, ir * 0.9), Rect2(inner.position, Vector2(w, inner.size.y * 0.68)))
	draw_style_box(UI.box(Color(1, 1, 1, 0.42), ir * 0.4), Rect2(inner.position + Vector2(ir * 0.8, inner.size.y * 0.14), Vector2(maxf(w - ir * 1.6, 1.0), maxf(inner.size.y * 0.2, 1.0))))
