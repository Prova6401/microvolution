class_name Store
extends RefCounted
## Acquisti con denaro reale: esistono solo su Android, con Google Play. Su PC non compare alcuna proposta.
## Finché Google Play Billing non è collegato buy() lo dichiara e basta: niente addebiti, niente accrediti.
## Quando lo sarà, l'accredito dovrà arrivare dopo la verifica della ricevuta, mai da questo file.


static func offers() -> bool:
	return OS.has_feature("android") or (OS.is_debug_build() and OS.get_environment("MV_TEST_STORE") == "android")


## Livelli che mancano al giocatore per gli organi richiesti e per la complessità del progetto.
static func levels_for(blueprint: Dictionary, owned: Dictionary, level: int) -> int:
	var need := level
	for item in Blueprint.missing_items(blueprint, owned):
		need = maxi(need, int(Catalog.item_info(item).level))
	var used := Blueprint.complexity(blueprint)
	if used > Progression.complexity_limit(level) and used <= Progression.complexity_limit(int(Catalog.num("progression/max_level"))):
		while Progression.complexity_limit(need) < used:
			need += 1
	return need - level


## «Ti mancano questi: vuoi comprarli?». Restituisce la finestra, o null dove gli acquisti non esistono.
static func propose(dna: int, levels: int) -> Control:
	if not offers() or (dna <= 0 and levels <= 0):
		return null
	var tr_ := func(key: String) -> String: return TranslationServer.translate(key)
	var v := UI.vbox(UI.S3, [UI.label("STORE_MISSING", "heading")])
	var chips := UI.flow(UI.S2)
	if dna > 0:
		chips.add_child(UI.chip("%s DNA" % LocalizationManager.number(dna), "dna", UI.DNA))
	if levels > 0:
		chips.add_child(UI.chip(tr_.call("STORE_LEVELS_1") if levels == 1 else tr_.call("STORE_LEVELS_N") % levels, "star", UI.ACCENT_2))
	v.add_child(chips)
	v.add_child(UI.label("STORE_ASK", "body"))
	var note := UI.label("STORE_EARN", "small", UI.MUTED, true)
	var refuse := func(pack: Dictionary) -> void:
		var res := buy(pack)
		if not res.ok:
			note.text = tr_.call(res.error)
			note.add_theme_color_override("font_color", UI.WARN)
			AudioManager.ui("error")
	for pack in packs_for(dna, levels):
		v.add_child(pack_row(pack, refuse))
	v.add_child(note)
	var root: Control = SceneManager.modal(v, 500)
	v.add_child(UI.hbox(UI.S3, [UI.spacer(), UI.button("STORE_LATER", "", "normal", func() -> void: SceneManager.close(root))]))
	return root


static func pack_row(pack: Dictionary, action: Callable) -> Control:
	var is_dna := pack.has("dna")
	var title: String = "%s DNA" % LocalizationManager.number(int(pack.dna)) if is_dna else (TranslationServer.translate("STORE_LEVELS_1") if int(pack.levels) == 1 else TranslationServer.translate("STORE_LEVELS_N") % int(pack.levels))
	return MenuPage.row("dna" if is_dna else "star", title, "", [UI.button("STORE_BUY", "", "primary", func() -> void: action.call(pack))], UI.DNA if is_dna else UI.ACCENT_2)


## Per ciascuna mancanza il pacchetto più piccolo che basta, e quello successivo.
static func packs_for(dna: int, levels: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for want: Array in [["dna_packs", "dna", dna], ["level_packs", "levels", levels]]:
		if want[2] <= 0:
			continue
		var list: Array = Catalog.shop[want[0]]
		var first := list.size() - 1
		for i in list.size():
			if int(list[i][want[1]]) >= want[2]:
				first = i
				break
		for i in range(first, mini(first + 2, list.size())):
			out.append(list[i])
	return out


## Punto unico in cui collegare Google Play Billing (pack.sku è il prodotto della Play Console).
static func buy(_pack: Dictionary) -> Dictionary:
	return {"ok": false, "error": "ERR_STORE_OFF"}
