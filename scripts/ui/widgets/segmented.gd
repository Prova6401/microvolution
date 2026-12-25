class_name Segmented
extends HBoxContainer
## Scelta esclusiva tra poche opzioni: [[valore, chiave testo, icona?], ...]

signal selected(value: Variant)

var value: Variant
var _buttons := {}


func _init(options: Array = [], current: Variant = null, compact: bool = false) -> void:
	add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	for o: Array in options:
		var b := UI.button(o[1], o[2] if o.size() > 2 else "")
		b.toggle_mode = true
		b.button_group = group
		if compact:
			b.set_padding(Vector4(14, 6, 14, 6))
		b.button_pressed = o[0] == current
		b.pressed.connect(func() -> void:
			value = o[0]
			selected.emit(o[0]))
		_buttons[o[0]] = b
		add_child(b)
	value = current


func select(v: Variant) -> void:
	value = v
	if _buttons.has(v):
		_buttons[v].button_pressed = true
