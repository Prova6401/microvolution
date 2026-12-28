class_name GeneChoice
extends Control
## Fase genetica della metamorfosi: quattro caratteri, uno solo resta. Viene prima del nuovo corpo.
## Chi giocava prima della 0.8 qui sceglie, uno dopo l'altro, i caratteri dei passaggi già compiuti.
## Si può interrompere: finché non si conferma non cambia niente, e tornando si riparte da qui.
## Argomenti: line, stage (mondo in cui si entra), blueprint, embedded (dentro la partita), then (partita da aprire dopo).

signal done
signal quit

var embedded := false
var line := ""
var stage := 1
var step := 0
var picked := ""
var _bp := {}
var _box: Control
var _busy := false
var _first := 0                          ## quanti caratteri mancavano entrando


func _ready() -> void:
	var args: Dictionary = get_meta("args", {})
	embedded = args.get("embedded", false)
	_bp = args.get("blueprint", AccountManager.active_creature().get("blueprint", Blueprint.default_creature()))
	line = args.get("line", str(_bp.get("line", AccountManager.line())))
	stage = int(args.get("stage", 1))
	var bg := WaterBackground.new()
	bg.brightness = 0.62
	add_child(bg)
	_box = UI.vbox(UI.S3)
	add_child(UI.full(UI.pad(_box, UI.S5, UI.S4)) if not UI.touch() else UI.inset(UI.pad(_box, UI.S3, UI.S2)))
	_first = AccountManager.missing_traits(stage, line).size()
	if not embedded:
		AudioManager.music("editor")
		AudioManager.ambience("")
	resized.connect(_show)
	_next()


func rebuild() -> void:
	_show()


func _next() -> void:
	picked = ""
	var left := AccountManager.missing_traits(stage, line)
	if left.is_empty():
		_finish()
		return
	step = left[0]
	_show()


func _finish() -> void:
	done.emit()
	if embedded:
		return
	var args: Dictionary = get_meta("args", {})
	if args.has("then"):
		PlayPage.launch.call_deferred(args.then, stage)
	else:
		SceneManager.go("menu", {"page": "evolution", "tab": "genome"})


func _have() -> PackedStringArray:
	return Genetics.listed(AccountManager.genome(line))


func _diet() -> String:
	var race := AccountManager.race(line)
	return race if race != "" else str(_bp.get("diet", "omni"))


func _show() -> void:
	if step == 0 or size.x < 10.0:
		return
	UI.clear(_box)
	_box.add_child(_top())
	if picked == "":
		_box.add_child(_cards())
		if not UI.touch():
			_box.add_child(GeneView.plain(tr("GC_HINT"), "small", UI.MUTED))
	else:
		_box.add_child(_detail())
	UI.appear(_box.get_child(1))
	if not UI.touch():
		SceneManager._focus_first.call_deferred(_box.get_child(1).get_instance_id())


func _top() -> Control:
	var touch := UI.touch()
	var texts := UI.vbox(0, [GeneView.plain(tr("GC_TITLE") % GeneView.world(step), "title" if not touch else "heading", UI.TEXT, false)])
	var done_n := _first - AccountManager.missing_traits(stage, line).size()
	texts.add_child(GeneView.plain((tr("GC_CATCH_UP") % [done_n + 1, _first]) if _first > 1 else tr("GC_TEXT"), "small", UI.MUTED))
	UI.expand(texts)
	var dots := UI.hbox(8)
	var have := AccountManager.genome(line)
	for s in range(1, Genetics.STEPS + 1):
		var id := str(have.get(str(s), ""))
		dots.add_child(UI.icon(Genetics.icon(id) if id != "" else ("genome" if s == step else "lock"), 28 if not touch else 22, GeneView.tint(id) if id != "" else (UI.ACCENT if s == step else UI.FAINT)))
	dots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return UI.hbox(UI.S3, [UI.icon("genome", 40 if not touch else 30, UI.ACCENT), texts, dots, UI.icon_button("close", tr("MORPH_LEAVE") if embedded else tr("BACK"), _leave)])


func _cards() -> Control:
	var wide := not UI.touch() and size.x >= 1180.0
	var g := UI.grid(4 if wide else 2, UI.S3 if not UI.touch() else UI.S2)
	UI.expand(g, true)
	for id in Genetics.options(_diet(), step):
		g.add_child(GeneView.card(id, func() -> void: _open(id), _bp, _have()))
	return UI.expand(UI.scroll(g), true)


func _open(id: String) -> void:
	picked = id
	_show()


func _detail() -> Control:
	var touch := UI.touch()
	var row := UI.hbox(UI.S3)
	UI.expand(row, true)
	# A sinistra chi è e come cambia il corpo, in mezzo che cosa fa, a destra le statistiche.
	var who := UI.vbox(UI.S3, [GeneView.head(picked, true)])
	var look := CreatureDisplay.make({}, Vector2(120, 210 if not touch else 92))
	look.set_blueprint(_bp, _have() + PackedStringArray([picked]))
	who.add_child(look)
	who.add_child(GeneView.plain(Genetics.about(picked), "body" if not touch else "small", UI.MUTED))
	who.add_child(GeneView.plain(Genetics.play(picked), "body" if not touch else "small", UI.ACCENT))
	row.add_child(_panel(who, 1.0))
	var what := GeneView.facts(picked)
	for s: Dictionary in GeneView.new_synergies(picked, _have(), str(_bp.get("spec", "none"))):
		what.add_child(GeneView.synergy(s))
	row.add_child(_panel(what, 1.05))
	var stats := UI.vbox(UI.S2, [UI.label("GC_PREVIEW", "heading" if not touch else "body"), UI.label("GC_PREVIEW_D", "caption", UI.FAINT, true)])
	var panel := StatsPanel.new(touch)
	stats.add_child(panel)
	panel.show_stats(_stats(_have() + PackedStringArray([picked])), _stats(_have()))
	row.add_child(_panel(stats, 0.95))
	var foot := UI.hbox(UI.S3, [UI.button("GC_OTHERS", "back", "normal", func() -> void:
		picked = ""
		_show()), UI.icon("lock", 22, UI.WARN), UI.expand(UI.label("GC_FOREVER", "small", UI.WARN, true)), UI.button("GC_CONFIRM", "check", "primary", _confirm)])
	var v := UI.vbox(UI.S3, [row, foot])
	return UI.expand(v, true)


func _panel(content: Control, ratio: float) -> Control:
	var p := UI.panel(UI.Glass.DEEP, UI.S4 if not UI.touch() else UI.S3)
	UI.expand(p, true)
	p.size_flags_stretch_ratio = ratio
	UI.expand(content)
	p.add_child(UI.scroll(content))
	return p


func _stats(genes: PackedStringArray) -> CreatureStats:
	var st := StatsCalculator.compute(_bp)
	Genetics.apply(st, genes, Genetics.STEPS)
	return st


func _confirm() -> void:
	if _busy or picked == "":
		return
	_busy = true
	var id := picked
	var res := await AccountManager.choose_trait(line, step, id)
	_busy = false
	if not is_inside_tree():
		return
	if not SceneManager.check(res):
		_next()      # scelto nel frattempo su un altro dispositivo: vale quella scelta, e si prosegue
		return
	AudioManager.sfx("evolve", -3.0)
	SceneManager.toast(tr("GC_DONE") % Genetics.title(id), Genetics.icon(id), GeneView.tint(id))
	_next()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel") and picked != "":
		get_viewport().set_input_as_handled()
		picked = ""
		_show()


func _leave() -> void:
	if embedded:
		if await SceneManager.confirm("MORPH_LEAVE_TITLE", "GC_LEAVE_TEXT", "MORPH_LEAVE", true):
			quit.emit()
		return
	SceneManager.go("menu", {"page": "home"})
