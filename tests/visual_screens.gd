extends Node
## Fotografa le schermate del gioco. Argomenti: elenco di scenari (vedi SHOTS), quality=, size=LxA
## Usa un profilo locale temporaneo in user://, mai quello del giocatore.

var shots := {}


func mark(text: String) -> void:
	print("[%6d ms] %s" % [Time.get_ticks_msec(), text])


func _ready() -> void:
	mark("pronto")
	LocalAccount.testing_path = "user://test_profile.json"
	if FileAccess.file_exists(LocalAccount.testing_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LocalAccount.testing_path))
	SettingsManager.persist = false
	LocalizationManager.choose("it")
	var wanted := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("quality="):
			SettingsManager.write("quality", a.substr(8))
		elif a.begins_with("touch="):
			SettingsManager.write("touch", a.substr(6))
		elif a.begins_with("lang="):
			LocalizationManager.choose(a.substr(5))
		else:
			wanted.append(a)
	AccountManager.create_local("Nilo")
	AccountManager.local.add_xp(4200)
	AccountManager.local.record(3000, "test", "test", "test")
	AccountManager.save_creature(Blueprint.default_creature("Primordia"), true)
	for i in 3:
		var c := CreatureGenerator.random(40 + i * 7, 8, ["hunter", "grazer", "tank"][i])
		for item in Blueprint.required_items(c):
			if not AccountManager.local.d.owned.has(item):
				AccountManager.local.d.owned.append(item)
		AccountManager.save_creature(c, true)
	AccountManager.set_active(AccountManager.profile.creatures[1].id)
	mark("profilo creato")
	for id in wanted:
		mark(id)
		await call("shot_" + id.get_slice(":", 0), id.get_slice(":", 1) if id.contains(":") else "")
	print("SCREENS OK")
	get_tree().quit()


func snap(name: String, wait: float = 0.7) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png("res://tests/output/%s.png" % name)


func shot_editor(cat: String) -> void:
	SceneManager._busy = false
	SceneManager.go("editor", {"blueprint": AccountManager.active_creature().blueprint, "baseline": AccountManager.active_creature().blueprint})
	await get_tree().create_timer(1.0).timeout
	var ed: CreatureEditor = SceneManager.current
	if cat != "":
		ed._show_category(cat)
	if cat == "attack":
		ed.model.add_part("spike_short")
	if cat == "body":
		ed.model.select_node(1)
	mark("editor aperto")
	await snap("editor_" + cat)


func shot_menu(page: String) -> void:
	SceneManager.go("menu", {"page": page if page != "" else "home"})
	await get_tree().create_timer(1.0).timeout
	await snap("menu_" + page)


func shot_onboarding(id: String) -> void:
	SceneManager.go("onboarding", {"step": id})
	await get_tree().create_timer(1.0).timeout
	if id == "cinematic":
		for t in [2.6, 4.0, 5.0]:
			await get_tree().create_timer(t).timeout
			await snap("onb_cinematic_%d" % int(t), 0.01)
	else:
		await snap("onb_" + id)


func shot_boot(_a: String) -> void:
	get_tree().root.add_child(load("res://scenes/boot/boot.tscn").instantiate())
	await snap("boot", 3.0)
