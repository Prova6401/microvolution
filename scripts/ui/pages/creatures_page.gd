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
	var beings := Progression.beings(list)
	var slots := Progression.creature_slots(AccountManager.level())
	header("NAV_CREATURES", [UI.label(tr("SLOTS_USED") % [beings.size(), slots], "body", UI.MUTED), UI.button("BP_IMPORT", "import", "normal", _import)])
	var line := UI.hbox(UI.S4)
	UI.expand(line, true)
	add_child(line)
	var left := panel(line, 1.0)
	var group := ButtonGroup.new()
	for forms in beings:      # chi ne aveva più di tre prima della 0.7 li conserva tutti
		left.add_child(_slot(forms, group))
	for i in range(beings.size(), slots):
		left.add_child(_free_slot())
	_details(panel(line, 1.15), AccountManager.creature(selected))


## Un posto occupato: figura, nome della specie, razza e stato.
func _slot(forms: Array, group: ButtonGroup) -> Control:
	var touch := UI.touch()
	var c: Dictionary = forms[-1]
	for f: Dictionary in forms:
		if f.id == selected or (f.id == AccountManager.profile.active and c.id != selected):
			c = f
	var race := AccountManager.race(Progression.line_of(c))
	var used := Progression.line_of(c) == AccountManager.line()
	var on := forms.any(func(f: Dictionary) -> bool: return f.id == selected)      # sul fondo acceso i colori si leggono male
	var tint: Color = UI.TEXT if on else Onboarding.PATH_COLORS.get(race, UI.WARN)
	var title := UI.label(c.blueprint.name, "heading" if not touch else "body")
	title.clip_text = true
	var kind: Control = UI.hbox(6, [UI.icon("path_" + race, 20, tint), UI.label("DIET_" + race.to_upper(), "small", tint)]) if race != "" else UI.label("SLOT_NO_RACE", "small", tint)
	var state := UI.label("ACTIVE" if used else tr("LEVEL_LONG") % int(c.level), "caption", UI.TEXT if on else (UI.ACCENT if used else UI.MUTED))
	var info := UI.vbox(2, [title, kind, state])
	UI.expand(info)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	var b := GlassButton.new()
	b.setup("")
	b.toggle_mode = true
	b.button_group = group
	b.button_pressed = on
	b.set_content(UI.hbox(UI.S3, [CreatureDisplay.make(c.blueprint, Vector2(140, 92) if not touch else Vector2(96, 62)), info]), Vector4(10, 8, 12, 8))
	b.pressed.connect(func() -> void:
		selected = c.id
		rebuild())
	return b


func _free_slot() -> Control:
	var touch := UI.touch()
	var pic := UI.icon("plus", 34 if not touch else 26, UI.ACCENT)
	pic.custom_minimum_size = Vector2(140, 92) if not touch else Vector2(96, 62)
	var info := UI.vbox(2, [UI.label("SLOT_FREE", "body"), UI.label("SLOT_FREE_D", "caption", UI.MUTED, true)])
	UI.expand(info)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	var b := GlassButton.new()
	b.setup("")
	b.set_content(UI.hbox(UI.S3, [pic, info]), Vector4(10, 8, 12, 8))
	b.pressed.connect(func() -> void: SceneManager.go("onboarding", {"step": "path", "being": true}))
	return b


## Nome di una forma tra altre: con il mondo in cui vive.
static func _form_name(c: Dictionary) -> String:
	return "%s · %s" % [c.blueprint.name, _world(c)]


static func _world(c: Dictionary) -> String:
	return TranslationServer.translate("STAGE_" + str(Catalog.stage(int(c.blueprint.get("era", 0))).id).to_upper())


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
	var forms: Array = AccountManager.profile.creatures.filter(func(o: Dictionary) -> bool: return Progression.line_of(o) == Progression.line_of(c))
	if forms.size() > 1:
		v.add_child(UI.label("SLOT_FORMS", "small", UI.MUTED))
		var worlds := UI.flow(6)
		for o: Dictionary in Progression.beings(forms)[0]:
			var w := UI.button(_world(o), "", "primary" if o.id == c.id else "normal", func() -> void:
				selected = o.id
				rebuild())
			w.set_padding(Vector4(12, 5, 12, 6))
			worlds.add_child(w)
		v.add_child(worlds)
	v.add_child(UI.separator())
	var others: Array = AccountManager.profile.creatures.filter(func(o: Dictionary) -> bool: return o.id != c.id)
	if not others.is_empty():
		v.add_child(UI.label("COMPARE_WITH", "small", UI.MUTED))
		var f := UI.flow(6)
		for o: Dictionary in others:
			var b := UI.button(_form_name(o), "", "primary" if o.id == compare else "normal", func() -> void:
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
	var active := Progression.line_of(c) == AccountManager.line()
	var acts := UI.flow(UI.S2)
	if not active:
		acts.add_child(UI.button("SET_ACTIVE", "check", "primary", _use.bind(c)))
	acts.add_child(UI.button("EDIT", "pencil", "primary" if active else "normal", func() -> void: SceneManager.go("editor", {"blueprint": bp, "baseline": bp})))
	acts.add_child(UI.button("ED_TEST", "test", "normal", func() -> void: SceneManager.go("world", {"sandbox": true, "blueprint": bp})))
	for a: Array in [["copy", "DUPLICATE", _duplicate.bind(c)], ["history", "HISTORY", _history.bind(c)], ["share", "SHARE_CARD", _share.bind(c)], ["export", "BP_EXPORT", _export.bind(c)], ["trash", "DELETE", _delete.bind(c)]]:
		acts.add_child(UI.icon_button(a[0], tr(a[1]), a[2]))
	v.add_child(acts)


func _use(c: Dictionary) -> void:
	if SceneManager.check(await AccountManager.set_active(c.id), "CREATURE_ACTIVE") and AccountManager.race() == "":
		SceneManager.go("onboarding", {"step": "path"})      # nato prima della 0.7: sceglie adesso la razza


func _room() -> bool:
	if Progression.lines(AccountManager.profile.creatures) >= Progression.creature_slots(AccountManager.level()):
		SceneManager.check({"error": "ERR_SLOTS"})
		return false
	return true


func _rename(c: Dictionary) -> void:
	var n := await MenuPage.ask_text("RENAME", c.blueprint.name, "OK")
	if n == "" or n == c.blueprint.name:
		return
	var res := {}
	for f: Dictionary in AccountManager.profile.creatures.filter(func(o: Dictionary) -> bool: return Progression.line_of(o) == Progression.line_of(c)):
		var bp: Dictionary = f.blueprint.duplicate(true)      # il nome è della specie: vale per tutte le sue forme
		bp.name = Blueprint.clean_name(n)
		res = await AccountManager.save_creature(bp, false)
		if not res.get("ok", false):
			break
	SceneManager.check(res, "ED_SAVED")


func _duplicate(c: Dictionary) -> void:
	if not _room():
		return
	var bp: Dictionary = c.blueprint.duplicate(true)
	bp.id = Blueprint.new_id()
	bp.line = bp.id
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


## Un modello della goccia diventa un essere nuovo; uno di un altro mondo diventa la forma dell'essere in uso in quel mondo.
func _import() -> void:
	var text := DisplayServer.clipboard_get()
	var bp := Blueprint.from_text(text)
	if bp.is_empty():
		text = await MenuPage.ask_text("BP_IMPORT", "", "BP_IMPORT", 0, "BP_IMPORT_TEXT")
		if text == "":
			return
		bp = Blueprint.from_text(text)
	if bp.is_empty():
		SceneManager.check({"error": "ERR_BP_INVALID"})
		return
	if int(bp.era) > 0:
		var known := AccountManager.form_for(int(bp.era))
		bp.line = AccountManager.line()
		bp.name = AccountManager.active_creature().blueprint.name
		if not known.is_empty():
			bp.id = known.id
	elif not _room():
		return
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
