extends MenuPage
## Pagina Gioca: scelta della modalità, elenco dei server, opzioni offline.

const BIOMES := ["surface", "forest", "reef", "sediment", "volcanic", "abyss"]

static var offline_biome := "surface"
static var offline_difficulty := 1.0
static var start_stage := 0


func build() -> void:
	var line := UI.hbox(UI.S4)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.expand(line, true)
	add_child(line)
	line.add_child(_creature_caption())
	var v := panel(line, 1.0)
	var side: Control = line.get_child(1)
	side.size_flags_horizontal = Control.SIZE_SHRINK_END
	side.custom_minimum_size.x = 420 if not menu.compact else 350
	v.add_child(UI.label("NAV_PLAY", "heading"))
	var online := AccountManager.mode == AccountManager.Mode.ONLINE
	var first := _mode("play", "MODE_OFFLINE", "MODE_OFFLINE_D" if not online else "MODE_OFFLINE_ONLINE_D", _offline, "primary")
	v.add_child(first)
	v.add_child(UI.separator())
	v.add_child(_mode("friends", "MODE_FRIENDS", "MODE_FRIENDS_D", _friends))
	if online:
		v.add_child(_mode("globe", "MODE_QUICK", "MODE_QUICK_D", _quick_play))
		v.add_child(_mode("server", "MODE_BROWSER", "MODE_BROWSER_D", _browser))
		v.add_child(_mode("party", "MODE_PARTY", "MODE_PARTY_D", func() -> void: menu.open("party")))
	v.add_child(_mode("test", "MODE_SANDBOX", "MODE_SANDBOX_D", func() -> void: SceneManager.go("world", {"sandbox": true, "blueprint": AccountManager.active_creature().blueprint})))
	if not SettingsManager.read("tutorial_done"):
		v.add_child(_mode("info", "TUT_TITLE", "TUT_SHORT", func() -> void: SceneManager.go("world", {"offline": {"bots": 16, "difficulty": 0.6, "biome": "surface"}, "tutorial": true})))
	first.grab_focus.call_deferred()


func _creature_caption() -> Control:
	var box := UI.vbox(UI.S2)
	box.alignment = BoxContainer.ALIGNMENT_END
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.expand(box, true)
	var c := AccountManager.active_creature()
	if c.is_empty():
		return box
	var name_label := UI.label(c.blueprint.name, "title")
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(name_label)
	var info := UI.label("%s · %s · %s" % [tr("LEVEL_LONG") % int(c.get("level", 1)), tr("DIET_" + str(c.blueprint.diet).to_upper()), tr("GENERATION_N") % int(c.get("version", 1))], "small", UI.MUTED)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(info)
	var row_box := UI.hbox(UI.S3, [UI.button("EDIT", "pencil", "normal", func() -> void: SceneManager.go("editor", {"blueprint": c.blueprint, "baseline": c.blueprint})), UI.button("CHANGE", "creature", "normal", func() -> void: menu.open("creatures"))])
	row_box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row_box)
	box.add_child(UI.gap(10))
	var ver := UI.label("v" + NetworkManager.version(), "caption", UI.FAINT)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(ver)
	return box


func _mode(icon_name: String, title: String, text: String, action: Callable, kind: String = "normal") -> GlassButton:
	var info := UI.vbox(1, [UI.label(title, "body"), UI.label(text, "small", UI.MUTED if kind != "primary" else UI.TEXT, true)])
	UI.expand(info)
	var b := GlassButton.new()
	b.setup("", "", kind)
	b.set_content(UI.hbox(UI.S3, [UI.icon(icon_name, 28, UI.ACCENT if kind != "primary" else UI.TEXT), info]), Vector4(16, 12, 16, 13))
	b.pressed.connect(action)
	return b


## Stanza tra amici: basta lo stesso codice. Il primo che entra ospita la partita sul proprio dispositivo.
func _friends() -> void:
	if OS.has_feature("web"):
		SceneManager.toast(tr("FR_NO_WEB"), "warning", UI.WARN)
		return
	var v := UI.vbox(UI.S3, [UI.label("MODE_FRIENDS", "heading"), UI.label("FR_HOW", "small", UI.MUTED, true)])
	var f := UI.field(tr("FR_CODE_HINT"))
	f.max_length = 12
	f.text = str(SettingsManager.read("room_code"))
	f.text_changed.connect(func(t: String) -> void:
		var c := FriendsRoom.clean_code(t)
		if c != t:
			var at := f.caret_column
			f.text = c
			f.caret_column = mini(at, c.length()))
	v.add_child(UI.hbox(UI.S2, [f, UI.icon_button("random", tr("FR_NEW_CODE"), func() -> void: f.text = FriendsRoom.random_code(), 52), UI.icon_button("copy", tr("COPY"), func() -> void:
		DisplayServer.clipboard_set(f.text)
		SceneManager.toast(tr("COPIED"), "check"), 52)]))
	v.add_child(UI.label("FR_STYLE", "small", UI.MUTED))
	var state := {"coop": SettingsManager.read("room_coop")}
	var seg := Segmented.new([[true, "FR_COOP"], [false, "FR_RIVALS"]], state.coop)
	seg.selected.connect(func(x: bool) -> void: state.coop = x)
	v.add_child(seg)
	_stage_choice(v)
	v.add_child(UI.label("FR_PRIVACY", "caption", UI.FAINT, true))
	if AccountManager.local == null:
		v.add_child(UI.label("MODE_OFFLINE_ONLINE_D", "small", UI.WARN, true))
	var root: Control = SceneManager.modal(v, 520)
	var go := func(_t: String = "") -> void:
		if f.text.length() < 4:
			SceneManager.check({"error": "ERR_ROOM_CODE"})
			return
		SettingsManager.write("room_code", f.text)
		SettingsManager.write("room_coop", state.coop)
		SceneManager.close(root)
		SceneManager.go("world", {"friends": {"code": f.text, "coop": state.coop, "biome": offline_biome, "stage": start_stage}})
	f.text_submitted.connect(go)
	v.add_child(UI.hbox(UI.S3, [UI.spacer(), UI.button("CANCEL", "", "normal", func() -> void: SceneManager.close(root)), UI.button("FR_ENTER", "play", "primary", go)]))


func _quick_play() -> void:
	if AccountManager.mode != AccountManager.Mode.ONLINE:
		menu.open("profile", {"tab": "account"})
		SceneManager.toast(tr("MODE_NEEDS_ONLINE"), "globe")
		return
	SceneManager.go("world", {"online": true, "prefs": {"pings": NetworkManager.known_pings, "region": SettingsManager.read("region")}})


## Da dove si parte. Il mare si sceglie solo dopo averlo raggiunto almeno una volta.
func _stage_choice(v: Control, changed: Callable = Callable()) -> void:
	var open := AccountManager.sea_open()
	if not open:
		start_stage = 0
	v.add_child(UI.label("OFFLINE_STAGE", "small", UI.MUTED))
	if not open:
		v.add_child(UI.hbox(UI.S2, [UI.icon("lock", 18, UI.MUTED), UI.expand(UI.label("STAGE_LOCKED", "small", UI.MUTED, true))]))
		return
	var note := UI.label("STAGE_SEA_D" if start_stage > 0 else "STAGE_DROP_D", "caption", UI.FAINT)
	var seg := Segmented.new([[0, "STAGE_DROP"], [1, "STAGE_SEA"]], start_stage)
	seg.selected.connect(func(x: int) -> void:
		start_stage = x
		note.text = "STAGE_SEA_D" if x > 0 else "STAGE_DROP_D"
		if changed.is_valid():
			changed.call())
	v.add_child(seg)
	v.add_child(note)


func _offline() -> void:
	var v := UI.vbox(UI.S3, [UI.label("MODE_OFFLINE", "heading")])
	var places := UI.vbox(UI.S3, [UI.label("OFFLINE_BIOME", "small", UI.MUTED)])
	_stage_choice(v, func() -> void: places.visible = start_stage == 0)
	places.visible = start_stage == 0
	v.add_child(places)
	var g := UI.grid(2, UI.S2)
	var group := ButtonGroup.new()
	for id: String in BIOMES:
		var d: Dictionary = Catalog.biomes[id]
		var locked := int(d.level) > AccountManager.level()
		var b := UI.button("BIOME_" + id.to_upper(), "lock" if locked else "map", "normal", func() -> void: offline_biome = id)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = id == offline_biome
		b.disabled = locked
		b.tooltip_text = tr("BIOME_%s_D" % id.to_upper()) if not locked else tr("ED_LOCKED") % int(d.level)
		UI.expand(b)
		g.add_child(b)
	places.add_child(g)
	v.add_child(UI.label("OFFLINE_DIFFICULTY", "small", UI.MUTED))
	var seg := Segmented.new([[0.6, "DIFF_CALM"], [1.0, "DIFF_NORMAL"], [1.45, "DIFF_WILD"]], offline_difficulty)
	seg.selected.connect(func(x: float) -> void: offline_difficulty = x)
	v.add_child(seg)
	if AccountManager.local == null:
		v.add_child(UI.label("MODE_OFFLINE_ONLINE_D", "small", UI.WARN, true))
	var root: Control = SceneManager.modal(v, 520)
	v.add_child(UI.hbox(UI.S3, [UI.spacer(), UI.button("CANCEL", "", "normal", func() -> void: SceneManager.close(root)), UI.button("START", "play", "primary", func() -> void:
		SceneManager.close(root)
		SceneManager.go("world", {"offline": {"biome": offline_biome, "difficulty": offline_difficulty, "stage": start_stage}}))]))


func _browser() -> void:
	if AccountManager.mode != AccountManager.Mode.ONLINE:
		_quick_play()
		return
	var list := UI.vbox(UI.S2)
	UI.expand(list)
	var scroll := UI.scroll(list)
	scroll.custom_minimum_size.y = minf(430.0, menu.size.y - 260.0)
	var v := UI.vbox(UI.S3, [UI.hbox(UI.S3, [UI.expand(UI.label("MODE_BROWSER", "heading"))]), scroll])
	var state := {"biome": "", "open": true}
	var filter := Segmented.new([["", "FILTER_ALL"], ["surface", "BIOME_SURFACE"], ["forest", "BIOME_FOREST"]], "", true)
	v.get_child(0).add_child(filter)
	var root: Control = SceneManager.modal(v, 900)
	root.set_meta("on_close", func() -> void: state.open = false)
	var fill := func() -> void:
		var res := await AccountManager.api.fetch("/v1/servers")
		if not state.open or not is_instance_valid(list):
			return
		UI.clear(list)
		if not res.ok:
			list.add_child(UI.empty_state("offline", str(res.error)))
			return
		var shown := 0
		for s: Dictionary in res.servers:
			if state.biome != "" and s.biome != state.biome:
				continue
			shown += 1
			list.add_child(_server_row(s, root))
		if shown == 0:
			list.add_child(UI.empty_state("server", "NO_SERVERS"))
	filter.selected.connect(func(b: String) -> void:
		state.biome = b
		fill.call())
	while state.open:
		await fill.call()
		await SceneManager.get_tree().create_timer(4.0).timeout


func _server_row(s: Dictionary, root: Control) -> Control:
	var full: bool = s.players >= s.capacity
	var ping: Variant = NetworkManager.known_pings.get(s.id)
	var d: Dictionary = Catalog.biomes.get(s.biome, Catalog.biomes.surface)
	var sub := "%s · %s · %s · %s" % [str(s.region).to_upper(), tr("BIOME_" + str(s.biome).to_upper()), tr("LEVEL_FROM") % int(d.level), tr("SERVER_BOTS") % int(s.bots)]
	if not s.friends.is_empty():
		sub += "\n" + tr("SERVER_FRIENDS") % ", ".join(PackedStringArray(s.friends))
	var players := UI.label("%d / %d" % [s.players, s.capacity], "body", UI.bad() if full else UI.TEXT)
	var ping_label := UI.label("%d ms" % ping if ping != null else "— ms", "small", UI.MUTED)
	ping_label.tooltip_text = tr("PING_HINT")
	ping_label.mouse_filter = Control.MOUSE_FILTER_STOP
	var go := UI.button("FULL" if full else "JOIN", "", "primary", func() -> void:
		SceneManager.close(root)
		SceneManager.go("world", {"online": true, "prefs": {"server": s.id}}))
	go.disabled = full
	return MenuPage.row("server", s.name, sub, [UI.icon("friends", 18, UI.MUTED), players, ping_label, go])
