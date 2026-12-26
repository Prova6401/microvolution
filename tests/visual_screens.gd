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
		elif a.begins_with("lang="):
			LocalizationManager.choose(a.substr(5))
		elif a.begins_with("prefix="):
			prefix = a.substr(7)
		else:
			wanted.append(a)
	AccountManager.create_local("Nilo")
	AccountManager.local.add_xp(4200)
	AccountManager.local.record(3000, "test", "test", "test")
	AccountManager.save_creature(Blueprint.default_creature("Primordia"), true)
	for i in 3:
		var c := CreatureGenerator.random(40 + i * 7, 8, ["hunter", "grazer", "tank"][i])
		for item in Blueprint.required_items(c):
			if not AccountManager.local.d.owned.has(item):
				AccountManager.local.d.owned.append(item)
		AccountManager.save_creature(c, true)
	AccountManager.set_active(AccountManager.profile.creatures[1].id)
	mark("profilo creato")
	for id in wanted:
		mark(id)
		await call("shot_" + id.get_slice(":", 0), id.get_slice(":", 1) if id.contains(":") else "")
	print("SCREENS OK")
	get_tree().quit()


var prefix := ""


func snap(name: String, wait: float = 0.7) -> void:
	await get_tree().create_timer(wait).timeout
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
	await snap("editor_" + cat)


## Stadio marino: un'immagine per ambiente e la metamorfosi. Arg: bioma[,massa] oppure "ascend".
func shot_sea(arg: String) -> void:
	var parts := arg.split(",")
	SceneManager._busy = false
	var jump := parts[0] == "ascend"
	SceneManager.go("world", {"offline": {"biome": "surface", "seed": 4242, "bots": 34, "stage": 0 if jump else 1}})
	await get_tree().create_timer(1.0).timeout
	var w: WorldScreen = SceneManager.current
	while w._loading or w.client == null:
		await get_tree().process_frame
	mark("in gioco")
	var server := NetworkManager.server
	var me: SimCreature = server.sessions.values()[0].creature
	me.protect_until = INF
	if jump:
		await get_tree().create_timer(1.0).timeout
		me.mass = 296.0
		await snap("sea_before", 1.6)
		me.mass = 301.0
		for i in 9:
			await snap("sea_ascend_%d" % i, 0.55)
		await snap("sea_after", 2.5)
		await NetworkManager.stop()
		return
	var sea := server.world_at(1)
	if parts.size() > 1:
		me.mass = float(parts[1])
	var spot := Vector2.ZERO
	var best := INF
	for i in 4000:
		var p := sea.random_open_pos(80.0)
		if sea.world.biome_at(p) == parts[0] and sea.world.biome_blend(p)[0][1] > 0.97:
			var near := sea.world.nearest_thicket(p, 900.0)
			var d := near.distance_to(p) if near != Vector2.INF else 2000.0
			if absf(d - 420.0) < best:
				best = absf(d - 420.0)
				spot = p
	me.motion.pos = spot
	if parts.size() > 2:
		# Ogni cibo marino in fila, per guardarlo da vicino.
		var ids := ["seagrass", "kelp", "seafruit", "fillet", "shrimp", "roe"]
		me.docked = true
		me.motion.pos = spot
		await get_tree().create_timer(1.5).timeout
		for id in sea.foods.ids_near(spot, 700.0):
			sea.foods.remove(id)
		for i in ids.size():
			for k in 4:
				sea.add_food(spot + Vector2(-200 + i * 80, 90 + k * 60), ids[i])
		await snap("sea_food", 1.5)
		await NetworkManager.stop()
		return
	for i in 1200:
		sea._spawn_food()
	await snap("sea_" + parts[0], 7.0)
	await NetworkManager.stop()


func shot_menu(page: String) -> void:
	SceneManager.go("menu", {"page": page if page != "" else "home"})
	await get_tree().create_timer(1.0).timeout
	await snap("menu_" + page)


func shot_onboarding(id: String) -> void:
	SceneManager.go("onboarding", {"step": id})
	await get_tree().create_timer(1.0).timeout
	if id == "cinematic":
		for t in [2.6, 4.0, 5.0]:
			await get_tree().create_timer(t).timeout
			await snap("onb_cinematic_%d" % int(t), 0.01)
	else:
		await snap("onb_" + id)


func shot_boot(_a: String) -> void:
	get_tree().root.add_child(load("res://scenes/boot/boot.tscn").instantiate())
	await snap("boot", 3.0)


## Partita reale offline: un pilota automatico insegue il cibo mentre si scattano le immagini.
func shot_world(arg: String) -> void:
	var parts := arg.split(",")
	var biome := parts[0] if parts[0] != "" else "surface"
	SceneManager._busy = false
	var args := {"offline": {"biome": biome, "seed": 4242, "bots": 34}}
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
	for p: String in ["map", "pause", "missions", "party"]:
		if parts.has(p):
			w.open_panel(p)
			await snap("world_" + p, 0.7)
			w.close_panel()
	if parts.has("editor"):
		me.motion.pos = NetworkManager.server.sim.world.chambers[0]
		await snap("world_chamber", 1.6)
		w._act("interact")
		w.client.input_dir = Vector2.ZERO
		await snap("world_docking", 1.4)
		await snap("world_editor", 3.0)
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
