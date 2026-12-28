extends MenuPage
## Negozio. L'aspetto si paga con il DNA guadagnato giocando. I pacchetti a pagamento compaiono solo dove
## gli acquisti sono previsti (Store.offers): finché il pagamento non è collegato, provarci lo dice e basta.


func build() -> void:
	header("NAV_SHOP", [MenuPage.dna_label(AccountManager.dna())])
	var line := UI.hbox(UI.S4)
	UI.expand(line, true)
	add_child(line)
	var left := panel(line, 1.4)
	left.add_child(UI.label("SHOP_SKINS", "heading"))
	left.add_child(UI.label("SHOP_SKINS_TEXT", "small", UI.MUTED, true))
	var skins := UI.flow(UI.S2)
	left.add_child(skins)
	left.add_child(UI.label("SHOP_LOOKS", "heading"))
	left.add_child(UI.label("SHOP_LOOKS_TEXT", "small", UI.MUTED, true))
	var grid := UI.flow(UI.S2)
	left.add_child(grid)
	var bp: Dictionary = AccountManager.active_creature().get("blueprint", Blueprint.default_creature())
	var owned := AccountManager.owned()
	for id: String in Catalog.patterns:
		if Catalog.patterns[id].has("skin"):
			skins.add_child(_skin(id, bp))
		elif not owned.has("pattern:" + id):
			grid.add_child(_item("pattern:" + id, "PATTERN_" + id.to_upper(), PartThumb.skin(bp, id, "membrane", Vector2(120, 78))))
	for id: String in Catalog.materials:
		if not owned.has("material:" + id):
			grid.add_child(_item("material:" + id, "MATERIAL_" + id.to_upper(), PartThumb.skin(bp, bp.pattern.id, id, Vector2(120, 78))))
	for def in Catalog.parts_in("deco"):
		if not owned.has(def.id):
			grid.add_child(_item(def.id, def.title_key(), PartThumb.part(def.id, bp.colors, Vector2(120, 78))))
	if grid.get_child_count() == 0:
		left.add_child(UI.empty_state("check", "SHOP_ALL_OWNED"))
	var right := panel(line)
	if Store.offers():
		for group: Array in [["SHOP_DNA", Catalog.shop.dna_packs], ["SHOP_LEVELS", Catalog.shop.level_packs]]:
			right.add_child(UI.label(group[0], "heading"))
			for pack: Dictionary in group[1]:
				right.add_child(Store.pack_row(pack, func(p: Dictionary) -> void: SceneManager.check(Store.buy(p))))
		right.add_child(UI.separator())
	right.add_child(UI.label("SHOP_EARN", "heading"))
	for e: Array in [["missions", "SHOP_EARN_1"], ["map", "SHOP_EARN_2"], ["star", "SHOP_EARN_3"], ["ab_bite", "SHOP_EARN_4"]]:
		right.add_child(UI.hbox(UI.S3, [UI.icon(e[0], 24, UI.ACCENT), UI.expand(UI.label(e[1], "small", UI.MUTED, true))]))


## Una skin: anteprima sulla creatura attiva. Se è già tua si indossa con un tocco.
func _skin(id: String, bp: Dictionary) -> Control:
	var item := "pattern:" + id
	var look := bp.duplicate(true)
	Blueprint.dress(look, id)
	var preview := CreatureDisplay.make(look, Vector2(150, 92), false)
	preview.fill = 0.9
	if not AccountManager.owned().has(item):
		return _item(item, "PATTERN_" + id.to_upper(), preview)
	var on: bool = bp.pattern.id == id
	var name_label := UI.label("PATTERN_" + id.to_upper(), "small")
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var state := UI.label("SHOP_WORN" if on else "SHOP_WEAR", "small", UI.DNA)
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var b := GlassButton.new()
	b.setup("", "", "primary" if on else "normal")
	b.set_content(UI.vbox(3, [preview, name_label, state]), Vector4(8, 8, 8, 9))
	b.min_size(140)
	b.pressed.connect(func() -> void:
		if not on and SceneManager.check(await AccountManager.save_creature(look, false)):
			AudioManager.ui("confirm")
			rebuild())
	return b


func _item(item: String, title: String, preview: Control) -> Control:
	var info := Catalog.item_info(item)
	var locked := int(info.level) > AccountManager.level()
	var price: Control = UI.label(tr("LEVEL_SHORT") % int(info.level), "small", UI.WARN) if locked else MenuPage.dna_label(int(info.cost))
	price.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var name_label := UI.label(title, "small")
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var b := GlassButton.new()
	b.setup("")
	b.set_content(UI.vbox(3, [preview, name_label, price]), Vector4(8, 8, 8, 9))
	b.min_size(140)
	b.pressed.connect(func() -> void:
		if Store.propose(int(info.cost) - AccountManager.dna(), int(info.level) - AccountManager.level()):
			return
		if locked:
			SceneManager.toast(tr("ED_LOCKED") % int(info.level), "lock", UI.WARN)
		elif int(info.cost) > AccountManager.dna():
			SceneManager.check({"error": "ERR_DNA"})
		elif await SceneManager.confirm(tr(title), tr("SHOP_CONFIRM") % LocalizationManager.number(int(info.cost)), "ED_UNLOCK"):
			if SceneManager.check(await AccountManager.buy([item]), "UNLOCKED"):
				AudioManager.ui("unlock"))
	return b
