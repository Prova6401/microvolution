extends MenuPage
## Genoma dell'essere: i quattro caratteri permanenti, ciò che danno insieme e, in partita, che cosa sta succedendo adesso.
## Si apre dal menu (Evoluzione) e durante la partita (args.client).

var _live: VBoxContainer
var _tick := 0.0


func build() -> void:
	header("GV_TITLE", [])
	add_child(grid(self))


static func grid(page: MenuPage) -> Control:
	var client: GameClient = page.args.get("client")
	var c := AccountManager.active_creature()
	var bp: Dictionary = c.get("blueprint", Blueprint.default_creature())
	if client and client.entities.has(client.my_id) and client.entities[client.my_id].blueprint.has("line"):
		bp = client.entities[client.my_id].blueprint
	var line := str(bp.line)
	var have := AccountManager.genome(line)
	var genes := Genetics.listed(have)
	var reached := AccountManager.stage_reached(line)
	var row := UI.hbox(UI.S3)
	UI.expand(row, true)
	var left: VBoxContainer = page.panel(row, 0.9)
	_who(left, bp, genes, reached)
	if client:
		page._live = UI.vbox(UI.S2)
		left.add_child(UI.label("GV_NOW", "heading"))
		left.add_child(page._live)
		page._fill_live()
	_together(left, bp, genes, conditions(client))
	var right: VBoxContainer = page.panel(row, 1.35)
	for step in range(1, Genetics.STEPS + 1):
		right.add_child(_level(page, str(bp.diet), step, have, reached))
	return row


static func _who(v: VBoxContainer, bp: Dictionary, genes: PackedStringArray, reached: int) -> void:
	var race := str(bp.diet)
	var name_ := GeneView.plain(str(bp.name), "heading", UI.TEXT, true)
	var info := GeneView.plain("%s · %s" % [GeneView.t("DIET_" + race.to_upper()), GeneView.t("GV_REACHED") % GeneView.world(reached)], "small", UI.MUTED)
	v.add_child(UI.hbox(UI.S3, [UI.icon("path_" + race, 34, Onboarding.PATH_COLORS[race]), UI.expand(UI.vbox(0, [name_, info]))]))
	var role := Genetics.identity(genes)
	if role != "":
		v.add_child(MenuPage.row(Genetics.icon(genes[-1]), "ROLE_" + role.to_upper(), "ROLE_%s_D" % role.to_upper(), [], GeneView.tint(genes[-1])))
	else:
		v.add_child(UI.label("GV_EMPTY", "small", UI.MUTED, true))
	var spec := str(bp.get("spec", "none"))
	var fit := MenuPage.row("star", "", "GV_SPEC_D", [], UI.ACCENT_2 if spec != "none" else UI.FAINT)
	var label: Label = fit.find_children("*", "Label", true, false)[0]
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = GeneView.t("GV_SPEC") % GeneView.t("SPEC_" + spec.to_upper())
	v.add_child(fit)


static func _together(v: VBoxContainer, bp: Dictionary, genes: PackedStringArray, live: Dictionary) -> void:
	if genes.is_empty():
		return
	v.add_child(UI.label("GV_TOTAL", "heading"))
	v.add_child(GeneView.totals(genes, live))
	var list := Genetics.synergies(genes, str(bp.get("spec", "none")))
	if not list.is_empty():
		v.add_child(UI.label("GV_SYNERGY", "heading"))
		for s: Dictionary in list:
			v.add_child(GeneView.synergy(s))


## Un passaggio: il carattere scelto e le tre alternative rimaste fuori, oppure ciò che si potrà scegliere.
static func _level(page: MenuPage, diet: String, step: int, have: Dictionary, reached: int) -> Control:
	var touch := UI.touch()
	var mine := str(have.get(str(step), ""))
	var state := "GV_CHOSEN" if mine != "" else ("GV_TO_CHOOSE" if step <= reached else "GV_FUTURE")
	var line := UI.hbox(UI.S2, [UI.icon("check" if mine != "" else ("genome" if step <= reached else "lock"), 20, UI.good() if mine != "" else (UI.WARN if step <= reached else UI.FAINT)), UI.expand(GeneView.plain("%d · %s" % [step, GeneView.world(step)], "body", UI.TEXT, false)), UI.label(state, "caption", UI.MUTED)])
	var g := UI.grid(4, UI.S2)
	for id in Genetics.options(diet, step):
		g.add_child(_cell(page, id, mine, step <= reached))
	return UI.vbox(6 if not touch else 4, [line, g])


static func _cell(page: MenuPage, id: String, mine: String, open: bool) -> Control:
	var is_mine := id == mine
	var lost := mine != "" and not is_mine
	var name_ := GeneView.plain(Genetics.title(id), "caption", UI.TEXT if is_mine else UI.MUTED)
	name_.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if UI.touch():
		name_.autowrap_mode = TextServer.AUTOWRAP_WORD
		name_.add_theme_font_size_override("font_size", 14)
	var ic := UI.icon(Genetics.icon(id), 40 if not UI.touch() else 28, UI.TEXT if is_mine else (GeneView.tint(id) if not lost else UI.FAINT))
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var box := UI.vbox(4, [ic, name_])
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	if lost:      # non solo più spento: anche il lucchetto dice che non è più acquisibile
		var lock := UI.icon("lock", 14, UI.FAINT)
		lock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(lock)
	var b := GlassButton.new()
	b.setup("", "", "primary" if is_mine else "ghost")
	b.set_content(box, Vector4(6, 9, 6, 9) if not UI.touch() else Vector4(4, 6, 4, 6), 16.0)
	b.min_size(0, 122 if not UI.touch() else 70)
	b.accessibility_name = Genetics.title(id)
	var state := "" if is_mine else ("GV_LOST" if lost else ("GV_TO_CHOOSE" if open else "GV_FUTURE_D"))
	b.pressed.connect(func() -> void:
		var client: GameClient = page.args.get("client")
		SceneManager.modal(GeneView.sheet(id, state, conditions(client) if is_mine else {}), 600))
	return UI.expand(b)


## Condizioni del momento, per dire quali effetti sono accesi. Vuoto fuori dalla partita.
static func conditions(client: GameClient) -> Dictionary:
	return client.bio.get("w", {}) if client else {}


func _fill_live() -> void:
	if not is_instance_valid(args.get("client")) or not is_instance_valid(_live):
		return      # fuori dalla partita, o partita appena chiusa
	var client: GameClient = args.client
	UI.clear(_live)
	var list := GeneView.now(client)
	for s: Dictionary in list:
		_live.add_child(GeneView.live_row(s))
	if list.is_empty():
		_live.add_child(UI.label("GV_NOW_EMPTY", "small", UI.MUTED, true))


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.6
		_fill_live()
