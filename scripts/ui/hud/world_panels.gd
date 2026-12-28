class_name WorldPanels
extends RefCounted
## Contenuti delle finestre aperte durante la partita. Ogni funzione restituisce un controllo pronto.


static func title(text: String, close: Callable) -> Control:
	return UI.hbox(UI.S3, [UI.expand(UI.label(text, "title")), UI.icon_button("close", TranslationServer.translate("CLOSE"), close, 46)])


## Pulsante quadrato, icona sopra e testo sotto: comodo da prendere con un dito.
static func tile(text: String, icon_name: String, action: Callable, kind: String = "normal") -> GlassButton:
	var l := UI.label(text, "small", UI.TEXT, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ic := UI.icon(icon_name, 30, UI.TEXT if kind != "normal" else UI.ACCENT)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var v := UI.vbox(6, [ic, l])
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var b := GlassButton.new()
	b.setup("", "", kind)
	b.set_content(v, Vector4(8, 10, 8, 10), 20.0)
	b.min_size(118, 92)
	b.accessibility_name = TranslationServer.translate(text)
	UI.expand(b)
	b.pressed.connect(action)
	return b


static func pause(screen: Control) -> Control:
	var touch := UI.touch()
	var v := UI.vbox(UI.S3)
	v.custom_minimum_size.x = 340 if not touch else 560
	var online := not NetworkManager.can_hold()
	var note := UI.label("PAUSE_ONLINE" if online else ("PAUSE_ALONE" if NetworkManager.is_open() else "PAUSE_OFFLINE"), "small", UI.WARN if online else UI.MUTED, true)
	var quit := func() -> void:
		if not online or await SceneManager.confirm("LEAVE_TITLE", "LEAVE_TEXT", "LEAVE_MATCH", true):
			screen.leave()
	var room := NetworkManager.kind == NetworkManager.Kind.FRIENDS and not NetworkManager.is_open()
	if touch:
		var go := UI.button("RESUME", "play", "primary", screen.close_panel).min_size(190, 60)
		v.add_child(UI.hbox(UI.S3, [UI.expand(UI.vbox(2, [UI.label("PAUSE_TITLE", "title"), note])), go]))
		if room:
			v.add_child(room_code())
		var g := UI.grid(3, UI.S3)
		if NetworkManager.is_shared():
			g.add_child(tile("PLAY_WHO", "friends", func() -> void: screen.open_panel("party")))
		g.add_child(tile("SET_ACT_MAP", "map", func() -> void: screen.open_panel("map")))
		g.add_child(tile("GV_TITLE", "genome", func() -> void: screen.open_panel("genome")))
		g.add_child(tile("NAV_MISSIONS", "missions", func() -> void: screen.open_panel("missions")))
		g.add_child(tile("NAV_SETTINGS", "settings", func() -> void: screen.open_panel("settings")))
		g.add_child(tile("TOUCH_EDIT", "drag", screen.edit_touch))
		if screen.client.mode == "sandbox":
			g.add_child(tile("MODE_SANDBOX", "test", func() -> void: screen.open_panel("tools")))
		if screen.back_to_editor():
			g.add_child(tile("BACK_EDITOR", "pencil", screen.leave))
		else:
			g.add_child(tile("LEAVE_MATCH", "exit", quit, "danger"))
		v.add_child(g)
		return v
	var t := UI.label("PAUSE_TITLE", "title")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)
	if room:
		v.add_child(room_code())
	v.add_child(UI.button("RESUME", "play", "primary", screen.close_panel))
	if NetworkManager.is_shared():
		v.add_child(UI.button("PLAY_WHO", "friends", "normal", func() -> void: screen.open_panel("party")))
	v.add_child(UI.button("GV_TITLE", "genome", "normal", func() -> void: screen.open_panel("genome")))
	v.add_child(UI.button("NAV_MISSIONS", "missions", "normal", func() -> void: screen.open_panel("missions")))
	v.add_child(UI.button("NAV_SETTINGS", "settings", "normal", func() -> void: screen.open_panel("settings")))
	if screen.back_to_editor():
		v.add_child(UI.button("BACK_EDITOR", "pencil", "normal", screen.leave))
	else:
		v.add_child(UI.button("LEAVE_MATCH", "exit", "danger", quit))
	return v


## Dentro una Camera Evolutiva: cambiare il corpo o potenziarsi, poi si torna in acqua.
static func chamber(screen: Control) -> Control:
	var v := UI.vbox(UI.S3 if UI.touch() else UI.S4)
	v.add_child(UI.hbox(UI.S3, [UI.icon("chamber", 34, UI.ACCENT), UI.expand(UI.label("MAP_CHAMBER", "title")), MenuPage.dna_label(AccountManager.dna())]))
	v.add_child(UI.label("CHAMBER_SAFE", "small", UI.MUTED, true))
	var rich := Upgrades.ready(AccountManager.upgrades(), AccountManager.level(), AccountManager.dna())
	var g := UI.grid(2, UI.S3)
	g.add_child(tile("UPG_TITLE", "dna", func() -> void: screen.open_panel("upgrades"), "primary" if rich else "normal"))
	g.add_child(tile("CHAMBER_BODY", "evolution", func() -> void: screen.open_editor(false), "normal"))
	v.add_child(g)
	v.add_child(UI.button("CHAMBER_LEAVE", "exit", "normal", screen.close_panel))
	return v


## Codice della stanza da passare agli amici.
static func room_code() -> Control:
	var code := str(NetworkManager.server_info.get("code", ""))
	return UI.hbox(UI.S2, [UI.label("FR_ROOM", "body", UI.MUTED), UI.expand(UI.label(code, "heading", UI.ACCENT)), UI.icon_button("copy", TranslationServer.translate("COPY"), func() -> void:
		DisplayServer.clipboard_set(code)
		SceneManager.toast(TranslationServer.translate("COPIED"), "check"), 46)])


## Pagine del menu riutilizzate in partita: il tasto per chiudere sta nella testata, sempre visibile.
static func page(path: String, close: Callable) -> Control:
	var p: MenuPage = (load(path) as GDScript).new()
	p.menu = null
	p.on_close = close
	(func() -> void: p.build()).call_deferred()
	return p


## Che cosa serve per passare al mondo successivo, e dove trovare ciò che manca.
static func passage(screen: Control, close: Callable) -> Control:
	var client: GameClient = screen.client
	var steps := Passage.progress(client.world, client.path, client.shown_mass())
	var next := TranslationServer.translate("STAGE_" + str(Catalog.stage(client.world.stage + 1).id).to_upper())
	var head := title(TranslationServer.translate("PASS_TITLE") % next, close)
	(head.get_child(0) as Label).auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var v := UI.vbox(UI.S3, [head, UI.label("PASS_FREE_D" if client.path.free else "PASS_D", "small", UI.MUTED, true)])
	var touch := UI.touch()
	v.custom_minimum_size.x = minf(640.0 if not touch else 900.0, screen.size.x - 100.0)
	var list := UI.vbox(UI.S3)
	UI.expand(list)
	var side := UI.vbox(UI.S3)      # schermo basso e largo: le regioni di lato, tutto si vede insieme
	UI.expand(side)
	for k: String in steps:
		var p: Array = steps[k]
		var done: bool = p[0] >= p[1]
		var n := UI.label(PassageChip.count_text(p), "body", UI.good() if done else UI.TEXT)
		n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var texts := UI.vbox(3, [UI.hbox(UI.S2, [UI.expand(UI.label("PASS_" + k.to_upper(), "heading")), n]), Meter.make(clampf(float(p[0]) / maxf(float(p[1]), 1.0), 0.0, 1.0), UI.good() if done else UI.ACCENT_2, 9.0)])
		if not done and k != "mass":
			texts.add_child(UI.label("PASS_%s_D" % k.to_upper(), "small", UI.MUTED, true))
		if k == "b":
			var chips := UI.flow(UI.S2)
			var ids := client.world.regions()
			for id: String in ids.filter(func(x: String) -> bool: return not client.path.b.has(x)) + ids.filter(func(x: String) -> bool: return client.path.b.has(x)):
				var name_ := "BIOME_" + id.to_upper()
				if client.path.b.has(id):
					chips.add_child(UI.chip(name_, "check", UI.good()))
				else:
					chips.add_child(UI.button(name_, "flag", "normal", func() -> void: screen.guide_to(nearest_region(client, id))))
			texts.add_child(chips)
		var mark := UI.icon("check" if done else PassageChip.ICONS[k], 30, UI.good() if done else UI.ACCENT_2)
		mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var row := UI.hbox(UI.S3, [mark, UI.expand(texts)])
		if not done and k in ["z", "g"]:
			var at := nearest_place(client) if k == "z" else nearest_game(client)
			var b := UI.icon_button("flag", TranslationServer.translate("PASS_GUIDE" if at != Vector2.INF else "PASS_NO_GAME"), func() -> void: screen.guide_to(at), 52)
			b.disabled = at == Vector2.INF
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(b)
		(side if touch and k == "b" else list).add_child(row)
	var both: Control = UI.hbox(UI.S5, [list, side]) if touch and side.get_child_count() > 0 else list
	UI.expand(both)
	var s := UI.scroll(both)
	s.custom_minimum_size.y = clampf(100.0 + 92.0 * steps.size(), 100.0, maxf(screen.size.y - (170.0 if UI.touch() else 300.0), 160.0))
	v.add_child(s)
	return v


static func nearest_region(client: GameClient, id: String) -> Vector2:
	return _nearest(client, client.world.sites.filter(func(s: Dictionary) -> bool: return s.biome == id and client.world.biome_at(s.pos) == id).map(func(s: Dictionary) -> Vector2: return s.pos))


## Il luogo non ancora visitato più vicino; le nicchie, dove entrano solo i piccoli, per ultime.
static func nearest_place(client: GameClient) -> Vector2:
	var seen: Array = client.path.get("v", [])
	var left := range(client.world.hotspots.size()).filter(func(i: int) -> bool: return not seen.has(i)).map(func(i: int) -> Dictionary: return client.world.hotspots[i])
	var wide := left.filter(func(h: Dictionary) -> bool: return h.kind != "hidden")
	return _nearest(client, (wide if not wide.is_empty() else left).map(func(h: Dictionary) -> Vector2: return h.pos))


static func nearest_game(client: GameClient) -> Vector2:
	return _nearest(client, client.events.values().filter(GameClient.is_challenge).map(func(e: Dictionary) -> Vector2: return Vector2(e.x, e.y)))


static func _nearest(client: GameClient, points: Array) -> Vector2:
	var best := Vector2.INF
	for p: Vector2 in points:
		if best == Vector2.INF or p.distance_squared_to(client.render_pos) < best.distance_squared_to(client.render_pos):
			best = p
	return best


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
	var smaller := UI.icon_button("zoom_out", TranslationServer.translate("ZOOM_OUT"), func() -> void: m.zoom_by(1.0 / 1.4), 46)
	var bigger := UI.icon_button("zoom_in", TranslationServer.translate("ZOOM_IN"), func() -> void: m.zoom_by(1.4), 46)
	var quit := UI.icon_button("close", TranslationServer.translate("CLOSE"), close, 46)
	if UI.touch():      # schermo basso e largo: titolo e legenda di lato, tutta l'altezza alla mappa
		var side := UI.vbox(UI.S3, [UI.label("SET_ACT_MAP", "title")])
		side.custom_minimum_size.x = 168
		for l: Control in _legend():
			side.add_child(l)
		side.add_child(UI.spacer())
		side.add_child(UI.label("MAP_TOUCH", "caption", UI.FAINT, true))
		var h := UI.hbox(UI.S3, [side, m, UI.vbox(UI.S2, [quit, UI.spacer(), bigger, smaller])])
		UI.expand(h, true)
		return h
	var v := UI.vbox(UI.S3)
	UI.expand(v, true)
	v.add_child(UI.hbox(UI.S2, [UI.expand(UI.label("SET_ACT_MAP", "title")), smaller, bigger, quit]))
	v.add_child(m)
	var legend := UI.flow(UI.S4)
	for l: Control in _legend():
		legend.add_child(l)
	v.add_child(legend)
	return v


static func _legend() -> Array:
	var dot := Panel.new()
	dot.add_theme_stylebox_override("panel", UI.box(UI.HUMAN, 7, Color.WHITE, 2))
	dot.custom_minimum_size = Vector2(14, 14)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var out := [UI.hbox(6, [dot, UI.label("PLAY_WHO", "small", UI.MUTED)])]
	for l: Array in [["chamber", "MAP_CHAMBER", UI.ACCENT], ["star", "MAP_EVENT", UI.WARN], ["skull", "EVENT_PREDATOR", UI.bad()], ["friends", "NAV_PARTY", UI.ACCENT], ["flag", "MAP_WAYPOINT", UI.WARN]]:
		out.append(UI.hbox(6, [UI.icon(l[0], 18, l[2]), UI.label(l[1], "small", UI.MUTED)]))
	return out


## Chi c'è in partita: da qui si chiede l'amicizia o il party senza uscire. Dove serve, anche silenzia e segnala.
static func social(screen: Control, close: Callable) -> Control:
	var client: GameClient = screen.client
	var open := NetworkManager.is_open()
	var v := UI.vbox(UI.S3, [title("PLAY_WHO", close)])
	v.custom_minimum_size.x = minf(620.0, screen.size.x - 100.0)
	if not NetworkManager.is_shared():
		v.add_child(UI.label("PARTY_ONLINE_ONLY", "body", UI.MUTED, true))
		return v
	var list := UI.vbox(UI.S2)
	UI.expand(list)
	if NetworkManager.kind == NetworkManager.Kind.FRIENDS:
		v.add_child(UI.label("PLAY_OPEN_D", "small", UI.MUTED, true) if open else room_code())
		if NetworkManager.is_host() and not NetworkManager.room.listed:
			v.add_child(UI.label("FR_UNLISTED", "small", UI.WARN, true))
	elif PartyManager.in_party():
		v.add_child(UI.hbox(UI.S2, [UI.label("PARTY_CODE", "body", UI.MUTED), UI.label(str(PartyManager.party.get("code", "")), "heading", UI.ACCENT), UI.spacer(), UI.label(TranslationServer.translate("PARTY_BONUS_NOW") % roundi(float(Catalog.balance.party.xp_bonus.get(str(mini(client.party.size(), 5)), 0.0)) * 100.0), "small", UI.ACCENT_2)]))
	var mates := client.party.filter(func(m: Dictionary) -> bool: return int(m.id) != client.my_id)
	if not mates.is_empty():
		var head := UI.hbox(UI.S3, [UI.expand(UI.label("NAV_PARTY", "heading"))])
		if client.team != "":
			head.add_child(UI.button("PARTY_LEAVE", "exit", "normal", screen.leave_party))
		list.add_child(head)
	for m: Dictionary in mates:
		var muted: Array = SettingsManager.read("muted")
		var mute := UI.icon_button("mute" if muted.has(m.a) else "volume", TranslationServer.translate("MUTE"), Callable(), 42)
		mute.pressed.connect(func() -> void:
			var quiet: Array = (SettingsManager.read("muted") as Array).duplicate()
			if quiet.has(m.a):
				quiet.erase(m.a)
			else:
				quiet.append(m.a)
			SettingsManager.write("muted", quiet)
			mute.set_icon_name("mute" if quiet.has(m.a) else "volume"))
		var acts := [mute] + _report(client, int(m.id), str(m.n))
		acts.push_front(_friend(screen, {"i": m.id, "n": m.n, "st": m.get("st", client.stage)}))
		var where := "" if int(m.get("st", client.stage)) != client.stage else "  ·  %d" % roundi(Vector2(m.x, m.y).distance_to(client.render_pos) / 10.0)
		list.add_child(MenuPage.row("party", m.n, _points(client, m) + where, acts))
	var players := client.people().filter(func(r: Dictionary) -> bool: return not (int(r.i) == client.my_id and int(r.get("st", client.stage)) == client.stage) and not mates.any(func(m: Dictionary) -> bool: return int(m.id) == int(r.i) and str(m.n) == str(r.n)))
	if not players.is_empty() and not mates.is_empty():
		list.add_child(UI.label("MATCH_PLAYERS", "heading"))
	for r: Dictionary in players:
		var acts := _report(client, int(r.i), str(r.n))
		if NetworkManager.kind == NetworkManager.Kind.FRIENDS:
			acts.push_front(_ask(screen, "party", r, "party", "ASK_PARTY"))
			acts.push_front(_friend(screen, r))
		list.add_child(MenuPage.row("profile", Blueprint.clean_name(str(r.n)), _points(client, r), acts, UI.HUMAN.lightened(0.25)))
	if players.is_empty() and mates.is_empty():
		list.add_child(UI.empty_state("friends", "PLAY_ALONE" if NetworkManager.kind == NetworkManager.Kind.FRIENDS else "PARTY_NOBODY"))
	var s := UI.scroll(list)
	var rows := players.size() + mates.size()
	s.custom_minimum_size.y = clampf(rows * 78.0 + (90.0 if not mates.is_empty() else 20.0), 150.0, maxf(screen.size.y - (210.0 if UI.touch() else 330.0), 160.0))
	v.add_child(s)
	return v


static func _points(client: GameClient, r: Dictionary) -> String:
	var st := int(r.get("st", client.stage))
	return TranslationServer.translate("POINTS_N") % LocalizationManager.number(float(r.m)) + ("" if st == client.stage else "  ·  " + TranslationServer.translate("STAGE_" + str(Catalog.stage(st).id).to_upper()))


static func _friend(screen: Control, r: Dictionary) -> Control:
	if AccountManager.friends.friends.any(func(f: Dictionary) -> bool: return str(f.name) == str(r.n)):
		return UI.chip("ASK_IS_FRIEND", "check", UI.good())
	return _ask(screen, "friend", r, "user_plus", "ASK_FRIEND")


static func _ask(screen: Control, kind: String, r: Dictionary, icon_name: String, text: String) -> Control:
	if screen.asked(kind, r):
		return UI.chip("ASK_WAITING", "clock", UI.MUTED)
	var b := UI.button(text, icon_name, "normal", func() -> void: screen.ask(kind, r))
	b.set_padding(Vector4(14, 8, 16, 8))
	return b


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
	if UI.touch():
		v.add_theme_constant_override("separation", UI.S3)
	var cause := ""
	if str(e.killer) != "":
		cause = TranslationServer.translate("DEATH_BY") % (e.killer if e.killer != "boss" else TranslationServer.translate("BOSS_NAME"))
	else:
		cause = TranslationServer.translate("DEATH_" + str(e.cause).to_upper())
	var head := UI.vbox(2, [UI.label("DEATH_TITLE", "title"), UI.label(cause, "body", UI.MUTED, true)])
	var touch := UI.touch()
	var show := CreatureDisplay.make(before.get("blueprint", {}), Vector2(150, 90 if not touch else 66))
	show.view.modulate = Color(0.75, 0.85, 0.95, 0.75)
	v.add_child(UI.hbox(UI.S4, [UI.expand(head), show]))
	var big := UI.hbox(UI.S3)
	for g: Array in [["star", "+%s XP" % LocalizationManager.number(e.xp), UI.ACCENT_2], ["dna", "+%s DNA" % LocalizationManager.number(e.dna), UI.DNA], ["trophy", TranslationServer.translate("RANK_N") % int(e.rank), UI.WARN]]:
		var p := UI.panel(UI.Glass.CLEAR, 14 if not touch else 9, 16)
		var l := UI.label(g[1], "heading", g[2])
		p.add_child(UI.hbox(10, [UI.icon(g[0], 26, g[2]), l]))
		big.add_child(UI.expand(p))
	v.add_child(big)
	var g := UI.grid(4 if screen.size.x > 900 else 2, UI.S2)
	var rows := [["clock", "D_TIME", LocalizationManager.duration(e.time)], ["mass", "D_MASS", LocalizationManager.number(floorf(e.max_mass))], ["ab_bite", "D_KILLS", str(int(e.kills))], ["diet", "D_FOOD", LocalizationManager.number(e.food)],
		["map", "D_BIOMES", str(int(e.biomes))], ["star", "D_EVENTS", str(int(e.events))], ["party", "D_PARTY", "+%s" % LocalizationManager.number(e.party_xp)], ["missions", "D_MISSIONS", str(int(before.get("missions_done", 0)))]]
	for r: Array in rows.slice(0, 4) if touch else rows:
		var p := UI.panel(UI.Glass.CLEAR, 10, 14)
		p.add_child(UI.hbox(8, [UI.icon(r[0], 20, UI.ACCENT), UI.vbox(0, [UI.label(r[2], "body"), UI.label(r[1], "caption", UI.MUTED)])]))
		g.add_child(UI.expand(p))
	v.add_child(g)
	if e.volatile and not touch:
		v.add_child(UI.label("DEATH_VOLATILE", "small", UI.WARN, true))
	var again := UI.button("RESPAWN", "reset", "primary", func() -> void: screen.respawn(false))
	var row: Container = UI.hbox(UI.S3) if touch else UI.flow(UI.S3)
	row.add_child(again)
	if touch:
		again.min_size(230, 64)
		UI.expand(again)
	if client_has_party(screen.client):
		row.add_child(UI.button("RESPAWN_PARTY", "party", "normal", func() -> void: screen.respawn(true)))
	row.add_child(UI.button("EDIT_CREATURE" if not touch else "EDIT", "pencil", "normal", func() -> void: screen.open_editor(true)))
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
