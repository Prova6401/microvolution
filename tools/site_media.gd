extends Node
## Immagini del sito, prese dal gioco vero: creature su fondo trasparente, un ciclo di nuoto, ambienti senza interfaccia.
## python tools/gd.py --limit 110 --shot -- res://tools/site_media.tscn --resolution 1920x1080 -- creature | ambienti | schermate | geni
## Escono in tests/output/site/ come PNG; tools/site_media.py le converte in site/img/.

const OUT := "res://tests/output/site/"
const BIOMES := ["surface", "forest", "reef", "abyss", "mangrove", "cliffs", "coralgarden", "sargasso", "openblue", "coldsea"]


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	LocalAccount.testing_path = "user://test_site_%d.json" % OS.get_process_id()
	if FileAccess.file_exists(LocalAccount.testing_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LocalAccount.testing_path))
	AccountManager.session_path = "user://test_site_%d.cfg" % OS.get_process_id()
	SettingsManager.persist = false
	SettingsManager.write("quality", "high")
	LocalizationManager.choose("it")
	AccountManager.create_local("Nilo")
	AccountManager.local.add_xp(260000)
	AccountManager.local.record(24000, "test", "test", "test")
	AccountManager.save_creature(Blueprint.default_creature("Primordia"), true)
	AccountManager.set_active(AccountManager.profile.creatures[0].id)
	for what in Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a not in BIOMES):
		await call(what)
	for f: String in [LocalAccount.testing_path, LocalAccount.testing_path + ".bak", AccountManager.session_path]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	print("SITE MEDIA OK")
	get_tree().quit()


func _view(d: Dictionary, side: int) -> Array:
	var box := SubViewport.new()
	box.size = Vector2i(side, side)
	box.transparent_bg = true
	box.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(box)
	var v := CreatureView.new()
	v.preview = true
	box.add_child(v)
	v.set_blueprint(d)
	v.position = Vector2(side, side) * 0.5
	v.scale = Vector2.ONE * (side * 0.23 / v.shape.bound)
	return [box, v]


func creature() -> void:
	var list := {"prima": Blueprint.default_creature()}
	for i in 6:
		list["goccia%d" % i] = CreatureGenerator.random(40 + i * 97, 5 + i * 3)
	for era in range(1, Catalog.stages.size()):
		for i in 8:
			list["%s%d" % [Catalog.stage(era).id, i]] = CreatureGenerator.random(i * 53 + 11, 24, "", {}, era)
	for id: String in list:
		var r := _view(list[id], 2000)
		for f in 30:
			r[1].animate(1.0 / 60.0, 0.0, 0.8)
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		r[0].get_texture().get_image().save_png(OUT + id + ".png")
		r[0].queue_free()
	var r := _view(Blueprint.default_creature(), 1400)
	for f in 60:
		r[1].animate(1.0 / 30.0, 0.0, 0.8)
	for f in 64:
		r[1].animate(1.0 / 30.0, 0.0, 0.8)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		r[0].get_texture().get_image().save_png(OUT + "nuoto_%03d.png" % f)


func ambienti() -> void:
	for biome: String in BIOMES.filter(func(b: String) -> bool: return b in OS.get_cmdline_user_args() or not BIOMES.any(func(x: String) -> bool: return x in OS.get_cmdline_user_args())):
		var stage := int(Catalog.biomes[biome].stages[-1])
		var sea := stage > 0
		if sea:
			await TestKit.veteran(stage, "hunter", 60 + stage)
		SceneManager._busy = false
		SceneManager.go("menu")
		await get_tree().create_timer(1.2).timeout
		SceneManager._busy = false
		SceneManager.go("world", {"offline": {"biome": Catalog.stage(stage).main if sea else biome, "seed": 4242, "bots": 34, "stage": stage}})
		await get_tree().create_timer(1.0).timeout
		var w: WorldScreen = SceneManager.current
		while w._loading or w.client == null:
			await get_tree().process_frame
		print("pronto ", biome)
		var server := NetworkManager.server
		var me: SimCreature = server.sessions.values()[0].creature
		me.protect_until = INF
		var sim := server.world_at(stage)
		var spot := me.motion.pos
		var best := INF
		for i in 3000:
			var p := sim.random_open_pos(80.0)
			if p.length() < sim.world.radius * 0.72 and sim.world.biome_at(p) == biome and sim.world.biome_blend(p)[0][1] > 0.95:
				var near := sim.world.nearest_thicket(p, 1200.0 * sim.world.view)
				var d := near.distance_to(p) if near != Vector2.INF else 3000.0 * sim.world.view
				if absf(d - 620.0 * sim.world.view) < best:
					best = absf(d - 620.0 * sim.world.view)
					spot = p
		me.motion.pos = spot
		if not sea:
			me.mass = 70.0
		w._hud.visible = false
		await get_tree().create_timer(5.5).timeout
		w._hud.visible = false
		var mine := w.creatures.body(w.client.my_id)      # il sito ci mette davanti la sua creatura: una sola
		w.creatures.bodies.erase(w.client.my_id)
		mine.view.queue_free()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OUT + "amb_" + biome + ".png")
		await NetworkManager.stop()


func schermate() -> void:
	for lang: String in ["it", "en"]:
		LocalizationManager.choose(lang)
		var c := CreatureGenerator.random(3 * 53 + 11, 24, "", {}, 2)
		for item in Blueprint.required_items(c):
			if not AccountManager.local.d.owned.has(item):
				AccountManager.local.d.owned.append(item)
		AccountManager.save_creature(c, true)
		SceneManager._busy = false
		SceneManager.go("editor", {"blueprint": c, "baseline": c})
		await get_tree().create_timer(2.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OUT + "editor_" + lang + ".png")
		SceneManager._busy = false
		SceneManager.go("menu", {"page": "evolution"})
		await get_tree().create_timer(2.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OUT + "albero_" + lang + ".png")


## La scelta del carattere genetico durante la metamorfosi.
func geni() -> void:
	for lang: String in ["it", "en"]:
		LocalizationManager.choose(lang)
		SceneManager._busy = false
		SceneManager.go("genes", {"stage": 1})
		await get_tree().create_timer(2.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OUT + "geni_" + lang + ".png")


## Partita vera guidata da un pilota automatico, in un mondo (MV_STAGE). Con --write-movie x.avi --fixed-fps 30 diventa il filmato del sito.
func partita() -> void:
	var stage := int(OS.get_environment("MV_STAGE"))
	if stage > 0:
		print("corpo: ", await TestKit.veteran(stage, "hunter", 60 + stage))
	else:
		var c := CreatureGenerator.random(40 + 97, 8)
		for item in Blueprint.required_items(c):
			if not AccountManager.local.d.owned.has(item):
				AccountManager.local.d.owned.append(item)
		AccountManager.save_creature(c, true)
		AccountManager.set_active(AccountManager.profile.creatures[-1].id)
	SceneManager._busy = false
	SceneManager.go("world", {"offline": {"biome": ["reef", "lagoon", "cliffs", "coralgarden", "openblue"][stage], "seed": 4242, "bots": 34, "stage": stage}})
	await get_tree().create_timer(1.0).timeout
	var w: WorldScreen = SceneManager.current
	while w._loading or w.client == null:
		await get_tree().process_frame
	var server := NetworkManager.server
	var sim := server.world_at(stage)
	var me: SimCreature = server.sessions.values()[0].creature
	me.protect_until = INF
	me.mass = 70.0 if stage == 0 else sim.world.start_mass * 1.6
	w.controls.enabled = false
	w.controls.set_process(false)
	var t := 0.0
	var target := -1
	var since := 0.0
	var tired := {}
	while t < 13.0:
		since += get_process_delta_time()
		if target >= 0 and since > 1.6:
			tired[target] = true
		if not w.client.food_pos.has(target) or tired.has(target):
			target = -1
			since = 0.0
			var best := INF
			for id: int in w.client.food_pos:
				var to: Vector2 = w.client.food_pos[id] - w.client.render_pos
				var cost := to.length() * (1.7 - w.client.input_dir.dot(to.normalized()))
				if cost < best and not tired.has(id):
					best = cost
					target = id
		if target >= 0:
			w.client.input_dir = w.client.input_dir.lerp((w.client.food_pos[target] - w.client.render_pos).normalized(), 0.2).normalized()
		await get_tree().process_frame
		t += get_process_delta_time()
	await NetworkManager.stop()
