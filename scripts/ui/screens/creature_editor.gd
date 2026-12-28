class_name CreatureEditor
extends Control
## Editor delle creature. Su schermi ampi: inventario a sinistra, proprietà a destra.
## Finestre piccole: carosello in basso e pannello proprietà a scomparsa.
## Con le dita: quattro schede grandi a sinistra, l'elenco a destra, la creatura in mezzo e sotto i comandi di ciò che si è scelto.
## Usato dal menu, dall'onboarding e, come sovrapposizione, dalla Camera Evolutiva in partita.

signal closed(saved_id: String)
signal quit                            ## metamorfosi: il giocatore preferisce lasciare la partita

const CATEGORIES := ["body", "models", "mouth", "eye", "propulsion", "defense", "attack", "sensory", "support", "deco", "colors", "pattern", "material", "diet"]
const TOUCH_TABS := [["body", "CAT_BODY", "body", ["body", "models"]], ["parts", "ED_TAB_PARTS", "creature", ["mouth", "eye", "propulsion", "defense", "attack", "sensory", "support", "deco"]],
	["look", "ED_TAB_LOOK", "colors", ["colors", "pattern", "material"]], ["life", "CAT_DIET", "diet", ["diet"]]]
const COLOR_ROLES := ["p", "s", "t", "app", "eye", "mem", "glow"]

static var draft := {}                 ## bozza conservata durante la prova in sandbox

var model := EditorModel.new()
var canvas: EditorCanvas
var embedded := false                  ## in partita: niente prova e chiusura verso il mondo
var onboarding := false
var morph := -1                        ## metamorfosi: stadio da raggiungere; non si esce finché il corpo non è adatto
var compact := false
var touch := false

var _category := "body"
var _filter := "all"
var _query := ""
var _content: Container
var _cards: Container
var _side: GlassPanel
var _side_box: VBoxContainer
var _bottom_box: Control
var _name: LineEdit
var _dna: Label
var _cost: Label
var _cx_meter: Meter
var _cx_label: Label
var _status: Label
var _confirm: GlassButton
var _undo: GlassButton
var _redo: GlassButton
var _rail := {}
var _stats: StatsPanel
var _base_stats: CreatureStats
var _side_open := true
var _side_key := ""
var _color_role := "p"
var _saving := false
var _refresh_cards := false
var _todo: Container                   ## elenco di ciò che resta da cambiare nella metamorfosi
var _todo_key := ""
var _inv: GlassPanel                   ## con le dita: elenco a destra, al suo posto si aprono le proprietà
var _subs: HBoxContainer               ## con le dita: categorie della scheda scelta
var _tab := ""
var _tabs := {}
var _last := {}                        ## ultima categoria vista per ogni scheda
var _tools: HBoxContainer
var _tools_key := ""
var _hold := Callable()                ## tasto tenuto premuto: ripete
var _hold_in := 0.0


func _ready() -> void:
	var args: Dictionary = get_meta("args", {})
	embedded = args.get("embedded", false)
	onboarding = args.get("onboarding", false)
	_sync_account()
	var source: Dictionary = args.get("blueprint", {})
	var base: Dictionary = args.get("baseline", {})
	if args.get("resume", false) and not draft.is_empty():
		source = draft.bp
		base = draft.baseline
	if source.is_empty():
		source = AccountManager.active_creature().get("blueprint", Blueprint.default_creature())
	morph = int(args.get("morph", -1))
	if morph >= 0:
		source = _successor(Blueprint.sanitize(source))
		base = {}
	model.load_blueprint(source, base)
	_sync_account()
	_base_stats = AccountManager.stats_of(args.blueprint if morph >= 0 else model.baseline)
	model.shape_changed.connect(_on_model)
	model.look_changed.connect(_on_model)
	model.selection_changed.connect(_on_selection)
	model.history_changed.connect(_update_history)
	AccountManager.profile_changed.connect(func() -> void:
		_sync_account()
		_refresh_cards = true
		_on_model())
	if not embedded:
		AudioManager.music("editor")
		AudioManager.ambience("")
	resized.connect(func() -> void:
		if _is_compact() != compact or touch != UI.touch():
			rebuild())
	rebuild()


## Il corpo di partenza della metamorfosi: la forma già creata per quello stadio, oppure quella attuale da trasformare.
func _successor(from: Dictionary) -> Dictionary:
	var known := AccountManager.form_for(morph, from.line)
	if not known.is_empty():
		return known.blueprint
	var out := from.duplicate(true)
	out.id = Blueprint.new_id()
	out.era = morph
	return out


func _sync_account() -> void:
	model.owned = AccountManager.owned()
	if model.race != "":      # la bocca della razza è compresa: a chi nasce adesso arriva con il primo salvataggio
		model.owned[str(Catalog.balance.diets[model.race].start)] = true
	model.level = AccountManager.level()
	model.dna = AccountManager.dna()


func _is_compact() -> bool:
	return not UI.touch() and (size.x < 1180.0 or size.y < 640.0)


func rebuild() -> void:
	compact = _is_compact()
	touch = UI.touch()
	_tab = ""
	_tabs.clear()
	_tools = null
	_subs = null
	_tools_key = ""
	UI.clear(self)
	_rail.clear()
	_side_key = ""
	var bg := WaterBackground.new()
	bg.brightness = 0.72
	add_child(bg)
	if canvas and is_instance_valid(canvas):
		canvas = null
	canvas = EditorCanvas.new(model)
	UI.full(canvas)
	add_child(canvas)
	add_child(UI.full(_build_layout()) if not touch else UI.inset(_build_touch()))
	canvas.body_mode = _category == "body"
	canvas._rebuild()
	_show_category(_category)
	_on_model()
	_update_history()


# --- struttura ------------------------------------------------------------------------

func _build_layout() -> Control:
	var root := UI.vbox(UI.S3)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_build_top())
	var middle := UI.hbox(UI.S3)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.expand(middle, true)
	root.add_child(middle)
	_side = UI.panel(UI.Glass.DEEP, UI.S4)
	_side.custom_minimum_size.x = 330 if not compact else 300
	_side_box = UI.vbox(UI.S3)
	UI.expand(_side_box)
	_side.add_child(UI.scroll(_side_box))
	var gap: Control = _build_todo() if morph >= 0 else UI.spacer()
	if compact:
		middle.add_child(gap)
		middle.add_child(_side)
		_side.visible = false
		_side_open = false
		root.add_child(_build_sheet())
		canvas.insets = Vector4(20, 90 if morph < 0 else 190, 20, 290)
	else:
		middle.add_child(_build_inventory())
		middle.add_child(gap)
		middle.add_child(_side)
		_side_open = true
		canvas.insets = Vector4(440, 90 if morph < 0 else 250, 360, 96)
	_bottom_box = _build_bottom()
	if not compact:
		root.add_child(_bottom_box)
	_ignore(root)
	var m := UI.pad(root, UI.S4, UI.S3)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return m


## Impaginazione per le dita. Tutto ciò che si preme sta ai lati, sotto i pollici; in mezzo solo la creatura.
func _build_touch() -> Control:
	var root := UI.vbox(UI.S2)
	root.add_child(_build_top())
	var middle := UI.hbox(UI.S2)
	UI.expand(middle, true)
	root.add_child(middle)
	var rail_box := UI.vbox(4)
	var group := ButtonGroup.new()
	for t: Array in TOUCH_TABS:
		var l := UI.label(t[1], "caption")
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var ic := UI.icon(t[2], 28, UI.TEXT)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var cell := UI.vbox(2, [ic, l])
		cell.alignment = BoxContainer.ALIGNMENT_CENTER
		var b := GlassButton.new()
		b.setup("", "", "ghost")
		b.set_content(cell, Vector4(4, 4, 4, 4), 16.0)
		b.min_size(82, 58)
		b.toggle_mode = true
		b.button_group = group
		b.accessibility_name = tr(t[1])
		UI.expand(b, true)
		b.pressed.connect(func() -> void: _show_category(_last.get(t[0], t[3][0])))
		_tabs[t[0]] = b
		rail_box.add_child(b)
	var rail := UI.panel(UI.Glass.DEEP, 5, 20)
	rail.add_child(rail_box)
	middle.add_child(rail)
	var center := UI.vbox(UI.S2)
	UI.expand(center, true)
	center.add_child(_build_todo() if morph >= 0 else UI.spacer())
	_status = UI.label("", "small", UI.WARN, true)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_color_override("font_outline_color", Color(0, 0.06, 0.09, 0.6))
	_status.add_theme_constant_override("outline_size", 6)
	center.add_child(_status)
	var bar := UI.panel(UI.Glass.DEEP, 5, UI.CAPSULE)
	_tools = UI.hbox(4)
	_tools.alignment = BoxContainer.ALIGNMENT_CENTER
	_tools.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(UI.strip(_tools))
	center.add_child(bar)
	middle.add_child(center)
	_inv = UI.panel(UI.Glass.DEEP, 10, 22)
	var list := UI.vbox(UI.S2)
	_subs = UI.hbox(5)
	list.add_child(UI.strip(_subs))
	_content = UI.vbox(UI.S2)
	UI.expand(_content, true)
	list.add_child(_content)
	_inv.add_child(list)
	_side = UI.panel(UI.Glass.DEEP, 10, 22)
	_side_box = UI.vbox(UI.S2)
	UI.expand(_side_box)
	var side_list := UI.vbox(UI.S2, [UI.button("BACK", "back", "normal", _toggle_side), UI.scroll(_side_box)])
	_side.add_child(side_list)
	for p: Control in [_inv, _side]:
		p.custom_minimum_size.x = 324
		middle.add_child(p)
	_side.visible = false
	_side_open = false
	canvas.insets = Vector4(UI.safe.x + 116.0, UI.safe.y + (76.0 if morph < 0 else 178.0), UI.safe.z + 346.0, UI.safe.w + 92.0)
	_ignore(root)
	var m := UI.pad(root, UI.S2, UI.S2)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return m


## Categorie della scheda scelta, in fila: si scorrono col dito.
func _fill_subs(cat: String) -> void:
	for t: Array in TOUCH_TABS:
		if not cat in t[3]:
			continue
		_last[t[0]] = cat
		_tabs[t[0]].button_pressed = true
		if _tab != t[0]:
			_tab = t[0]
			_rail.clear()
			UI.clear(_subs)
			(_subs.get_parent() as Control).visible = t[3].size() > 1
			if t[3].size() > 1:
				var group := ButtonGroup.new()
				for c: String in t[3]:
					var b := UI.button("CAT_" + c.to_upper(), c, "normal", _show_category.bind(c))
					b.set_padding(Vector4(12, 6, 14, 6))
					b.toggle_mode = true
					b.button_group = group
					b.focus_mode = Control.FOCUS_NONE
					_rail[c] = b
					_subs.add_child(b)
		if _rail.has(cat):
			_rail[cat].button_pressed = true
			_reveal.call_deferred(_rail[cat])


func _reveal(b: Control) -> void:
	if is_instance_valid(b) and b.is_inside_tree():
		(_subs.get_parent() as ScrollContainer).ensure_control_visible(b)


## Comandi sotto la creatura: cambiano con ciò che è scelto.
func _update_tools() -> void:
	if _tools == null or not is_instance_valid(_tools):
		return
	var key := "part%d" % model.selection.size() if not model.selection.is_empty() else ("node%d" % model.node if _category == "body" and model.node >= 0 else "none")
	if key == _tools_key:
		return
	_tools_key = key
	_hold = Callable()
	UI.clear(_tools)
	if key.begins_with("part"):
		_step_tool("minus", "ED_SIZE", func() -> void: model.set_prop("sc", clampf(model.primary().sc - 0.06, 0.5, 2.0)))
		_step_tool("plus", "ED_SIZE", func() -> void: model.set_prop("sc", clampf(model.primary().sc + 0.06, 0.5, 2.0)))
		_step_tool("reset", "ED_ROTATION", func() -> void: model.set_prop("rot", wrapf(model.primary().rot + 9.0, -180.0, 180.0)))
		for a: Array in [["mirror", "ED_MIRROR", model.mirror_selected], ["copy", "ED_DUPLICATE", model.duplicate_selected], ["trash", "ED_DELETE", model.remove_selected], ["settings", "ED_PROPERTIES", _toggle_side]]:
			_tool(a[0], a[1], a[2])
	elif key.begins_with("node"):
		_step_tool("minus", "ED_WIDTH", func() -> void: model.set_node(model.node, "w", clampf(model.bp.body.nodes[model.node].w - 1.5, 8.0, 62.0)))
		_step_tool("plus", "ED_WIDTH", func() -> void: model.set_node(model.node, "w", clampf(model.bp.body.nodes[model.node].w + 1.5, 8.0, 62.0)))
		_tool("layers", "ED_ADD_NODE", func() -> void: model.add_node(model.node))
		_tool("trash", "ED_DEL_NODE", func() -> void: model.remove_node(model.node))
		_tool("settings", "ED_PROPERTIES", _toggle_side)
	else:
		var lucky := UI.button("ED_LUCKY", "random", "normal", func() -> void:
			model.randomize_all()
			canvas.view.celebrate())
		_tools.add_child(lucky)
		_tools.add_child(UI.button("ED_STATS_SHORT", "compare", "normal", _toggle_side))
		for b: GlassButton in _tools.get_children():
			b.set_padding(Vector4(14, 8, 16, 8))
			b.focus_mode = Control.FOCUS_NONE


func _tool(icon_name: String, hint: String, action: Callable) -> GlassButton:
	var b := UI.icon_button(icon_name, tr(hint), action, 50)
	b.focus_mode = Control.FOCUS_NONE
	_tools.add_child(b)
	return b


## Tasto che ripete finché è premuto: un colpo o una corsa, poi un solo annulla.
func _step_tool(icon_name: String, hint: String, action: Callable) -> void:
	var b := _tool(icon_name, hint, Callable())
	b.button_down.connect(func() -> void:
		action.call()
		_hold = action
		_hold_in = 0.38)
	b.button_up.connect(func() -> void:
		_hold = Callable()
		model.end_group())


func _process(delta: float) -> void:
	if not _hold.is_valid():
		return
	_hold_in -= delta
	if _hold_in <= 0.0:
		_hold_in = 0.06
		_hold.call()


# --- metamorfosi ------------------------------------------------------------------------

## Riquadro in alto: che cosa il nuovo stadio non ammette più e che cosa pretende. Ogni voce si risolve con un tocco.
func _build_todo() -> Control:
	var box := UI.vbox(0)
	UI.expand(box, true)
	var p := UI.panel(UI.Glass.DEEP, UI.S3 if compact or touch else UI.S4)
	_todo = UI.vbox(UI.S2)
	p.add_child(_todo)
	box.add_child(p)
	box.add_child(UI.spacer())
	_todo_key = ""
	return box


func _update_todo() -> void:
	if _todo == null or not is_instance_valid(_todo):
		return
	var wrong := {}
	for i: Variant in Blueprint.misfits(model.bp):
		var id: String = i if i is String else str(model.bp.parts[i].id)
		wrong[id] = int(wrong.get(id, 0)) + 1
	var lacks := Blueprint.lacks(model.bp)
	var key := str([wrong, lacks])
	if key == _todo_key:
		return
	_todo_key = key
	UI.clear(_todo)
	var name_ := tr("STAGE_" + str(Catalog.stage(morph).id).to_upper())
	var ready := wrong.is_empty() and lacks.is_empty()
	var head := UI.hbox(UI.S3, [UI.icon("check" if ready else "evolution", 26, UI.ACCENT if ready else UI.WARN), UI.expand(UI.label(tr("MORPH_READY" if ready else "MORPH_TITLE") % name_ if not touch or ready else name_, "body" if compact or touch else "heading"))])
	if not ready:
		head.add_child(UI.button("MORPH_SUGGEST_SHORT" if compact or touch else "MORPH_SUGGEST", "random", "primary", func() -> void:
			model.suggest()
			AudioManager.sfx("evolve", -6.0)
			canvas.view.celebrate()))
	_todo.add_child(head)
	if ready:
		if not compact and not touch:
			_todo.add_child(UI.label("MORPH_READY_D", "small", UI.MUTED, true))
		return
	if not compact and not touch:
		_todo.add_child(UI.label("MORPH_TEXT", "small", UI.MUTED, true))
	var chips: Container = UI.flow(6) if not touch else UI.hbox(6)
	for id: String in wrong:
		var title := tr("MATERIAL_" + str(model.bp.material.id).to_upper()) if id == "material" else tr(Catalog.part(id).title_key())
		chips.add_child(_todo_chip("close", title + ("" if int(wrong[id]) < 2 else " ×%d" % int(wrong[id])), UI.WARN, tr("MORPH_SWAP_HINT"), model.swap_out.bind(id)))
	for need: String in lacks:
		chips.add_child(_todo_chip("plus", tr("NEED_" + need.to_upper()), UI.ACCENT_2, tr("MORPH_GROW_HINT"), model.grow.bind(need)))
	_todo.add_child(chips if not touch else UI.strip(chips))


func _todo_chip(icon_name: String, text: String, color: Color, hint: String, action: Callable) -> Control:
	var b := GlassButton.new()
	b.setup("", "", "normal")
	b.set_content(UI.hbox(6, [UI.icon(icon_name, 16, color), UI.label(text, "small", UI.TEXT)]), Vector4(11, 6, 13, 7), 14)
	b.tooltip_text = hint
	b.pressed.connect(func() -> void:
		action.call()
		AudioManager.ui("snap"))
	return b


func _ignore(node: Node) -> void:
	if node is BoxContainer or node is MarginContainer:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in node.get_children():
		if c is not GlassPanel:
			_ignore(c)


func _build_top() -> Control:
	var small := compact or touch
	var bar := UI.hbox(UI.S2 if small else UI.S3)
	bar.add_child(UI.icon_button("back", tr("BACK"), _leave))
	_name = UI.field(tr("ED_NAME"))
	_name.text = model.bp.name
	_name.max_length = 20
	_name.custom_minimum_size.x = (150 if compact else 210) if not touch else 118
	_name.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_name.text_changed.connect(func(t: String) -> void: model.edit(func() -> void: model.bp.name = t, "name", true))
	_name.focus_exited.connect(func() -> void: _name.text = model.bp.name)
	bar.add_child(_name)
	bar.add_child(UI.spacer())
	var info := UI.panel(UI.Glass.DEEP, 0, UI.CAPSULE)
	info.set_padding(Vector4(20, 7, 22, 7) if not touch else Vector4(14, 5, 14, 5))
	_dna = UI.label("", "body", UI.DNA)
	_cost = UI.label("", "small", UI.MUTED)
	_cx_label = UI.label("", "small", UI.TEXT)
	_cx_meter = Meter.make(0, UI.ACCENT, 8)
	_cx_meter.custom_minimum_size.x = (70 if compact else 120) if not touch else 44
	_cx_meter.visible = not touch
	info.add_child(UI.hbox(UI.S3 if not touch else 7, [UI.icon("dna", 22, UI.DNA), _dna, _cost, UI.gap(4), UI.icon("layers", 20, UI.MUTED), _cx_meter, _cx_label]))
	info.tooltip_text = tr("ED_COMPLEXITY_HINT")
	bar.add_child(info)
	bar.add_child(UI.spacer())
	_undo = UI.icon_button("undo", tr("ED_UNDO") + " (Ctrl+Z)", model.undo)
	_redo = UI.icon_button("redo", tr("ED_REDO") + " (Ctrl+Y)", model.redo)
	bar.add_child(_undo)
	bar.add_child(_redo)
	if touch:
		bar.add_child(UI.icon_button("menu", tr("ED_ACTIONS"), _actions_menu))
		_confirm = UI.button("ED_CONFIRM_SHORT", "check", "primary", _save.bind(true))
		bar.add_child(_confirm)
		return bar
	var snap := UI.icon_button("snap", tr("ED_SNAP"))
	snap.toggle_mode = true
	snap.button_pressed = model.snap
	snap.toggled.connect(func(on: bool) -> void: model.snap = on)
	bar.add_child(snap)
	bar.add_child(UI.icon_button("fit", tr("ED_FIT"), func() -> void: canvas.reset_view()))
	if compact:
		var props := UI.icon_button("settings", tr("ED_PROPERTIES"), _toggle_side)
		bar.add_child(props)
		bar.add_child(UI.icon_button("menu", tr("ED_ACTIONS"), _actions_menu))
		_confirm = UI.button("ED_CONFIRM_SHORT", "evolution", "primary", _save.bind(true))
		bar.add_child(_confirm)
	return bar


func _build_bottom() -> Control:
	var row := UI.hbox(UI.S3)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(UI.button("ED_RANDOM", "random", "normal", func() -> void: model.randomize_all()))
	row.add_child(UI.button("ED_RESET", "reset", "normal", model.reset))
	if not embedded and not onboarding:
		row.add_child(UI.button("ED_TEST", "test", "normal", _test))
	_status = UI.label("", "small", UI.WARN)
	_status.custom_minimum_size.x = 250
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_status)
	if not onboarding and not embedded:
		row.add_child(UI.button("ED_SAVE", "save", "normal", _save.bind(false)))
	if not compact:
		_confirm = UI.button("ED_CONFIRM", "evolution", "primary", _save.bind(true))
		row.add_child(_confirm)
	return row


func _build_inventory() -> Control:
	var wrap := UI.hbox(UI.S2)
	var rail_box := UI.vbox(3)
	var group := ButtonGroup.new()
	for cat: String in CATEGORIES:
		rail_box.add_child(_rail_button(cat, group, 41))
	var rail := UI.panel(UI.Glass.DEEP, 7, 29)
	rail.add_child(rail_box)
	rail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wrap.add_child(rail)
	var panel := UI.panel(UI.Glass.DEEP, UI.S4)
	panel.custom_minimum_size.x = 344
	_content = UI.vbox(UI.S3)
	panel.add_child(_content)
	wrap.add_child(panel)
	return wrap


func _rail_button(cat: String, group: ButtonGroup, s: float) -> GlassButton:
	var b := UI.icon_button({"eye": "eye"}.get(cat, cat), tr("CAT_" + cat.to_upper()), _show_category.bind(cat), s)
	b.toggle_mode = true
	b.button_group = group
	_rail[cat] = b
	return b


func _build_sheet() -> Control:
	var sheet := UI.panel(UI.Glass.DEEP, UI.S3)
	sheet.custom_minimum_size.y = 264
	var v := UI.vbox(UI.S2)
	_content = UI.vbox(UI.S2)
	UI.expand(_content, true)
	v.add_child(_content)
	var row := UI.hbox(4)
	var group := ButtonGroup.new()
	for cat: String in CATEGORIES:
		var b := _rail_button(cat, group, UI.TOUCH)
		UI.expand(b)
		row.add_child(b)
	v.add_child(row)
	sheet.add_child(v)
	return sheet


func _toggle_side() -> void:
	_side_open = not _side_open
	_side.visible = _side_open
	if touch:
		_inv.visible = not _side_open
	if _side_open:
		_side_key = ""
		_update_side()


func _actions_menu() -> void:
	if touch:
		var g := UI.grid(3, UI.S3)
		var frame := [null]
		var items := [["ED_LUCKY", "random", model.randomize_all], ["ED_RESET", "reset", model.reset], ["ED_FIT", "fit", canvas.reset_view]]
		if not embedded and not onboarding:
			items.append_array([["ED_TEST", "test", _test], ["ED_SAVE", "save", _save.bind(false)]])
		items.append(["ED_SNAP_ON" if not model.snap else "ED_SNAP_OFF", "snap", func() -> void: model.snap = not model.snap])
		for a: Array in items:
			g.add_child(WorldPanels.tile(a[0], a[1], func() -> void:
				SceneManager.close(frame[0])
				(a[2] as Callable).call()))
		frame[0] = SceneManager.modal(UI.vbox(UI.S3, [UI.label("ED_ACTIONS", "heading"), g]), 480)
		return
	var v := UI.vbox(UI.S3, [UI.label("ED_ACTIONS", "heading")])
	var root := [null]
	for a: Array in [["ED_RANDOM", "random", func() -> void: model.randomize_all()], ["ED_RESET", "reset", model.reset], ["ED_TEST", "test", _test], ["ED_SAVE", "save", _save.bind(false)]]:
		if (embedded or onboarding) and a[0] in ["ED_TEST", "ED_SAVE"]:
			continue
		var b := UI.button(a[0], a[1], "normal", func() -> void:
			SceneManager.close(root[0])
			(a[2] as Callable).call())
		v.add_child(b)
	root[0] = SceneManager.modal(v, 360)


# --- categorie -----------------------------------------------------------------------------

func _show_category(cat: String) -> void:
	_category = cat
	_query = ""
	if touch:
		_fill_subs(cat)
		if _side_open:
			_toggle_side()
	if _rail.has(cat):
		_rail[cat].button_pressed = true
	canvas.body_mode = cat == "body"
	UI.clear(_content)
	if not compact and not touch:
		_content.add_child(UI.label("CAT_" + cat.to_upper(), "heading"))
	match cat:
		"body": _body_page()
		"models": _models_page()
		"colors": _colors_page()
		"pattern": _pattern_page()
		"material": _material_page()
		"diet": _diet_page()
		_: _parts_page(cat)
	_side_key = ""
	_update_side()
	_update_tools()


func _page_box() -> Container:
	if compact:
		var s := ScrollContainer.new()
		s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		s.scroll_deadzone = 12
		UI.expand(s, true)
		var h := UI.hbox(UI.S2)
		s.add_child(h)
		_content.add_child(s)
		return h
	var g := UI.grid(3, 8)
	_content.add_child(UI.scroll(g))
	return g


func _parts_page(cat: String) -> void:
	if touch:      # niente ricerca né filtri: prima ciò che si ha, poi ciò che si può comprare
		_filter = "all"
		_cards = _page_box()
		_fill_parts(cat)
		return
	var search := UI.field(tr("SEARCH"))
	search.text_changed.connect(func(t: String) -> void:
		_query = t.to_lower()
		_fill_parts(cat))
	var filter := Segmented.new([["all", "FILTER_ALL"], ["owned", "FILTER_OWNED"], ["afford", "FILTER_AFFORD"]], _filter, true)
	filter.selected.connect(func(v: String) -> void:
		_filter = v
		_fill_parts(cat))
	if compact:
		_content.add_child(UI.hbox(UI.S2, [filter, search]))
	else:
		_content.add_child(search)
		_content.add_child(filter)
	_cards = _page_box()
	_fill_parts(cat)


func _fill_parts(cat: String) -> void:
	UI.clear(_cards)
	var list := Catalog.parts_in(cat)
	if touch:
		var rank := func(d: PartDef) -> int: return 0 if model.owned.has(d.id) else (1 if d.level <= model.level else 2)
		list = list.duplicate()
		list.sort_custom(func(a: PartDef, b: PartDef) -> bool: return [rank.call(a), a.level, a.cost] < [rank.call(b), b.level, b.cost])
	for def in list:
		var has: bool = model.owned.has(def.id)
		if not def.fits(model.era()):
			continue
		if _query != "" and not tr(def.title_key()).to_lower().contains(_query):
			continue
		if _filter == "owned" and not has or _filter == "afford" and (has or def.cost > model.dna or def.level > model.level):
			continue
		_cards.add_child(_part_card(def, has))
	if _cards.get_child_count() == 0:
		_cards.add_child(UI.label("ED_NO_RESULTS", "small", UI.MUTED))


func _card_w() -> float:
	return 98.0 if not touch else 91.0


func _part_card(def: PartDef, has: bool) -> Control:
	var locked := def.level > model.level
	var v := UI.vbox(3)
	var thumb := PartThumb.part(def.id, Blueprint.palette_colors("lagoon"), Vector2(88 if not touch else 78, 58))
	v.add_child(thumb)
	var title := UI.label(def.title_key(), "caption")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.custom_minimum_size.x = 84 if not touch else 76
	v.add_child(title)
	v.add_child(_price_row(has, locked, def.cost, def.level))
	var b := EditorCard.new()
	b.part_id = "" if locked else def.id
	b.setup("")
	b.set_content(v, Vector4(6, 6, 6, 7))
	b.min_size(_card_w())
	b.tooltip_text = _part_tooltip(def)
	b.pressed.connect(func() -> void:
		if locked:
			_locked(def.id)
		else:
			model.add_part(def.id)
			AudioManager.ui("snap"))
	if locked:
		thumb.modulate = Color(0.45, 0.6, 0.65, 0.65)
	return b


## Voce oltre il proprio livello: su Android si propone ciò che manca, altrove si dice quando si sblocca.
func _locked(item: String) -> void:
	var info := Catalog.item_info(item)
	AudioManager.ui("error")
	if Store.propose(model.cost() + (0 if model.owned.has(item) else int(info.cost)) - model.dna, int(info.level) - model.level) == null:
		SceneManager.toast(tr("ED_LOCKED") % int(info.level), "lock", UI.WARN)


## Mancano solo DNA o livelli: su Android il tasto resta attivo e apre la proposta d'acquisto.
func _for_sale(problem: String) -> bool:
	return Store.offers() and (problem in ["ERR_DNA", "ERR_BP_LEVEL"] or (problem == "ERR_BP_COMPLEXITY" and Store.levels_for(model.bp, model.owned, model.level) > 0))


func _price_row(has: bool, locked: bool, cost: int, lvl: int) -> Control:
	var row := UI.hbox(4)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	if locked:
		row.add_child(UI.icon("lock", 14, UI.WARN))
		row.add_child(UI.label(tr("LEVEL_SHORT") % lvl, "caption", UI.WARN))
	elif has:
		row.add_child(UI.icon("check", 14, UI.ACCENT))
		if not touch:
			row.add_child(UI.label("OWNED", "caption", UI.ACCENT))
	else:
		row.add_child(UI.icon("dna", 14, UI.DNA))
		row.add_child(UI.label(str(cost), "caption", UI.DNA if cost <= model.dna else UI.bad()))
	return row


static func effects(def: PartDef) -> Array:
	var out := []
	for key: String in def.stats:
		var v := float(def.stats[key])
		if v != 0.0:
			out.append([UI.stat_name(key), v, v > 0.0 if not key in ["upkeep", "weight"] else v < 0.0])
	return out


func _part_tooltip(def: PartDef) -> String:
	var lines := PackedStringArray([tr(def.title_key())])
	for e: Array in effects(def):
		lines.append("%s %+d%%" % [tr(e[0]), roundi(e[1] * 100.0)])
	if def.ability != "":
		lines.append(tr("AB_" + def.ability.to_upper()) + ": " + tr("AB_%s_D" % def.ability.to_upper()))
	if def.cosmetic:
		lines.append(tr("ED_COSMETIC"))
	return "\n".join(lines)


func _slider_row(text: String, s: GlassSlider, changed: Callable, format: Callable = Callable()) -> Control:
	var value := UI.label("", "caption", UI.TEXT)
	value.custom_minimum_size.x = 42
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var show := func(v: float) -> void: value.text = format.call(v) if format.is_valid() else ("%d%%" % roundi(v * 100.0))
	show.call(s.value)
	s.accessibility_name = tr(text)
	s.value_changed.connect(func(v: float) -> void:
		show.call(v)
		changed.call(v))
	s.drag_ended.connect(model.end_group)
	var l := UI.label(text, "small", UI.MUTED)
	l.custom_minimum_size.x = 96.0 * float(SettingsManager.read("text_scale"))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if touch:      # nome e valore sopra, il cursore largo quanto il pannello
		return UI.vbox(-8, [UI.hbox(8, [UI.expand(l), value]), s])
	return UI.hbox(8, [l, s, value])


func _body_page() -> void:
	var box := _page_box()
	for id: String in model.shapes():
		var bp := model.bp.duplicate(true)
		bp.parts = []
		bp.body.nodes = EditorModel.SHAPES[id].map(func(r: Array) -> Dictionary: return {"g": float(r[1]), "w": float(r[0]), "y": 0.0, "a": 0.0})
		var v := UI.vbox(3, [CreatureDisplay.make(Blueprint.sanitize(bp), Vector2(88 if not touch else 78, 56), false), UI.label("BPSHAPE_" + id.to_upper(), "caption")])
		(v.get_child(1) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var b := GlassButton.new()
		b.setup("")
		b.set_content(v, Vector4(6, 6, 6, 7))
		b.min_size(_card_w())
		b.pressed.connect(func() -> void: model.apply_shape(id))
		box.add_child(b)
	if not compact:
		_content.add_child(UI.label("ED_BODY_HINT", "small", UI.MUTED, true))


## Animali veri da cui partire: si paga solo ciò che manca, e poi si cambia tutto come si vuole.
func _models_page() -> void:
	if not compact and not touch:
		_content.add_child(UI.label("ED_MODELS_HINT", "small", UI.MUTED, true))
	var box := _page_box()
	var list := []
	for id: String in Species.models(model.era()):
		var price := model.model_price(id)
		list.append([int(price.level) > model.level, -int(Catalog.species[id].era), int(price.level), int(price.cost), id])
	list.sort()
	for row: Array in list:
		var id: String = row[4]
		var name_label := UI.label(Species.title(id), "caption")
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.custom_minimum_size.x = _card_w() - 12.0
		var v := UI.vbox(3, [CreatureDisplay.make(Species.model(id, model.era(), model.race), Vector2(88 if not touch else 78, 56), false), name_label,
			_price_row(row[3] == 0, row[0], row[3], row[2])])
		var b := GlassButton.new()
		b.setup("")
		b.set_content(v, Vector4(6, 6, 6, 7))
		b.min_size(_card_w())
		b.tooltip_text = Species.title(id)
		b.pressed.connect(func() -> void:
			model.apply_model(id)
			AudioManager.ui("confirm"))
		box.add_child(b)


func _colors_page() -> void:
	var box: Container = UI.vbox(UI.S3)
	if compact:
		box = _page_box()
	else:
		_content.add_child(UI.scroll(box))
	var roles := UI.grid(4, 6) if not compact else UI.grid(4, 6)
	var group := ButtonGroup.new()
	for role: String in COLOR_ROLES:
		var sw := ColorRect.new()
		sw.color = Color(model.bp.colors[role])
		sw.custom_minimum_size = Vector2(54, 26)
		var lab := UI.label("COLOR_" + role.to_upper(), "caption")
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lab.custom_minimum_size.x = 54
		var b := GlassButton.new()
		b.setup("")
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = role == _color_role
		b.set_content(UI.vbox(3, [sw, lab]), Vector4(7, 7, 7, 5), 12)
		b.tooltip_text = tr("COLOR_" + role.to_upper())
		b.set_meta("role", role)
		b.pressed.connect(func() -> void:
			_color_role = role
			_side_key = ""
			if compact and not _side_open:
				_toggle_side()
			_show_category("colors") if not compact else _update_side())
		roles.add_child(b)
	box.add_child(roles)
	if not compact:
		var picker := ColorField.new(Color(model.bp.colors[_color_role]))
		picker.picked.connect(func(c: Color) -> void:
			model.set_look("colors", _color_role, "#" + c.to_html(false))
			for b in roles.get_children():
				if b.get_meta("role") == _color_role:
					(b as GlassButton).row.get_child(0).get_child(0).color = c)
		picker.finished.connect(model.end_group)
		box.add_child(picker)
		box.add_child(UI.label("ED_PALETTES", "small", UI.MUTED))
	var pals := UI.grid(2 if not compact else 4, 6)
	var all := {}
	for id: String in Catalog.palettes:
		all["PALETTE_" + id.to_upper()] = Blueprint.palette_colors(id)
	var custom: Array = SettingsManager.read("palettes")
	for i in custom.size():
		all[tr("ED_MY_PALETTE") % (i + 1)] = custom[i]
	for key: String in all:
		pals.add_child(_palette_button(key, all[key]))
	box.add_child(pals)
	box.add_child(UI.button("ED_SAVE_PALETTE", "plus", "ghost", func() -> void:
		var list: Array = SettingsManager.read("palettes").duplicate()
		list.append(model.bp.colors.duplicate())
		SettingsManager.write("palettes", list.slice(-8))
		_show_category("colors")))


func _palette_button(title: String, colors: Dictionary) -> Control:
	var strip := UI.hbox(0)
	for role: String in COLOR_ROLES:
		var c := ColorRect.new()
		c.color = Color(colors[role])
		c.custom_minimum_size = Vector2(17, 20)
		UI.expand(c)
		strip.add_child(c)
	var b := GlassButton.new()
	b.setup("")
	b.set_content(UI.vbox(4, [strip, UI.label(title, "caption")]), Vector4(9, 8, 9, 6), 12)
	b.min_size(142 if not touch else 138)
	b.pressed.connect(func() -> void:
		model.set_palette(colors)
		_show_category("colors"))
	return b


func _item_card(item: String, title: String, preview: Control, on: bool, action: Callable) -> Control:
	var info := Catalog.item_info(item)
	var locked := int(info.level) > model.level
	var v := UI.vbox(3, [preview, UI.label(title, "caption"), _price_row(model.owned.has(item), locked, int(info.cost), int(info.level))])
	(v.get_child(1) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var b := GlassButton.new()
	b.setup("", "", "primary" if on else "normal")
	b.set_content(v, Vector4(6, 6, 6, 7))
	b.min_size(_card_w())
	if touch:
		preview.custom_minimum_size.x = 78
	b.pressed.connect(func() -> void:
		if locked:
			_locked(item)
		else:
			action.call()
			_show_category(_category))
	return b


func _pattern_page() -> void:
	var box := _page_box()
	for id: String in Catalog.patterns:
		box.add_child(_item_card("pattern:" + id, "PATTERN_" + id.to_upper(), PartThumb.skin(model.bp, id, Blueprint.MATERIALS[model.era()]), model.bp.pattern.id == id, func() -> void: model.wear(id)))
	_tune_button()


func _material_page() -> void:
	var box := _page_box()
	for id: String in Catalog.materials:
		if not Blueprint.material_fits(id, model.era()):
			continue
		box.add_child(_item_card("material:" + id, "MATERIAL_" + id.to_upper(), PartThumb.skin(model.bp, model.bp.pattern.id, id), model.bp.material.id == id, func() -> void: model.set_look("material", "id", id)))
	_tune_button()


## Con le dita i cursori di motivo e materiale stanno dietro un tasto, per lasciare spazio alle schede.
func _tune_button() -> void:
	if touch:
		_content.add_child(UI.button("ED_TUNE", "settings", "normal", _toggle_side))


func _diet_page() -> void:
	var box: Container = UI.vbox(UI.S2) if not compact else null
	if compact:
		box = _page_box()
	else:
		_content.add_child(UI.scroll(box))
	# La razza è dell'essere, scelta quando è nato: qui si legge soltanto.
	var race := str(model.bp.diet)
	box.add_child(UI.label("ED_DIET", "small", UI.MUTED))
	box.add_child(UI.hbox(UI.S3, [UI.icon("path_" + race, 30, Onboarding.PATH_COLORS[race]), UI.expand(UI.vbox(2, [UI.label("DIET_" + race.to_upper(), "body"), UI.label("DIET_%s_D" % race.to_upper(), "caption", UI.MUTED, true)]))]))
	# I caratteri genetici si leggono: sono dell'essere e nessuna modifica al corpo li cambia.
	var genes := Genetics.listed(AccountManager.genome(str(model.bp.line)))
	if not genes.is_empty():
		box.add_child(UI.label("ED_GENES", "small", UI.MUTED))
		var row := UI.flow(6)
		for id in genes:
			row.add_child(UI.button(Genetics.title(id), Genetics.icon(id), "ghost", func() -> void: SceneManager.modal(GeneView.sheet(id), 600)))
		box.add_child(row)
		box.add_child(UI.label("ED_GENES_D", "caption", UI.FAINT, true))
	box.add_child(UI.label("ED_SPEC", "small", UI.MUTED))
	box.add_child(UI.label("ED_SPEC_D", "caption", UI.FAINT, true))
	for id: String in Catalog.balance.specializations:
		box.add_child(_bio_card("SPEC_" + id.to_upper(), "spec:" + id, model.bp.spec == id, func() -> void: model.set_bio("spec", id)))


func _bio_card(key: String, item: String, on: bool, action: Callable) -> Control:
	var head := UI.hbox(8, [UI.label(key, "body")])
	head.add_child(UI.spacer())
	var locked := false
	if item != "" and item != "spec:none":
		var info := Catalog.item_info(item)
		locked = int(info.level) > model.level
		head.add_child(_price_row(model.owned.has(item), locked, int(info.cost), int(info.level)))
	var desc := UI.label(key + "_D", "caption", UI.MUTED, true)
	desc.custom_minimum_size.x = 230
	var b := GlassButton.new()
	b.setup("", "", "primary" if on else "normal")
	b.set_content(UI.vbox(3, [head, desc]), Vector4(14, 10, 14, 11))
	b.pressed.connect(func() -> void:
		if locked:
			_locked(item)
		else:
			action.call()
			_show_category("diet"))
	return b


# --- pannello laterale ------------------------------------------------------------------------

func _update_side() -> void:
	if not _side_open:
		return
	var key := "%s|%s|%d" % [_category, model.selection, model.node]
	if not model.selection.is_empty():
		var p := model.primary()
		key += "|%d|%s" % [p.sym, p.col != ""]
	if key == _side_key:
		if _stats and is_instance_valid(_stats):
			_stats.show_stats(canvas.view.stats, _base_stats)
		return
	_side_key = key
	_stats = null
	UI.clear(_side_box)
	if _category == "colors" and compact:
		var picker := ColorField.new(Color(model.bp.colors[_color_role]))
		picker.picked.connect(func(c: Color) -> void: model.set_look("colors", _color_role, "#" + c.to_html(false)))
		picker.finished.connect(model.end_group)
		_side_box.add_child(UI.label("COLOR_" + _color_role.to_upper(), "heading"))
		_side_box.add_child(picker)
	elif _category == "pattern":
		_pattern_props()
	elif _category == "material":
		_material_props()
	elif _category in ["body", "models"]:
		_body_props()
	elif not model.selection.is_empty():
		_part_props()
		return
	_side_box.add_child(UI.label("ED_STATS", "heading"))
	_side_box.add_child(UI.label("ED_STATS_HINT", "caption", UI.FAINT, true))
	_stats = StatsPanel.new(compact)
	_side_box.add_child(_stats)
	_stats.show_stats(canvas.view.stats if canvas.view.stats else _base_stats, _base_stats)


func _part_props() -> void:
	var p := model.primary()
	var def := Catalog.part(p.id)
	var many := model.selection.size() > 1
	_side_box.add_child(UI.label(tr("ED_SELECTED_N") % model.selection.size() if many else def.title_key(), "heading"))
	var tools := UI.hbox(6)
	for a: Array in [["copy", "ED_DUPLICATE", model.duplicate_selected], ["mirror", "ED_MIRROR", model.mirror_selected], ["trash", "ED_DELETE", model.remove_selected], ["close", "ED_DESELECT", func() -> void: model.select(-1)]]:
		tools.add_child(UI.icon_button(a[1 - 1], tr(a[1]), a[2], 44))
	if not touch:      # con le dita sono già sotto la creatura
		_side_box.add_child(tools)
	if not many:
		var fx := UI.flow(6)
		for e: Array in effects(def):
			fx.add_child(_effect_chip(tr(e[0]), "%+d%%" % roundi(e[1] * 100.0), e[2]))
		for food: String in def.diet:
			if float(def.diet[food]) > 0.0:
				fx.add_child(_effect_chip(tr("FOOD_KIND_" + food.to_upper()), "%d%%" % roundi(float(def.diet[food]) * 100.0), true))
		if def.ability != "":
			fx.add_child(UI.chip("AB_" + def.ability.to_upper(), UI.ability_icon(def.ability)))
		if fx.get_child_count() > 0:
			_side_box.add_child(fx)
		if def.ability != "":
			_side_box.add_child(UI.label("AB_%s_D" % def.ability.to_upper(), "caption", UI.MUTED, true))
	_side_box.add_child(UI.label("ED_SYMMETRY", "small", UI.MUTED))
	var sym := Segmented.new([[0, "SYM_NONE"], [1, "SYM_BI"], [2, "SYM_RADIAL"], [3, "SYM_MULTI"]], int(p.sym), true)
	for b in sym.get_children():
		(b as GlassButton).set_padding(Vector4(9, 5, 9, 5))
	sym.selected.connect(func(v: int) -> void: model.set_prop("sym", v))
	_side_box.add_child(sym if not touch else UI.strip(sym))
	var x := func(v: float) -> String: return "%.2f" % v
	var deg := func(v: float) -> String: return "%d°" % roundi(v)
	if int(p.sym) >= 2:
		_side_box.add_child(_slider_row("ED_COUNT", GlassSlider.make(2, 8, p.n, 1), func(v: float) -> void: model.set_prop("n", int(v)), func(v: float) -> String: return str(int(v))))
	for row: Array in [["ED_SIZE", "sc", 0.5, 2.0, x], ["ED_LENGTH", "len", 0.5, 2.0, x], ["ED_WIDTH", "wid", 0.5, 2.0, x], ["ED_ROTATION", "rot", -180.0, 180.0, deg], ["ED_CURVE", "cur", -1.0, 1.0, x], ["ED_POS_LONG", "t", 0.0, 1.0, Callable()], ["ED_POS_SIDE", "s", -1.0, 1.0, x], ["ED_ALPHA", "al", 0.4, 1.0, Callable()], ["ED_GLOW", "gl", 0.0, 1.0, Callable()]]:
		var s := GlassSlider.make(row[2], row[3], p[row[1]], 1.0 if row[1] == "rot" else 0.01)
		s.default_value = {"sc": 1.0, "len": 1.0, "wid": 1.0, "al": 1.0}.get(row[1], 0.0 if row[1] != "t" else p.t)
		_side_box.add_child(_slider_row(row[0], s, func(v: float) -> void: model.set_prop(row[1], v), row[4]))
	_side_box.add_child(UI.label("ED_VARIANT", "small", UI.MUTED))
	var vr := Segmented.new([[0, "A"], [1, "B"], [2, "C"], [3, "D"]], int(p["var"]), true)
	vr.selected.connect(func(v: int) -> void: model.set_prop("var", v))
	_side_box.add_child(vr)
	_side_box.add_child(UI.label("ED_DEPTH", "small", UI.MUTED))
	var z := Segmented.new([[-1, "ED_BEHIND"], [0, "ED_AUTO"], [1, "ED_FRONT"]], int(p.z), true)
	z.selected.connect(func(v: int) -> void: model.set_prop("z", v))
	_side_box.add_child(z if not touch else UI.strip(z))
	var toggle := GlassToggle.new()
	toggle.button_pressed = p.col != ""
	toggle.toggled.connect(func(on: bool) -> void:
		model.set_prop("col", model.bp.colors.app if on else "")
		model.end_group()
		_update_side())
	_side_box.add_child(UI.hbox(8, [UI.expand(UI.label("ED_CUSTOM_COLOR", "small", UI.MUTED)), toggle]))
	if p.col != "":
		var picker := ColorField.new(Color(p.col))
		picker.picked.connect(func(c: Color) -> void: model.set_prop("col", "#" + c.to_html(false)))
		picker.finished.connect(model.end_group)
		_side_box.add_child(picker)


func _effect_chip(text: String, value: String, positive: bool) -> Control:
	var c := UI.panel(UI.Glass.CLEAR, 0, 12)
	c.set_padding(Vector4(10, 4, 10, 4))
	c.add_child(UI.hbox(6, [UI.label(text, "caption", UI.MUTED), UI.label(value, "caption", UI.good() if positive else UI.bad())]))
	return c


func _body_props() -> void:
	_side_box.add_child(UI.label("CAT_BODY", "heading"))
	var nodes: Array = model.bp.body.nodes
	var row := UI.hbox(6)
	row.add_child(UI.button("ED_ADD_NODE", "plus", "normal", func() -> void: model.add_node(model.node if model.node >= 0 else nodes.size() - 2)))
	row.add_child(UI.icon_button("trash", tr("ED_DEL_NODE"), func() -> void: model.remove_node(model.node)))
	if not touch:
		_side_box.add_child(row)
	var i := model.node
	if i < 0 or i >= nodes.size():
		_side_box.add_child(UI.label("ED_NODE_HINT", "small", UI.MUTED, true))
		return
	var n: Dictionary = nodes[i]
	var num := func(v: float) -> String: return str(roundi(v))
	_side_box.add_child(UI.label(tr("ED_NODE_N") % [i + 1, nodes.size()], "small", UI.ACCENT))
	_side_box.add_child(_slider_row("ED_WIDTH", GlassSlider.make(8, 62, n.w, 0.5), func(v: float) -> void: model.set_node(i, "w", v), num))
	if i > 0:
		_side_box.add_child(_slider_row("ED_LENGTH", GlassSlider.make(12, 46, n.g, 0.5), func(v: float) -> void: model.set_node(i, "g", v), num))
	_side_box.add_child(_slider_row("ED_CURVE", GlassSlider.make(-60, 60, n.y, 0.5), func(v: float) -> void: model.set_node(i, "y", v), num))
	_side_box.add_child(_slider_row("ED_ASYM", GlassSlider.make(-0.45, 0.45, n.a, 0.01), func(v: float) -> void: model.set_node(i, "a", v)))
	_side_box.add_child(UI.separator())


func _pattern_props() -> void:
	_side_box.add_child(UI.label("PATTERN_" + str(model.bp.pattern.id).to_upper(), "heading"))
	for key: String in Blueprint.PATTERN_KEYS:
		var r: Array = Blueprint.PATTERN_KEYS[key]
		var s := GlassSlider.make(r[0], r[1], model.bp.pattern[key], 1.0 if key in ["rot", "seed"] else 0.01)
		s.default_value = r[2]
		_side_box.add_child(_slider_row("PAT_" + key.to_upper(), s, func(v: float) -> void: model.set_look("pattern", key, v), (func(v: float) -> String: return str(roundi(v))) if key in ["rot", "seed"] else Callable()))
	_side_box.add_child(UI.separator())


func _material_props() -> void:
	_side_box.add_child(UI.label("MATERIAL_" + str(model.bp.material.id).to_upper(), "heading"))
	_side_box.add_child(UI.label("MAT_GRAD", "small", UI.MUTED))
	var g := Segmented.new([[0, "GRAD_NONE"], [1, "GRAD_LONG"], [2, "GRAD_RADIAL"]], int(model.bp.material.grad), true)
	g.selected.connect(func(v: int) -> void: model.set_look("material", "grad", v))
	_side_box.add_child(g if not touch else UI.strip(g))
	for row: Array in [["MAT_AMT", "amt", 0.0, 1.0], ["ED_ALPHA", "alpha", 0.55, 1.0], ["MAT_IRI", "iri", 0.0, 1.0], ["MAT_GLOSS", "gloss", 0.0, 1.0], ["ED_GLOW", "glow", 0.0, 1.0]]:
		_side_box.add_child(_slider_row(row[0], GlassSlider.make(row[2], row[3], model.bp.material[row[1]]), func(v: float) -> void: model.set_look("material", row[1], v)))
	_side_box.add_child(UI.separator())


# --- aggiornamenti ---------------------------------------------------------------------------------

func _on_selection() -> void:
	_update_tools()
	if touch and _side_open and model.selection.is_empty() and not _category in ["body", "pattern", "material"]:
		_toggle_side()
	if not model.selection.is_empty():
		canvas.body_mode = false
		var cat := Catalog.part(model.primary().id).category
		if cat != _category and _category in ["body", "colors", "pattern", "material", "diet"]:
			_show_category(cat)
		if compact and not _side_open:
			_toggle_side()
	_update_side()


func _on_model() -> void:
	if _dna == null or not is_instance_valid(_dna):
		return
	var cost := model.cost()
	_dna.text = LocalizationManager.number(model.dna)
	_cost.text = tr("ED_COST") % LocalizationManager.number(cost) if cost > 0 else tr("ED_NO_COST")
	if touch:
		_cost.text = "−" + LocalizationManager.number(cost) if cost > 0 else ""
		_cx_label.add_theme_color_override("font_color", UI.bad() if model.problem() == "ERR_BP_COMPLEXITY" else UI.TEXT)
	_cost.add_theme_color_override("font_color", UI.bad() if cost > model.dna else UI.muted())
	var used := Blueprint.complexity(model.bp)
	var limit := Progression.complexity_limit(model.level)
	_cx_label.text = "%d / %d" % [used, limit]
	_cx_meter.value = float(used) / limit
	_cx_meter.color = UI.bad() if used > limit else (UI.WARN if used > limit * 0.85 else UI.ACCENT)
	_cx_meter.queue_redraw()
	var problem := model.problem()
	if _status and is_instance_valid(_status):
		_status.text = problem if morph < 0 or not touch or problem != "ERR_BP_ERA" else ""      # lo dice già il riquadro in alto
	_confirm.disabled = (problem != "" and not _for_sale(problem)) or _saving
	_confirm.tooltip_text = tr(problem) if problem != "" else ""
	if not _name.has_focus() and _name.text != model.bp.name:
		_name.text = model.bp.name
	_update_todo()
	_update_tools()
	if _refresh_cards:
		_refresh_cards = false
		_show_category(_category)
	_update_side()


func _update_history() -> void:
	if _undo and is_instance_valid(_undo):
		_undo.disabled = not model.can_undo()
		_redo.disabled = not model.can_redo()


func _unhandled_key_input(e: InputEvent) -> void:
	if not e.pressed or SceneManager.has_modal():
		return
	var ctrl: bool = e.is_command_or_control_pressed()
	var used := true
	if ctrl and e.keycode == KEY_Z:
		model.redo() if e.shift_pressed else model.undo()
	elif ctrl and e.keycode == KEY_Y:
		model.redo()
	elif ctrl and e.keycode == KEY_D:
		model.duplicate_selected()
	elif ctrl and e.keycode == KEY_S and not e.echo:
		_save(false)
	elif ctrl and e.keycode == KEY_A:
		model.selection.assign(range(model.bp.parts.size()))
		model.selection_changed.emit()
	elif e.keycode in [KEY_DELETE, KEY_BACKSPACE]:
		model.remove_selected() if not model.selection.is_empty() else model.remove_node(model.node)
	elif e.keycode == KEY_M and not model.selection.is_empty():
		model.mirror_selected()
	elif e.keycode == KEY_ESCAPE:
		if not model.selection.is_empty():
			model.select(-1)
		else:
			_leave()
	else:
		used = false
	if used:
		get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventJoypadButton and e.pressed and not model.bp.parts.is_empty():
		var n: int = model.bp.parts.size()
		var i := model.selection[-1] if not model.selection.is_empty() else -1
		if e.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			model.select((i + 1) % n)
		elif e.button_index == JOY_BUTTON_LEFT_SHOULDER:
			model.select(posmod(i - 1, n))


# --- azioni ------------------------------------------------------------------------------------------

## evolve = true: rende attiva la creatura e chiude l'editor.
func _save(evolve: bool) -> void:
	if _saving:
		return
	var problem := model.problem()
	if problem != "":
		if _for_sale(problem):
			Store.propose(model.cost() - model.dna, Store.levels_for(model.bp, model.owned, model.level))
			return
		SceneManager.check({"error": problem})
		return
	var missing := model.missing()
	if not missing.is_empty() and not await _confirm_purchase(missing):
		return
	_saving = true
	_confirm.disabled = true
	var saved := model.bp.duplicate(true)
	var res := await AccountManager.save_creature(saved, true)
	if res.get("ok", false) and evolve and not embedded and AccountManager.profile.active != saved.id:
		res = await AccountManager.set_active(saved.id)
	_saving = false
	if not is_inside_tree():
		return
	if SceneManager.check(res, "ED_SAVED"):
		model.baseline = saved
		_base_stats = AccountManager.stats_of(saved)
		canvas.view.celebrate()
		if evolve:
			AudioManager.sfx("evolve")
			await get_tree().create_timer(0.5).timeout
			_finish(saved.id)
			return
	_side_key = ""
	_on_model()


func _confirm_purchase(missing: PackedStringArray) -> bool:
	var list := UI.vbox(6)
	for item in missing:
		var key := item
		if item.contains(":"):
			key = item.get_slice(":", 0).to_upper() + "_" + item.get_slice(":", 1).to_upper()
		else:
			key = Catalog.part(item).title_key()
		list.add_child(UI.hbox(8, [UI.expand(UI.label(key, "body")), UI.icon("dna", 16, UI.DNA), UI.label(str(int(Catalog.item_info(item).cost)), "body", UI.DNA)]))
	var answer := [false, false]
	var total := model.cost()
	var v := UI.vbox(UI.S3, [UI.label("ED_UNLOCK_TITLE", "heading"), UI.label("ED_UNLOCK_TEXT", "small", UI.MUTED, true), list, UI.separator(),
		UI.hbox(8, [UI.expand(UI.label("ED_TOTAL", "body")), UI.icon("dna", 18, UI.DNA), UI.label("%s / %s" % [LocalizationManager.number(total), LocalizationManager.number(model.dna)], "body", UI.DNA)])])
	var row := UI.hbox(UI.S3)
	row.alignment = BoxContainer.ALIGNMENT_END
	var root: Control = SceneManager.modal(v, 460)
	row.add_child(UI.button("CANCEL", "", "normal", func() -> void: SceneManager.close(root)))
	row.add_child(UI.button("ED_UNLOCK", "dna", "primary", func() -> void:
		answer[0] = true
		AudioManager.ui("unlock")
		SceneManager.close(root)))
	v.add_child(row)
	root.set_meta("on_close", func() -> void: answer[1] = true)
	while not answer[1]:
		await get_tree().process_frame
	return answer[0]


func _finish(id: String) -> void:
	draft = {}
	closed.emit(id)
	if embedded:
		return
	var then: Dictionary = get_meta("args", {}).get("then", {})
	if not then.is_empty():
		SceneManager.go("world", then)
		return
	SceneManager.go("menu", {"page": "home", "tutorial": onboarding})


func _leave() -> void:
	if onboarding:
		SceneManager.toast(tr("ED_FINISH_FIRST"), "info")
		return
	if morph >= 0 and embedded:
		if await SceneManager.confirm("MORPH_LEAVE_TITLE", "MORPH_LEAVE_TEXT", "MORPH_LEAVE", true):
			quit.emit()
		return
	if model.is_dirty() and not await SceneManager.confirm("ED_LEAVE_TITLE", "ED_LEAVE_TEXT", "ED_LEAVE", true):
		return
	draft = {}
	closed.emit("")
	if not embedded:
		SceneManager.go("menu", {"page": "creatures"})


func _test() -> void:
	draft = {"bp": model.bp.duplicate(true), "baseline": model.baseline.duplicate(true)}
	SceneManager.go("world", {"sandbox": true, "blueprint": model.bp.duplicate(true), "back": "editor"})
