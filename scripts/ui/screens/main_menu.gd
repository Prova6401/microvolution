class_name MainMenu
extends Control
## Menu principale: scena acquatica viva, barra superiore, navigazione e pagina attiva.

const PAGES := [["play", "NAV_PLAY", "play"], ["creatures", "NAV_CREATURES", "creature"], ["evolution", "NAV_EVOLUTION", "evolution"], ["missions", "NAV_MISSIONS", "missions"], ["friends", "NAV_FRIENDS", "friends"], ["party", "NAV_PARTY", "party"], ["shop", "NAV_SHOP", "shop"], ["profile", "NAV_PROFILE", "profile"], ["settings", "NAV_SETTINGS", "settings"]]

const DEDICATED_ONLY := ["party"]      ## i gruppi vivono nel backend di un server dedicato

var page_id := "play"
var page: MenuPage
var compact := false
var hero: CreatureDisplay

var _water: WaterBackground
var _life: Aquarium
var _ui: Control
var _holder: MarginContainer
var _nav := {}
var _top: HBoxContainer
var _t := 0.0


func _ready() -> void:
	if AccountManager.profile.is_empty():
		SceneManager.go.call_deferred("onboarding", {"step": "account"})
		return
	if AccountManager.race() == "":      # nessun essere, oppure uno nato prima della 0.7: qui si sceglie la razza
		SceneManager.go.call_deferred("onboarding", {"step": "path"})
		return
	var args: Dictionary = get_meta("args", {})
	_water = WaterBackground.new()
	add_child(_water)
	_life = Aquarium.new()
	_life.area = size
	add_child(_life)
	_life.populate(5, 90)
	_life.plant_weeds(12, 5)
	hero = CreatureDisplay.make({}, Vector2.ZERO)
	hero.interactive = true
	hero.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(hero)
	_ui = Control.new()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UI.full(_ui))
	AudioManager.music("menu")
	AudioManager.ambience("surface")
	AccountManager.profile_changed.connect(_on_profile)
	AccountManager.signed_out.connect(func() -> void: SceneManager.go("onboarding", {"step": "account"}))
	AccountManager.cloud.changed.connect(_on_cloud)
	AccountManager.cloud.conflict.connect(_on_conflict)
	if AccountManager.cloud.state == CloudAccount.State.CONFLICT:
		_on_conflict.call_deferred()
	PartyManager.changed.connect(_update_top)
	PartyManager.leader_playing.connect(_follow_leader)
	resized.connect(func() -> void:
		_life.area = size
		if _is_compact() != compact:
			rebuild()
		else:
			_place_hero())
	page_id = args.get("page", "play")
	if page_id == "home":
		page_id = "play"
	compact = _is_compact()
	_build(args)
	if args.get("tutorial", false) and not SettingsManager.read("tutorial_done"):
		_offer_tutorial.call_deferred()


func _is_compact() -> bool:
	return UI.touch() or size.x < 1240.0 or size.y < 640.0


func rebuild() -> void:
	compact = _is_compact()
	_build(page.args if page else {})


func _build(args: Dictionary) -> void:
	UI.clear(_ui)
	_nav.clear()
	if UI.touch():
		_build_touch(args)
		return
	var root := UI.vbox(UI.S3)
	_top = UI.hbox(UI.S3)
	root.add_child(_top)
	var body := UI.hbox(UI.S4)
	UI.expand(body, true)
	root.add_child(body)
	body.add_child(_build_nav())
	_holder = MarginContainer.new()
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.expand(_holder, true)
	body.add_child(_holder)
	for c: Control in [root, _top, body]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := UI.pad(root, UI.S5 if not compact else UI.S3, UI.S4 if not compact else UI.S2)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(UI.full(m))
	_update_top()
	open(page_id, args)


## Con le dita: colonna di voci grandi, sempre tutte in vista, e il resto dello schermo alla pagina.
func _build_touch(args: Dictionary) -> void:
	var body := UI.hbox(UI.S3)
	var v := UI.vbox(0)
	var group := ButtonGroup.new()
	for p: Array in pages():
		var l := UI.label(p[1], "caption")
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var ic := UI.icon(p[2], 24, UI.TEXT)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var cell := UI.vbox(0, [ic, l])
		cell.alignment = BoxContainer.ALIGNMENT_CENTER
		var b := GlassButton.new()
		b.setup("", "", "ghost")
		b.set_content(cell, Vector4(4, 2, 4, 2), 16.0)
		b.min_size(92, 44)
		b.accessibility_name = tr(p[1])
		b.toggle_mode = true
		b.button_group = group
		UI.expand(b, true)
		b.pressed.connect(open.bind(p[0]))
		_nav[p[0]] = b
		v.add_child(b)
	var rail := UI.panel(UI.Glass.DEEP, 5, 22)
	rail.add_child(v)
	body.add_child(rail)
	_top = UI.hbox(UI.S2)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder = MarginContainer.new()
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.expand(_holder, true)
	var side := UI.vbox(UI.S2, [_top, _holder])
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.expand(side, true)
	body.add_child(side)
	var m := UI.pad(body, UI.S2, UI.S2)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(UI.inset(m))
	_update_top()
	open(page_id, args)


static func pages() -> Array:
	return PAGES.filter(func(p: Array) -> bool: return AccountManager.mode == AccountManager.Mode.ONLINE or not p[0] in DEDICATED_ONLY)


func _on_cloud() -> void:
	_update_top()
	if page and page_id == "profile":
		page.rebuild()


func _on_conflict() -> void:
	if not SceneManager.has_modal():
		AccountForms.resolve()


func _build_nav() -> Control:
	var v := UI.vbox(5)
	var group := ButtonGroup.new()
	for p: Array in pages():
		var b: GlassButton
		if compact:
			b = UI.icon_button(p[2], tr(p[1]), open.bind(p[0]), 46)
		else:
			b = UI.button(p[1], p[2], "ghost", open.bind(p[0]))
			b.min_size(196, 50)
			b.row.alignment = BoxContainer.ALIGNMENT_BEGIN
		b.toggle_mode = true
		b.button_group = group
		_nav[p[0]] = b
		v.add_child(b)
	var p := UI.panel(UI.Glass.DEEP, UI.S2, 30)
	if compact:
		var s := UI.scroll(v)
		s.custom_minimum_size.x = 50
		p.add_child(s)
	else:
		p.add_child(v)
		p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return p


func open(id: String, args: Dictionary = {}) -> void:
	page_id = id
	if _nav.has(id):
		_nav[id].button_pressed = true
	UI.clear(_holder)
	page = (load("res://scripts/ui/pages/%s_page.gd" % id) as GDScript).new()
	page.menu = self
	page.args = args
	_holder.add_child(page)
	page.build()
	_life.modulate.a = 1.0 if id == "play" else 0.45
	_top.visible = id == "play" or not UI.touch()
	_water.brightness = 0.95 if id == "play" else 0.6
	_place_hero()


func _on_profile() -> void:
	if AccountManager.profile.is_empty():
		return
	_update_top()
	_place_hero()
	if page:
		page.rebuild()


## La creatura attiva nuota nello spazio libero della pagina Gioca.
func _place_hero() -> void:
	hero.visible = page_id == "play"
	var bp: Dictionary = AccountManager.active_creature().get("blueprint", {})
	if hero.visible and not bp.is_empty():
		if UI.touch():
			var x := UI.safe.x + 122.0
			hero.position = Vector2(x, UI.safe.y + 62.0)
			hero.size = Vector2(maxf(size.x - x - UI.safe.z - 366.0, 200.0), size.y - UI.safe.y - UI.safe.w - 222.0)
			hero.set_blueprint(bp)
			return
		var left := 90.0 if compact else 250.0
		var right := 380.0 if compact else 470.0
		hero.position = Vector2(left, size.y * 0.16)
		hero.size = Vector2(maxf(size.x - left - right, 200.0), size.y * 0.6)
		hero.set_blueprint(bp)


func notifications() -> Array:
	var out := []
	for inv: Dictionary in PartyManager.data.invites:
		out.append(["party", tr("TOAST_INVITE") % inv.from.name, func() -> void: open("party")])
	for r: Dictionary in PartyManager.data.incoming:
		out.append(["user_plus", tr("TOAST_REQUEST") % r.name, func() -> void: open("friends")])
	for list: Array in [[AccountManager.profile.missions, Catalog.missions, "MISSION_", "missions"], [AccountManager.profile.achievements, Catalog.achievements, "ACH_", "missions"]]:
		for m: Dictionary in list[0]:
			if not m.claimed and list[1].has(m.id) and m.progress >= float(list[1][m.id].goal):
				out.append(["trophy", tr("NOTE_CLAIM") + " " + tr(list[2] + str(m.id).to_upper()), func() -> void: open(list[3])])
	return out


func _update_top() -> void:
	if _top == null or not is_instance_valid(_top) or AccountManager.profile.is_empty():
		return
	UI.clear(_top)
	var p := AccountManager.profile
	var prog := Progression.level_progress(p.xp)
	var bar := Meter.make(float(prog[0]) / maxf(prog[1], 1.0), UI.ACCENT_2, 6)
	bar.custom_minimum_size.x = 150
	var id_box := UI.vbox(3, [UI.hbox(UI.S2, [UI.label(p.name, "body"), UI.label(tr("LEVEL_SHORT") % p.level, "small", UI.ACCENT_2)]), bar])
	var b := GlassButton.new()
	b.setup("")
	b.set_content(UI.hbox(UI.S3, [UI.icon("avatar_" + str(p.avatar), 38, UI.ACCENT), id_box]), Vector4(12, 6, 22, 7), UI.CAPSULE)
	b.tooltip_text = tr("XP_PROGRESS") % [LocalizationManager.number(prog[0]), LocalizationManager.number(prog[1])]
	b.pressed.connect(open.bind("profile"))
	_top.add_child(b)
	_top.add_child(UI.spacer())
	if not compact:
		_top.add_child(Logo.make(24))
		_top.add_child(UI.spacer())
	var online := AccountManager.mode == AccountManager.Mode.ONLINE
	var look := AccountForms.status()
	if online:
		look = ["STATUS_ONLINE", "signal", UI.good()] if AccountManager.online_ready else ["STATUS_LOST", "signal", UI.WARN]
	var chip := UI.chip(look[0], look[1], look[2])
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not compact:
		_top.add_child(chip)
	var notes := notifications()
	var bell := UI.icon_button("bell", tr("NOTIFICATIONS"), _show_notifications)
	if not notes.is_empty():
		var dot := UI.label(str(mini(notes.size(), 99)), "caption", UI.INK)
		var badge := PanelContainer.new()
		var sb := UI.box(UI.WARN, 10)
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		badge.add_theme_stylebox_override("panel", sb)
		badge.add_child(dot)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.position = Vector2(28, -4)
		bell.add_child(badge)
	_top.add_child(bell)
	var dna_button := GlassButton.new()
	dna_button.setup("")
	dna_button.set_content(MenuPage.dna_label(p.dna), Vector4(16, 10, 18, 10), UI.CAPSULE)
	dna_button.tooltip_text = tr("DNA_TIP")
	dna_button.pressed.connect(open.bind("shop"))
	_top.add_child(dna_button)
	if not (OS.has_feature("web") or OS.has_feature("mobile")):      # sui telefoni si esce col gesto di sistema
		_top.add_child(UI.icon_button("exit", tr("QUIT"), _quit))


func _quit() -> void:
	if await SceneManager.confirm("QUIT_TITLE", "QUIT_TEXT", "QUIT"):
		SceneManager.quit_game()


func _show_notifications() -> void:
	var v := UI.vbox(UI.S2, [UI.label("NOTIFICATIONS", "heading")])
	var list := notifications()
	var root := [null]
	for n: Array in list:
		v.add_child(MenuPage.row(n[0], n[1], "", [UI.icon_button("next", tr("OPEN"), func() -> void:
			SceneManager.close(root[0])
			(n[2] as Callable).call(), 42)]))
	if list.is_empty():
		v.add_child(UI.empty_state("bell", "NO_NOTIFICATIONS"))
	root[0] = SceneManager.modal(v, 520)


func _follow_leader(server: String) -> void:
	if not SceneManager.has_modal() and await SceneManager.confirm("PARTY_LEADER_TITLE", "PARTY_LEADER_TEXT", "JOIN"):
		SceneManager.go("world", {"online": true, "prefs": {"server": server}})


func _offer_tutorial() -> void:
	await get_tree().create_timer(0.9).timeout
	if is_inside_tree() and await SceneManager.confirm("TUT_TITLE", "TUT_TEXT", "TUT_START", false, "TUT_SKIP"):
		SceneManager.go("world", {"offline": {"bots": 6, "difficulty": 0.6, "biome": "surface", "plenty": 3.0}, "tutorial": true})
	else:
		SettingsManager.write("tutorial_done", true)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER] and not SceneManager.has_modal():
		var ids := pages().map(func(p: Array) -> String: return p[0])
		open(ids[posmod(ids.find(page_id) + (1 if e.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1), ids.size())])
		_nav[page_id].grab_focus()
