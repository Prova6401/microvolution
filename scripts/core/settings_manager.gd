extends Node
## Impostazioni persistenti, profili di qualità e comandi rimappabili.

signal changed(key: String)

const PATH := "user://settings.cfg"
const DEFAULTS := {
	"language": "", "backend_url": "", "region": "", "room_code": "", "room_coop": true, "upnp": true, "open_game": true, "lan_asked": false,
	"vol_master": 0.85, "vol_music": 0.6, "vol_ambience": 0.7, "vol_sfx": 0.8, "vol_ui": 0.7, "mute_unfocused": true,
	"quality": "auto", "q_particles": 1.0, "q_water": 2, "q_glass": 2, "q_creatures": 1.0, "q_flora": 1.0, "render_scale": 1.0, "fps_cap": 0, "vsync": true, "window": "windowed",
	"text_scale": 1.0, "hud_scale": 1.0, "high_contrast": false, "reduced_motion": false, "reduced_particles": false, "reduced_glow": false, "color_mode": "default",
	"move_mode": "cursor", "invert_y": false, "deadzone": 0.18, "aim_smooth": 0.0, "shake": 1.0, "zoom": 1.0, "vibration": true,
	"touch": "auto", "joystick": "dynamic", "touch_size": 1.0, "touch_alpha": 0.8, "touch_spots": {}, "left_handed": false, "auto_attack": false,
	"show_names": true, "show_minimap": true, "show_fps": false, "show_tips": true, "bindings": {}, "muted": [], "tutorial_done": false, "hints": [], "intro_seen": false, "palettes": [],
}
## Ogni profilo imposta gli stessi parametri che il profilo Personalizzato espone uno per uno.
const QUALITY := {
	"low": {"q_particles": 0.3, "q_water": 0, "q_glass": 0, "q_creatures": 0.0, "q_flora": 0.45, "render_scale": 0.75},
	"medium": {"q_particles": 0.6, "q_water": 1, "q_glass": 1, "q_creatures": 0.6, "q_flora": 0.75, "render_scale": 1.0},
	"high": {"q_particles": 1.0, "q_water": 2, "q_glass": 2, "q_creatures": 1.0, "q_flora": 1.0, "render_scale": 1.0},
	"ultra": {"q_particles": 1.6, "q_water": 3, "q_glass": 2, "q_creatures": 1.0, "q_flora": 1.3, "render_scale": 1.0},
}
## azione -> [tasto/mouse predefinito, pulsante controller]
const ACTIONS := {
	"move_up": [KEY_W, -1], "move_down": [KEY_S, -1], "move_left": [KEY_A, -1], "move_right": [KEY_D, -1],
	"sprint": [KEY_SPACE, JOY_BUTTON_A], "attack": [-MOUSE_BUTTON_LEFT, JOY_BUTTON_X], "ability_1": [KEY_Q, JOY_BUTTON_LEFT_SHOULDER], "ability_2": [KEY_E, JOY_BUTTON_RIGHT_SHOULDER], "ability_3": [KEY_R, JOY_BUTTON_Y],
	"interact": [KEY_F, JOY_BUTTON_B], "map": [KEY_M, JOY_BUTTON_BACK], "missions": [KEY_J, JOY_BUTTON_DPAD_UP], "party": [KEY_P, JOY_BUTTON_DPAD_LEFT], "genome": [KEY_G, -1], "wheel": [KEY_C, JOY_BUTTON_DPAD_DOWN],
	"leaderboard": [KEY_TAB, JOY_BUTTON_DPAD_RIGHT], "pause": [KEY_ESCAPE, JOY_BUTTON_START], "accept": [KEY_Y, JOY_BUTTON_RIGHT_STICK], "decline": [KEY_N, JOY_BUTTON_LEFT_STICK], "debug": [KEY_F3, -1],
}

var values := {}
var persist := true                     ## i test lo disattivano
var pretend := {}                       ## solo prove: schermo di un telefono, {"points": altezza in punti, "safe": [sinistra, sopra, destra, sotto]}
var _dirty := false
var _resolved_quality := ""


func _ready() -> void:
	values = DEFAULTS.duplicate(true)
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for key: String in DEFAULTS:
			var v: Variant = cfg.get_value("settings", key, DEFAULTS[key])
			if typeof(v) == typeof(DEFAULTS[key]) or (v is float and DEFAULTS[key] is int) or (v is int and DEFAULTS[key] is float):
				values[key] = v
	if values.backend_url == "http://127.0.0.1:24570":
		values.backend_url = ""      # vecchio valore predefinito: a quell'indirizzo non c'è mai stato un servizio per i giocatori
	_resolved_quality = values.quality if values.quality != "auto" else _guess_quality()
	if QUALITY.has(_resolved_quality):
		for key: String in QUALITY[_resolved_quality]:
			values[key] = QUALITY[_resolved_quality][key]
	for action: String in ACTIONS:
		InputMap.add_action(action, 0.4)
		_bind(action)
	_apply_window()
	apply_scale.call_deferred()
	get_tree().root.size_changed.connect(apply_scale)
	if OS.has_feature("mobile"):      # girando il telefono la tacca passa dall'altra parte senza che cambi la misura
		var t := Timer.new()
		t.wait_time = 1.0
		t.autostart = true
		t.timeout.connect(_read_safe)
		add_child(t)



func read(key: String) -> Variant:
	return values[key]


func quality_name() -> String:
	return _resolved_quality


func write(key: String, value: Variant) -> void:
	if values.get(key) == value:
		return
	values[key] = value
	if key == "quality":
		_resolved_quality = value if value != "auto" else _guess_quality()
		if QUALITY.has(_resolved_quality):
			for k: String in QUALITY[_resolved_quality]:
				values[k] = QUALITY[_resolved_quality][k]
	elif key.begins_with("q_") or key == "render_scale":
		values.quality = "custom"
		_resolved_quality = "custom"
	if key in ["fps_cap", "vsync", "window"]:
		_apply_window()
	if key in ["quality", "render_scale", "touch"]:
		apply_scale()
	changed.emit(key)
	if not _dirty:
		_dirty = true
		_save_soon.call_deferred()


func _save_soon() -> void:
	await get_tree().create_timer(0.6).timeout
	save()


func save() -> void:
	_dirty = false
	if not persist:
		return
	var cfg := ConfigFile.new()
	for key: String in values:
		cfg.set_value("settings", key, values[key])
	cfg.save(PATH)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED] and _dirty:
		save()


func reset_group(keys: Array) -> void:
	for key: String in keys:
		write(key, DEFAULTS[key])


func _guess_quality() -> String:
	if OS.has_feature("web"):      # il browser non dice quanti processori ci sono
		return "low" if uses_touch() else "medium"
	if OS.has_feature("mobile"):
		return "medium" if OS.get_processor_count() >= 8 else "low"
	return "high" if OS.get_processor_count() >= 6 else "medium"


func _apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	Engine.max_fps = int(values.fps_cap)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)
	if OS.has_feature("pc") and not OS.get_cmdline_args().has("--resolution"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if values.window == "fullscreen" else DisplayServer.WINDOW_MODE_WINDOWED)


## Risoluzione interna ridotta per i dispositivi deboli. Con il tocco conta la grandezza vera dello schermo:
## un pulsante deve essere largo quanto un dito su un telefono da cinque pollici come su un tablet.
func apply_scale() -> void:
	UI.TOUCH = 54.0 if uses_touch() else 48.0
	if DisplayServer.get_name() == "headless":
		return
	var root := get_tree().root
	var s := clampf(float(values.render_scale), 0.5, 1.0)
	var k := 1.0
	if uses_touch():
		var px := _window()
		var aspect := maxf(px.x / px.y, 1.0)
		k = 900.0 / _height(px) if aspect >= 16.0 / 9.0 else 1600.0 / (aspect * _height(px))
	var mode := Window.CONTENT_SCALE_MODE_CANVAS_ITEMS if s > 0.99 else Window.CONTENT_SCALE_MODE_VIEWPORT
	var base := Vector2i(Vector2(1600, 900) * s)
	if root.content_scale_mode != mode:
		root.content_scale_mode = mode
	if root.content_scale_size != base:
		root.content_scale_size = base
	if not is_equal_approx(root.content_scale_factor, s * k):
		root.content_scale_factor = s * k
	_read_safe()


static func _window() -> Vector2:
	return Vector2(DisplayServer.window_get_size()).max(Vector2.ONE)


## Altezza dello schermo in unità dell'interfaccia: 1,18 per ogni punto, cioè circa un sessantesimo di pollice.
func _height(px: Vector2) -> float:
	var points := px.y * (96.0 if OS.has_feature("web") else 160.0) / maxf(DisplayServer.screen_get_dpi(), 72.0)
	return clampf(float(pretend.get("points", points)) * 1.18, 420.0, 760.0)


## Bordi coperti dalla tacca, dal foro della fotocamera, dagli angoli tondi o dalla barra in basso.
func _read_safe() -> void:
	var out := Vector4.ZERO
	var px := _window()
	var unit := _height(px) / px.y
	var system := str(pretend.get("system", "ios" if OS.has_feature("ios") else "android"))
	if pretend.has("safe"):
		var e: Array = pretend.safe
		out = safe_edges(Vector4(e[0], e[1], e[2], e[3]), px.x / px.y, system) * 1.18
	elif OS.has_feature("mobile") and not OS.has_feature("web") and uses_touch():
		var said := Vector4.ZERO
		var r := DisplayServer.get_display_safe_area()
		if r.size.x > 0 and r.size.y > 0:
			said = Vector4(r.position.x, r.position.y, px.x - r.end.x, px.y - r.end.y).max(Vector4.ZERO)
		for hole: Rect2 in DisplayServer.get_display_cutouts():
			if hole.size.x <= 0.0 or hole.size.x > px.x * 0.3:
				continue
			if hole.get_center().x < px.x * 0.2:
				said.x = maxf(said.x, hole.end.x)
			elif hole.get_center().x > px.x * 0.8:
				said.z = maxf(said.z, px.x - hole.position.x)
		out = safe_edges(said * unit / 1.18, px.x / px.y, system) * 1.18
	if not out.is_equal_approx(UI.safe):
		UI.safe = out
		for c: Node in get_tree().get_nodes_in_group("safe_area"):
			UI.fit_safe(c)


## Bordi da rispettare, in punti (sinistra, sopra, destra, sotto), partendo da ciò che dichiara il telefono. Non basta da solo:
## su iPhone il motore può rispondere "nessun bordo" anche con la Dynamic Island. Uno schermo così allungato ha sempre una
## tacca, un foro o almeno gli angoli tondi.
static func safe_edges(said: Vector4, aspect: float, system: String) -> Vector4:
	if aspect < 1.9:
		return said.max(Vector4(0, 0, 0, 20)) if system == "ios" and aspect < 1.7 else said      # iPad: la barra in basso
	if system == "ios":
		return said.max(Vector4(0, 0, 0, 21)) if minf(said.x, said.z) >= 40.0 else Vector4(62, maxf(said.y, 0.0), 62, 21)
	if maxf(said.x, said.z) < 8.0:
		return said.max(Vector4(42, 0, 42, 0))      # foro non dichiarato: non si sa da che parte sia
	return Vector4(maxf(said.x + (6.0 if said.x > 8.0 else 0.0), 18.0), said.y, maxf(said.z + (6.0 if said.z > 8.0 else 0.0), 18.0), said.w)


func uses_touch() -> bool:
	return values.touch == "on" or (values.touch == "auto" and (OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
			or OS.has_feature("web_macos") and DisplayServer.is_touchscreen_available()))      # un iPad si presenta come Mac


# --- comandi ----------------------------------------------------------------------

## Codice tastiera positivo, pulsante mouse negativo.
func binding(action: String, pad: bool = false) -> int:
	var custom: Array = values.bindings.get(action, [])
	return int(custom[1 if pad else 0]) if custom.size() == 2 else int(ACTIONS[action][1 if pad else 0])


func rebind(action: String, code: int, pad: bool = false) -> String:
	for other: String in ACTIONS:
		if other != action and binding(other, pad) == code:
			return other      # conflitto: l'interfaccia lo segnala
	var b: Dictionary = values.bindings.duplicate()
	b[action] = [binding(action) if pad else code, code if pad else binding(action, true)]
	write("bindings", b)
	_bind(action)
	return ""


func reset_bindings() -> void:
	write("bindings", {})
	for action: String in ACTIONS:
		_bind(action)


func _bind(action: String) -> void:
	InputMap.action_erase_events(action)
	var code := binding(action)
	if code > 0:
		var k := InputEventKey.new()
		k.physical_keycode = code
		InputMap.action_add_event(action, k)
	elif code < 0:
		var m := InputEventMouseButton.new()
		m.button_index = -code
		InputMap.action_add_event(action, m)
	var pad := binding(action, true)
	if pad >= 0:
		var j := InputEventJoypadButton.new()
		j.button_index = pad
		InputMap.action_add_event(action, j)


func key_label(action: String, pad: bool = false) -> String:
	var code := binding(action, pad)
	if pad:
		return ["A", "B", "X", "Y", "Back", "Home", "Start", "L3", "R3", "LB", "RB", "D-Up", "D-Down", "D-Left", "D-Right"][code] if code >= 0 and code < 15 else "—"
	if code < 0:
		return {1: "Mouse L", 2: "Mouse R", 3: "Mouse M"}.get(-code, "Mouse %d" % -code)
	return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(code) if DisplayServer.get_name() not in ["headless", "web"] else code)
