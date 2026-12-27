class_name TouchScroll
extends ScrollContainer
## Elenco che si trascina col dito anche quando il dito parte da un pulsante, con lo slancio al rilascio.
## Il pulsante sotto il dito non scatta se si è trascinato. Con il mouse resta un normale elenco con la rotella.

const SLOP := 10.0                     ## sotto questa distanza è un tocco, non un trascinamento

var _from := Vector2.INF
var _at := Vector2.ZERO
var _origin := Vector2.ZERO
var _speed := Vector2.ZERO
var _dragging := false
var _stamp := 0
var _float := Vector2.ZERO             ## posizione esatta durante lo slancio: gli elenchi si spostano a unità intere


func _finger(e: InputEvent) -> bool:
	return UI.touch() or e.device == InputEvent.DEVICE_ID_EMULATION


func _axis(v: Vector2) -> Vector2:
	return Vector2(v.x if horizontal_scroll_mode != SCROLL_MODE_DISABLED else 0.0, v.y if vertical_scroll_mode != SCROLL_MODE_DISABLED else 0.0)


func _gui_input(e: InputEvent) -> void:
	if not e is InputEventMouse or not _finger(e):
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_from = e.position
			_at = e.position
			_origin = Vector2(scroll_horizontal, scroll_vertical)
			_speed = Vector2.ZERO
			_dragging = false
		else:
			_from = Vector2.INF
			if Time.get_ticks_msec() - _stamp > 90:
				_speed = Vector2.ZERO      # il dito si era fermato prima di alzarsi
		accept_event()
	elif e is InputEventMouseMotion and _from != Vector2.INF:
		if not e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_from = Vector2.INF
			return
		var d: Vector2 = e.position - _from
		var along := _axis(d)
		if not _dragging and along.length() > SLOP and along.length() >= (d - along).length():
			_dragging = true
			_from = e.position
			d = Vector2.ZERO
			propagate_notification(NOTIFICATION_SCROLL_BEGIN)
		if _dragging:
			var now := Time.get_ticks_msec()
			_speed = _speed.lerp(_axis(_at - e.position) / maxf((now - _stamp) * 0.001, 0.004), 0.5)
			_stamp = now
			_go(_origin - _axis(d))
		_at = e.position
		accept_event()


func _go(p: Vector2) -> void:
	if horizontal_scroll_mode != SCROLL_MODE_DISABLED:
		scroll_horizontal = roundi(p.x)
	if vertical_scroll_mode != SCROLL_MODE_DISABLED:
		scroll_vertical = roundi(p.y)


func _process(delta: float) -> void:
	if _from != Vector2.INF or _speed.length() < 20.0:
		return
	var before := Vector2(scroll_horizontal, scroll_vertical)
	if _float.distance_to(before) > 2.0:
		_float = before      # arrivati in fondo, o appena lasciato il dito
	_float += _speed * delta
	_go(_float)
	_speed *= exp(-3.6 * delta)
