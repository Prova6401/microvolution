extends MenuPage
## Evoluzione: l'albero delle parti (ricerca, filtri, anteprima, sblocco permanente), il genoma dell'essere e i gradi dei
## potenziamenti, che si comprano solo in partita nelle Camere Evolutive.

static var selected := "flag_double"
static var view := {}
static var tab := "tree"

const GenomePage := preload("res://scripts/ui/pages/genome_page.gd")
const UpgradesPage := preload("res://scripts/ui/pages/upgrades_page.gd")

var _tree: EvolutionTree
var _detail: VBoxContainer


func build() -> void:
	tab = args.get("tab", tab)
	args.erase("tab")
	var tabs := Segmented.new([["tree", "EVO_TREE", "evolution"], ["genome", "GV_TITLE", "genome"], ["upgrades", "UPG_TITLE", "dna"]], tab, true)
	tabs.selected.connect(func(t: String) -> void:
		tab = t
		rebuild())
	if tab == "genome":
		header("NAV_EVOLUTION", [tabs])
		add_child(GenomePage.grid(self))
		return
	if tab == "upgrades":
		header("NAV_EVOLUTION", [tabs])
		add_child(UpgradesPage.grid(self))
		return
	var search := UI.field(tr("SEARCH"))
	search.custom_minimum_size.x = 200 if not UI.touch() else 150
	var filter := Segmented.new([["all", "FILTER_ALL"], ["owned", "FILTER_OWNED"], ["afford", "FILTER_AFFORD"]], "all", true)
	header("NAV_EVOLUTION", [tabs, filter, search])
	var line := UI.hbox(UI.S4)
	UI.expand(line, true)
	add_child(line)
	var p := UI.panel(UI.Glass.DEEP, 4.0)
	UI.expand(p, true)
	_tree = EvolutionTree.new()
	p.add_child(_tree)
	line.add_child(p)
	_detail = panel(line)
	var side: Control = line.get_child(1)
	side.size_flags_horizontal = Control.SIZE_SHRINK_END
	side.custom_minimum_size.x = 320 if not menu.compact else 280
	_tree.selected = selected
	_tree.sync()
	_tree.picked.connect(func(item: String) -> void:
		selected = item
		_show_detail())
	filter.selected.connect(func(f: String) -> void: _tree.filter = f)
	search.text_changed.connect(func(t: String) -> void: _tree.query = t.strip_edges().to_lower())
	search.text_submitted.connect(func(_t: String) -> void:
		var item := _tree.first_match()
		if item != "":
			_tree.choose(item)
			_tree.focus_on(item))
	if view.is_empty():
		_tree.resized.connect(_tree.fit, CONNECT_ONE_SHOT)
	else:
		_tree.zoom = view.zoom
		_tree.pan = view.pan
	_tree.tree_exiting.connect(func() -> void: view = {"zoom": _tree.zoom, "pan": _tree.pan})
	_show_detail()


func _show_detail() -> void:
	UI.clear(_detail)
	var info := Catalog.item_info(selected)
	var has := AccountManager.owned().has(selected)
	var is_part := not selected.begins_with("spec:")
	_detail.add_child(UI.label(EvolutionTree.title(selected), "heading" if not UI.touch() else "body", UI.TEXT, true))
	if UI.touch():
		_price(info, has)      # prezzo e sblocco subito sotto il nome, senza scorrere
	if is_part:
		var def := Catalog.part(selected)
		var colors: Dictionary = AccountManager.active_creature().get("blueprint", {}).get("colors", Blueprint.palette_colors("lagoon"))
		_detail.add_child(PartThumb.part(selected, colors, Vector2(260, 170) if not UI.touch() else Vector2(200, 92)))
		_detail.add_child(UI.label("CAT_" + def.category.to_upper(), "small", UI.MUTED))
		var fx := UI.flow(6)
		for e: Array in CreatureEditor.effects(def):
			var c := UI.panel(UI.Glass.CLEAR, 0, 12)
			c.set_padding(Vector4(10, 4, 10, 4))
			c.add_child(UI.hbox(6, [UI.label(e[0], "caption", UI.MUTED), UI.label("%+d%%" % roundi(e[1] * 100.0), "caption", UI.good() if e[2] else UI.bad())]))
			fx.add_child(c)
		for food: String in def.diet:
			if float(def.diet[food]) > 0.0:
				fx.add_child(UI.chip("%s %d%%" % [tr("FOOD_KIND_" + food.to_upper()), roundi(float(def.diet[food]) * 100.0)], "", UI.DNA))
		_detail.add_child(fx)
		if def.ability != "":
			_detail.add_child(MenuPage.row(UI.ability_icon(def.ability), "AB_" + def.ability.to_upper(), "AB_%s_D" % def.ability.to_upper()))
		if def.cosmetic:
			_detail.add_child(UI.label("ED_COSMETIC", "small", UI.MUTED, true))
	else:
		_detail.add_child(UI.label(EvolutionTree.title(selected) + "_D", "body", UI.MUTED, true))
	if not UI.touch():
		_detail.add_child(UI.separator())
		_price(info, has)


func _price(info: Dictionary, has: bool) -> void:
	if has:
		_detail.add_child(UI.chip("OWNED", "check"))
		_family()
		_detail.add_child(UI.button("ED_USE", "pencil", "normal", func() -> void: SceneManager.go("editor", {"blueprint": AccountManager.active_creature().blueprint, "baseline": AccountManager.active_creature().blueprint})))
		return
	_detail.add_child(UI.hbox(UI.S2, [UI.expand(UI.label("ED_UNLOCK", "body", UI.MUTED) if not UI.touch() else UI.gap(1)), MenuPage.dna_label(int(info.cost))]))
	var locked := int(info.level) > AccountManager.level()
	var buy := UI.button(tr("ED_LOCKED") % int(info.level) if locked else "ED_UNLOCK", "lock" if locked else "dna", "primary", func() -> void:
		if Store.propose(int(info.cost) - AccountManager.dna(), int(info.level) - AccountManager.level()):
			return
		if SceneManager.check(await AccountManager.buy([selected]), "UNLOCKED"):
			AudioManager.ui("unlock"))
	buy.disabled = not Store.offers() and (locked or int(info.cost) > AccountManager.dna())
	_detail.add_child(buy)
	if not locked and int(info.cost) > AccountManager.dna():
		_detail.add_child(UI.label(tr("DNA_MISSING") % (int(info.cost) - AccountManager.dna()), "small", UI.WARN, true))


## Una parte posseduta si può sempre migliorare: si potenzia la famiglia a cui appartiene.
func _family() -> void:
	if selected.begins_with("spec:"):
		return
	var track := Upgrades.track_of(Catalog.part(selected).category)
	if track == "":
		return
	var n := int(AccountManager.upgrades().get(track, 0))
	_detail.add_child(UI.hbox(UI.S2, [UI.icon(Upgrades.ICONS[track], 22, UI.DNA), UI.expand(UI.label("%s · %s" % [tr("UPG_" + track.to_upper()), tr("UPG_GRADE") % n], "small")), UI.label(UpgradesPage.percent(track, n), "small", UI.DNA)]))
	_detail.add_child(UpgradesPage.buttons(track, self))
