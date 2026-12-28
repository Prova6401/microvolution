extends Node2D
## Foglio di verifica visiva: genera un PNG con creature diverse. Argomenti: niente | era1…era4 | parts N | recast1…recast4 | foods | genes carn|omni|herb


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("0b4a5e"))
	var views: Array[CreatureView] = []
	var set_name: String = (Array(OS.get_cmdline_user_args()) + [""])[0]
	if set_name == "foods":
		await _foods()
		return
	if set_name == "genes":
		await _genes((Array(OS.get_cmdline_user_args()) + ["", "carn"])[1])
		return
	for i in 12:
		var d := Blueprint.default_creature() if i == 0 else CreatureGenerator.random(i * 97 + 5, 4 + i * 3)
		if set_name.begins_with("era"):
			d = CreatureGenerator.random(i * 31 + 7, 6 + i * 2, ["hunter", "grazer", "tank", "shoal" if set_name > "era2" else "drifter"][i % 4], {}, int(set_name.right(1)))
		elif set_name.begins_with("recast"):
			# Evoluzione suggerita: la stessa creatura della goccia ripensata uno stadio dopo l'altro.
			for era in range(1, int(set_name.right(1)) + 1):
				d = Blueprint.recast(d, era)
			d = Blueprint.sanitize(d)
			print(i, " ", d.parts.map(func(p: Dictionary) -> String: return p.id), " cx ", Blueprint.complexity(d), " fuori ", Blueprint.misfits(d), " manca ", Blueprint.lacks(d))
		elif set_name == "parts":
			# Una parte per creatura, da sola, per giudicarne la forma.
			var ids := Catalog.parts.keys().filter(func(id: String) -> bool: return Catalog.part(id).stage > 0)
			var def := Catalog.part(ids[(i + 12 * int((Array(OS.get_cmdline_user_args()) + ["", "0"])[1])) % ids.size()])
			d = CreatureGenerator.random(i * 31 + 7, 6, "grazer", {}, maxi(def.stage, 1))
			d.name = def.id
			d.parts = d.parts.filter(func(p: Dictionary) -> bool: return Catalog.part(p.id).category != def.category or def.category == "defense")
			var side := def.category in ["eye", "sensory"] or def.shape in ["gills", "fin", "frill"] and def.id not in ["fin_dorsal", "fin_spiny", "fin_high"]
			d.parts.append(Blueprint.new_part(def.id, {"mouth": 0.0, "eye": 0.2}.get(def.category, 1.0 if def.zone == "tail" else (0.05 if def.id == "sword_bill" else 0.42)), 0.7 if side else 0.0, Blueprint.SYM_BILATERAL if side else 0))
			d = Blueprint.sanitize(d)
			print(i, " ", def.id, " ", def.category)
		var v := CreatureView.new()
		add_child(v)
		v.set_blueprint(d)
		v.position = Vector2(200 + (i % 4) * 400, 150 + (i / 4) * 300)
		v.scale = Vector2.ONE * minf(1.55, 170.0 / v.shape.bound)
		views.append(v)
	for f in 40:
		for v in views:
			v.animate(1.0 / 60.0, -0.25, 0.8)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tests/output/creatures%s.png" % ("" if set_name == "" else "_" + set_name + "".join(Array(OS.get_cmdline_user_args()).slice(1))))
	get_tree().quit()


## I sedici caratteri di una razza, ciascuno da solo sul corpo del suo mondo; in fondo quattro genomi completi.
func _genes(diet: String) -> void:
	var views: Array[CreatureView] = []
	for i in 20:
		var genes := PackedStringArray()
		var step := i / 4 + 1
		if step <= 4:
			genes = [Genetics.options(diet, step)[i % 4]]
		else:
			for s in range(1, 5):
				genes.append(Genetics.options(diet, s)[(i + s) % 4])
		var v := CreatureView.new()
		add_child(v)
		v.genes = genes
		v.set_blueprint(CreatureGenerator.random((i % 4) * 41 + 9, 8, {"carn": "hunter", "omni": "drifter", "herb": "grazer"}[diet], {}, mini(step, 4)))
		v.position = Vector2(200 + (i % 4) * 400, 95 + (i / 4) * 178)
		v.scale = Vector2.ONE * minf(1.5, 88.0 / v.shape.bound)
		views.append(v)
		var l := Label.new()
		l.text = "  ".join(Array(genes).map(func(g: String) -> String: return g.get_slice("_", 1) + ":" + str(Genetics.def(g).look)))
		l.add_theme_font_size_override("font_size", 13)
		l.position = v.position + Vector2(-150, 70)
		add_child(l)
	for f in 40:
		for v in views:
			v.animate(1.0 / 60.0, 0.0, 0.8)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tests/output/creatures_genes_%s.png" % diet)
	get_tree().quit()


## Tutti i cibi, ingranditi, con il nome.
func _foods() -> void:
	var view := FoodView.new()
	view.scale = Vector2(2.4, 2.4)
	add_child(view)
	for i in Catalog.food_ids.size():
		var p := Vector2(90 + (i % 10) * 158, 80 + (i / 10) * 176)
		view.add(i * 7 + 1, p / 2.4, i)
		var l := Label.new()
		l.text = Catalog.food_ids[i]
		l.position = p + Vector2(-50, 58)
		add_child(l)
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tests/output/creatures_foods.png")
	get_tree().quit()
