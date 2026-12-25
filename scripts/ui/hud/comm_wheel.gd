class_name CommWheel
extends Control
## Ruota dei messaggi rapidi del party: tieni premuto, punta, rilascia. Al tocco: tocca una voce.

signal chosen(kind: String)

const ITEMS := ["follow", "food", "attack", "evolve", "done", "retreat", "help", "danger"]

var stick: Callable
var sticky := false                    ## aperta con tocco o pulsante: si chiude con una scelta
var _index := -1
var _open := 0.0


func _init() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func open(p_sticky: bool) -> void:
	sticky = p_sticky
	mouse_filter = Control.MOUSE_FILTER_STOP if sticky else Control.MOUSE_FILTER_IGNORE
	_index = -1
	_open = 0.0 if not UI.reduced_motion() else 1.0
	visible = true
	AudioManager.ui("open")


func close(send: bool) -> void:
	if not visible:
		return
	visible = false
	if send and _index >= 0:
		chosen.emit(ITEMS[_index])


func _gui_input(e: InputEvent) -> void:
	if sticky and e is InputEventMouseButton and e.pressed:
		_aim(e.position - size * 0.5)
		close(true)
		accept_event()


func _aim(v: Vector2) -> void:
	var i := posmod(roundi((v.angle() + PI * 0.5) / TAU * ITEMS.size()), ITEMS.size()) if v.length() > 48.0 else -1
	if i != _index:
		_index = i
		if i >= 0:
			AudioManager.ui("hover")


func _process(delta: float) -> void:
	if not visible:
		return
	_open = minf(_open + delta * 7.0, 1.0)
	var s: Vector2 = stick.call()
	if s.length() > 0.4:
		_aim(s * 200.0)
	elif not sticky or DisplayServer.is_touchscreen_available() == false:
		_aim(get_local_mouse_position() - size * 0.5)
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var e := 1.0 - pow(1.0 - _open, 3.0)
	var r := 168.0 * e
	draw_circle(c, r + 62.0, Color(0.005, 0.05, 0.08, 0.62 * e))
	draw_arc(c, r + 62.0, 0, TAU, 80, Color(UI.ACCENT, 0.4 * e), 2.0, true)
	var font := UI.font("medium")
	var fs := UI.text_size("small")
	for i in ITEMS.size():
		var a := TAU * i / ITEMS.size() - PI * 0.5
		var p := c + Vector2.from_angle(a) * r
		var on := i == _index
		var color := WorldOverlay.ping_color(ITEMS[i])
		draw_circle(p, 34.0 if on else 28.0, Color(color.darkened(0.55), 0.95) if on else Color(0.02, 0.14, 0.19, 0.9))
		draw_arc(p, 34.0 if on else 28.0, 0, TAU, 40, Color(color, 1.0 if on else 0.55), 2.5 if on else 1.5, true)
		draw_texture_rect(UI.icon_texture(WorldOverlay.ping_icon(ITEMS[i])), Rect2(p - Vector2(14, 14), Vector2(28, 28)), false, UI.TEXT)
		var text := tr("PING_" + ITEMS[i].to_upper())
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(font, p + Vector2(-w * 0.5, 50), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0.05, 0.08, 0.8 * e))
		draw_string(font, p + Vector2(-w * 0.5, 50), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UI.TEXT, e))
	if _index < 0:
		var t := tr("WHEEL_HINT")
		var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, c + Vector2(-w * 0.5, 5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.muted())
