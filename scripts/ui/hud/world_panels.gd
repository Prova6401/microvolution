class_name WorldPanels
extends RefCounted
## Contenuti delle finestre aperte durante la partita. Ogni funzione restituisce un controllo pronto.


static func title(text: String, close: Callable) -> Control:
	return UI.hbox(UI.S3, [UI.expand(UI.label(text, "title")), UI.icon_button("close", TranslationServer.translate("CLOSE"), close, 46)])


static func pause(screen: Control) -> Control:
	var v := UI.vbox(UI.S3)
	v.custom_minimum_size.x = 340
	var t := UI.label("PAUSE_TITLE", "title")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var online := not NetworkManager.can_hold()
	var note := UI.label("PAUSE_ONLINE" if online else ("PAUSE_ALONE" if NetworkManager.is_open() else "PAUSE_OFFLINE"), "small", UI.WARN if online else UI.MUTED, true)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)
	if NetworkManager.kind == NetworkManager.Kind.FRIENDS and not NetworkManager.is_open():
		v.add_child(room_code())
	v.add_child(UI.button("RESUME", "play", "primary", screen.close_panel))
	v.add_child(UI.button("NAV_MISSIONS", "missions", "normal", func() -> void: screen.open_panel("missions")))
	v.add_child(UI.button("NAV_SETTINGS", "settings", "normal", func() -> void: screen.open_panel("settings")))
	if SettingsManager.uses_touch():
		v.add_child(UI.button("TOUCH_EDIT", "drag", "normal", screen.edit_touch))
	if screen.back_to_editor():
		v.add_child(UI.button("BACK_EDITOR", "pencil", "normal", screen.leave))
	else:
		v.add_child(UI.button("LEAVE_MATCH", "exit", "danger", func() -> void:
			if not online or await SceneManager.confirm("LEAVE_TITLE", "LEAVE_TEXT", "LEAVE_MATCH", true):
				screen.leave()))
	return v


## Codice della stanza da passare agli amici.
static func room_code() -> Control:
	var code := str(NetworkManager.server_info.get("code", ""))
	return UI.hbox(UI.S2, [UI.label("FR_ROOM", "body", UI.MUTED), UI.expand(UI.label(code, "heading", UI.ACCENT)), UI.icon_button("copy", TranslationServer.translate("COPY"), func() -> void:
		DisplayServer.clipboard_set(code)
		SceneManager.toast(TranslationServer.translate("COPIED"), "check"), 46)])


## Pagine del menu riutilizzate in partita.
static func page(path: String, close: Callable) -> Control:
	var p: MenuPage = (load(path) as GDScript).new()
	p.menu = null
	var v := UI.vbox(UI.S3)
	UI.expand(v, true)
	var top := UI.hbox(0, [UI.spacer(), UI.button("CLOSE", "close", "normal", close)])
	v.add_child(p)
	v.add_child(top)
	(func() -> void: p.build()).call_deferred()
	return v


static func map(client: GameClient, layer: CreatureLayer, overlay: WorldOverlay, waypoint: Vector2, picked: Callable, close: Callable) -> Control:
	var m := WorldMap.new(true)
	m.client = client
	m.layer = layer
	m.overlay = overlay
	m.waypoint = waypoint
	UI.expand(m, true)
	m.picked.connect(func(p: Vector2) -> void:
		m.waypoint = Vector2.INF if m.waypoint != Vector2.INF and m.waypoint.distance_to(p) < 260.0 / m._zoom else p
		picked.call(m.waypoint))
	var v := UI.vbox(UI.S3)
	UI.expand(v, true)
	v.add_child(UI.hbox(UI.S2, [UI.expand(UI.label("SET_ACT_MAP", "title")), UI.icon_button("zoom_out", TranslationServer.translate("ZOOM_OUT"), func() -> void: m.zoom_by(1.0 / 1.4), 46), UI.icon_button("zoom_in", TranslationServer.translate("ZOOM_IN"), func() -> void: m.zoom_by(1.4), 46), UI.icon_button("close", TranslationServer.translate("CLOSE"), close, 46)]))
	v.add_child(m)
	var legend := UI.flow(UI.S4)
	for l: Array in [["chamber", "MAP_CHAMBER", UI.ACCENT], ["star", "MAP_EVENT", UI.WARN], ["skull", "EVENT_PREDATOR", UI.bad()], ["friends", "NAV_PARTY", UI.ACCENT], ["flag", "MAP_WAYPOINT", UI.WARN]]:
		legend.add_child(UI.hbox(6, [UI.icon(l[0], 18, l[2]), UI.label(l[1], "small", UI.MUTED)]))
	v.add_child(legend)
	return v


## Party e giocatori presenti: silenzia, segnala.
static func social(client: GameClient, close: Callable) -> Control:
	var open := NetworkManager.is_open()
	var v := UI.vbox(UI.S3, [title("PLAY_WHO" if open else "NAV_PARTY", close)])
	v.custom_minimum_size.x = 560
	var mates := client.party.filter(func(m: Dictionary) -> bool: return int(m.id) != client.my_id)
	if not NetworkManager.is_shared():
		v.add_child(UI.label("PARTY_ONLINE_ONLY", "body", UI.MUTED, true))
		return v
	if NetworkManager.kind == NetworkManager.Kind.FRIENDS:
		v.add_child(UI.label("PLAY_OPEN_D", "body", UI.MUTED, true) if open else room_code())
		v.add_child(UI.label(TranslationServer.translate("FR_HOST_IS") % (TranslationServer.translate("FR_YOU") if NetworkManager.is_host() else NetworkManager.room.host_name), "small", UI.MUTED))
		if NetworkManager.is_host() and not NetworkManager.room.listed:
			v.add_child(UI.label("FR_UNLISTED", "small", UI.WARN, true))
	elif PartyManager.in_party():
		v.add_child(UI.hbox(UI.S2, [UI.label("PARTY_CODE", "body", UI.MUTED), UI.label(str(PartyManager.party.get("code", "")), "heading", UI.ACCENT), UI.spacer(), UI.label(TranslationServer.translate("PARTY_BONUS_NOW") % roundi(float(Catalog.balance.party.xp_bonus.get(str(mini(client.party.size(), 5)), 0.0)) * 100.0), "small", UI.ACCENT_2)]))
	if mates.is_empty() and not open:
		v.add_child(UI.label("PARTY_NOBODY", "body", UI.MUTED, true))
	for m: Dictionary in mates:
		var muted: Array = SettingsManager.read("muted")
		var mute := UI.icon_button("mute" if muted.has(m.a) else "volume", TranslationServer.translate("MUTE"), Callable(), 42)
		mute.pressed.connect(func() -> void:
			var list: Array = (SettingsManager.read("muted") as Array).duplicate()
			if list.has(m.a):
				list.erase(m.a)
			else:
				list.append(m.a)
			SettingsManager.write("muted", list)
			mute.set_icon_name("mute" if list.has(m.a) else "volume"))
		v.add_child(MenuPage.row("friends", m.n, TranslationServer.translate("PARTY_MATE_INFO") % [int(m.m), roundi(Vector2(m.x, m.y).distance_to(client.render_pos) / 10.0)], [mute] + _report(client, int(m.id), str(m.n))))
	var players := client.people().filter(func(r: Dictionary) -> bool: return int(r.i) != client.my_id and not mates.any(func(m: Dictionary) -> bool: return int(m.id) == int(r.i)))
	if not players.is_empty() and not open:
		v.add_child(UI.label("MATCH_PLAYERS", "heading"))
	for r: Dictionary in players:
		v.add_child(MenuPage.row("creature", Blueprint.clean_name(str(r.n)), TranslationServer.translate("MASS_N") % int(r.m) + ("" if int(r.get("st", client.stage)) == client.stage else "  ·  " + TranslationServer.translate("STAGE_" + str(Catalog.stage(int(r.st)).id).to_upper())), _report(client, int(r.i), str(r.n))))
	if open and players.is_empty():
		v.add_child(UI.label("PLAY_ALONE", "body", UI.MUTED, true))
	return v


## Le segnalazioni arrivano a qualcuno solo su un server dedicato: tra giocatori il tasto non c'è.
static func _report(client: GameClient, id: int, who: String) -> Array:
	if NetworkManager.kind != NetworkManager.Kind.ONLINE:
		return []
	var b := UI.icon_button("flag", TranslationServer.translate("REPORT"), Callable(), 42)
	b.pressed.connect(func() -> void:
		if await SceneManager.confirm("REPORT", TranslationServer.translate("REPORT_TEXT") % who, "REPORT", true):
			client.request({"r": "report", "id": id})
			b.disabled = true
			SceneManager.toast(TranslationServer.translate("REPORT_SENT"), "check"))
	return [b]


static func death(e: Dictionary, before: Dictionary, screen: Control) -> Control:
	var v := UI.vbox(UI.S4)
	v.custom_minimum_size.x = 640
	var cause := ""
	if str(e.killer) != "":
		cause = TranslationServer.translate("DEATH_BY") % (e.killer if e.killer != "boss" else TranslationServer.translate("BOSS_NAME"))
	else:
		cause = TranslationServer.translate("DEATH_" + str(e.cause).to_upper())
	var head := UI.vbox(2, [UI.label("DEATH_TITLE", "title"), UI.label(cause, "body", UI.MUTED, true)])
	var show := CreatureDisplay.make(before.get("blueprint", {}), Vector2(150, 90))
	show.view.modulate = Color(0.75, 0.85, 0.95, 0.75)
	v.add_child(UI.hbox(UI.S4, [UI.expand(head), show]))
	var big := UI.hbox(UI.S3)
	for g: Array in [["star", "+%s XP" % LocalizationManager.number(e.xp), UI.ACCENT_2], ["dna", "+%s DNA" % LocalizationManager.number(e.dna), UI.DNA], ["trophy", TranslationServer.translate("RANK_N") % int(e.rank), UI.WARN]]:
		var p := UI.panel(UI.Glass.CLEAR, 14, 16)
		var l := UI.label(g[1], "heading", g[2])
		p.add_child(UI.hbox(10, [UI.icon(g[0], 26, g[2]), l]))
		big.add_child(UI.expand(p))
	v.add_child(big)
	var g := UI.grid(4 if screen.size.x > 900 else 2, UI.S2)
	var rows := [["clock", "D_TIME", LocalizationManager.duration(e.time)], ["mass", "D_MASS", LocalizationManager.number(floorf(e.max_mass))], ["ab_bite", "D_KILLS", str(int(e.kills))], ["diet", "D_FOOD", LocalizationManager.number(e.food)],
		["map", "D_BIOMES", str(int(e.biomes))], ["star", "D_EVENTS", str(int(e.events))], ["party", "D_PARTY", "+%s" % LocalizationManager.number(e.party_xp)], ["missions", "D_MISSIONS", str(int(before.get("missions_done", 0)))]]
	for r: Array in rows:
		var p := UI.panel(UI.Glass.CLEAR, 10, 14)
		p.add_child(UI.hbox(8, [UI.icon(r[0], 20, UI.ACCENT), UI.vbox(0, [UI.label(r[2], "body"), UI.label(r[1], "caption", UI.MUTED)])]))
		g.add_child(UI.expand(p))
	v.add_child(g)
	if e.volatile:
		v.add_child(UI.label("DEATH_VOLATILE", "small", UI.WARN, true))
	var row := UI.flow(UI.S3)
	row.add_child(UI.button("RESPAWN", "reset", "primary", func() -> void: screen.respawn(false)))
	if client_has_party(screen.client):
		row.add_child(UI.button("RESPAWN_PARTY", "party", "normal", func() -> void: screen.respawn(true)))
	row.add_child(UI.button("EDIT_CREATURE", "pencil", "normal", func() -> void: screen.open_editor(true)))
	row.add_child(UI.button("BACK_EDITOR" if screen.back_to_editor() else "MENU", "home", "normal", screen.leave))
	v.add_child(row)
	return v


static func client_has_party(client: GameClient) -> bool:
	return client.party.any(func(m: Dictionary) -> bool: return int(m.id) != client.my_id and m.s != "dead" and m.s != "away")


## Strumenti della sandbox: agiscono sul server locale, mai disponibili online.
static func sandbox(client: GameClient) -> Control:
	var p := UI.panel(UI.Glass.DEEP, 14, 20)
	p.custom_minimum_size.x = 250
	var v := UI.vbox(7)
	p.add_child(v)
	v.add_child(UI.label("MODE_SANDBOX", "heading"))
	var dev := func(cmd: String, extra: Dictionary = {}) -> void:
		var m := {"r": "dev", "cmd": cmd}
		m.merge(extra)
		client.request(m)
	# Massa mostrata: da 10 a 1500 nella goccia, da 500 a 75.000 in mare.
	var shown := func(x: float) -> float: return 10.0 * pow(150.0, x) * client.world.scale
	var start := clampf(log(maxf(client.my_mass, 10.0) / 10.0) / log(150.0), 0.0, 1.0)
	var mass := GlassSlider.make(0.0, 1.0, start, 0.01)
	var ml := UI.label(TranslationServer.translate("MASS_N") % roundi(client.shown_mass()), "small", UI.MUTED)
	mass.value_changed.connect(func(x: float) -> void: ml.text = TranslationServer.translate("MASS_N") % roundi(shown.call(x)))
	mass.drag_ended.connect(func() -> void: dev.call("mass", {"v": shown.call(mass.value)}))
	v.add_child(ml)
	v.add_child(mass)
	var small := func(text: String, icon_name: String, action: Callable) -> GlassButton:
		var b := UI.button(text, icon_name, "normal", action)
		b.set_padding(Vector4(12, 6, 14, 6))
		return b
	var diet := {"i": 0}
	var foods := ["algae", "remains", "detritus", "mineral", "helix", "kelp", "seafruit", "shrimp", "crab", "krill", "anchovy", "squid", "roe", "pearl"]
	v.add_child(small.call("SBX_STAGE", "evolution", func() -> void: dev.call("stage", {"v": (client.stage + 1) % Catalog.stages.size()})))
	v.add_child(small.call("SBX_HEAL", "heart", func() -> void: dev.call("heal")))
	v.add_child(small.call("SBX_FOOD", "diet", func() -> void:
		dev.call("food", {"v": foods[diet.i % foods.size()]})
		diet.i += 1))
	v.add_child(small.call("SBX_DUMMY", "defense", func() -> void: dev.call("dummy")))
	var kinds := ["hunter", "grazer", "tank", "drifter", "cleaner"]
	v.add_child(small.call("SBX_BOT", "bot", func() -> void: dev.call("bot", {"v": kinds.pick_random(), "m": randf_range(0.6, 1.5)})))
	var ev := {"i": 0}
	var types: Array = Catalog.events.types.keys()
	v.add_child(small.call("SBX_EVENT", "star", func() -> void:
		dev.call("event", {"v": types[ev.i % types.size()]})
		ev.i += 1))
	v.add_child(small.call("SBX_CLEAR", "trash", func() -> void: dev.call("clear")))
	for b in v.get_children():
		if b is BaseButton or b is GlassSlider:
			b.focus_mode = Control.FOCUS_NONE
	return p
