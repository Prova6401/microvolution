extends MenuPage
## La mia specie: raccolta, dettagli, confronto, cronologia, scheda condivisibile, blueprint.

static var selected := ""
static var compare := ""


func build() -> void:
	var list: Array = AccountManager.profile.creatures
	if AccountManager.creature(selected).is_empty():
		selected = AccountManager.profile.active
	if AccountManager.creature(compare).is_empty():
		compare = ""
	header("NAV_CREATURES", [UI.label("%d / %d" % [list.size(), Progression.creature_slots(AccountManager.level())], "body", UI.MUTED), UI.button("BP_IMPORT", "import", "normal", _import), UI.button("CREATURE_NEW", "plus", "primary", _new)])
	var line := UI.hbox(UI.S4)
	UI.expand(line, true)
	add_child(line)
	var left := panel(line, 1.0)
	var grid := UI.flow(UI.S3)
	left.add_child(grid)
	var group := ButtonGroup.new()
	for c: Dictionary in list:
		grid.add_child(_card(c, group))
	_details(panel(line, 1.15), AccountManager.creature(selected))


func _card(c: Dictionary, group: ButtonGroup) -> Control:
	var touch := UI.touch()
	var v := UI.vbox(4 if not touch else 0, [CreatureDisplay.make(c.blueprint, Vector2(150, 96) if not touch else Vector2(120, 70), list_small()), UI.label(c.blueprint.name, "body"), UI.label(tr("LEVEL_LONG") % int(c.level), "caption", UI.MUTED)])
	for i in [1, 2]:
		(v.get_child(i) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if c.id == AccountManager.profile.active:
		(v.get_child(2) as Label).text = tr("ACTIVE")
		(v.get_child(2) as Label).add_theme_color_override("font_color", UI.ACCENT)
	var b := GlassButton.new()
	b.setup("")
	b.toggle_mode = true
	b.button_group = group
	b.button_pressed = c.id == selected
	b.set_content(v, Vector4(8, 8, 8, 9))
	b.min_size(168 if not touch else 140)
	b.pressed.connect(func() -> void:
		selected = c.id
		rebuild())
	return b


func list_small() -> bool:
	return AccountManager.profile.creatures.size() <= 9


func _details(v: VBoxContainer, c: Dictionary) -> void:
	if c.is_empty():
		return
	var bp: Dictionary = c.blueprint
	var touch := UI.touch()
	var show := CreatureDisplay.make(bp, Vector2(200, 200 if not menu.compact else 130) if not touch else Vector2(120, 84))
	show.interactive = not touch
	show.mouse_filter = Control.MOUSE_FILTER_STOP if not touch else Control.MOUSE_FILTER_PASS
	var title := UI.label(bp.name, "heading")
	title.clip_text = true
	if touch:      # i comandi principali si vedono senza scorrere
		v.add_child(UI.hbox(UI.S2, [show, UI.expand(title), _rename_button(c)]))
		_actions(v, c)
	else:
		v.add_child(show)
		v.add_child(UI.hbox(UI.S2, [UI.expand(title), _rename_button(c)]))
	var chips := UI.flow(6, [UI.chip("DIET_" + str(bp.diet).to_upper(), "diet"), UI.chip(tr("GENERATION_N") % int(c.get("version", 1)), "history", UI.ACCENT_2), UI.chip("%d" % Blueprint.complexity(bp), "layers", UI.MUTED)])
	if bp.spec != "none":
		chips.add_child(UI.chip("SPEC_" + str(bp.spec).to_upper(), "star", UI.WARN))
	v.add_child(chips)
	var xp := Progression.level_progress(int(c.get("xp", 0)))
	v.add_child(UI.hbox(UI.S2, [UI.label(tr("LEVEL_LONG") % int(c.level), "small", UI.ACCENT_2), Meter.make(float(xp[0]) / maxf(xp[1], 1.0), UI.ACCENT_2, 6)]))
	if not touch:
		_actions(v, c)
	v.add_child(UI.separator())
	var others: Array = AccountManager.profile.creatures.filter(func(o: Dictionary) -> bool: return o.id != c.id)
	if not others.is_empty():
		v.add_child(UI.label("COMPARE_WITH", "small", UI.MUTED))
		var f := UI.flow(6)
		for o: Dictionary in others:
			var b := UI.button(o.blueprint.name, "", "primary" if o.id == compare else "normal", func() -> void:
				compare = "" if compare == o.id else o.id
				rebuild())
			b.set_padding(Vector4(12, 5, 12, 6))
			f.add_child(b)
		v.add_child(f)
	var st := StatsPanel.new()
	v.add_child(st)
	var other := AccountManager.creature(compare) if compare != c.id else {}
	st.show_stats(StatsCalculator.compute(bp), StatsCalculator.compute(other.blueprint) if not other.is_empty() else null)


func _actions(v: VBoxContainer, c: Dictionary) -> void:
	var bp: Dictionary = c.blueprint
	var active: bool = c.id == AccountManager.profile.active
	var acts := UI.flow(UI.S2)
	if not active:
		acts.add_child(UI.button("SET_ACTIVE", "check", "primary", func() -> void: SceneManager.check(await AccountManager.set_active(c.id), "CREATURE_ACTIVE")))
	acts.add_child(UI.button("EDIT", "pencil", "primary" if active else "normal", func() -> void: SceneManager.go("editor", {"blueprint": bp, "baseline": bp})))
	acts.add_child(UI.button("ED_TEST", "test", "normal", func() -> void: SceneManager.go("world", {"sandbox": true, "blueprint": bp})))
	for a: Array in [["copy", "DUPLICATE", _duplicate.bind(c)], ["history", "HISTORY", _history.bind(c)], ["share", "SHARE_CARD", _share.bind(c)], ["export", "BP_EXPORT", _export.bind(c)], ["trash", "DELETE", _delete.bind(c)]]:
		acts.add_child(UI.icon_button(a[0], tr(a[1]), a[2]))
	v.add_child(acts)


func _room() -> bool:
	if AccountManager.profile.creatures.size() >= Progression.creature_slots(AccountManager.level()):
		SceneManager.check({"error": "ERR_SLOTS"})
		return false
	return true


func _new() -> void:
	if _room():
		SceneManager.go("editor", {"blueprint": Blueprint.default_creature(CreatureGenerator.random_name(RandomNumberGenerator.new()), AccountManager.path())})


func _rename(c: Dictionary) -> void:
	var n := await MenuPage.ask_text("RENAME", c.blueprint.name, "OK")
	if n != "" and n != c.blueprint.name:
		var bp: Dictionary = c.blueprint.duplicate(true)
		bp.name = Blueprint.clean_name(n)
		SceneManager.check(await AccountManager.save_creature(bp, false), "ED_SAVED")


func _duplicate(c: Dictionary) -> void:
	if not _room():
		return
	var bp: Dictionary = c.blueprint.duplicate(true)
	bp.id = Blueprint.new_id()
	bp.name = Blueprint.clean_name(str(bp.name).left(17) + " II")
	selected = bp.id
	SceneManager.check(await AccountManager.save_creature(bp, false), "CREATURE_DUPLICATED")


func _delete(c: Dictionary) -> void:
	if await SceneManager.confirm(tr("DELETE_TITLE") % c.blueprint.name, "DELETE_TEXT", "DELETE", true):
		SceneManager.check(await AccountManager.delete_creature(c.id), "CREATURE_DELETED")


func _history(c: Dictionary) -> void:
	var versions := await AccountManager.creature_history(c.id)
	var g := UI.flow(UI.S3)
	for i in versions.size():
		var h: Dictionary = versions[i]
		var bp := Blueprint.sanitize(h.blueprint)
		var v := UI.vbox(3, [CreatureDisplay.make(bp, Vector2(150, 92), i < 4), UI.label(tr("GENERATION_N") % int(h.get("version", versions.size() - i)), "small"), UI.label(Time.get_date_string_from_unix_time(int(float(h.get("created", 0)) / 1000.0)), "caption", UI.MUTED)])
		var b := GlassButton.new()
		b.setup("")
		b.set_content(v, Vector4(10, 8, 10, 8))
		b.tooltip_text = tr("HISTORY_OPEN")
		b.pressed.connect(func() -> void: SceneManager.go("editor", {"blueprint": bp, "baseline": c.blueprint}))
		g.add_child(b)
	var scroll := UI.scroll(g)
	scroll.custom_minimum_size.y = 380
	SceneManager.modal(UI.vbox(UI.S3, [UI.label("HISTORY", "heading"), UI.label("HISTORY_TEXT", "small", UI.MUTED, true), scroll]), 760)


func _export(c: Dictionary) -> void:
	DisplayServer.clipboard_set(Blueprint.to_text(c.blueprint))
	SceneManager.toast(tr("BP_COPIED"), "copy")


func _import() -> void:
	if not _room():
		return
	var text := DisplayServer.clipboard_get()
	var bp := Blueprint.from_text(text)
	if bp.is_empty():
		text = await MenuPage.ask_text("BP_IMPORT", "", "BP_IMPORT", 0, "BP_IMPORT_TEXT")
		if text == "":
			return
		bp = Blueprint.from_text(text)
	if bp.is_empty():
		SceneManager.check({"error": "ERR_BP_INVALID"})
	else:
		SceneManager.go("editor", {"blueprint": bp})


## Compone la scheda in un viewport separato e la salva come PNG.
func _share(c: Dictionary) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 630)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := Control.new()
	root.size = vp.size
	root.theme = get_tree().root.theme
	vp.add_child(root)
	var bg := WaterBackground.new()
	root.add_child(bg)
	var show := CreatureDisplay.make(c.blueprint, Vector2(720, 470))
	show.position = Vector2(10, 90)
	show.size = Vector2(720, 470)
	root.add_child(show)
	var st := StatsPanel.new()
	st.show_stats(StatsCalculator.compute(c.blueprint))
	var info := UI.vbox(UI.S3, [UI.label(c.blueprint.name, "title"), UI.label("%s · %s" % [tr("LEVEL_LONG") % int(c.level), tr("CARD_BY") % AccountManager.profile.name], "body", UI.MUTED), st])
	var back := PanelContainer.new()
	back.add_theme_stylebox_override("panel", UI.box(Color(0.01, 0.08, 0.12, 0.72), 26, Color(0.5, 0.95, 1, 0.3), 1))
	back.position = Vector2(740, 40)
	back.size = Vector2(430, 550)
	back.add_child(UI.pad(info, 24))
	root.add_child(back)
	var logo := Logo.make(30)
	logo.position = Vector2(40, 34)
	root.add_child(logo)
	await get_tree().create_timer(0.45).timeout
	var img := vp.get_texture().get_image()
	vp.queue_free()
	var file := "Microvolution_%s.png" % str(c.blueprint.name).validate_filename().replace(" ", "_")
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(img.save_png_to_buffer(), file, "image/png")
		return
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES) if LocalAccount.testing_path == "" else ""
	if dir == "" or img.save_png(dir.path_join(file)) != OK:
		dir = ProjectSettings.globalize_path("user://")
		img.save_png(dir.path_join(file))
	SceneManager.toast(tr("CARD_SAVED") % dir.path_join(file), "share")


func _rename_button(c: Dictionary) -> Control:
	var b := UI.icon_button("pencil", tr("RENAME"), _rename.bind(c), 42)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b
