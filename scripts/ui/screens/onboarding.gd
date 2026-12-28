class_name Onboarding
extends Control
## Primo avvio: filmato in-engine, lingua, tipo di profilo, nome, razza, come si diventa forti, DNA, prima creatura.
## Chi giocava già prima della 0.7 passa di qui una volta sola, per scegliere la razza.

var step := ""
var _water: WaterBackground
var _life: Aquarium
var _cell: CreatureDisplay
var _logo: Logo
var _box: Control
var _foot: VBoxContainer
var _t := 0.0
var _choice := ""
var _lines: Label
var _skip: GlassButton
var _busy := false
var _race := ""
var _species := ""

const PATH_COLORS := {"herb": Color("#8ff08a"), "omni": Color("#ffd27a"), "carn": Color("#ff8f7a")}


func _ready() -> void:
	step = get_meta("args", {}).get("step", "cinematic")
	_water = WaterBackground.new()
	add_child(_water)
	_life = Aquarium.new()
	_life.area = size
	add_child(_life)
	_life.populate(9, 21)
	_life.plant_weeds(18)
	_cell = CreatureDisplay.make(Blueprint.default_creature("Primordia"), Vector2(320, 240))
	_cell.swim = 0.5
	add_child(_cell)
	_logo = Logo.make(62)
	_logo.reveal = 0.0
	add_child(_logo)
	_box = Control.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UI.full(_box))
	resized.connect(_place)
	AudioManager.music("menu")
	AudioManager.ambience("surface")
	_place()
	if step == "cinematic":
		_water.brightness = 0.05
		_life.modulate.a = 0.0
		_cell.modulate.a = 0.0
		_lines = UI.label("", "title")
		_lines.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lines.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_lines.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_lines.position.y -= 130
		_box.add_child(_lines)
		_skip = UI.icon_button("next", "SKIP", _end_cinematic, 56)
		_skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_skip.position = size - Vector2(84, 80)
		_box.add_child(_skip)
	else:
		_logo.reveal = 1.0
		if step == "path" and not _is_new():
			_cell.set_blueprint(AccountManager.active_creature().blueprint)
		_show(step)


func rebuild() -> void:
	if step != "cinematic":
		_show(step)


func _place() -> void:
	if _logo == null:
		return
	_life.area = size
	var small := UI.touch() and step != "cinematic"      # sul telefono il logo sta sopra la creatura: il pannello ha tutta l'altezza
	_logo.resize(62.0 if not UI.touch() else (44.0 if step == "cinematic" else 24.0))
	_logo.size = Vector2(size.x * (0.42 if small else 1.0), 90)
	_logo.position = Vector2(UI.safe.x * 0.5 if small else 0.0, size.y * (0.16 if step == "cinematic" else (0.1 if small else 0.055)))
	var s := Vector2(size.x * 0.42, size.y * 0.5) if step == "cinematic" else Vector2(size.x * 0.36, size.y * 0.42)
	_cell.size = s
	_cell.position = Vector2((size.x - s.x) * 0.5, size.y * 0.32) if step == "cinematic" else Vector2(size.x * 0.05, size.y * 0.32)


## Filmato: discesa nell'acqua scura, vita intorno, zoom sulla cellula primordiale, titolo.
func _process(delta: float) -> void:
	if step != "cinematic":
		return
	_t += delta
	var calm := UI.reduced_motion()
	_water.cam.y = 0.0 if calm else minf(_t, 9.0) * 95.0
	_water.brightness = 0.08 + 0.92 * smoothstep(0.4, 6.0, _t)
	_water.zoom = 1.0 + (0.0 if calm else 0.7 * smoothstep(6.0, 10.5, _t))
	_life.modulate.a = smoothstep(2.2, 4.4, _t) * (1.0 - 0.45 * smoothstep(8.0, 10.0, _t))
	if not calm:
		var z := 0.7 + 0.45 * smoothstep(1.0, 10.0, _t)
		_life.scale = Vector2.ONE * z
		_life.position = size * 0.5 * (1.0 - z) + Vector2(0, (1.0 - smoothstep(1.0, 7.0, _t)) * 180.0)
	_cell.modulate.a = smoothstep(6.4, 8.2, _t)
	_cell.fill = 0.25 + 0.6 * smoothstep(6.4, 10.5, _t)
	_cell._fit()
	_logo.reveal = clampf((_t - 10.2) / 2.0, 0.0, 1.0)
	if _logo.reveal > 0.0 and _logo.reveal < 0.06:
		AudioManager.sfx("evolve", -6.0)
	if _t > 14.6:
		_end_cinematic()


func _unhandled_input(e: InputEvent) -> void:
	if step == "cinematic" and (e is InputEventKey or e is InputEventJoypadButton) and e.pressed:
		_end_cinematic()


func _end_cinematic() -> void:
	if step != "cinematic":
		return
	SettingsManager.write("intro_seen", true)
	step = "language"
	set_process(false)
	_life.scale = Vector2.ONE
	_life.position = Vector2.ZERO
	_life.modulate.a = 1.0
	_water.brightness = 0.9
	_water.zoom = 1.0
	_logo.reveal = 1.0
	_cell.modulate.a = 1.0
	_cell.fill = 0.78
	_place()
	_cell._fit()
	_show("language")


# --- passi ----------------------------------------------------------------------------

func _show(id: String) -> void:
	step = id
	UI.clear(_box)
	_place()
	var v := UI.vbox(UI.S4)
	var touch := UI.touch()
	if touch:
		v.add_theme_constant_override("separation", UI.S3)
	var panel := UI.panel(UI.Glass.DEEP, UI.S6 if not touch else UI.S4)
	panel.custom_minimum_size.x = minf(560.0, size.x - 40.0) if not touch else minf(size.x * 0.54 - UI.safe.z, 560.0)
	_foot = UI.vbox(0)      # i tasti che decidono restano fermi in fondo: scorre solo il testo
	call("_step_" + id, v)
	var room := size.y - (100.0 if not touch else 60.0) - UI.safe.y - UI.safe.w
	if _foot.get_child_count() == 0:
		_foot.free()
		panel.add_child(FitScroll.wrap(v, room))
	else:
		panel.add_child(UI.vbox(UI.S3, [FitScroll.wrap(v, room - _foot.get_combined_minimum_size().y - UI.S3), _foot]))
	var holder := CenterContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.anchor_left = 0.42
	holder.anchor_right = 1.0
	holder.anchor_bottom = 1.0
	holder.offset_top = 60 if not touch else UI.safe.y
	holder.offset_right = 0.0 if not touch else -UI.safe.z
	holder.add_child(panel)
	_box.add_child(holder)
	UI.appear(panel)
	if id == "path" and touch:
		return      # con le dita niente fuoco: sposterebbe la pagina e nasconderebbe il titolo
	SceneManager._focus_first.call_deferred(_foot.get_instance_id() if is_instance_valid(_foot) else v.get_instance_id())


func _choice_button(icon_name: String, title: String, text: String, action: Callable, kind: String = "normal") -> GlassButton:
	var main := kind == "primary"
	var info := UI.vbox(2, [UI.label(title, "body"), UI.label(text, "small", UI.TEXT if main else UI.MUTED, true)])
	UI.expand(info)
	var b := GlassButton.new()
	b.setup("", "", kind)
	var air := 14 if step != "path" or not UI.touch() else 7
	b.set_content(UI.hbox(UI.S4, [UI.icon(icon_name, 30, UI.TEXT if main else UI.ACCENT), info]), Vector4(18, air, 18, air))
	b.pressed.connect(action)
	return b


func _step_language(v: VBoxContainer) -> void:
	v.add_child(UI.label("ONB_LANGUAGE", "title"))
	for code: String in LocalizationManager.LANGUAGES:
		var b := UI.button(LocalizationManager.LANGUAGES[code], "globe", "primary" if code == LocalizationManager.current() else "normal", func() -> void:
			step = "account"
			if LocalizationManager.current() == code:
				_show("account")
			LocalizationManager.choose(code))
		v.add_child(b)
	v.add_child(UI.label("ONB_LANGUAGE_NOTE", "small", UI.MUTED, true))


func _step_offline(v: VBoxContainer) -> void:
	v.add_child(UI.label("ONB_OFFLINE", "title"))
	v.add_child(UI.label("ONB_OFFLINE_TEXT", "body", UI.MUTED, true))
	v.add_child(UI.button("RETRY", "reset", "primary", func() -> void:
		if await AccountManager.restore() == "online":
			SceneManager.go("menu", {})
		else:
			SceneManager.toast(tr("ERR_NETWORK"), "offline", UI.WARN)))
	v.add_child(UI.button("ONB_PLAY_LOCAL", "offline", "normal", func() -> void:
		if AccountManager.use_local():
			SceneManager.go("menu", {})
		else:
			_choice = "local"
			_show("name")))


func _step_account(v: VBoxContainer) -> void:
	v.add_child(UI.label("ONB_ACCOUNT", "title"))
	if not AccountManager.dedicated():
		v.add_child(_choice_button("play", "ONB_LOCAL", "ONB_LOCAL_TEXT", func() -> void:
			_choice = "local"
			_show("name"), "primary"))
		v.add_child(UI.separator())
		v.add_child(_choice_button("user_plus", "ONB_REGISTER", "ONB_REGISTER_TEXT", _open_form.bind("register")))
		v.add_child(_choice_button("globe", "ONB_LOGIN", "ONB_LOGIN_TEXT", _open_form.bind("login")))
		return
	var status := UI.label("ONB_CHECKING", "small", UI.MUTED, true)
	var guest := _choice_button("globe", "ONB_GUEST", "ONB_GUEST_TEXT", func() -> void:
		_choice = "guest"
		_show("name"))
	var login := _choice_button("user_plus", "ONB_LOGIN", "ONB_LOGIN_TEXT", func() -> void:
		if await AccountForms.open("login"):
			_enter())
	guest.disabled = true
	login.disabled = true
	v.add_child(_choice_button("play", "ONB_LOCAL", "ONB_LOCAL_TEXT", func() -> void:
		_choice = "local"
		_show("name"), "primary"))
	v.add_child(UI.separator())
	v.add_child(guest)
	v.add_child(login)
	v.add_child(status)
	var ok := await AccountManager.check_backend()
	if is_instance_valid(status):
		guest.disabled = not ok
		login.disabled = not ok
		status.text = "ONB_ONLINE_OK" if ok else "ONB_ONLINE_NO"
		status.add_theme_color_override("font_color", UI.good() if ok else UI.WARN)


func _open_form(kind: String) -> void:
	if await AccountForms.open(kind):
		_enter()


## Dopo l'accesso: prima di tutto la razza, se l'essere in uso non ce l'ha ancora.
func _enter() -> void:
	if AccountManager.race() == "":
		_show("path")
	else:
		SceneManager.go("menu", {})


func _first() -> bool:
	return (AccountManager.profile.get("creatures", []) as Array).is_empty()


## Si sta facendo nascere un essere; altrimenti si dà una razza a quello in uso, nato prima della 0.7.
func _is_new() -> bool:
	return _first() or get_meta("args", {}).get("being", false)


## Nomi degli esseri che hanno già una razza.
static func _named(race: String) -> String:
	var names := PackedStringArray()
	for l: Array in Progression.beings(AccountManager.profile.creatures):
		if AccountManager.race(Progression.line_of(l[0])) == race:
			names.append(l[0].blueprint.name)
	return ", ".join(names)


## Le tre razze. Toccandone una se ne leggono pregi e difetti prima di confermare.
func _step_path(v: VBoxContainer) -> void:
	v.add_child(UI.label("PATH_TITLE", "title" if not UI.touch() else "heading"))
	var intro: String = "PATH_INTRO" if _first() else ("PATH_INTRO_NEW" if _is_new() else TranslationServer.translate("PATH_INTRO_OLD") % AccountManager.active_creature().blueprint.name)
	v.add_child(UI.label(intro, "small", UI.MUTED, true))
	for id: String in Catalog.balance.diets:
		var key := "PATH_" + id.to_upper()
		var mine := _named(id)
		var text: String = TranslationServer.translate(key + "_S")
		v.add_child(_choice_button("path_" + id, "DIET_" + id.to_upper(), text if mine == "" else "%s. %s" % [text, TranslationServer.translate("PATH_YOURS") % mine], _open_path.bind(id)))
	if not _first() and _is_new():
		_foot.add_child(UI.hbox(UI.S3, [UI.button("BACK", "back", "normal", func() -> void: SceneManager.go("menu", {"page": "creatures"}))]))


func _open_path(id: String) -> void:
	AudioManager.ui("unlock")
	_race = id
	_cell.set_blueprint(Blueprint.default_creature("Primordia", id))
	_show("race")


func _step_race(v: VBoxContainer) -> void:
	var def: Dictionary = Catalog.balance.diets[_race]
	var key := "PATH_" + _race.to_upper()
	var text := "body" if not UI.touch() else "small"
	v.add_child(UI.hbox(UI.S3, [UI.icon("path_" + _race, 38 if not UI.touch() else 28, PATH_COLORS[_race]), UI.expand(UI.label("DIET_" + _race.to_upper(), "title" if not UI.touch() else "heading"))]))
	var chips := UI.flow(8, [UI.chip("%s ×%s" % [tr("PATH_GROWTH"), Progression.short(float(def.growth))], "arrow_up", UI.good() if float(def.growth) > 1.0 else (UI.WARN if float(def.growth) < 1.0 else UI.MUTED)),
		UI.chip("%s ×%s" % [tr("PATH_ATTACK"), str(def.damage).trim_suffix(".0").replace(".", "," if TranslationServer.get_locale().begins_with("it") else ".")], "ab_bite", UI.good() if float(def.damage) > 1.0 else UI.MUTED),
		UI.chip(key + "_FOOD", "path_" + _race, UI.ACCENT)])
	v.add_child(chips)
	for side: Array in [["pro", "check", UI.good()], ["con", "minus", UI.bad()]]:
		var i := 1
		var line := "%s_%s1" % [key, str(side[0]).to_upper()]
		while tr(line) != line:
			v.add_child(UI.hbox(UI.S3, [UI.icon(side[1], 22, side[2]), UI.expand(UI.label(line, text, UI.TEXT, true))]))
			i += 1
			line = "%s_%s%d" % [key, str(side[0]).to_upper(), i]
	_foot.add_theme_constant_override("separation", UI.S2)
	_foot.add_child(UI.label("PATH_NEXT", "small", UI.MUTED, true))
	_foot.add_child(UI.label("PATH_FOREVER", "small", UI.WARN, true))
	_foot.add_child(UI.hbox(UI.S3, [UI.button("PATH_OTHERS", "back", "normal", func() -> void: _show("path")), UI.spacer(), UI.button("CONFIRM", "check", "primary", _choose_race)]))


func _choose_race() -> void:
	if _busy:
		return
	if _is_new():      # diventa definitiva quando l'essere nasce, con il primo salvataggio nell'editor
		AudioManager.sfx("evolve", -4.0)
		_show("species")
		return
	_busy = true
	var ok := SceneManager.check(await AccountManager.choose_race(AccountManager.line(), _race))
	_busy = false
	if ok:
		AudioManager.sfx("evolve", -4.0)
		if AccountManager.profile.races.size() == 1:
			_show("power")
		else:
			SceneManager.go("menu", {})


## Il nome dell'essere. Quello dell'account resta com'è.
func _step_species(v: VBoxContainer) -> void:
	v.add_child(UI.label("SPECIES_TITLE", "title" if not UI.touch() else "heading"))
	v.add_child(UI.label(TranslationServer.translate("SPECIES_TEXT") % AccountManager.profile.name, "body" if not UI.touch() else "small", UI.MUTED, true))
	if _species == "":
		_species = CreatureGenerator.random_name(RandomNumberGenerator.new())
	var f := UI.field(tr("SPECIES_NAME"))
	f.max_length = 20
	f.text = _species
	f.text_changed.connect(func(t: String) -> void: _species = t)
	UI.expand(f)
	v.add_child(UI.hbox(UI.S2, [f, UI.icon_button("random", tr("SPECIES_RANDOM"), func() -> void:
		_species = CreatureGenerator.random_name(RandomNumberGenerator.new())
		f.text = _species, 52)]))
	var go := func(_x: String = "") -> void:
		var n := f.text.strip_edges()
		if n == "" or Blueprint.clean_name(n) != n:
			SceneManager.check({"error": "ERR_SPECIES_NAME"})
			return
		_species = n
		if _first():
			_show("power")
		else:
			_create()
	f.text_submitted.connect(go)
	_foot.add_child(UI.hbox(UI.S3, [UI.button("BACK", "back", "normal", func() -> void: _show("race")), UI.spacer(), UI.button("CONTINUE", "next", "primary", go)]))


func _create() -> void:
	SceneManager.go("editor", {"onboarding": _first(), "blueprint": Blueprint.default_creature(_species, _race)})


## Le regole nuove, in cinque righe: numeri, attacco, vista, potenziamenti, grandezza vera.
func _step_power(v: VBoxContainer) -> void:
	v.add_child(UI.label("POW_TITLE", "title" if not UI.touch() else "heading"))
	for item: Array in [["heart", "POW_1", UI.DANGER], ["at_bite", "POW_2", UI.WARN], ["eye", "POW_3", UI.ACCENT], ["dna", "POW_4", UI.DNA], ["ruler", "POW_5", UI.ACCENT_2]]:
		v.add_child(UI.hbox(UI.S3, [UI.icon(item[0], 26, item[2]), UI.expand(UI.label(item[1], "body" if not UI.touch() else "small", UI.TEXT, true))]))
	_foot.add_child(UI.button("CONTINUE", "next", "primary", func() -> void:
		if _is_new():
			_show("dna")
		else:
			SceneManager.go("menu", {})))


func _step_name(v: VBoxContainer) -> void:
	v.add_child(UI.label("ONB_NAME", "title"))
	v.add_child(UI.label("ONB_NAME_TEXT", "body", UI.MUTED, true))
	var f := UI.field(tr("ACC_USERNAME"))
	f.max_length = 16
	v.add_child(f)
	var go := func(_x: String = "") -> void:
		var n := f.text.strip_edges()
		if n.length() < 3 or Blueprint.clean_name(n) != n:
			SceneManager.check({"error": "ERR_USERNAME"})
			return
		if _busy:
			return
		_busy = true
		var ok := true
		if _choice == "guest":
			ok = SceneManager.check(await AccountManager.create_guest(n))
		else:
			AccountManager.create_local(n)
		_busy = false
		if ok:
			_show("path")
	f.text_submitted.connect(go)
	v.add_child(UI.hbox(UI.S3, [UI.button("BACK", "back", "normal", func() -> void: _show("account")), UI.spacer(), UI.button("CONTINUE", "next", "primary", go)]))


func _step_dna(v: VBoxContainer) -> void:
	AudioManager.ui("unlock")
	var count := UI.label("0", "display", UI.DNA)
	var row := UI.hbox(UI.S3, [UI.icon("dna", 56, UI.DNA), count])
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(UI.label("ONB_DNA", "title"))
	v.add_child(row)
	var tw := count.create_tween()
	tw.tween_method(func(x: float) -> void: count.text = LocalizationManager.number(x), 0.0, float(AccountManager.dna()), 0.1 if UI.reduced_motion() else 1.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for item: Array in [["dna", "ONB_DNA_1", UI.DNA], ["star", "ONB_DNA_2", UI.WARN], ["mass", "ONB_DNA_3", UI.ACCENT]]:
		v.add_child(UI.hbox(UI.S3, [UI.icon(item[0], 26, item[2]), UI.expand(UI.label(item[1], "body", UI.TEXT, true))]))
	v.add_child(UI.button("ONB_CREATE", "creature", "primary", _create))
