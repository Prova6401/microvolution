class_name Meter
extends Control
## Barra animata con valore di confronto opzionale (statistiche dell'editor, vita, energia, XP).

var value := 0.0
var compare := -1.0
var color := UI.ACCENT
var thickness := 8.0
var _shown := 0.0


static func make(v: float, c: Color = UI.ACCENT, h: float = 8.0) -> Meter:
	var m := Meter.new()
	m.value = v
	m._shown = v
	m.color = c
	m.thickness = h
	m.custom_minimum_size = Vector2(60, h + 4)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return m


func _process(delta: float) -> void:
	if absf(_shown - value) > 0.0015:
		_shown = value if UI.reduced_motion() else lerpf(_shown, value, 1.0 - exp(-10.0 * delta))
		queue_redraw()


func set_compare(v: float) -> void:
	compare = v
	queue_redraw()


func _draw() -> void:
	var y := (size.y - thickness) * 0.5
	var r := thickness * 0.5
	draw_style_box(UI.box(Color(0.0, 0.07, 0.1, 0.65), r), Rect2(0, y, size.x, thickness))
	var w := clampf(_shown, 0.0, 1.0) * size.x
	if compare >= 0.0 and absf(compare - value) > 0.004:
		var c := clampf(compare, 0.0, 1.0) * size.x
		if c < w:
			draw_style_box(UI.box(UI.good(), r), Rect2(0, y, maxf(w, thickness), thickness))
			w = c
		else:
			draw_style_box(UI.box(Color(UI.bad(), 0.7), r), Rect2(0, y, maxf(c, thickness), thickness))
	if w > 0.5:
		draw_style_box(UI.box(color, r), Rect2(0, y, maxf(w, thickness), thickness))
		draw_style_box(UI.box(Color(1, 1, 1, 0.22), r * 0.5), Rect2(r, y + 1.5, maxf(w - thickness, 0.0), thickness * 0.3))
