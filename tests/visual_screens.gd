extends Node
## Fotografa le schermate del gioco. Argomenti: elenco di scenari (vedi SHOTS), quality=, size=LxA
## Usa un profilo locale temporaneo in user://, mai quello del giocatore.

var shots := {}


func mark(text: String) -> void:
	print("[%6d ms] %s" % [Time.get_ticks_msec(), text])


func _ready() -> void:
	mark("pronto")
	LocalAccount.testing_path = "user://test_profile.json"
	if FileAccess.file_exists(LocalAccount.testing_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LocalAccount.testing_path))
	AccountManager.session_path = "user://test_session.cfg"
	SettingsManager.persist = false
	LocalizationManager.choose("it")
	var wanted := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("quality="):
			SettingsManager.write("quality", a.substr(8))
		elif a.begins_with("touch="):
			SettingsManager.write("touch", a.substr(6))
		elif a.begins_with("phone="):      # telefono finto: altezza in punti, con le aree coperte di un iPhone in orizzontale
			var points := float(a.substr(6))
			SettingsManager.pretend = {"points": points, "system": "ios", "safe": [0, 0, 0, 0] if "nosafe" in OS.get_cmdline_user_args() else ([59, 0, 59, 21] if points < 600.0 else [0, 0, 0, 20])}
			SettingsManager.write("touch", "on")
			get_window().mode = Window.MODE_WINDOWED
			get_window().size = Vector2i(1704, 786) if points < 600.0 else Vector2i(1180, 820)
			SettingsManager.apply_scale()
		elif a in ["nosafe", "nopath"]:      # il telefono non dichiara la tacca
			pass
		elif a.begins_with("keyboard="):   # tastiera del telefono aperta, altezza in unità; il cursore va nel primo campo
			keyboard = float(a.substr(9))
		elif a.begins_with("lang="):
			LocalizationManager.choose(a.substr(5))
		elif a.begins_with("prefix="):
			prefix = a.substr(7)
		else:
			wanted.append(a)
	AccountManager.create_local("Nilo")
	AccountManager.local.add_xp(4200)
	AccountManager.local.record(3000, "test", "test", "test")
	AccountManager.save_creature(Blueprint.default_creature("Primordia", "omni"), true)
	for i in 2:
		var c := CreatureGenerator.random(40 + i * 7, AccountManager.local.level(), ["hunter", "grazer"][i])
		for item in Blueprint.required_items(c):
			if not AccountManager.local.d.owned.has(item):
				AccountManager.local.d.owned.append(item)
		var res: Dictionary = await AccountManager.save_creature(c, true)
		if not res.ok:
			print("SCRIPT creatura non salvata: ", res.error)
	AccountManager.set_active(AccountManager.profile.creatures[1].id)
	if "nopath" in OS.get_cmdline_user_args():      # come un profilo della 0.6
		AccountManager.local.d.races = {}
		AccountManager.refresh()
	mark("profilo creato")
	for id in wanted:
		mark(id)
		await call("shot_" + id.get_slice(":", 0), id.get_slice(":", 1) if id.contains(":") else "")
	print("SCREENS OK")
	get_tree().quit()


var prefix := ""
var keyboard := 0.0


func until_panel(w: Control, id: String) -> void:
	for i in 300:
		if w.panel_id == id:
			return
		await get_tree().process_frame


func snap(name: String, wait: float = 0.7) -> void:
	await get_tree().create_timer(wait).timeout
	if keyboard > 0.0:
		var fields := get_tree().root.find_children("*", "LineEdit", true, false).filter(func(f: LineEdit) -> bool: return f.is_visible_in_tree())
		if not fields.is_empty():
			fields[-1].grab_focus()
			SettingsManager.pretend.keyboard = keyboard
			await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png("res://tests/output/%s%s.png" % [prefix, name])


func shot_editor(cat: String) -> void:
	SceneManager._busy = false
	SceneManager.go("editor", {"blueprint": AccountManager.active_creature().blueprint, "baseline": AccountManager.active_creature().blueprint})
	await get_tree().create_timer(1.0).timeout
	var ed: CreatureEditor = SceneManager.current
	if cat != "":
		ed._show_category(cat)
	if cat == "attack":
		ed.model.add_part("spike_short")
	if cat == "body":
		ed.model.select_node(1)
	mark("editor aperto")
	if cat == "propulsion":
		ed.model.select(0)
	await snap("editor_" + cat)
	if cat == "propulsion" and ed.touch:
		ed._toggle_side()
		await snap("editor_props")
	if cat == "diet" and ed.touch:
		ed._actions_menu()
		await snap("editor_menu")
		SceneManager.close_all() if SceneManager.has_method("close_all") else null


## Un ambiente di uno stadio, con un corpo adatto. Arg: stadio,bioma[,massa mostrata], per esempio "3,coralgarden,20000".
func shot_sea(arg: String, stay: bool = false) -> void:
	var parts := arg.split(",")
	var stage := int(parts[0])
	SceneManager._busy = false
	if SceneManager.current_id == "world":
		SceneManager.go("menu", {"page": "play"})
		await get_tree().create_timer(1.2).timeout
	if stage > 0:
		mark("corpo: %s" % await TestKit.veteran(stage))
	SceneManager.go("world", {"offline": {"biome": parts[1], "seed": 4242, "bots": 10, "stage": stage}})
	await get_tree().create_timer(1.0).timeout
	var w: WorldScreen = SceneManager.current
	while w._loading or w.client == null:
		await get_tree().process_frame
	mark("in gioco")
	var server := NetworkManager.server
	var me: SimCreature = server.sessions.values()[0].creature
	me.protect_until = INF
	var sea := server.world_at(stage)
	if parts.size() > 2:
		me.mass = float(parts[2]) / sea.world.scale
	var spot := Vector2.ZERO
	var best := INF
	for i in 4000:
		var p := sea.random_open_pos(80.0)
		if sea.world.biome_at(p) == parts[1] and sea.world.biome_blend(p)[0][1] > 0.97:
			var near := sea.world.nearest_thicket(p, 900.0)
			var d := near.distance_to(p) if near != Vector2.INF else 2000.0
			if absf(d - 420.0) < best:
				best = absf(d - 420.0)
				spot = p
	me.motion.pos = spot
	me.mass = maxf(me.mass, sea.world.start_mass)
	await snap("stage%d_%s" % [stage, parts[1]], 7.0)
	if not stay:
		await NetworkManager.stop()


## Editor con una metamorfosi da completare. Arg: stadio da raggiungere.
## Chi gioca nei panni di un animale vero, accanto a un suo simile e ad altre specie. Arg: stadio,bioma,specie
func shot_folk(arg: String) -> void:
	var parts := arg.split(",")
	var stage := int(parts[0])
	await shot_sea("%s,%s" % [parts[0], parts[1]], true)
	var sim: SimWorld = NetworkManager.server.world_at(stage)
	var me: SimCreature = NetworkManager.server.sessions.values()[0].creature
	var d := Species.model(parts[2], stage, str(me.blueprint.diet))
	d.id = me.blueprint.id
	d.line = me.blueprint.line
	d.name = me.blueprint.name
	me.set_blueprint(d)
	me.bp_version += 1
	var around := Catalog.species.keys().filter(func(id: String) -> bool: return int(Catalog.species[id].era) == stage and id != parts[2])
	for i in 9:
		var id: String = parts[2] if i < 2 else around[(i * 5) % around.size()]
		var c := sim.spawn_custom(Species.individual(id, i + 3), me.mass * [0.5, 0.35, 0.8, 0.4, 1.2, 0.3, 0.6, 0.9, 0.5][i], me.pos() + Vector2.from_angle(TAU * i / 9.0) * me.radius() * (4.5 + i % 3), SimCreature.Kind.FAUNA, AiBrain.Mode.DUMMY)
		c.folk = id
	me.protect_until = INF
	await snap("folk_%s" % parts[2], 1.6)
	await NetworkManager.stop()


func shot_morph(arg: String) -> void:
	SceneManager._busy = false
	SceneManager.go("editor", {"blueprint": AccountManager.active_creature().blueprint, "morph": int(arg)})
	await get_tree().create_timer(1.2).timeout
	await snap("morph_" + arg)


func shot_menu(page: String) -> void:
	if page.contains(","):      # pagina,linguetta
		var parts := page.split(",")
		var script: GDScript = load("res://scripts/ui/pages/%s_page.gd" % parts[0])
		if parts[1] == "mare":      # tutti i mari aperti
			for i in range(1, Catalog.stages.size()):
				await TestKit.veteran(i)
		else:
			script.tab = parts[1]
		SceneManager._busy = false
		SceneManager.go("menu", {"page": parts[0]})
		await get_tree().create_timer(1.6).timeout
		await snap("menu_%s_%s" % [parts[0], parts[1]])
		return
	SceneManager._busy = false
	SceneManager.go("menu", {"page": page if page != "" else "home"})
	await get_tree().create_timer(1.0).timeout
	await snap("menu_" + page)


func shot_onboarding(id: String) -> void:
	SceneManager._busy = false
	SceneManager.go("onboarding", {"step": "path" if id.begins_with("race-") or id == "being" else id, "being": id == "being"})
	await get_tree().create_timer(1.0).timeout
	if id == "cinematic":
		for t in [2.6, 4.0, 5.0]:
			await get_tree().create_timer(t).timeout
			await snap("onb_cinematic_%d" % int(t), 0.01)
	elif id.begins_with("race-"):
		SceneManager.current._open_path(id.substr(5))
		await snap("onb_" + id)
	else:
		await snap("onb_" + id)


## Tutte le skin sulla stessa creatura.
func shot_skins(_a: String) -> void:
	SceneManager._busy = false
	var g := UI.grid(4, UI.S3)
	for id: String in Catalog.patterns:
		if Catalog.patterns[id].has("skin"):
			var bp: Dictionary = AccountManager.profile.creatures[1].blueprint.duplicate(true)
			Blueprint.dress(bp, id)
			g.add_child(UI.vbox(0, [CreatureDisplay.make(bp, Vector2(380, 210), false), UI.label("PATTERN_" + id.to_upper(), "small")]))
	var back := ColorRect.new()
	back.color = Color("0a4a5c")
	UI.full(back)
	get_tree().root.add_child.call_deferred(back)
	back.add_child(g)
	await snap("skins", 1.0)
	back.queue_free()


func shot_boot(_a: String) -> void:
	get_tree().root.add_child(load("res://scenes/boot/boot.tscn").instantiate())
	await snap("boot", 3.0)


## Partita reale offline: un pilota automatico insegue il cibo mentre si scattano le immagini.
func shot_world(arg: String) -> void:
	var parts := arg.split(",")
	var biome := parts[0] if parts[0] != "" else "surface"
	SceneManager._busy = false
	var args := {"offline": {"biome": biome, "seed": 4242, "bots": 10}}
	if parts.has("sandbox"):
		args = {"sandbox": true, "blueprint": AccountManager.active_creature().blueprint}
	if parts.has("tutorial"):
		args["tutorial"] = true
	SceneManager.go("world", args)
	await get_tree().create_timer(1.2).timeout
	var w: WorldScreen = SceneManager.current
	var limit := Time.get_ticks_msec() + 25000
	while (w._loading or w.client == null) and Time.get_ticks_msec() < limit:
		await get_tree().process_frame
	mark("mondo pronto")
	if parts.has("start"):
		await snap("world_%s_start" % biome, 1.0)
	var me: SimCreature = NetworkManager.server.sessions.values()[0].creature
	for m: float in ([10.0, 90.0, 420.0] if parts.has("sizes") else [60.0]):
		me.mass = m
		me.health = me.stats.max_health(m) * 0.8
		var t := 0.0
		while t < 3.2:
			var best := INF
			var at := Vector2.ZERO
			for id: int in w.client.food_pos:
				var d: float = w.client.food_pos[id].distance_squared_to(w.client.render_pos)
				if d < best and d > 900.0:
					best = d
					at = w.client.food_pos[id]
			w.controls.enabled = false
			w.controls.set_process(false)
			w.client.input_dir = (at - w.client.render_pos).normalized()
			await get_tree().process_frame
			t += get_process_delta_time()
		await snap("world_%s_%d" % [biome, int(m)], 0.01)
	if parts.has("debug"):
		w._act("debug")
		await snap("world_debug", 1.0)
	for p in parts:
		if p == "skills":      # tre abilità: pronta, in ricarica, senza energia
			var three := PackedStringArray(["jet", "shock", "fortify"])
			me.stats.abilities = three
			w.client.my_stats.abilities = three
			me.cooldowns["shock"] = 6.0
			me.energy = me.stats.max_energy() * 0.16
			var mates: Array[Dictionary] = []
			for m: Array in [["Marea", 0.9, "ok"], ["Coral", 0.3, "fighting"]]:      # compagni di prova: si vede solo l'impaginazione
				mates.append({"id": 900 + mates.size(), "n": m[0], "h": m[1], "s": m[2], "a": m[0], "m": 80.0, "x": 0.0, "y": 0.0, "st": w.client.stage})
			w.client.party.assign(mates)
			w._hud._fill_party()
			w._hud._fill_board(w.client.board)
			await snap("world_skills", 0.5)
		if p.begins_with("ev-"):      # evento addosso al giocatore, con tutti i potenziamenti attivi
			var sim := NetworkManager.server.sim
			var type := p.substr(3)
			for k: String in SimCreature.BOOSTS:
				me.boosts[k] = sim.time + 8.0
			sim.events.active.clear()
			var ev := sim.events.start(type, me.pos() + Vector2(260, 60))
			w.client.input_dir = Vector2.ZERO
			ev.score[me.id] = 3.0
			ev.names[me.id] = "Nilo"
			for i in 4:
				sim.add_boost(me.pos() + Vector2(-240 + i * 130, -190))
			me.motion.vel = Vector2.ZERO
			await snap("world_ev_" + type, 1.6)
			w._hud.banner("", "")
			await snap("world_ev2_" + type, 1.2)
	if parts.has("ask"):
		w._on_event({"t": "ask", "k": "party", "id": 3, "st": 0, "n": "Marea", "code": ""})
		await snap("world_ask", 0.7)
		w._asks.reply(false)
	if parts.has("people"):      # elenco dei giocatori con dati di prova
		NetworkManager.kind = NetworkManager.Kind.FRIENDS
		var me_id := w.client.my_id
		w.client.team = "t000000000001"
		NetworkManager.server_info["code"] = "KRILL7"
		var fake := {"top": [{"i": 91, "n": "Marea", "m": 1834000, "b": false, "st": 4}, {"i": me_id, "n": "Nilo", "m": 65, "b": false, "st": 0}, {"i": 92, "n": "Coral", "m": 40, "b": false, "st": 0}], "n": 4, "bots": 30, "me": 2,
			"who": [{"i": me_id, "n": "Nilo", "m": 65, "st": 0, "x": 0, "y": 0, "up": true}, {"i": 91, "n": "Marea", "m": 1834000, "st": 4, "x": 0, "y": 0, "up": true}, {"i": 92, "n": "Coral", "m": 40, "st": 0, "x": 900, "y": 700, "up": true}, {"i": 93, "n": "Onda blu", "m": 210, "st": 0, "x": -2900, "y": 700, "up": true}]}
		var hold := func() -> void:      # il server vero manda la sua ogni secondo: qui resta quella di prova
			if w.client and w.client.board != fake:
				w.client.board = fake
				w.client.board_changed.emit(fake)
		get_tree().process_frame.connect(hold)
		w._hud._build()
		w._hud._scale()
		await snap("world_people_hud", 1.2)
		w.open_panel("party")
		await snap("world_people", 0.7)
		w.close_panel()
		w.open_panel("map")
		await snap("world_people_map", 0.7)
		w.close_panel()
		get_tree().process_frame.disconnect(hold)
		NetworkManager.kind = NetworkManager.Kind.OFFLINE
	if parts.has("path"):      # a metà del cammino verso il mondo successivo
		var here: SimWorld = NetworkManager.server.sims[w.client.stage]
		for id: String in here.world.regions().slice(0, 2):
			me.path.b[id] = true
		me.path.z = 9
		me.path.g = 1
		here._tell_path(me)
		await snap("world_path_hud", 1.2)
		w.open_panel("passage")
		await snap("world_path", 0.7)
		w.close_panel()
		me.mass = float(here.rules.ascend) / here.world.scale * 1.02
		await snap("world_path_ready", 3.2)
	for p: String in ["map", "pause", "missions", "party", "settings"]:
		if parts.has(p):
			w.open_panel(p)
			await snap("world_" + p, 0.7)
			w.close_panel()
	if parts.has("editor"):
		me.motion.pos = NetworkManager.server.sim.world.chambers[0]
		w.controls.enabled = false      # il puntatore vero non deve portarla via
		w.client.input_dir = Vector2.ZERO
		await snap("world_chamber", 1.6)
		me.motion.pos = NetworkManager.server.sim.world.chambers[0]
		me.motion.vel = Vector2.ZERO
		w._act("interact")
		await snap("world_docking", 1.4)
		await until_panel(w, "chamber")
		await snap("world_hub", 0.6)
		w.open_panel("upgrades")
		await snap("world_upgrades", 0.7)
		w.close_panel()
		w.open_editor(false)
		await snap("world_editor", 1.6)
		(w._panel_root as CreatureEditor)._finish("")
		await get_tree().create_timer(0.6).timeout
	if parts.has("death"):
		me.life.kills = 3
		me.health = -9999.0
		await snap("world_death", 3.4)
	if parts.has("sandbox"):
		await snap("world_sandbox", 0.1)
	if parts.has("tutorial"):
		await snap("world_tutorial", 0.1)
	await NetworkManager.stop()


## Scelta del carattere. Arg: mondo di arrivo[,carattere aperto], per esempio "2,carn_ambusher". Mostra anche il recupero di quelli mancanti.
func shot_genes(arg: String) -> void:
	var parts := arg.split(",")
	SceneManager._busy = false
	SceneManager.go("genes", {"stage": int(parts[0])})
	await get_tree().create_timer(1.0).timeout
	var c: GeneChoice = SceneManager.current
	if parts.size() > 1:
		c._open(parts[1] if parts[1] != "" else Genetics.options(c._diet(), c.step)[0])
	await snap("genes_%s" % ("cards" if parts.size() == 1 else "detail"))


## Il genoma dal menu, con i caratteri indicati (o nessuno). Arg: carattere,carattere…
func shot_genome(arg: String) -> void:
	SceneManager._busy = false
	var bp: Dictionary = AccountManager.active_creature().blueprint
	if arg != "":
		AccountManager.local.d["genetics"] = {bp.line: {"v": 1, "traits": TestKit.genome(arg.split(","))}}
		AccountManager.refresh()
	SceneManager.go("menu", {"page": "evolution", "tab": "genome"})
	await snap("genome_menu", 1.4)
	if arg != "":
		SceneManager.modal(GeneView.sheet(arg.split(",")[0], "", {}), 600)
		await snap("genome_sheet")
		SceneManager.close_all()


## In partita: indicatori accanto al gioco e genoma con le condizioni del luogo. Arg: mondo,bioma,carattere,carattere…
func shot_traits(arg: String) -> void:
	var parts := arg.split(",")
	var stage := int(parts[0])
	SceneManager._busy = false
	var race := parts[2].get_slice("_", 0)
	var line := AccountManager.line()
	AccountManager.local.d.races[line] = race
	AccountManager.local.d["genetics"] = {line: {"v": 1, "traits": TestKit.genome(parts.slice(2))}}
	AccountManager.refresh()
	mark("corpo: %s" % await TestKit.veteran(stage, {"carn": "hunter", "omni": "drifter", "herb": "grazer"}[race]))
	SceneManager.go("world", {"offline": {"biome": parts[1], "seed": 4242, "bots": 10, "stage": stage}})
	await get_tree().create_timer(1.0).timeout
	var w: WorldScreen = SceneManager.current
	while w._loading or w.client == null:
		await get_tree().process_frame
	var me: SimCreature = NetworkManager.server.sessions.values()[0].creature
	me.protect_until = INF
	await snap("traits_hud", 6.0)
	w.open_panel("genome")
	await snap("traits_panel", 1.0)
	await NetworkManager.stop()
