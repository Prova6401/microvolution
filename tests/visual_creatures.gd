extends Node2D
## Foglio di verifica visiva: genera un PNG con creature diverse. Argomenti: niente | fish | sea


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("0b4a5e"))
	var views: Array[CreatureView] = []
	var set_name: String = (Array(OS.get_cmdline_user_args()) + [""])[0]
	for i in 12:
		var d := Blueprint.default_creature() if i == 0 else CreatureGenerator.random(i * 97 + 5, 4 + i * 3)
		if set_name == "fish":
			d = CreatureGenerator.fish(i * 31 + 7, i % 4 == 3)
		elif set_name == "sea":
			d = CreatureGenerator.random(i * 53 + 11, 24, "", {}, 1)
		elif set_name == "parts":
			# Una parte marina per creatura, da sola, per giudicarne la forma.
			var ids := Catalog.parts.keys().filter(func(id: String) -> bool: return Catalog.part(id).stage > 0)
			var def := Catalog.part(ids[i % ids.size()])
			d = CreatureGenerator.fish(i * 31 + 7, i % 2 == 1)
			d.name = def.id
			d.parts = d.parts.filter(func(p: Dictionary) -> bool: return Catalog.part(p.id).category != def.category or def.category == "defense")
			var side := def.category in ["eyes", "gill", "sensors"] or def.id == "fin_pectoral"
			d.parts.append(Blueprint.new_part(def.id, {"mouth": 0.0, "eyes": 0.2}.get(def.category, 1.0 if def.id == "fin_lunate" else (0.05 if def.id == "sword_bill" else 0.42)), 0.7 if side else 0.0, Blueprint.SYM_BILATERAL if side else 0))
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
	get_viewport().get_texture().get_image().save_png("res://tests/output/creatures%s.png" % ("" if set_name == "" else "_" + set_name))
	get_tree().quit()
