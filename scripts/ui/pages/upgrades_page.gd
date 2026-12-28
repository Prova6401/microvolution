extends MenuPage
## Potenziamenti: ogni famiglia di parti cresce con il DNA, un grado alla volta e senza un tetto fisso.
## Il limite è il livello dell'account. In partita la stessa pagina si apre nelle Camere Evolutive (args.done avvisa il server).


func build() -> void:
	header("UPG_TITLE", [UI.chip(tr("LEVEL_LONG") % AccountManager.level(), "star", UI.ACCENT_2), MenuPage.dna_label(AccountManager.dna())])
	add_child(grid(self))


## Le sette famiglie, da mettere in qualunque pagina.
static func grid(page: MenuPage) -> Control:
	var v := UI.vbox(UI.S3)
	UI.expand(v)
	v.add_child(UI.label("UPG_INTRO", "small", UI.MUTED, true))
	if not sells(page):
		v.add_child(UI.hbox(UI.S2, [UI.icon("chamber", 22, UI.ACCENT), UI.expand(UI.label("UPG_MENU", "body", UI.ACCENT, true))]))
	var g := UI.grid(3 if UI.touch() or (page.menu != null and page.menu.compact) else 4, UI.S3)
	UI.expand(g)
	v.add_child(g)
	for t in Upgrades.TRACKS:
		g.add_child(card(t, page))
	return UI.scroll(v)


## Si comprano solo in partita, dentro una Camera Evolutiva: nel menu principale la pagina mostra i gradi raggiunti.
static func sells(page: MenuPage) -> bool:
	return page.menu == null


static func percent(track: String, n: int) -> String:
	return "+%s%%" % Progression.short((Upgrades.gain(track, n) - 1.0) * 100.0)


static func card(track: String, page: MenuPage) -> Control:
	var n := int(AccountManager.upgrades().get(track, 0))
	var up := track.to_upper()
	var p := UI.panel(UI.Glass.CLEAR, UI.S3, 18)
	UI.expand(p)
	var head := UI.hbox(UI.S3, [UI.icon(Upgrades.ICONS[track], 30, UI.ACCENT), UI.expand(UI.vbox(0, [UI.label("UPG_" + up, "body"), UI.label("UPG_%s_D" % up, "caption", UI.MUTED, true)]))])
	var grade := UI.label(TranslationServer.translate("UPG_GRADE") % n, "small", UI.DNA)
	var effect := UI.label("%s  →  %s" % [percent(track, n), percent(track, n + 1)], "small", UI.TEXT)
	effect.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	grade.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	p.add_child(UI.vbox(UI.S2, [head, UI.hbox(UI.S3, [grade, UI.spacer(), effect]), UI.spacer(), buttons(track, page)]))
	return p


## Un grado, oppure tutti quelli che il DNA e il livello permettono.
static func buttons(track: String, page: MenuPage) -> Control:
	var n := int(AccountManager.upgrades().get(track, 0))
	var level := AccountManager.level()
	var cost := Upgrades.cost(n + 1)
	if not sells(page):
		var next := UI.label(TranslationServer.translate("UPG_NEXT") % LocalizationManager.number(cost), "small", UI.MUTED)
		next.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		return UI.expand(next)
	if n >= level:
		var wait := UI.button(TranslationServer.translate("UPG_CAP") % (n + 1), "lock", "normal", func() -> void:
			if not Store.propose(0, 1):
				SceneManager.check({"error": "ERR_UPGRADE_LEVEL"}))
		wait.disabled = not Store.offers()
		return UI.expand(wait)
	var price := LocalizationManager.number(cost)      # sul telefono le schede sono tre per riga: basta il prezzo
	var one := UI.button(price if UI.touch() else TranslationServer.translate("UPG_BUY") % price, "dna", "primary", func() -> void: await _buy(track, 1, page))
	one.disabled = not Store.offers() and cost > AccountManager.dna()
	var row := UI.hbox(UI.S2, [UI.expand(one)])
	var many := Upgrades.affordable(n, level, AccountManager.dna())
	if many > 1:
		var total := 0
		for i in many:
			total += Upgrades.cost(n + i + 1)
		var all := UI.button("+%d" % many, "", "normal", func() -> void:
			if await SceneManager.confirm(TranslationServer.translate("UPG_" + track.to_upper()), TranslationServer.translate("UPG_ALL") % [many, LocalizationManager.number(total)], "UPG_CONFIRM"):
				await _buy(track, many, page))
		all.tooltip_text = "-%s DNA" % LocalizationManager.number(total)
		row.add_child(all)
	return row


static func _buy(track: String, n: int, page: MenuPage) -> void:
	var at := int(AccountManager.upgrades().get(track, 0))
	if Store.propose(Upgrades.cost(at + 1) - AccountManager.dna(), 0):
		return
	if SceneManager.check(await AccountManager.upgrade(track, n)):
		AudioManager.ui("unlock")
		SceneManager.toast("%s · %s" % [TranslationServer.translate("UPG_" + track.to_upper()), percent(track, at + n)], Upgrades.ICONS[track], UI.DNA)
		var done: Callable = page.args.get("done", Callable()) if is_instance_valid(page) else Callable()
		if done.is_valid():
			done.call()
		if is_instance_valid(page):
			page.rebuild()
