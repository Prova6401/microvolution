extends Control
## Galleria del design system per la verifica visiva: salva tests/output/ui_kit_<qualità>.png

func _ready() -> void:
	for q: String in ["high", "low"]:
		SettingsManager.persist = false
		SettingsManager.write("quality", q)
		UI.clear(self)
		_build()
		await get_tree().create_timer(0.8).timeout
		get_viewport().get_texture().get_image().save_png("res://tests/output/ui_kit_%s.png" % q)
	print("KIT OK")
	get_tree().quit()


func _build() -> void:
	UI.full(self)
	add_child(WaterBackground.new())
	var v := UI.vbox(20)
	add_child(UI.full(UI.pad(v, 40)))
	v.add_child(Logo.make(64))
	var row := UI.hbox(12, [UI.button("Gioca ora", "play", "primary"), UI.button("Creature", "creature"), UI.button("Elimina", "trash", "danger"), UI.button("Fantasma", "map", "ghost"), UI.icon_button("settings", "x"), GlassToggle.new(), UI.chip("2.000", "dna", UI.DNA)])
	var on := GlassToggle.new()
	on.button_pressed = true
	row.add_child(on)
	var dis := UI.button("Disabilitato", "lock")
	dis.disabled = true
	row.add_child(dis)
	v.add_child(row)
	(row.get_child(1) as Control).grab_focus.call_deferred(true)
	var cols := UI.hbox(20)
	v.add_child(UI.expand(cols, true))
	for kind: UI.Glass in [UI.Glass.CLEAR, UI.Glass.DEEP, UI.Glass.SOLID]:
		var p := UI.panel(kind)
		UI.expand(p)
		var m := Meter.make(0.62)
		m.set_compare(0.45)
		p.add_child(UI.vbox(12, [UI.label("Pannello %d" % kind, "heading"), UI.label("Testo descrittivo con un accento: perché l'evoluzione è così.", "body", UI.MUTED, true), GlassSlider.make(-1, 1, 0.3), m, UI.field("Nome"), Segmented.new([["a", "Uno"], ["b", "Due"]], "a", true), CreatureDisplay.make(CreatureGenerator.random(kind * 7 + 3, 12), Vector2(200, 150))]))
		cols.add_child(p)
	var icons := UI.flow(10)
	for f in DirAccess.get_files_at("res://assets/icons/ui"):
		if f.ends_with(".svg"):
			icons.add_child(UI.icon(f.get_basename(), 30))
	v.add_child(icons)
	var thumbs := UI.hbox(8)
	for id: String in ["mouth_carn", "eye_compound", "flag_long", "fin_side", "spike_short", "shell_dome", "antenna", "electro_organ"]:
		thumbs.add_child(PartThumb.part(id, Blueprint.palette_colors("lagoon")))
	v.add_child(thumbs)
