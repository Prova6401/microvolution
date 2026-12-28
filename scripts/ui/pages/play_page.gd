class_name PlayPage
extends MenuPage
## Pagina Gioca: due tasti. "Gioca" entra nella partita aperta di chi sta già giocando, oppure ne apre una;
## "Amici" apre una partita privata con un codice.

static var start_stage := 0


func build() -> void:
	var line := UI.hbox(UI.S4)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.expand(line, true)
	add_child(line)
	line.add_child(_creature_caption())
	var v := panel(line, 1.0, false)      # alto quanto serve: il tasto «Gioca» deve vedersi sempre per intero
	var side: Control = line.get_child(1)
	side.size_flags_horizontal = Control.SIZE_SHRINK_END
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	side.custom_minimum_size = Vector2(420 if not menu.compact else 350, 0)
	if UI.touch():
		v.add_theme_constant_override("separation", UI.S2)
	var dedicated := AccountManager.mode == AccountManager.Mode.ONLINE
	var open := NetworkManager.can_open()
	var with_others := "MODE_PLAY_D" if not UI.touch() else "MODE_PLAY_T"
	var alone := "MODE_PLAY_WEB_D" if not NetworkManager.can_share() else "MODE_PLAY_SOLO_D"
	var first := _mode("play", "MODE_PLAY", "MODE_QUICK_D" if dedicated else (with_others if open else alone), _quick_play if dedicated else _play, "primary", 46)
	v.add_child(first)
	v.add_child(_mode("friends", "MODE_FRIENDS", "MODE_FRIENDS_D", _friends, "normal", 38))
	if dedicated:
		var browse := UI.icon_button("server", tr("MODE_BROWSER"), _browser)
		browse.size_flags_horizontal = Control.SIZE_SHRINK_END
		v.add_child(browse)
	elif AccountManager.stage_open(1):
		_stage_choice(v)
	else:
		start_stage = 0
	first.grab_focus.call_deferred()


func _play() -> void:
	launch({"play": {"stage": start_stage}}, start_stage)


## Ogni stadio vuole un corpo adatto: se all'essere in uso manca, prima lo si crea nell'editor.
static func launch(args: Dictionary, stage: int) -> void:
	var from := AccountManager.form_for(stage - 1)
	if from.is_empty():
		from = AccountManager.active_creature()
	if not AccountManager.missing_traits(stage).is_empty():      # prima i caratteri, poi il corpo
		SceneManager.go("genes", {"stage": stage, "blueprint": from.blueprint, "then": args})
		return
	if not AccountManager.form_for(stage).is_empty():
		SceneManager.go("world", args)
		return
	SceneManager.go("editor", {"blueprint": from.blueprint, "morph": stage, "then": args})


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
	if not UI.touch():
		box.add_child(UI.gap(10))
	var ver := UI.label("v" + NetworkManager.version(), "caption", UI.FAINT)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(ver)
	return box


func _mode(icon_name: String, title: String, text: String, action: Callable, kind: String, icon_size: int) -> GlassButton:
	var main := kind == "primary"
	var info := UI.vbox(3, [UI.label(title, "title" if main else "heading"), UI.label(text, "small", UI.TEXT if main else UI.MUTED, true)])
	UI.expand(info)
	var b := GlassButton.new()
	b.setup("", "", kind)
	b.set_content(UI.hbox(UI.S4, [UI.icon(icon_name, icon_size, UI.TEXT if main else UI.ACCENT), info]), Vector4(20, 18, 18, 20) if not UI.touch() else Vector4(18, 12, 14, 13))
	b.pressed.connect(action)
	return b


## Stanza tra amici: basta lo stesso codice. Il primo che entra ospita la partita sul proprio dispositivo.
func _friends() -> void:
	if not NetworkManager.can_share():
		SceneManager.toast(tr("FR_NO_WEB"), "warning", UI.WARN)
		return
	var v := UI.vbox(UI.S3, [UI.label("MODE_FRIENDS", "heading"), UI.label("FR_HOW", "small", UI.MUTED, true)])
	# Chi è già in partita si raggiunge con un tocco, senza scambiarsi codici.
	var playing := AccountManager.friends.friends.filter(func(x: Dictionary) -> bool: return x.on and x.place.has("room"))
	for x: Dictionary in playing.slice(0, 3):
		v.add_child(MenuPage.row("avatar_" + str(x.avatar), x.name, FriendsPage.state_text(x), [UI.button("FRIEND_JOIN", "play", "normal", func() -> void:
			SceneManager.close_all()
			AccountManager.friends.join(x))], UI.good()))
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
	if AccountManager.stage_open(1):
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
		launch({"friends": {"code": f.text, "coop": state.coop, "stage": start_stage}}, start_stage)
	f.text_submitted.connect(go)
	v.add_child(UI.hbox(UI.S3, [UI.spacer(), UI.button("CANCEL", "", "normal", func() -> void: SceneManager.close(root)), UI.button("FR_ENTER", "play", "primary", go)]))


func _quick_play() -> void:
	if AccountManager.mode != AccountManager.Mode.ONLINE:
		menu.open("profile", {"tab": "account"})
		SceneManager.toast(tr("MODE_NEEDS_ONLINE"), "globe")
		return
	SceneManager.go("world", {"online": true, "prefs": {"pings": NetworkManager.known_pings, "region": SettingsManager.read("region")}})


## Da dove si parte: compaiono gli stadi già raggiunti almeno una volta.
func _stage_choice(v: Control) -> void:
	if UI.touch():
		_stage_steps(v)
		return
	v.add_child(UI.label("OFFLINE_STAGE", "small", UI.MUTED))
	var list := []
	for i in Catalog.stages.size():
		if AccountManager.stage_open(i):
			list.append([i, "STAGE_" + str(Catalog.stages[i].id).to_upper()])
	start_stage = mini(start_stage, list.size() - 1)
	var note := UI.label("STAGE_%s_D" % str(Catalog.stage(start_stage).id).to_upper(), "caption", UI.FAINT, true)
	var seg := Segmented.new(list, start_stage)
	seg.selected.connect(func(x: int) -> void:
		start_stage = x
		note.text = "STAGE_%s_D" % str(Catalog.stage(x).id).to_upper())
	v.add_child(seg)
	v.add_child(note)


## Con le dita: due frecce grandi e in mezzo il mare scelto.
func _stage_steps(v: Control) -> void:
	var most := 0
	for i in Catalog.stages.size():
		if AccountManager.stage_open(i):
			most = i
	start_stage = mini(start_stage, most)
	var name_label := UI.label("", "body")
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var note := UI.label("OFFLINE_STAGE", "caption", UI.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var box := UI.vbox(0, [note, name_label])
	UI.expand(box)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var back := UI.icon_button("back", tr("BACK"), Callable())
	var next := UI.icon_button("next", tr("CONTINUE"), Callable())
	var show := func() -> void:
		name_label.text = "STAGE_" + str(Catalog.stage(start_stage).id).to_upper()
		back.disabled = start_stage <= 0
		next.disabled = start_stage >= most
	back.pressed.connect(func() -> void:
		start_stage = maxi(start_stage - 1, 0)
		show.call())
	next.pressed.connect(func() -> void:
		start_stage = mini(start_stage + 1, most)
		show.call())
	show.call()
	v.add_child(UI.hbox(UI.S2, [back, box, next]))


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
