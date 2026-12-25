class_name PlayerControls
extends Node
## Unifica mouse, tastiera, controller e touch in direzione, scatto e azioni.

signal acted(action: String)
signal device_changed(device: String)

const ONE_SHOT := ["ability_1", "ability_2", "ability_3", "interact", "map", "missions", "party", "leaderboard", "pause", "debug"]

var client: GameClient
var touch: TouchControls
var to_screen: Callable
var body_px := 24.0                    ## raggio della creatura in pixel, per la zona morta del cursore
var enabled := false
var device := "mouse"
var moved := false                     ## usato dal tutorial
var _attacking := false
var _keys_drive := false
var _mouse_travel := 0.0
var _smooth := Vector2.ZERO


func _set_device(d: String) -> void:
	if d != device:
		device = d
		device_changed.emit(d)


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		_set_device("touch")
	elif e.device == InputEvent.DEVICE_ID_EMULATION:
		return
	elif e is InputEventMouseMotion:
		_mouse_travel += e.relative.length()
		if _mouse_travel > 24.0:
			_mouse_travel = 0.0
			_keys_drive = false
			_set_device("mouse")
	elif e is InputEventKey:
		if device != "mouse":
			_set_device("mouse")
	elif e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		_set_device("pad")
	if e.is_action_released("attack"):
		_attacking = false


func _unhandled_input(e: InputEvent) -> void:
	if e.device == InputEvent.DEVICE_ID_EMULATION or e.is_echo():
		return
	if e.is_action_pressed("attack") and enabled:
		_attacking = true
		get_viewport().set_input_as_handled()
		return
	if e.is_action_pressed("wheel"):
		acted.emit("wheel")
	elif e.is_action_released("wheel"):
		acted.emit("wheel_off")
	for a: String in ONE_SHOT:
		if e.is_action_pressed(a):
			acted.emit(a)
			get_viewport().set_input_as_handled()
			return


func stick() -> Vector2:
	var v := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	var dead := float(SettingsManager.read("deadzone"))
	return Vector2.ZERO if v.length() < dead else v.normalized() * inverse_lerp(dead, 1.0, minf(v.length(), 1.0))


func update(delta: float) -> void:
	if client == null:
		return
	if not enabled:
		client.input_dir = Vector2.ZERO
		client.input_sprint = false
		_attacking = false
		return
	var dir := Vector2.ZERO
	var sprint := Input.is_action_pressed("sprint")
	var keys := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if touch and touch.visible and device == "touch":
		dir = touch.direction
		sprint = sprint or touch.held.has("sprint")
		if touch.held.has("attack"):
			client.attack()
	elif device == "pad":
		dir = stick()
		sprint = sprint or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.4
		if Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.4:
			client.attack()
	elif keys != Vector2.ZERO or _keys_drive or SettingsManager.read("move_mode") == "keys":
		_keys_drive = true
		dir = keys
	else:
		var rel: Vector2 = get_viewport().get_mouse_position() - to_screen.call(client.render_pos)
		var near := clampf(body_px * 0.7, 14.0, 70.0)
		dir = rel.normalized() * clampf((rel.length() - near) / 90.0, 0.0, 1.0)
	if _attacking:
		client.attack()
	_smooth = _smooth.lerp(dir, 1.0 - exp(-24.0 * delta)) if device != "mouse" else dir
	client.input_dir = _smooth
	client.input_sprint = sprint
	if dir.length() > 0.3:
		moved = true


func vibrate(strength: float, seconds: float) -> void:
	if not SettingsManager.read("vibration"):
		return
	if device == "pad":
		Input.start_joy_vibration(0, strength * 0.5, strength, seconds)
	elif device == "touch" and OS.has_feature("mobile"):
		Input.vibrate_handheld(roundi(seconds * 1000.0 * clampf(strength, 0.2, 1.0)))
