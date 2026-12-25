class_name TouchControls
extends Control
## Joystick e pulsanti multi-touch. In modalità modifica ogni elemento si trascina dove si preferisce.

signal acted(action: String)
signal edit_done

const DEFAULTS := {"joystick": Vector2(0.13, 0.74), "attack": Vector2(0.9, 0.8), "sprint": Vector2(0.785, 0.87), "ability_1": Vector2(0.81, 0.68), "ability_2": Vector2(0.875, 0.57), "ability_3": Vector2(0.95, 0.53), "wheel": Vector2(0.7, 0.92)}
const RADII := {"joystick": 78.0, "attack": 58.0, "sprint": 44.0, "ability_1": 40.0, "ability_2": 40.0, "ability_3": 40.0, "wheel": 32.0}

var client: GameClient
var direction := Vector2.ZERO
var held := {}
var editing := false
var party := false
var _fingers := {}                      ## dito -> elemento
var _stick_center := Vector2.INF
var _stick_pos := Vector2.ZERO
var _layout := {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(self)


func _ready() -> void:
	_layout = (SettingsManager.read("touch_layout") as Dictionary).duplicate()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		release()


func release() -> void:
	_fingers.clear()
	held.clear()
	direction = Vector2.ZERO
	_stick_center = Vector2.INF


func _spot(id: String) -> Vector2:
	var n: Vector2 = DEFAULTS[id]
	if _layout.has(id):
		n = Vector2(_layout[id][0], _layout[id][1])
	elif SettingsManager.read("left_handed"):
		n.x = 1.0 - n.x
	return n * size


func _radius(id: String) -> float:
	return RADII[id] * float(SettingsManager.read("touch_size"))


func _shown(id: String) -> bool:
	if editing or id == "joystick" or id == "attack" or id == "sprint":
		return true
	if id == "wheel":
		return party
	return client != null and client.my_stats != null and int(id.right(1)) <= client.my_stats.abilities.size()


func _hit(p: Vector2) -> String:
	for id: String in DEFAULTS:
		if id != "joystick" and _shown(id) and p.distance_to(_spot(id)) < _radius(id) * 1.25:
			return id
	var spot := _spot("joystick")
	if editing or SettingsManager.read("joystick") == "fixed":
		return "joystick" if p.distance_to(spot) < _radius("joystick") * (1.6 if not editing else 1.0) else ""
	return "joystick" if absf(p.x - spot.x) < size.x * 0.3 and p.y > size.y * 0.32 else ""


func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if editing and e is InputEventMouseButton and e.device != InputEvent.DEVICE_ID_EMULATION and e.button_index == MOUSE_BUTTON_LEFT:
		_touch(99, e.position, e.pressed)
	elif editing and e is InputEventMouseMotion and _fingers.has(99):
		_drag(99, e.position)
	elif e is InputEventScreenTouch:
		_touch(e.index, e.position, e.pressed)
	elif e is InputEventScreenDrag:
		_drag(e.index, e.position)


func _touch(finger: int, screen_pos: Vector2, down: bool) -> void:
	var p := (get_global_transform().affine_inverse() * screen_pos) as Vector2
	if down:
		var id := _hit(p)
		if id == "":
			return
		_fingers[finger] = id
		if editing:
			return
		if id == "joystick":
			_stick_center = _spot("joystick") if SettingsManager.read("joystick") == "fixed" else p
			_stick_pos = p
			_steer()
		else:
			held[id] = true
			if id.begins_with("ability") or id == "wheel":
				acted.emit(id)
	elif _fingers.has(finger):
		var id: String = _fingers[finger]
		_fingers.erase(finger)
		held.erase(id)
		if editing:
			SettingsManager.write("touch_layout", _layout.duplicate(true))
		elif id == "joystick":
			direction = Vector2.ZERO
			_stick_center = Vector2.INF
		elif id == "wheel":
			acted.emit("wheel_off")
	queue_redraw()


func _drag(finger: int, screen_pos: Vector2) -> void:
	if not _fingers.has(finger):
		return
	var p := (get_global_transform().affine_inverse() * screen_pos) as Vector2
	if editing:
		var q := (p / size).clamp(Vector2(0.05, 0.12), Vector2(0.95, 0.94))
		_layout[_fingers[finger]] = [q.x, q.y]
	elif _fingers[finger] == "joystick":
		_stick_pos = p
		_steer()
	queue_redraw()


func _steer() -> void:
	var reach := _radius("joystick") * 0.8
	var v := _stick_pos - _stick_center
	direction = Vector2.ZERO if v.length() < reach * 0.14 else v.normalized() * minf(v.length() / reach, 1.0)


func reset_layout() -> void:
	_layout.clear()
	SettingsManager.write("touch_layout", {})
	queue_redraw()


func _process(_d: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var alpha := 1.0 if editing else float(SettingsManager.read("touch_alpha"))
	var jr := _radius("joystick")
	var c := _stick_center if _stick_center != Vector2.INF else _spot("joystick")
	draw_circle(c, jr, Color(0.02, 0.13, 0.18, 0.42 * alpha))
	draw_arc(c, jr, 0, TAU, 64, Color(UI.ACCENT, 0.5 * alpha), 2.0, true)
	var knob := c + direction * jr * 0.62
	draw_circle(knob, jr * 0.42, Color(0.2, 0.62, 0.64, 0.75 * alpha))
	draw_arc(knob, jr * 0.42, 0, TAU, 40, Color(1, 1, 1, 0.55 * alpha), 2.0, true)
	for id: String in DEFAULTS:
		if id == "joystick" or not _shown(id):
			continue
		var p := _spot(id)
		var r := _radius(id)
		var icon_name: String = {"attack": "ab_bite", "sprint": "propulsion", "wheel": "chat"}.get(id, "ab_jet")
		var cd := 0.0
		if client and client.my_stats and id.begins_with("ability"):
			var slot := int(id.right(1)) - 1
			if slot < client.my_stats.abilities.size():
				var ab: String = client.my_stats.abilities[slot]
				icon_name = UI.ability_icon(ab)
				cd = client.my_cooldowns[slot + 1] / float(Catalog.abilities[ab].cooldown)
		var down := held.has(id)
		draw_circle(p, r * (0.95 if down else 1.0), Color(0.05, 0.36, 0.4, 0.8 * alpha) if down else Color(0.02, 0.14, 0.19, 0.62 * alpha))
		draw_arc(p, r, 0, TAU, 48, Color(UI.WARN if editing else UI.ACCENT, (0.4 if cd > 0.0 else 0.8) * alpha), 2.5, true)
		if cd > 0.0:
			draw_arc(p, r - 5.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(1.0 - cd, 0.0, 1.0), 40, Color(1, 1, 1, 0.7 * alpha), 4.0, true)
		var s := r * 0.95
		draw_texture_rect(UI.icon_texture(icon_name), Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(1, 1, 1, (0.4 if cd > 0.0 else 0.95) * alpha))
