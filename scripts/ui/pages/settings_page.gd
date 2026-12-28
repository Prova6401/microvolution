extends MenuPage
## Impostazioni: audio, grafica, comandi, accessibilità, generali. Usata anche dalla pausa in partita.

const TABS := [["audio", "SET_AUDIO"], ["video", "SET_VIDEO"], ["controls", "SET_CONTROLS"], ["access", "SET_ACCESS"], ["general", "SET_GENERAL"]]
const GROUPS := {
	"audio": ["vol_master", "vol_music", "vol_ambience", "vol_sfx", "vol_ui", "mute_unfocused"],
	"video": ["quality", "window", "vsync", "fps_cap", "shake"],
	"controls": ["move_mode", "deadzone", "aim_smooth", "zoom", "vibration", "touch", "joystick", "auto_attack", "touch_size", "touch_alpha", "touch_spots", "left_handed"],
	"access": ["text_scale", "hud_scale", "high_contrast", "reduced_motion", "reduced_particles", "reduced_glow", "color_mode"],
	"general": ["show_names", "show_minimap", "show_fps", "show_tips", "open_game", "upnp"],
}

static var tab := "audio"

var _listening := []


func build() -> void:
	var seg := Segmented.new(TABS, tab, menu == null or menu.compact)
	seg.selected.connect(func(v: String) -> void:
		tab = v
		rebuild())
	header("NAV_SETTINGS", [seg])
	var v := panel(self)
	call("_tab_" + tab, v)
	v.add_child(UI.gap(6))
	var reset := UI.button("SET_RESET", "reset", "ghost", func() -> void:
		SettingsManager.reset_group(GROUPS[tab])
		if tab == "controls":
			SettingsManager.reset_bindings()
		rebuild())
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(reset)


func _line(v: VBoxContainer, key: String, control: Control, hint: String = "") -> void:
	var texts := UI.vbox(1, [UI.label("SET_" + key.to_upper(), "body")])
	if hint != "":
		texts.add_child(UI.label(hint, "small", UI.MUTED, true))
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UI.expand(texts)
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	control.accessibility_name = tr("SET_" + key.to_upper())
	v.add_child(UI.hbox(UI.S4, [texts, control]))


func _toggle(v: VBoxContainer, key: String, hint: String = "") -> void:
	var t := GlassToggle.new()
	t.button_pressed = SettingsManager.read(key)
	t.toggled.connect(func(on: bool) -> void: SettingsManager.write(key, on))
	_line(v, key, t, hint)


func _slide(v: VBoxContainer, key: String, lo: float, hi: float, step: float = 0.01, late: bool = false, percent: bool = true) -> void:
	var s := GlassSlider.make(lo, hi, float(SettingsManager.read(key)), step)
	s.default_value = float(SettingsManager.DEFAULTS[key])
	s.custom_minimum_size.x = 300 if not UI.touch() else 260
	var value := UI.label("", "small")
	value.custom_minimum_size.x = 56
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var show := func(x: float) -> void: value.text = "%d%%" % roundi(x * 100.0) if percent else str(snappedf(x, 0.01))
	show.call(s.value)
	s.value_changed.connect(func(x: float) -> void:
		show.call(x)
		if not late:
			SettingsManager.write(key, x))
	if late:
		s.drag_ended.connect(func() -> void: SettingsManager.write(key, s.value))
	_line(v, key, UI.hbox(UI.S2, [s, value]))


func _pick(v: VBoxContainer, key: String, options: Array, hint: String = "", redraw: bool = false) -> void:
	var seg := Segmented.new(options, SettingsManager.read(key), true)
	seg.selected.connect(func(x: Variant) -> void:
		SettingsManager.write(key, x)
		if redraw:
			rebuild())
	_line(v, key, seg, hint)


func _tab_audio(v: VBoxContainer) -> void:
	for key: String in ["vol_master", "vol_music", "vol_ambience", "vol_sfx", "vol_ui"]:
		_slide(v, key, 0.0, 1.0)
	_toggle(v, "mute_unfocused")


func _tab_video(v: VBoxContainer) -> void:
	_pick(v, "quality", [["auto", "Q_AUTO"], ["low", "Q_LOW"], ["medium", "Q_MEDIUM"], ["high", "Q_HIGH"], ["ultra", "Q_ULTRA"], ["custom", "Q_CUSTOM"]], tr("SET_QUALITY_NOW") % tr("Q_" + SettingsManager.quality_name().to_upper()), true)
	if SettingsManager.read("quality") == "custom":
		_slide(v, "q_particles", 0.0, 1.6)
		_pick(v, "q_water", [[0, "0"], [1, "1"], [2, "2"], [3, "3"]])
		_pick(v, "q_glass", [[0, "0"], [1, "1"], [2, "2"]])
		_slide(v, "q_creatures", 0.0, 1.0)
		_slide(v, "q_flora", 0.0, 1.3)
		_slide(v, "render_scale", 0.5, 1.0, 0.05, true)
	if OS.has_feature("pc"):
		_pick(v, "window", [["windowed", "WIN_WINDOW"], ["fullscreen", "WIN_FULL"]])
	if not OS.has_feature("mobile"):
		_toggle(v, "vsync")
	_pick(v, "fps_cap", [[0, "FPS_FREE"], [30, "30"], [60, "60"], [120, "120"], [144, "144"]])
	_slide(v, "shake", 0.0, 1.0)


func _tab_controls(v: VBoxContainer) -> void:
	if UI.touch():
		_touch_settings(v)
		if OS.has_feature("mobile"):
			return      # su un telefono tasti e mouse non servono
		v.add_child(UI.separator())
	_pick(v, "move_mode", [["cursor", "MOVE_CURSOR"], ["keys", "MOVE_KEYS"]], "SET_MOVE_HINT")
	if not UI.touch():
		_slide(v, "zoom", 0.7, 1.2)
	_slide(v, "deadzone", 0.05, 0.5)
	if not UI.touch():
		_toggle(v, "vibration")
	v.add_child(UI.separator())
	v.add_child(UI.label("SET_KEYS", "heading"))
	v.add_child(UI.label("SET_KEYS_HINT", "small", UI.MUTED, true))
	for action: String in SettingsManager.ACTIONS:
		var keys := UI.hbox(UI.S2)
		for pad: bool in [false, true]:
			var b := UI.button(SettingsManager.key_label(action, pad), "", "normal")
			b.min_size(150)
			b.pressed.connect(func() -> void:
				_listening = [action, pad, b]
				b.set_text_key("SET_PRESS"))
			keys.add_child(b)
		_line(v, "act_" + action, keys)
	if not UI.touch():
		v.add_child(UI.separator())
		_touch_settings(v)


func _touch_settings(v: VBoxContainer) -> void:
	v.add_child(UI.label("SET_TOUCH", "heading"))
	_pick(v, "touch", [["auto", "Q_AUTO"], ["on", "ON"], ["off", "OFF"]])
	_pick(v, "joystick", [["dynamic", "JOY_DYNAMIC"], ["fixed", "JOY_FIXED"]])
	_toggle(v, "auto_attack", "SET_AUTO_ATTACK_D")
	_slide(v, "touch_size", 0.7, 1.5)
	_slide(v, "touch_alpha", 0.3, 1.0)
	_toggle(v, "left_handed")
	if UI.touch():
		_slide(v, "zoom", 0.7, 1.2)
		_toggle(v, "vibration")


func _tab_access(v: VBoxContainer) -> void:
	_slide(v, "text_scale", 0.85, 1.4, 0.05, true)
	_slide(v, "hud_scale", 0.8, 1.4, 0.05)
	_toggle(v, "high_contrast", "SET_CONTRAST_HINT")
	_toggle(v, "reduced_motion", "SET_MOTION_HINT")
	_toggle(v, "reduced_particles")
	_toggle(v, "reduced_glow")
	_pick(v, "color_mode", [["default", "COLORS_DEFAULT"], ["blue_orange", "COLORS_BO"]], "SET_COLORS_HINT")


func _tab_general(v: VBoxContainer) -> void:
	var langs := []
	for code: String in LocalizationManager.LANGUAGES:
		langs.append([code, LocalizationManager.LANGUAGES[code]])
	var seg := Segmented.new(langs, LocalizationManager.current(), true)
	seg.selected.connect(LocalizationManager.choose)
	_line(v, "language", seg)
	for key: String in ["show_names", "show_minimap", "show_tips", "show_fps"]:
		_toggle(v, key)
	if NetworkManager.can_share():
		_toggle(v, "open_game", "SET_OPEN_GAME_D")
	if not OS.has_feature("web"):
		_toggle(v, "upnp", "SET_UPNP_D")
	v.add_child(UI.separator())
	v.add_child(UI.label("CREDITS_TITLE", "heading"))
	v.add_child(UI.label("CREDITS_TEXT", "small", UI.MUTED, true))


func _input(e: InputEvent) -> void:
	if _listening.is_empty():
		return
	var pad: bool = _listening[1]
	var code := 0
	var got := false
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_ESCAPE and _listening[0] != "pause":
			_listening = []
			get_viewport().set_input_as_handled()
			rebuild()
			return
		code = e.physical_keycode
		got = not pad
	elif e is InputEventMouseButton and e.pressed:
		code = -e.button_index
		got = not pad
	elif e is InputEventJoypadButton and e.pressed:
		code = e.button_index
		got = pad
	if got:
		get_viewport().set_input_as_handled()
		var clash := SettingsManager.rebind(_listening[0], code, pad)
		if clash != "":
			SceneManager.toast(tr("SET_CLASH") % tr("SET_ACT_" + clash.to_upper()), "warning", UI.WARN)
		_listening = []
		rebuild()
