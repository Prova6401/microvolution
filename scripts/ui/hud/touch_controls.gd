class_name TouchControls
extends Control
## Comandi per i pollici: bolle d'acqua. A sinistra la leva nasce dove si appoggia il dito e lo segue; a destra il morso,
## grande, con scatto e abilità ad arco attorno. Il liquido dentro ogni bolla dice quanto manca: l'energia per lo scatto,
## la ricarica per il resto. In modalità modifica ogni elemento si trascina dove si preferisce.

signal acted(action: String)

const STICK := Vector2(126, -112)      ## leva a riposo, dall'angolo in basso a sinistra
const BITE := Vector2(-84, -82)        ## morso, dall'angolo in basso a destra
const ARC := 132.0                     ## distanza dei tasti minori dal morso
const RADII := {"joystick": 72.0, "attack": 62.0, "sprint": 43.0, "ability_1": 37.0, "ability_2": 37.0, "ability_3": 37.0, "wheel": 27.0}

var client: GameClient
var direction := Vector2.ZERO
var held := {}
var editing := false
var party := false
var blocked := Callable()               ## punto occupato da un pulsante dell'interfaccia: il tocco è suo
var _fingers := {}                      ## dito -> elemento
var _stick_center := Vector2.INF
var _stick_pos := Vector2.ZERO
var _layout := {}
var _bubbles := {}                     ## elemento -> bolla
var _stick: HudBubble
var _knob: HudBubble
var _arrow := Control.new()            ## verso della leva, disegnato sopra
var _rest := 0.0                       ## 0 = leva a riposo, 1 = in uso


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.inset(self)


func _ready() -> void:
	_layout = (SettingsManager.read("touch_spots") as Dictionary).duplicate()
	_stick = HudBubble.new(_radius("joystick"), HudBubble.COLORS.glass)
	_stick.hollow = 0.55
	_stick.level = 0.0
	_stick.bursts = false
	_knob = HudBubble.new(_radius("joystick") * 0.44, HudBubble.COLORS.glass)
	_knob.bursts = false
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.draw.connect(_draw_arrow)
	add_child(_stick)
	add_child(_arrow)
	add_child(_knob)
	for id: String in RADII:
		if id != "joystick":
			var b := HudBubble.new(_radius(id), HudBubble.COLORS.get(id, UI.ACCENT), {"attack": "jaws", "sprint": "dash", "wheel": "chat"}.get(id, "b_jet"))
			b.icon_size = 1.0
			_bubbles[id] = b
			add_child(b)
	_dress()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		release()


func release() -> void:
	_fingers.clear()
	held.clear()
	direction = Vector2.ZERO
	_stick_center = Vector2.INF


func _spot(id: String) -> Vector2:
	if _layout.has(id):
		return Vector2(_layout[id][0], _layout[id][1]) * size
	var k := float(SettingsManager.read("touch_size"))
	var at := BITE
	match id:
		"joystick":
			at = STICK
		"sprint", "ability_1", "ability_2", "ability_3":
			at = BITE + Vector2.from_angle(deg_to_rad(176.0 + 38.0 * ["sprint", "ability_1", "ability_2", "ability_3"].find(id))) * ARC
		"wheel":
			at = BITE + Vector2(-ARC - 82.0, 28.0)
	at *= k
	var p := Vector2(at.x if at.x > 0.0 else size.x + at.x, size.y + at.y)
	if SettingsManager.read("left_handed"):
		p.x = size.x - p.x
	return p


func _radius(id: String) -> float:
	return RADII[id] * float(SettingsManager.read("touch_size"))


func _shown(id: String) -> bool:
	if editing or id == "joystick" or id == "attack" or id == "sprint":
		return true
	if id == "wheel":
		return party
	return client != null and client.my_stats != null and int(id.right(1)) <= client.my_stats.abilities.size()


## Tra due tasti vicini vince quello il cui bordo è più vicino al dito.
func _hit(p: Vector2) -> String:
	var best := ""
	var near := 16.0
	for id: String in RADII:
		if id != "joystick" and _shown(id):
			var d := p.distance_to(_spot(id)) - _radius(id)
			if d < near:
				near = d
				best = id
	if best != "":
		return best
	var spot := _spot("joystick")
	if editing or SettingsManager.read("joystick") == "fixed":
		return "joystick" if p.distance_to(spot) < _radius("joystick") * (1.6 if not editing else 1.0) else ""
	var mine := p.x < size.x * 0.5 if spot.x < size.x * 0.5 else p.x > size.x * 0.5
	return "joystick" if mine and p.y > size.y * 0.2 else ""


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
		if blocked.is_valid() and not editing and blocked.call(screen_pos):
			return
		var id := _hit(p)
		if id == "" or (id == "joystick" and _fingers.values().has("joystick")):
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
			if SettingsManager.read("vibration") and OS.has_feature("mobile"):
				Input.vibrate_handheld(14)
			if id.begins_with("ability") or id == "wheel":
				acted.emit(id)
	elif _fingers.has(finger):
		var id: String = _fingers[finger]
		_fingers.erase(finger)
		held.erase(id)
		if editing:
			SettingsManager.write("touch_spots", _layout.duplicate(true))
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
	if v.length() > reach * 1.35 and SettingsManager.read("joystick") != "fixed":
		_stick_center = _stick_pos - v.normalized() * reach * 1.35      # la leva segue il pollice: per invertire basta poco
		v = _stick_pos - _stick_center
	direction = Vector2.ZERO if v.length() < reach * 0.12 else v.normalized() * minf(v.length() / reach, 1.0)


func reset_layout() -> void:
	_layout.clear()
	SettingsManager.write("touch_spots", {})
	queue_redraw()


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_dress(delta)


## Posizione, colore e contenuto di ogni bolla.
func _dress(delta: float = 1.0) -> void:
	var alpha := 1.0 if editing else float(SettingsManager.read("touch_alpha"))
	var active := _stick_center != Vector2.INF
	var c := _stick_center if active else _spot("joystick")
	var jr := _radius("joystick")
	_rest = move_toward(_rest, 1.0 if active or editing else 0.0, delta * 6.0)
	_stick.radius = jr
	_stick.strength = alpha * lerpf(0.62, 1.0, _rest)
	_stick.put(c)
	_knob.radius = jr * 0.44
	_knob.strength = alpha * lerpf(0.75, 1.0, _rest)
	_knob.glow = 0.35 * direction.length()
	_knob.down = active
	_knob.put(c + direction * jr * 0.6)
	_arrow.position = c
	_arrow.queue_redraw()
	for id: String in _bubbles:
		var b: HudBubble = _bubbles[id]
		b.visible = _shown(id)
		if not b.visible:
			continue
		b.radius = _radius(id)
		b.put(_spot(id))
		b.down = held.has(id)
		b.strength = sqrt(alpha)
		if client and client.my_stats and id != "wheel":
			AbilityBar.dress(b, id, client)


## Verso della leva: un arco di luce sul bordo. A riposo quattro punte discrete dicono che si può muovere.
func _draw_arrow() -> void:
	var alpha := (1.0 if editing else float(SettingsManager.read("touch_alpha")))
	var jr := _radius("joystick")
	for i in 4:
		var d := Vector2.from_angle(PI * 0.5 * i)
		var side := d.orthogonal() * 5.5
		_arrow.draw_polyline(PackedVector2Array([d * (jr - 15.0) + side, d * (jr - 9.5), d * (jr - 15.0) - side]), Color(1, 1, 1, 0.34 * alpha * (1.0 - _rest * 0.6)), 2.6, true)
	var push := direction.length()
	if push > 0.05:
		var a := direction.angle()
		for k in 3:      # più strati, sempre più stretti: luce che sfuma ai lati
			var half := lerpf(0.62, 0.2, k / 2.0)
			_arrow.draw_arc(Vector2.ZERO, jr + 1.0, a - half, a + half, 24, Color(HudBubble.COLORS.glass.lightened(0.35), (0.2 + 0.22 * k) * push * alpha), 5.0, true)
	if editing:
		for id: String in _bubbles:
			if _shown(id):
				_arrow.draw_arc(_spot(id) - _arrow.position, _radius(id) + 8.0, 0, TAU, 48, Color(UI.WARN, 0.9), 2.0, true)
		_arrow.draw_arc(Vector2.ZERO, jr + 8.0, 0, TAU, 56, Color(UI.WARN, 0.9), 2.0, true)
