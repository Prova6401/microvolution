extends Node
## Gioca davvero attraverso l'interfaccia: tasti, clic, trascinamenti e tocchi passano dal normale
## percorso degli input. Scenario come argomento: first_run | match | touch | sea | store | online_<ruolo>.
## Usa profili temporanei propri, mai quello del giocatore.

var failed := 0
var tag := "flow"
var _held := {}
var _secret := ""
var _meal := {"id": -1, "since": 0}
var _ignored := {}                  ## bocconi irraggiungibili -> fino a quando
var _still := {"at": Vector2.INF, "since": 0, "dodge": 0, "side": 1.0}


func _ready() -> void:
	var what := "first_run"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
		else:
			what = a
	LocalAccount.testing_path = "user://test_%s_profile.json" % tag
	AccountManager.session_path = "user://test_%s_session.cfg" % tag
	for p: String in [LocalAccount.testing_path, LocalAccount.testing_path + ".bak", AccountManager.session_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	SettingsManager.persist = false
	if not OS.has_environment("MV_ROOMS_URL") and not OS.has_environment("MV_FLOW_LIVE"):
		# Mai toccare Supabase per sbaglio: qui la rete non risponde, e «Gioca» deve funzionare lo stesso.
		OS.set_environment("MV_ROOMS_URL", "http://127.0.0.1:9/")
		OS.set_environment("MV_ROOMS_STUN", "127.0.0.1:9")
		OS.set_environment("MV_ROOMS_RELAY", "ws://127.0.0.1:9")
	for key: String in SettingsManager.DEFAULTS:
		if key != "quality" and not key.begins_with("q_") and not key in ["render_scale", "vsync", "fps_cap", "window"]:
			SettingsManager.write(key, SettingsManager.DEFAULTS[key])
	SettingsManager.reset_bindings()      # i comandi scelti da chi usa questo PC non valgono nelle prove
	await get_tree().process_frame
	if await call("run_" + what) != true:
		check("scenario arrivato in fondo", false)
	await NetworkManager.stop()
	print("FLOW %s: %s" % [what, "OK" if failed == 0 else "%d FALLITI" % failed])
	get_tree().quit(1 if failed else 0)


# --- strumenti ---------------------------------------------------------------------------

func check(text: String, ok: bool, info: Variant = "") -> bool:
	print("%s [%5.1fs] %s  %s" % ["PASS" if ok else "FAIL", Time.get_ticks_msec() / 1000.0, text, info])
	if not ok:
		failed += 1
		get_viewport().get_texture().get_image().save_png("res://tests/output/%s_fail%d.png" % [tag, failed])
	return ok


func pause(s: float) -> void:
	await get_tree().create_timer(s).timeout


func until(cond: Callable, seconds: float = 8.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await get_tree().process_frame
	return false


func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tests/output/%s_%s.png" % [tag, name])


func key(code: Key, down: Variant = null, ctrl: bool = false, unicode: int = 0) -> void:
	for on: bool in ([true, false] if down == null else [down]):
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.unicode = unicode if on else 0
		e.ctrl_pressed = ctrl
		e.pressed = on
		Input.parse_input_event(e)
	await get_tree().process_frame


func type(text: String) -> void:
	for c in text:
		await key(OS.find_keycode_from_string(c.to_upper()), null, false, c.unicode_at(0))


func _px(p: Vector2) -> Vector2:
	return get_tree().root.get_final_transform() * p


func mouse(p: Vector2, down: Variant = null, held: bool = false) -> void:
	var e: InputEventMouse
	if down == null:
		e = InputEventMouseMotion.new()
		e.relative = Vector2(6, 2)
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	else:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.position = _px(p)
	e.global_position = e.position
	Input.parse_input_event(e)
	await get_tree().process_frame


func touch(finger: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = _px(p)
	e.pressed = down
	Input.parse_input_event(e)
	await get_tree().process_frame


func drag(finger: int, p: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = finger
	e.position = _px(p)
	e.relative = rel
	Input.parse_input_event(e)
	await get_tree().process_frame


## Trova un pulsante visibile e attivo per testo (chiave), etichetta interna o suggerimento.
func find(text: String, node: Node = null) -> BaseButton:
	if node == null:
		node = SceneManager._stack.back() if SceneManager.has_modal() else get_tree().root      # una finestra copre il resto
	for i in range(node.get_child_count() - 1, -1, -1):
		var hit := find(text, node.get_child(i))
		if hit:
			return hit
	if node is BaseButton and node.is_visible_in_tree() and not node.disabled:
		if node.tooltip_text in [text, tr(text)]:
			return node
		for l: Label in node.find_children("*", "Label", true, false):
			if l.text in [text, tr(text)]:
				return node
	return null


func click(text: String, seconds: float = 6.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	var b: BaseButton
	while (b == null or SceneManager._wash.visible) and Time.get_ticks_msec() < end:
		b = find(text)
		await get_tree().process_frame
	if b == null:
		check("pulsante «%s» presente" % text, false)
		return false
	await pause(0.25)       # animazione di comparsa
	if not is_instance_valid(b):
		b = find(text)
	# Con altre finestre aperte il fuoco o il puntatore vero possono intromettersi a metà clic: solo in quel caso si ripete.
	for attempt in 3:
		if not is_instance_valid(b):      # la pagina si è ricostruita nel frattempo
			b = find(text)
			if b == null:
				break
		var got := [false]
		var mark := func() -> void: got[0] = true
		b.pressed.connect(mark, CONNECT_ONE_SHOT)
		var focused := DisplayServer.window_is_focused()
		var p := b.get_global_rect().get_center()
		await mouse(p)
		await mouse(p, true)
		await mouse(p, false)
		if got[0] or not is_instance_valid(b) or b.disabled:
			break
		b.pressed.disconnect(mark)
		var over := get_viewport().gui_get_hovered_control()
		print("   clic su «%s» perso: fuoco %s→%s, puntatore %s invece di %s, sopra %s, velo %s" % [text, focused, DisplayServer.window_is_focused(), get_viewport().get_mouse_position().round(), p.round(), over.get_path() if over else null, SceneManager._wash.visible])
		if focused and DisplayServer.window_is_focused() and get_viewport().get_mouse_position().distance_to(p) < 2.0:
			break
		await pause(0.3)
	return true


func screen_is(id: String, seconds: float = 10.0) -> bool:
	return await until(func() -> bool: return SceneManager.current_id == id and not SceneManager._busy, seconds)


# --- pilota automatico con la tastiera ----------------------------------------------------

func steer(dir: Vector2, sprint: bool = false) -> void:
	var want := {KEY_D: dir.x > 0.38, KEY_A: dir.x < -0.38, KEY_S: dir.y > 0.38, KEY_W: dir.y < -0.38, KEY_SPACE: sprint}
	for k: Key in want:
		if want[k] != _held.get(k, false):
			_held[k] = want[k]
			key(k, want[k])


func halt() -> void:
	steer(Vector2.ZERO)


func world() -> WorldScreen:
	return SceneManager.current as WorldScreen


func enter_world(seconds: float = 25.0) -> bool:
	return await screen_is("world") and await until(func() -> bool: return world() != null and world().client != null and world()._loading == null and world().controls.enabled, seconds)


func me() -> SimCreature:
	return NetworkManager.server.sessions.values()[0].creature


## Se un sasso lo blocca, gira di lato per un attimo, come farebbe chi gioca.
func food_dir(c: GameClient) -> Vector2:
	var now := Time.get_ticks_msec()
	if c.render_pos.distance_to(_still.at) > 25.0:
		_still.at = c.render_pos
		_still.since = now
	elif now - int(_still.since) > 700:
		_still.since = now
		_still.dodge = now + 900
		_still.side = -_still.side
	var straight := _nearest_food(c)
	return straight.rotated(1.9 * float(_still.side)) if now < int(_still.dodge) else straight


func _nearest_food(c: GameClient) -> Vector2:
	var best := INF
	var out := Vector2.RIGHT
	var now := Time.get_ticks_msec()
	var pick := -1
	for id: int in c.food_pos:
		var kind: String = Catalog.foods[Catalog.food_ids[c.food_type[id]]].kind
		if c.my_stats and c.my_stats.diet.get(kind, 1.0) < 0.6:      # potenziamenti e cibi per tutti non dipendono dalla dieta
			continue
		var d: Vector2 = c.food_pos[id] - c.render_pos
		if d.length_squared() < best and int(_ignored.get(id, 0)) < now:
			best = d.length_squared()
			out = d.normalized()
			pick = id
	# Un boccone che non si raggiunge in tre secondi sta dietro una roccia: si cambia meta, come farebbe chiunque.
	if pick != int(_meal.id):
		_meal = {"id": pick, "since": now}
	elif now - int(_meal.since) > 3000:
		_ignored[pick] = now + 20000
	return out


## Insegue il cibo finché la condizione è vera.
func graze(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if cond.call():
			halt()
			return true
		if world() == null or world().client == null:
			break
		steer(food_dir(world().client))
		await get_tree().process_frame
	halt()
	return cond.call()


# --- scenari --------------------------------------------------------------------------------

## Dal video dello studio al ritorno nel menu, come al primo avvio, senza rete.
func run_first_run() -> bool:
	add_child((load("res://scenes/boot/boot.tscn") as PackedScene).instantiate())
	var boot := get_child(-1)
	var video: VideoStreamPlayer = boot._player
	check("il video dello studio parte", await until(func() -> bool: return video.stream_position > 1.2, 6.0), "%.2f s" % video.stream_position)
	await snap("boot")
	await key(KEY_ENTER)
	check("il video si può saltare", await screen_is("onboarding", 5.0))
	var onb: Onboarding = SceneManager.current
	check("filmato iniziale in-engine", onb.step == "cinematic")
	await pause(1.0)
	await key(KEY_ESCAPE)
	check("filmato saltabile", await until(func() -> bool: return onb.step == "language", 2.0))
	await click("Italiano")
	check("scelta della lingua", await until(func() -> bool: return onb.step == "account", 3.0))
	await pause(0.6)
	check("giocare con il solo nome utente è il primo tasto", _first_button(onb._box) == tr("ONB_LOCAL"), _first_button(onb._box))
	await snap("choice")
	await click("ONB_LOCAL")
	await until(func() -> bool: return onb.step == "name", 3.0)
	await pause(0.3)
	await type("Nilo")
	await key(KEY_ENTER)
	check("profilo locale creato", await until(func() -> bool: return AccountManager.profile.get("name", "") == "Nilo" and onb.step == "path", 3.0), AccountManager.profile.get("name", ""))
	await choose_race()
	await until(func() -> bool: return onb.step == "dna", 3.0)
	check("esattamente 2000 DNA iniziali", AccountManager.dna() == 2000, AccountManager.dna())
	await pause(0.4)
	await click("ONB_CREATE")

	# Editor: trascina una parte, annulla, ripeti, conferma e paga.
	check("editor della prima creatura", await screen_is("editor"))
	await pause(0.6)
	var ed: CreatureEditor = SceneManager.current
	await click("CAT_DEFENSE")
	await pause(0.4)
	var card: EditorCard
	for c: EditorCard in ed.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is EditorCard and n.is_visible_in_tree()):
		if c.part_id != "" and int(Catalog.item_info(c.part_id).cost) > 0 and int(Catalog.item_info(c.part_id).get("level", 1)) <= 1:
			card = c
			break
	var before: int = ed.model.bp.parts.size()
	if check("scheda di una parte acquistabile", card != null):
		var from := card.get_global_rect().get_center()
		var to := ed.canvas.get_global_transform() * ed.canvas.to_screen(Vector2.ZERO)
		await mouse(from)
		await mouse(from, true)
		for i in 8:
			await mouse(from.lerp(to, (i + 1) / 8.0), null, true)
		await mouse(to, false)
		check("trascinamento di «%s» sul corpo" % card.part_id, ed.model.bp.parts.size() == before + 1, "%d parti" % ed.model.bp.parts.size())
	await key(KEY_Z, null, true)
	check("annulla", ed.model.bp.parts.size() == before)
	await key(KEY_Y, null, true)
	check("ripeti", ed.model.bp.parts.size() == before + 1)
	var cost := ed.model.cost()
	await snap("editor")
	await click("ED_CONFIRM")
	await click("ED_UNLOCK")
	check("prima creatura salvata, menu principale", await screen_is("menu"))
	check("DNA scalato del costo esatto", cost > 0 and AccountManager.dna() == 2000 - cost, "costo %d, restano %d" % [cost, AccountManager.dna()])
	await click("TUT_START")

	# Tutorial: ogni passo si completa solo giocando.
	if not check("ingresso nel mondo", await enter_world()):
		return false
	var w := world()
	var c := w.client
	var t := w._tutorial
	var passed := func(id: String) -> Callable: return func() -> bool: return not is_instance_valid(t) or t.STEPS.find(id) < t.step
	me().health = 1e9
	check("tutorial: nuoto", await graze(passed.call("move"), 8.0))
	await snap("tutorial")
	check("tutorial: cibo raccolto nuotando", await graze(passed.call("eat"), 25.0), "massa %.1f" % c.my_mass)
	var end := Time.get_ticks_msec() + 6000
	while not passed.call("sprint").call() and Time.get_ticks_msec() < end:
		steer(Vector2.from_angle(Time.get_ticks_msec() * 0.001), true)
		await get_tree().process_frame
	halt()
	check("tutorial: scatto", passed.call("sprint").call())
	# Un bersaglio vicino, poi morsi reali con il mouse.
	var meet := func() -> void:
		var prey: SimCreature
		for o: SimCreature in NetworkManager.server.sim.creatures.values():
			if o != me() and o.mass < me().mass and not NetworkManager.server.sim.akin(me(), o) and (prey == null or o.motion.pos.distance_to(me().motion.pos) < prey.motion.pos.distance_to(me().motion.pos)):
				prey = o
		if prey:
			me().motion.pos = prey.motion.pos + Vector2(60, 0)
	meet.call()
	me().protect_until = 0.0
	var tries := 0
	var seen := {"colpi": 0, "a segno": 0, "uccise": 0}
	var closest := INF
	var watch := func(e: Dictionary) -> void:
		if e.t == "fx" and e.k == "bite" and int(e.id) == c.my_id:
			seen.colpi += 1
		elif e.t == "fx" and e.k == "hit" and int(e.get("a", 0)) == c.my_id:
			seen["a segno"] += 1
		elif e.t == "death" and int(e.by) == c.my_id:
			seen.uccise += 1
	c.game_event.connect(watch)
	end = Time.get_ticks_msec() + 14000
	while not passed.call("bite").call() and Time.get_ticks_msec() < end:
		me().health = me().stats.max_health(me().mass)
		var near := INF
		var dir := Vector2.ZERO
		for id: int in c.entities:
			if id != c.my_id and not c.kin(c.entities[id]):
				var d: Vector2 = c.entities[id].pos - c.render_pos
				if d.length() < near:
					near = d.length()
					dir = d.normalized()
		closest = minf(closest, near)
		tries += 1
		if near > 320.0 and tries % 20 == 0:      # la preda è fuggita nel buio: se ne raggiunge un'altra
			meet.call()
		steer(dir)
		await mouse(w.get_global_rect().get_center() + Vector2(0, 160), true)
		await mouse(w.get_global_rect().get_center() + Vector2(0, 160), false)
	halt()
	c.game_event.disconnect(watch)
	check("tutorial: morso a segno", passed.call("bite").call(), "%s, più vicina %.0f, energia %.0f, passo %s, giri %d" % [seen, closest, c.my_energy, t.STEPS[t.step] if is_instance_valid(t) else "", tries])
	await pause(0.9)
	await mouse(w.get_global_rect().get_center() + Vector2(0, 160), true)
	await pause(1.25)
	check("tenendo premuto l'anello si riempie", c.charge() > 0.95, c.charge())
	await snap("charge")
	await mouse(w.get_global_rect().get_center() + Vector2(0, 160), false)
	check("tutorial: colpo potente al rilascio", await until(passed.call("charge"), 2.0))
	check("tutorial: crescita", await graze(passed.call("grow"), 25.0), "massa %.1f" % c.my_mass)
	return true


## Dalla Camera Evolutiva al ritorno nel menu: evoluzione, pannelli, pausa, morte, rientro, salvataggio.
func run_match() -> bool:
	SettingsManager.write("move_mode", "keys")      # il cursore reale di chi usa il PC non deve guidare la creatura
	AccountManager.create_local("Nilo")
	AccountManager.save_creature(Blueprint.default_creature("Primordia", "omni"), true)
	SceneManager.go("world", {"offline": {"bots": 6, "difficulty": 0.6, "biome": "surface"}, "tutorial": true})
	if not check("ingresso nel mondo", await enter_world()):
		return false
	var w := world()
	var c := w.client
	var ed: CreatureEditor
	while w._tutorial.STEPS[w._tutorial.step] != "chamber":
		w._tutorial._next()
	await graze(func() -> bool: return me().counters.get("food", 0) > 0 or c.my_xp > 0.0, 12.0)
	me().motion.pos = c.world.chambers[0]
	me().protect_until = NetworkManager.server.sim.time + 14.0      # un morso qui annullerebbe l'attracco, come previsto dal gioco
	me().motion.vel = Vector2.ZERO
	await pause(maxf(0.7, me().last_combat + Catalog.num("combat/combat_timer") + 0.3 - NetworkManager.server.sim.time))      # non si entra subito dopo uno scontro
	check("la corrente non porta via dalla camera", me().motion.pos.distance_to(c.world.chambers[0]) < 40.0)
	var seen := []
	c.game_event.connect(func(e: Dictionary) -> void:
		if str(e.t) in ["dock_begin", "dock_cancel", "docked", "error"]:
			seen.append([e.t, e.get("error", ""), roundi(me().motion.pos.distance_to(c.world.chambers[0])), snappedf(NetworkManager.server.sim.time - me().last_combat, 0.1)]))
	await key(KEY_F)
	check("camera evolutiva: attivazione e attracco", await until(func() -> bool: return w.panel_id == "chamber", 8.0), [seen, me().dock_progress, w._dock_start, w.panel_id, w.controls.enabled])
	check("creatura intoccabile in attracco", me().docked)

	# Potenziamento ed evoluzione in partita: solo qui dentro.
	if w.panel_id == "chamber":
		await pause(0.4)
		await snap("chamber")
		var had: Dictionary = me().upgrades.duplicate()
		await click("UPG_TITLE")
		await until(func() -> bool: return w.panel_id == "upgrades", 3.0)
		await pause(0.4)
		var price := Upgrades.cost(1)
		await click(tr("UPG_BUY") % LocalizationManager.number(price))
		check("potenziamento comprato nella Camera, valido subito", await until(func() -> bool: return me().upgrades != had and me().upgrades == AccountManager.upgrades(), 5.0), [had, me().upgrades, AccountManager.upgrades()])
		await key(KEY_ESCAPE)
		check("dai potenziamenti si torna alla Camera", await until(func() -> bool: return w.panel_id == "chamber", 3.0) and me().docked, w.panel_id)
		await click("CHAMBER_BODY")
		await until(func() -> bool: return w.panel_id == "editor", 3.0)
	if w.panel_id == "editor":
		await pause(0.5)
		ed = w._panel_root
		ed.model.set_look("colors", "p", "#ff7a3c")
		await get_tree().process_frame
		await click("ED_CONFIRM")
		check("evoluzione applicata dal server", await until(func() -> bool: return str(me().blueprint.colors.p).to_lower() == "#ff7a3c", 6.0), me().blueprint.colors.p)
		check("aspetto aggiornato nel client", await until(func() -> bool: return c.entities.has(c.my_id) and str(c.entities[c.my_id].blueprint.colors.p).to_lower() == "#ff7a3c", 4.0))
		check("ritorno in acqua", await until(func() -> bool: return w.panel_id == "" and w.controls.enabled, 4.0))
		check("tutorial completato", await until(func() -> bool: return SettingsManager.read("tutorial_done"), 4.0))
		await pause(0.6)
		await snap("evolved")

	# Mappa, missioni e pausa da tastiera; la pausa ferma davvero la simulazione.
	for p: Array in [[KEY_M, "map"], [KEY_J, "missions"], [KEY_P, "party"]]:
		await key(p[0])
		await pause(0.35)
		var opened: bool = w.panel_id == p[1]
		await key(KEY_ESCAPE)
		await pause(0.35)
		check("pannello %s da tastiera" % p[1], opened and w.panel_id == "")
	await key(KEY_ESCAPE)
	await pause(0.4)
	var frozen := NetworkManager.server.sim.time
	await pause(0.6)
	check("pausa offline: mondo fermo", w.panel_id == "pause" and is_equal_approx(frozen, NetworkManager.server.sim.time))
	await click("RESUME")
	await pause(0.5)
	check("ripresa", NetworkManager.server.sim.time > frozen)

	# Morte, riepilogo, rientro.
	var peak: float = me().mass
	me().health = -9999.0
	check("riepilogo della morte", await until(func() -> bool: return w.panel_id == "death", 6.0), "massa massima %.0f" % peak)
	await pause(0.4)
	await click("RESPAWN")
	check("rientro in gioco", await until(func() -> bool: return c.phase == GameClient.Phase.PLAYING and w.controls.enabled and me().health > 0.0, 5.0), "massa %.0f" % c.my_mass)
	check("si riparte piccoli", me().mass <= 12.0, me().mass)

	# Uscita: i progressi sono registrati.
	await pause(0.3)
	await key(KEY_ESCAPE)
	await click("LEAVE_MATCH")
	check("ritorno al menu", await screen_is("menu"))
	var p := AccountManager.profile
	check("XP e DNA registrati", p.xp > 0 and AccountManager.dna() >= 2000, "xp %d, dna %d" % [p.xp, AccountManager.dna()])
	check("partita nella cronologia", (await AccountManager.matches()).size() >= 1)
	var ledger := await AccountManager.ledger()
	check("bonus iniziale registrato una volta sola", ledger.filter(func(r: Dictionary) -> bool: return int(r.amount) == 2000).size() == 1, "%d movimenti" % ledger.size())
	# Riavvio simulato: il profilo si ricarica dal disco.
	var dna := AccountManager.dna()
	AccountManager.profile = {}
	AccountManager.local = null
	check("profilo ripristinato al riavvio", await AccountManager.restore() == "local" and AccountManager.dna() == dna and AccountManager.profile.creatures.size() == 1, "dna %d" % AccountManager.dna())
	return true


## Razza: si guardano pregi e difetti di una, si torna indietro, se ne conferma un'altra. Poi le regole nuove.
## species: nome da dare a un essere nuovo, "" per uno che c'era già.
func choose_race(species: String = "Nilus") -> void:
	await click("DIET_CARN")
	await pause(0.3)
	check("la razza si spiega prima di confermare", SceneManager.current.step == "race" and find("CONFIRM") != null and AccountManager.race() == "")
	await click("PATH_OTHERS")
	await pause(0.3)
	await click("DIET_OMNI")
	await pause(0.3)
	await click("CONFIRM")
	if species == "":
		check("razza scelta", await until(func() -> bool: return AccountManager.race() == "omni", 6.0), AccountManager.race())
	else:
		check("poi si dà un nome alla specie", await until(func() -> bool: return SceneManager.current.step == "species", 6.0))
		await name_species(species)
	await pause(0.3)
	await click("CONTINUE")
	await pause(0.3)


## Il nome della specie, scritto con la tastiera al posto di quello proposto.
func name_species(species: String) -> void:
	await pause(0.3)
	var f: LineEdit = SceneManager.current.find_children("*", "LineEdit", true, false)[0]
	check("c'è già un nome proposto, diverso da quello dell'account", f.text != "" and f.text != AccountManager.profile.name, f.text)
	f.grab_focus()
	f.select_all()
	await type(species)
	await click("CONTINUE")


## Chi aveva già un account: al primo avvio della 0.7 sceglie la razza, e ritrova livello, DNA, parti e creature.
func run_veteran() -> bool:
	AccountManager.create_local("Antico")
	var d := AccountManager.local.d
	d.xp = 60000
	d.owned = Catalog.parts.keys().filter(func(id: String) -> bool: return id != "mouth_omni")
	AccountManager.refresh()
	var bp := Blueprint.default_creature("Vecchia", "herb")
	bp.diet = "herb"
	AccountManager.save_creature(bp, true)
	var other := Blueprint.default_creature("Seconda", "carn")
	AccountManager.save_creature(other, true)
	d.erase("races")      # come un profilo della 0.6
	d.erase("upgrades")
	AccountManager.local.save_to_disk()
	var dna := AccountManager.dna()
	AccountManager.profile = {}
	AccountManager.local = null
	check("il vecchio profilo si apre", await AccountManager.restore() == "local" and AccountManager.dna() == dna and AccountManager.level() > 10, AccountManager.level())
	SceneManager.go("menu", {})
	if not check("prima di giocare si sceglie la razza", await until(func() -> bool: return SceneManager.current is Onboarding and SceneManager.current.step == "path", 8.0)):
		return false
	await pause(0.4)
	await choose_race("")
	check("poi si torna al menu", await screen_is("menu"))
	await pause(0.5)
	var p := AccountManager.profile
	check("niente è andato perso", AccountManager.dna() == dna and p.creatures.size() == 2 and p.creatures[0].blueprint.name == "Vecchia", [dna, AccountManager.dna(), p.creatures.size()])
	check("la creatura segue la razza scelta", p.creatures[0].blueprint.diet == "omni" and Blueprint.validate(Blueprint.sanitize(p.creatures[0].blueprint), AccountManager.local.d.owned.reduce(func(o: Dictionary, id: String) -> Dictionary: o[id] = true; return o, {}), AccountManager.level()) == "", p.creatures[0].blueprint.diet)
	SceneManager.go("menu", {})
	await pause(1.0)
	check("la domanda non torna più", await screen_is("menu"))
	# L'altro essere sceglie la sua quando lo si usa; nel terzo posto ne nasce uno nuovo, con il suo nome.
	await click("NAV_CREATURES")
	await pause(0.6)
	await press_slot(1)
	await click("SET_ACTIVE")
	check("anche l'altro essere sceglie la sua razza", await until(func() -> bool: return SceneManager.current is Onboarding and SceneManager.current.step == "path", 6.0))
	await pause(0.4)
	await click("DIET_HERB")
	await pause(0.3)
	await click("CONFIRM")
	check("due esseri, due razze", await screen_is("menu") and AccountManager.race() == "herb" and AccountManager.profile.races.values() == ["omni", "herb"], AccountManager.profile.races)
	await pause(0.5)
	await click("NAV_CREATURES")
	await pause(0.6)
	await press_slot(2)
	check("il posto libero fa nascere un essere", await until(func() -> bool: return SceneManager.current is Onboarding and SceneManager.current.step == "path", 6.0))
	await pause(0.4)
	await click("DIET_CARN")
	await pause(0.3)
	await click("CONFIRM")
	await pause(0.3)
	await name_species("Dente")
	check("poi si apre l'editor", await screen_is("editor"))
	await pause(0.6)
	await click("ED_CONFIRM")
	check("nato: nome, razza e posto suoi, l'account tiene il suo nome", await screen_is("menu") and AccountManager.active_creature().blueprint.name == "Dente" and AccountManager.race() == "carn" and Progression.lines(AccountManager.profile.creatures) == 3 and AccountManager.profile.name == "Antico" and AccountManager.dna() == dna, [AccountManager.active_creature().blueprint.name, AccountManager.race(), AccountManager.dna()])
	await click("NAV_CREATURES")
	await pause(0.6)
	check("tre posti pieni", find("SLOT_FREE") == null)
	await snap("slots")
	SceneManager.go("menu", {"page": "evolution", "tab": "upgrades"})
	await pause(0.8)
	check("i gradi si vedono anche dal menu", SceneManager.current.page.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text in ["UPG_MENU", tr("UPG_MENU")]))
	check("ma dal menu non si comprano", find(tr("UPG_BUY") % LocalizationManager.number(Upgrades.cost(1))) == null)
	return true


## Preme il posto n della pagina delle creature.
func press_slot(n: int) -> void:
	var left: Node = SceneManager.current.page.find_children("*", "CreatureDisplay", true, false)[0]
	while left is not GlassButton:
		left = left.get_parent()
	var b: Control = left.get_parent().get_child(n)
	await mouse(b.get_global_rect().get_center(), true)
	await mouse(b.get_global_rect().get_center(), false)
	await pause(0.5)


func _hunter(level_xp: int = 0) -> void:
	AccountManager.create_local("Nilo")
	if level_xp > 0:
		AccountManager.local.add_xp(level_xp)
	var bp := Blueprint.default_creature("Primordia")
	for p: Dictionary in bp.parts:
		if Catalog.part(p.id).category == "mouth":
			p.id = "mouth_omni"
	bp.diet = "omni"
	AccountManager.local.d.owned.append("mouth_omni")
	AccountManager.save_creature(bp, true)
	AccountManager.set_active(AccountManager.profile.creatures[0].id)


## Titolo del pulsante più in alto; prefix limita la ricerca alle voci con quelle chiavi.
func _first_button(root: Node, prefix: String = "") -> String:
	var keys := ["MODE_PLAY", "MODE_FRIENDS"] if prefix != "" else []
	var top := INF
	var out := ""
	for b: BaseButton in root.find_children("*", "BaseButton", true, false):
		if not b.is_visible_in_tree() or b.global_position.y >= top:
			continue
		for l: Label in b.find_children("*", "Label", true, false):
			if keys.is_empty() or l.text in keys or keys.any(func(k: String) -> bool: return tr(k) == l.text):
				top = b.global_position.y
				out = tr(l.text)
				break
	return out


var _searched := 0      ## quanto è durata la ricerca di una partita, in ms


## Dalla pagina Gioca al mondo, con il tasto principale. choose: voce da toccare prima.
func press_play(choose: String = "") -> bool:
	SceneManager.go("menu", {"page": "play"})
	await screen_is("menu")
	await pause(0.6)
	var page: Control = SceneManager.current.page
	var big := page.find_children("*", "BaseButton", true, false).filter(func(b: BaseButton) -> bool: return b.is_visible_in_tree() and b.size.y > 70.0)
	check("due soli tasti: Gioca e Amici", big.size() == 2 and _first_button(page, "MODE_") == tr("MODE_PLAY") and find("MODE_FRIENDS", page) != null, big.size())
	if choose != "":
		await click(choose)
		await pause(0.3)
	await snap("play_page")
	var play := find("MODE_PLAY", page)
	check("«Gioca» si vede per intero", play != null and play.get_global_rect().size.y > 70.0 and get_viewport().get_visible_rect().encloses(play.get_global_rect()) and page.get_global_rect().grow(4).encloses(play.get_global_rect()), play.get_global_rect() if play else null)
	await click("MODE_PLAY")
	var t := Time.get_ticks_msec()
	await until(func() -> bool: return NetworkManager.client != null, 25.0)
	_searched = Time.get_ticks_msec() - t
	return await enter_world()


func _modal_text() -> String:
	var out := PackedStringArray()
	if SceneManager.has_modal():
		for l: Label in SceneManager._stack.back().find_children("*", "Label", true, false):
			out.append(tr(l.text))
	return " | ".join(out)


## Abbastanza grandi ma senza aver esplorato: non si passa, il gioco dice che cosa manca e porta alla regione più vicina.
func passage_blocks() -> void:
	var w := world()
	var c := w.client
	me().mass = float(Catalog.stage(0).ascend) * 1.01
	check("la taglia da sola non basta e il gioco lo dice", await until(func() -> bool: return w._told_ready, 6.0) and w._swell < 0.0 and me().ascend_at < 0.0, c.shown_mass())
	await snap("passage_blocked")
	var at := w._hud.passage.bubble.get_global_rect().get_center()
	await mouse(at)
	await mouse(at, true)
	await mouse(at, false)
	check("la bolla apre l'elenco di ciò che manca", await until(func() -> bool: return w.panel_id == "passage", 3.0))
	await pause(0.5)
	await snap("passage")
	var missing := c.world.regions().filter(func(id: String) -> bool: return not c.path.b.has(id))
	await click("BIOME_" + str(missing[0]).to_upper())
	check("toccando una regione la si segna sulla mappa", w.panel_id == "" and w._waypoint != Vector2.INF and c.world.biome_at(w._waypoint) == missing[0], w._waypoint)
	w._set_waypoint(Vector2.INF)
	var games := int(c.path.g)
	NetworkManager.server.world_at(0).trial(me())
	check("una sfida superata si vede subito e resta nel profilo", await until(func() -> bool: return int(c.path.g) == games + 1 and float(AccountManager.profile.get("stats", {}).get("w0_games", 0.0)) >= 1.0, 4.0), AccountManager.profile.get("stats", {}).get("w0_games"))


## Legge due schede, ne conferma una. Con keys usa solo la tastiera.
func pick_trait(choice: GeneChoice, step: int, n: int, keys: bool = false) -> bool:
	await pause(0.7)
	var ids := Genetics.options(choice._diet(), step)
	check("carattere %d: quattro alternative della propria razza" % step, choice.step == step and ids.size() == 4 and Array(ids).all(func(id: String) -> bool: return find(Genetics.title(id), choice) != null), ids)
	await snap("genes_%d" % step)
	if keys:
		for i in n:
			await key(KEY_RIGHT)
			await pause(0.1)
		await key(KEY_ENTER)
	else:
		await click(Genetics.title(ids[(n + 1) % 4]))
		await pause(0.3)
		check("si legge prima di decidere: niente è ancora scelto", choice.picked == ids[(n + 1) % 4] and not AccountManager.genome(choice.line).has(str(step)))
		await click("GC_OTHERS")
		await pause(0.3)
		await click(Genetics.title(ids[n]))
	await pause(0.5)
	check("scheda aperta", choice.picked == ids[n], choice.picked)
	await snap("genes_%d_detail" % step)
	var line := choice.line
	await click("GC_CONFIRM")
	return check("il carattere è dell'essere: %s" % ids[n], await until(func() -> bool: return AccountManager.genome(line).get(str(step), "") == ids[n], 8.0), AccountManager.genome(line))


## Porta la creatura alla soglia, mangia l'ultimo boccone, e attraversa la metamorfosi come farebbe una persona:
## l'editor si apre da solo, il corpo vecchio non passa, si usa l'evoluzione suggerita e si conferma.
func metamorphose(to: int, first: bool = false) -> bool:
	var w := world()
	var c := w.client
	var from := Catalog.stage(to - 1)
	me().protect_until = INF
	me().health = me().stats.max_health(me().mass)
	if first:
		await passage_blocks()
	TestKit.travelled(me(), NetworkManager.server.world_at(to - 1).world)
	me().mass = float(from.ascend) / float(from.scale) * 0.9999
	NetworkManager.server.world_at(to - 1).pastures.welcome(me())      # il cibo è raro: qui si prova l'ultimo boccone, non quanto ci vuole a trovarlo
	await pause(0.5)
	if not check("mangiando si supera il limite: %s" % Catalog.stage(to).id, await graze(func() -> bool: return w._swell >= 0.0, 40.0), "massa %.1f" % c.my_mass):
		return false
	if first:
		await until(func() -> bool: return w._surge.material.get_shader_parameter("cover") > 0.4, 8.0)
		await snap("surge")
	if not check("prima si sceglie il carattere genetico", await until(func() -> bool: return w.panel_id == "editor" and w._panel_root is GeneChoice, 12.0)):
		return false
	if not await pick_trait(w._panel_root, to, to % 4):
		return false
	if not check("poi l'editor si apre da solo", await until(func() -> bool: return w.panel_id == "editor" and w._panel_root is CreatureEditor, 6.0)):
		return false
	var ed: CreatureEditor = w._panel_root
	await pause(0.8)
	check("il corpo attuale non va più bene", ed.morph == to and (not Blueprint.misfits(ed.model.bp).is_empty() or not Blueprint.lacks(ed.model.bp).is_empty()) and ed.model.problem() != "", ed.model.problem())
	await snap("morph_%d" % to)
	if first:
		check("il vecchio corpo non si può confermare", ed._confirm.disabled and w.panel_id == "editor" and c.stage == to - 1)
		var wrong := Blueprint.misfits(ed.model.bp).size() + Blueprint.lacks(ed.model.bp).size()
		var chip := ed._todo.find_children("*", "BaseButton", true, false).filter(func(b: BaseButton) -> bool: return b.tooltip_text == tr("MORPH_SWAP_HINT"))
		if check("ogni voce dell'elenco si tocca", not chip.is_empty()):
			var at: Vector2 = chip[0].get_global_rect().get_center()
			await mouse(at)
			await mouse(at, true)
			await mouse(at, false)
			await pause(0.4)
			check("e ne risolve una", Blueprint.misfits(ed.model.bp).size() + Blueprint.lacks(ed.model.bp).size() < wrong, wrong)
	var fix := find("MORPH_SUGGEST")
	if fix:
		await click("MORPH_SUGGEST")
		await pause(0.5)
	check("corpo pronto", ed.model.problem() == "", ed.model.problem())
	await snap("ready_%d" % to)
	await click("ED_CONFIRM")
	var frames := {"worst": 0, "last": Time.get_ticks_usec()}
	if not check("si arriva nel mondo successivo", await until(func() -> bool:
		var now := Time.get_ticks_usec()
		frames.worst = maxi(frames.worst, now - frames.last)
		frames.last = now
		return c.stage == to and w._swell < 0.0, 14.0), "stadio %d" % c.stage):
		return false
	check("nessun blocco sensibile nel passaggio", frames.worst < 400000, "pausa massima %d ms" % (frames.worst / 1000))
	await until(func() -> bool: return absf(w._zoom - w._target_zoom()) < 0.02, 6.0)
	await snap("arrived_%d" % to)
	check("ambiente e corpo adatti", Catalog.biome_in(w._biome, to) and int(me().blueprint.era) == to, "%s, corpo %d" % [w._biome, me().blueprint.era])
	check("la massa mostrata prosegue", absf(c.shown_mass() / float(from.ascend) - 1.0) < 0.08 and w._hud._badge.tier.text == Progression.tier_name(Progression.tier_of(c.shown_mass())), "%.0f %s" % [c.shown_mass(), w._hud._badge.tier.text])
	check("comandi attivi e vista pulita", w.controls.enabled and not w._surge.visible)
	return true


## Dalla goccia all'oceano: crescita, quattro metamorfosi con editor obbligatorio, prede da un boccone, morte e ritorno, partenza dall'ultimo stadio.
func run_sea() -> bool:
	SettingsManager.write("move_mode", "keys")
	_hunter()
	if not check("ingresso nella goccia", await press_play()):
		return false
	check("senza rete «Gioca» fa giocare da soli", NetworkManager.kind == NetworkManager.Kind.OFFLINE and NetworkManager.server_info.get("solo", "") == "ERR_NETWORK" and _searched < 6000, "%d ms" % _searched)
	var w := world()
	var c := w.client
	check("si comincia nella goccia", c.stage == 0 and c.world.scale == 1.0)
	var drop_radius := c.world.radius
	var old_dna := c.my_dna
	if not await metamorphose(1, true):
		return false
	check("mappa molto più grande", c.world.radius > drop_radius * 2.0, "%d → %d" % [drop_radius, c.world.radius])
	check("il DNA guadagnato non si perde", c.my_dna >= old_dna + Catalog.num("ascend/dna") - 1.0, "%.0f → %.0f" % [old_dna, c.my_dna])
	check("creature di ogni taglia attorno", NetworkManager.server.world_at(1).creatures.values().filter(func(o: SimCreature) -> bool: return o.pos().distance_to(me().pos()) < 3500.0).size() >= 5)

	# Caccia con la tastiera: solo contatto, nessun tasto d'attacco.
	var mouthful := func() -> bool: return float(me().counters.get("swallowed", 0.0)) + float(me().life.get("gulps", 0.0)) > 0.0 or AccountManager.profile.get("stats", {}).get("swallowed", 0.0) > 0.0
	var end := Time.get_ticks_msec() + 45000
	while not mouthful.call() and Time.get_ticks_msec() < end:
		var near := INF
		var dir := Vector2.ZERO
		for id: int in c.entities:
			var e: GameClient.Entity = c.entities[id]
			if id != c.my_id and not c.kin(e) and e.mass * float(Catalog.stage(1).swallow_ratio) < c.my_mass * 0.95:
				var d: Vector2 = e.pos + Vector2.from_angle(e.angle) * e.speed * 0.3 - c.render_pos
				if d.length() < near:
					near = d.length()
					dir = d.normalized()
		steer(dir if near < INF else food_dir(c), near < 420.0 and c.my_energy > 25.0)
		await get_tree().process_frame
	halt()
	check("preda ingoiata in un boccone, solo toccandola", mouthful.call())
	await snap("hunt")
	for to in range(2, Catalog.stages.size()):
		if not await metamorphose(to):
			return false

	await key(KEY_M)
	await pause(0.6)
	check("mappa dell'oceano", w.panel_id == "map")
	await snap("map")
	await key(KEY_ESCAPE)
	await pause(0.4)
	me().protect_until = 0.0
	me().health = -9999.0
	check("morte nell'oceano", await until(func() -> bool: return w.panel_id == "death", 6.0))
	await pause(0.4)
	await snap("death")
	await click("RESPAWN")
	var last := Catalog.stages.size() - 1
	check("si rinasce nello stesso mondo", await until(func() -> bool: return c.phase == GameClient.Phase.PLAYING and w.controls.enabled and me().health > 0.0, 5.0) and c.stage == last and c.shown_mass() >= float(Catalog.stage(last - 1).ascend) * 0.95, "stadio %d, massa %.0f" % [c.stage, c.shown_mass()])
	me().mass *= 1.5
	var size_then := me().mass * c.world.scale
	await pause(2.6)
	await key(KEY_ESCAPE)
	await click("LEAVE_MATCH")
	await screen_is("menu")
	var stats: Dictionary = AccountManager.profile.stats
	check("metamorfosi e massa registrate", stats.get("ascensions", 0.0) == float(last) and stats.get("world", 0.0) == float(last) and stats.get("max_mass", 0.0) >= float(Catalog.stage(last - 1).ascend) * 0.95, stats.get("max_mass", 0.0))
	check("una sola stirpe, una forma per stadio", Progression.lines(AccountManager.profile.creatures) == 1 and AccountManager.profile.creatures.size() == Catalog.stages.size(), AccountManager.profile.creatures.size())
	check("ora si può cominciare direttamente dall'oceano", await press_play("STAGE_OCEAN") and world().client.stage == last, world().client.stage if world() and world().client else -1)
	check("un solo mondo attivo", NetworkManager.server.sims.size() == 1)
	check("si riparte dalla taglia di prima", absf(world().client.shown_mass() / size_then - 1.0) < 0.06, "%.0f → %.0f" % [size_then, world().client.shown_mass()])
	return true


## Chi arriva dalla 0.7 con i mondi già raggiunti sceglie i caratteri che mancano; una metamorfosi interrotta riparte dalla scelta.
func run_genes() -> bool:
	SettingsManager.write("move_mode", "keys")
	_hunter()
	await TestKit.veteran(4, "drifter")
	var d := AccountManager.local.d
	var line := AccountManager.line()
	d.erase("genetics")      # come un profilo della 0.7
	AccountManager.local.save_to_disk()
	AccountManager.profile = {}
	AccountManager.local = null
	check("il profilo della 0.7 si apre senza caratteri", await AccountManager.restore() == "local" and AccountManager.genome(line).is_empty() and AccountManager.stage_open(4), AccountManager.genome(line))
	var kept := [AccountManager.dna(), AccountManager.profile.creatures.size(), AccountManager.profile.xp]
	SceneManager.go("menu", {"page": "play"})
	await screen_is("menu")
	await pause(0.6)
	await click("STAGE_OCEAN")
	await pause(0.3)
	await click("MODE_PLAY")
	if not check("prima di entrare in oceano si scelgono i caratteri mancanti", await until(func() -> bool: return SceneManager.current is GeneChoice, 8.0)):
		return false
	var ids := PackedStringArray()
	for step in [1, 2]:
		if not await pick_trait(SceneManager.current, step, step, step == 2):
			return false
	# Si interrompe a metà: ciò che è scelto resta, il resto si riprende dopo.
	await pause(0.5)
	await click("BACK")
	check("si può interrompere", await screen_is("menu") and AccountManager.genome(line).size() == 2, AccountManager.genome(line))
	SceneManager.go("menu", {"page": "play"})
	await screen_is("menu")
	await pause(0.6)
	await click("STAGE_OCEAN")
	await pause(0.3)
	await click("MODE_PLAY")
	check("si riparte dal terzo", await until(func() -> bool: return SceneManager.current is GeneChoice and SceneManager.current.step == 3, 8.0))
	for step in [3, 4]:
		if not await pick_trait(SceneManager.current, step, step % 4):
			return false
	if not check("poi si entra in oceano", await enter_world() and world().client.stage == 4):
		return false
	check("niente è andato perso", kept == [AccountManager.dna(), AccountManager.profile.creatures.size(), AccountManager.profile.xp], kept)
	var w := world()
	ids = Genetics.listed(AccountManager.genome(line))
	check("i quattro caratteri valgono in partita", me().stats.genes == ids and w.client.entities[w.client.my_id].genes == ids, me().stats.genes)
	check("gli indicatori parlano del luogo", await until(func() -> bool: return not w._hud.genes.bubbles().is_empty(), 6.0), w.client.bio)
	await key(KEY_G)
	await pause(0.7)
	check("il genoma si apre in partita", w.panel_id == "genome")
	await snap("panel")
	await key(KEY_ESCAPE)
	await pause(0.4)
	check("e si chiude", w.panel_id == "")
	me().protect_until = 0.0
	me().health = -9999.0
	check("morte", await until(func() -> bool: return w.panel_id == "death", 6.0))
	await pause(0.5)
	await click("RESPAWN")
	check("dopo la morte i caratteri restano", await until(func() -> bool: return w.client.phase == GameClient.Phase.PLAYING and me().health > 0.0, 5.0) and me().stats.genes == ids, me().stats.genes)
	await pause(0.5)
	await leave_online()
	return true


## Proposta d'acquisto: su Android quando mancano DNA o livelli, mai su PC, e senza mai accreditare nulla.
## L'elenco si aggiorna mentre il dito è già su un pulsante: il tocco deve arrivare lo stesso.
func tap_during_rebuild() -> void:
	SceneManager.go("menu", {"page": "profile"})
	await screen_is("menu")
	await pause(0.8)
	var page: MenuPage = SceneManager.current.page
	var b: BaseButton = page.find_children("*", "BaseButton", true, false).filter(func(x: BaseButton) -> bool: return x.is_visible_in_tree() and not x.disabled and _safe_rect().encloses(x.get_global_rect()))[-1]
	var got := [false]
	b.pressed.connect(func() -> void: got[0] = true)
	var p := b.get_global_rect().get_center()
	await mouse(p)
	await mouse(p, true)
	page.rebuild()
	await pause(0.25)
	if is_instance_valid(b):
		await mouse(p, null, true)      # il cursore vero del PC può essere passato sopra la finestra
		await mouse(p, false)
	check("un tocco arriva anche se la pagina si aggiorna in quel momento", got[0])
	await mouse(Vector2(4, 4), false)
	await pause(0.3)
	check("poi la pagina si aggiorna", not is_instance_valid(b) or SceneManager.current.page != page)


## Uscire dalla partita riporta sempre al menu, da vivi e da morti, e si può rientrare subito.
func run_leave() -> bool:
	_hunter()
	for i in 6:
		SceneManager.go("world", {"offline": {"bots": 6, "biome": "surface"}})
		if not check("ingresso %d" % (i + 1), await enter_world()):
			return false
		await roam(0.6)
		if i % 2 == 1:
			var w := world()
			me().protect_until = 0.0
			NetworkManager.server.sim._die(me(), "predation")
			check("finestra della morte", await until(func() -> bool: return w.panel_id == "death", 6.0))
			await key(KEY_ESCAPE)
			await pause(0.2)
			check("Esc non la chiude", w.panel_id == "death")
		await leave_online()
		if SceneManager.current_id != "menu":
			return false
	return true


func run_store() -> bool:
	OS.set_environment("MV_TEST_STORE", "android")
	_hunter()
	await tap_during_rebuild()
	var dna := AccountManager.dna()
	var level := AccountManager.level()
	var bp: Dictionary = AccountManager.active_creature().blueprint
	SceneManager.go("editor", {"blueprint": bp, "baseline": bp})
	await screen_is("editor")
	await pause(0.6)
	var ed: CreatureEditor = SceneManager.current
	await click("CAT_MOUTH")
	await pause(0.4)
	await click(Catalog.part("mouth_mandible").title_key())
	await pause(0.4)
	check("parte oltre il livello: ti mancano, vuoi comprarli?", _modal_text().contains(tr("STORE_MISSING")) and _modal_text().contains(tr("STORE_ASK")), _modal_text())
	check("la proposta dice quanti livelli mancano", _modal_text().contains(tr("STORE_LEVELS_N") % (Catalog.part("mouth_mandible").level - level)))
	await snap("propose")
	await click("STORE_BUY")
	await pause(0.3)
	check("comprare dice che i pagamenti non sono attivi", _modal_text().contains(tr("ERR_STORE_OFF")))
	await snap("not_active")
	check("nessun accredito", AccountManager.dna() == dna and AccountManager.level() == level, "%d DNA, livello %d" % [AccountManager.dna(), AccountManager.level()])
	await click("STORE_LATER")
	await pause(0.4)
	check("la proposta si chiude", not SceneManager.has_modal())
	# Creatura troppo cara: il tasto di conferma resta vivo e spiega cosa manca.
	AccountManager.local.d.dna = 10
	AccountManager.profile.dna = 10
	ed.model.dna = 10
	ed.model.add_part("spike_short")
	await pause(0.4)
	check("mancano solo i DNA", ed.model.problem() == "ERR_DNA" and not ed._confirm.disabled, ed.model.problem())
	await click("ED_CONFIRM")
	await pause(0.4)
	check("conferma senza DNA: proposta con la cifra esatta", _modal_text().contains("%d DNA" % (ed.model.cost() - 10)), _modal_text())
	await click("STORE_LATER")
	await pause(0.3)
	SceneManager.go("menu", {"page": "shop"})
	await screen_is("menu")
	await pause(0.5)
	check("negozio Android: pacchetti DNA e livelli", find("STORE_BUY") != null)
	await snap("shop_android")

	# PC: niente proposta e niente pacchetti, in nessun punto.
	OS.set_environment("MV_TEST_STORE", "")
	SceneManager.go("menu", {"page": "home"})
	await pause(0.8)
	SceneManager.go("menu", {"page": "shop"})
	await screen_is("menu")
	await pause(0.5)
	check("negozio PC: nessun pacchetto a pagamento", find("STORE_BUY") == null and find("SHOP_DNA") == null)
	await snap("shop_pc")
	SceneManager.go("editor", {"blueprint": bp, "baseline": bp})
	await screen_is("editor")
	await pause(0.6)
	ed = SceneManager.current
	await click("CAT_MOUTH")
	await pause(0.4)
	await click(Catalog.part("mouth_mandible").title_key())
	await pause(0.4)
	check("editor PC: solo l'avviso del livello, nessuna proposta", not SceneManager.has_modal())
	ed.model.dna = 10
	ed.model.add_part("spike_short")
	await pause(0.4)
	check("editor PC: conferma spenta senza DNA", ed._confirm.disabled and ed.model.problem() == "ERR_DNA")
	return true


## Tocco breve su un punto o su un pulsante, come fa un dito vero (il mouse emulato aziona i pulsanti).
func tap(p: Vector2) -> void:
	await touch(0, p, true)
	await pause(0.06)
	await touch(0, p, false)
	await pause(0.25)


func tap_on(text: String, node: Node = null) -> bool:
	if not await until(func() -> bool: return find(text, node) != null and not SceneManager._wash.visible, 5.0):
		return check("tasto «%s» presente" % text, false)
	await pause(0.3)
	var b := find(text, node)
	var r := b.get_global_rect()
	check("«%s» sta tutto sullo schermo ed è grande per un dito" % text, _safe_rect().grow(3).encloses(r) and minf(r.size.x, r.size.y) >= 40.0, r)
	await tap(r.get_center())
	return true


func _safe_rect() -> Rect2:
	var s := get_viewport().get_visible_rect().size
	return Rect2(UI.safe.x, 0, s.x - UI.safe.x - UI.safe.z, s.y)


## Telefono: schermo di un iPhone in orizzontale, tutto con le dita. Menu, partita, richieste degli altri, editor.
## Punto dello schermo in cui sta un comando di gioco.
func _button(id: String) -> Vector2:
	var t := world()._touch
	return t.get_global_transform() * t._spot(id)


func run_touch() -> bool:
	SettingsManager.pretend = {"points": 393.0, "system": "ios", "safe": [59, 0, 59, 21]}
	SettingsManager.write("touch", "on")
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1704, 786)
	SettingsManager.apply_scale()
	await pause(0.4)
	AccountManager.create_local("Nilo")
	AccountManager.save_creature(Blueprint.default_creature("Primordia", "omni"), true)
	SceneManager.go("menu", {"page": "play"})
	await screen_is("menu")
	var s := get_viewport().get_visible_rect().size
	check("unità dello schermo: punti del telefono più un po' d'aria", absf(s.y - 393.0 * 1.18) < 2.0 and UI.safe.x > 60.0, "%s %s" % [s, UI.safe])
	for nav: String in ["NAV_CREATURES", "NAV_MISSIONS", "NAV_SETTINGS", "NAV_PLAY"]:
		await tap_on(nav)
		check("si apre " + nav, SceneManager.current._nav.values().any(func(n: BaseButton) -> bool: return n.button_pressed and n.accessibility_name == tr(nav)))
	SceneManager.go("world", {"offline": {"bots": 5, "seed": 4242, "difficulty": 0.3}})
	if not check("ingresso nel mondo", await enter_world()):
		return false
	var w := world()
	var c := w.client
	var from := c.render_pos
	var base := Vector2(UI.safe.x + 150.0, s.y * 0.62)
	await touch(0, base, true)
	await drag(0, base + Vector2(90, 0), Vector2(90, 0))
	check("joystick: la creatura nuota a destra", await until(func() -> bool: return c.input_dir.x > 0.8 and c.render_pos.x > from.x + 60.0, 2.0), "%.0f unità" % (c.render_pos.x - from.x))
	await drag(0, base + Vector2(190, 0), Vector2(100, 0))
	await drag(0, base + Vector2(60, 0), Vector2(-130, 0))
	check("la levetta segue il pollice: basta tornare un po' indietro per girarsi", await until(func() -> bool: return c.input_dir.x < -0.3, 1.0), c.input_dir)
	await drag(0, base + Vector2(230, 0), Vector2(130, 0))
	var energy := c.my_energy
	await touch(1, _button("sprint"), true)
	await pause(0.9)
	check("due dita: joystick e scatto insieme", c.input_sprint and c.input_dir.x > 0.8 and c.my_energy < energy, "energia %.0f → %.0f" % [energy, c.my_energy])
	await snap("sprint")
	await touch(1, _button("sprint"), false)
	await touch(1, _button("attack"), true)
	await pause(0.3)
	check("pulsante attacco", me().combo_time > 0.0 and c.charge() > 0.1, c.charge())
	await touch(1, _button("attack"), false)
	await touch(0, base + Vector2(230, 0), false)
	await pause(0.4)
	check("rilascio: la creatura si ferma", c.input_dir.length() < 0.1)
	# Richiesta di un altro giocatore: si risponde col dito mentre si nuota.
	c.game_event.emit({"t": "ask", "k": "party", "id": 77, "st": c.stage, "n": "Ondina"})
	check("la richiesta arriva senza fermare la partita", await until(func() -> bool: return w._asks.open(), 2.0) and w.panel_id == "")
	await touch(0, base, true)
	await drag(0, base + Vector2(90, 0), Vector2(90, 0))
	await pause(0.5)
	check("mentre si nuota la richiesta resta lì", c.input_dir.x > 0.8 and w._asks.open())
	await snap("ask")
	await touch(0, base + Vector2(90, 0), false)
	var no: Control = w._asks.find_child("No", true, false)
	check("i tasti della richiesta sono grandi e non coprono i comandi", no != null and no.size.y >= 44.0 and not w._asks.covers(_button("attack")) and not w._asks.covers(base))
	if no:
		await tap(no.get_global_rect().get_center())
	check("rifiutata con un tocco", await until(func() -> bool: return not w._asks.open(), 2.0))
	# Mappa: due dita per ingrandire.
	w.open_panel("map")
	await pause(0.5)
	var map: WorldMap = w.find_children("*", "WorldMap", true, false).filter(func(m: Control) -> bool: return m.is_visible_in_tree() and m.size.x > 200.0).front()
	var mid := map.get_global_rect().get_center()
	var z: float = map._zoom
	await touch(0, mid - Vector2(40, 0), true)
	await touch(1, mid + Vector2(40, 0), true)
	for i in 4:
		await drag(0, mid - Vector2(50 + i * 15, 0), Vector2(-15, 0))
		await drag(1, mid + Vector2(50 + i * 15, 0), Vector2(15, 0))
	check("due dita ingrandiscono la mappa", map._zoom > z * 1.2, "%.2f → %.2f" % [z, map._zoom])
	await touch(0, mid, false)
	await touch(1, mid, false)
	w.close_panel()
	await pause(0.4)
	# Modifica della disposizione.
	w.open_panel("pause")
	await pause(0.4)
	await tap_on("TOUCH_EDIT")
	await pause(0.4)
	var spot := _button("attack")
	await touch(0, spot, true)
	for i in 5:
		await drag(0, spot + Vector2(-30, -20) * (i + 1), Vector2(-30, -20))
	await touch(0, spot + Vector2(-150, -100), false)
	await pause(0.2)
	await snap("edit")
	check("comando spostato e salvato", _button("attack").distance_to(spot + Vector2(-150, -100)) < 12.0 and SettingsManager.read("touch_spots").has("attack"), _button("attack") - spot)
	await tap_on("DONE_EDIT")
	check("fine disposizione", await until(func() -> bool: return not w._touch.editing, 2.0))
	SettingsManager.write("touch_spots", {})
	# Tasto Indietro di Android: apre la pausa e la richiude.
	if world() and world().panel_id == "":
		SceneManager.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
		check("tasto Indietro apre la pausa", await until(func() -> bool: return world().panel_id == "pause", 3.0), world().panel_id)
		await pause(0.4)
		SceneManager.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
		check("tasto Indietro chiude la pausa", await until(func() -> bool: return world().panel_id == "", 3.0), world().panel_id)
	return await _touch_editor()


## Editor con le dita: scegliere una parte, metterla, ingrandirla, spostarla, toglierla, tornare indietro, salvare.
func _touch_editor() -> bool:
	SceneManager.go("editor", {"blueprint": AccountManager.active_creature().blueprint, "baseline": AccountManager.active_creature().blueprint})
	await screen_is("editor")
	await pause(0.8)
	var ed: CreatureEditor = SceneManager.current
	var m := ed.model
	await tap_on("ED_TAB_PARTS")
	await tap_on("CAT_EYE")
	var before: int = m.bp.parts.size()
	var card: Control = ed._cards.get_child(0)
	await tap(card.get_global_rect().get_center())
	check("un tocco sulla scheda mette la parte", m.bp.parts.size() == before + 1 and not m.selection.is_empty(), m.bp.parts.size())
	var size_ := float(m.primary().sc)
	var plus := find("ED_SIZE", ed._tools)      # il primo dall'ultimo: il «+»
	await touch(0, plus.get_global_rect().get_center(), true)
	await pause(0.7)
	await touch(0, plus.get_global_rect().get_center(), false)
	await pause(0.2)
	check("tenere premuto «+» la ingrandisce", float(m.primary().sc) > size_ + 0.1, "%.2f → %.2f" % [size_, float(m.primary().sc)])
	await snap("editor")
	m.undo()
	check("un solo annulla riporta la misura di prima", is_equal_approx(float(m.bp.parts[-1].sc), size_), m.bp.parts[-1].sc)
	m.redo()
	m.select(m.bp.parts.size() - 1)
	await pause(0.2)
	var inst := ed.canvas._main_instance(m.selection[-1])
	var at := ed.canvas.get_global_position() + ed.canvas.to_screen(m.shape.point_at(inst.t, inst.s))
	var t0 := float(m.primary().t)
	await touch(0, at, true)
	for i in 6:
		await drag(0, at + Vector2(-10, 0) * (i + 1), Vector2(-10, 0))
	await touch(0, at + Vector2(-60, 0), false)
	check("trascinarla col dito la sposta verso la coda", float(m.bp.parts[-1].t) > t0 + 0.05, "%.2f → %.2f" % [t0, float(m.bp.parts[-1].t)])
	var zoom := ed.canvas.zoom
	var mid := ed.canvas.center()
	await touch(0, mid + Vector2(-30, 60), true)
	await touch(1, mid + Vector2(30, 60), true)
	for i in 4:
		await drag(0, mid + Vector2(-40 - i * 15, 60), Vector2(-15, 0))
		await drag(1, mid + Vector2(40 + i * 15, 60), Vector2(15, 0))
	await touch(0, mid, false)
	await touch(1, mid, false)
	check("due dita ingrandiscono la creatura", ed.canvas.zoom > zoom * 1.2, "%.2f → %.2f" % [zoom, ed.canvas.zoom])
	ed.canvas.reset_view()
	await pause(0.3)
	m.select(m.bp.parts.size() - 1)
	await pause(0.3)
	await tap_on("ED_PROPERTIES", ed._tools)
	check("le proprietà si aprono al posto dell'elenco", ed._side.is_visible_in_tree() and not ed._inv.is_visible_in_tree())
	await tap_on("BACK", ed._side)
	check("e si richiudono", not ed._side.is_visible_in_tree() and ed._inv.is_visible_in_tree())
	await tap_on("ED_DELETE", ed._tools)
	check("tolta la parte", m.bp.parts.size() == before, m.bp.parts.size())
	await tap_on("CAT_BODY", ed)
	var knob := ed.canvas.get_global_position() + ed.canvas.to_screen(m.shape.node_pos[2])
	await tap(knob)
	check("toccare un punto del corpo lo sceglie", m.node == 2, m.node)
	var wide := float(m.bp.body.nodes[2].w)
	await tap(find("ED_WIDTH", ed._tools).get_global_rect().get_center())
	check("e lo si allarga con «+»", float(m.bp.body.nodes[2].w) > wide, "%.1f → %.1f" % [wide, float(m.bp.body.nodes[2].w)])
	await tap_on("ED_CONFIRM_SHORT", ed)
	check("creatura salvata: si torna al menu", await screen_is("menu"))
	SettingsManager.pretend = {}
	return true


# --- due giocatori online (avviati da tests/online_flow.py) -----------------------------------

func share(name: String, value: Variant) -> void:
	var f := FileAccess.open(OS.get_environment("MV_FLOW_DIR").path_join(name), FileAccess.WRITE)
	f.store_string(JSON.stringify(value))


func shared(name: String, seconds: float = 30.0) -> Variant:
	var path := OS.get_environment("MV_FLOW_DIR").path_join(name)
	var out := [null]
	await until(func() -> bool:
		if FileAccess.file_exists(path):
			out[0] = JSON.parse_string(FileAccess.get_file_as_string(path))
		return out[0] != null, seconds)
	return out[0]


func focus_field(index: int = 0, root: Node = null) -> LineEdit:
	var list := (root if root else SceneManager.current as Node).find_children("*", "LineEdit", true, false).filter(func(f: LineEdit) -> bool: return f.is_visible_in_tree())
	if index >= list.size():
		check("campo di testo %d presente" % index, false)
		return null
	list[index].grab_focus()
	await get_tree().process_frame
	return list[index]


## Primo accesso online come ospite, dall'interfaccia.
func sign_in(player: String) -> bool:
	SceneManager.go("onboarding", {"step": "account"})
	await screen_is("onboarding")
	if not await click("ONB_GUEST", 10.0):
		return false
	await until(func() -> bool: return SceneManager.current.step == "name", 3.0)
	await pause(0.3)
	await type(player)
	await key(KEY_ENTER)
	check("ospite creato sul backend", await until(func() -> bool: return AccountManager.mode == AccountManager.Mode.ONLINE and SceneManager.current.step == "path", 6.0), AccountManager.profile.get("name", ""))
	await choose_race()
	check("2000 DNA verificati dal backend", AccountManager.dna() == 2000, AccountManager.dna())
	await click("ONB_CREATE")
	await screen_is("editor")
	await pause(0.5)
	await click("ED_CONFIRM")
	check("prima creatura salvata online", await screen_is("menu") and AccountManager.profile.creatures.size() == 1)
	await click("TUT_SKIP")
	await pause(0.6)
	check("Gioca è il primo tasto anche con un server dedicato", _first_button(SceneManager.current.page, "MODE_") == tr("MODE_PLAY"))
	await snap("menu")
	return true


## Nuota verso il cibo. Con hungry non si ferma finché non ha mangiato qualcosa, al massimo mezzo minuto: il cibo è raro.
func roam(seconds: float, hungry: bool = false) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	var limit := Time.get_ticks_msec() + 30000
	while (Time.get_ticks_msec() < end or (hungry and Time.get_ticks_msec() < limit and world() and world().client and world().client.my_mass <= 10.0)) and world() and world().client and world().client.phase == GameClient.Phase.PLAYING:
		steer(food_dir(world().client))
		await get_tree().process_frame
	halt()


func mates_in(c: GameClient) -> int:
	return c.party.filter(func(m: Dictionary) -> bool: return int(m.id) != c.my_id and m.s != "away").size()


func leave_online() -> void:
	var dead: bool = world() != null and world().panel_id == "death"
	if dead:      # ucciso mentre aspettava: la pausa non c'è, si esce dalla finestra della morte
		await click("MENU")
	else:
		await key(KEY_ESCAPE)
		await pause(0.1)
		var shown: String = world().panel_id if world() else "nessun mondo"
		var alone := NetworkManager.can_hold()      # chi ospita ed è rimasto solo esce senza conferma
		if not await click("LEAVE_MATCH"):
			print("FAIL    finestra aperta: «%s»" % shown)
		if not alone:
			await pause(0.4)
			await click("LEAVE_MATCH")
	check("uscita, ritorno al menu", await screen_is("menu"), "da morto" if dead else "dalla pausa")


func run_online_a() -> bool:
	if not await sign_in("Alfa"):
		return false
	share("a_code", AccountManager.profile.friend_code)
	await click("NAV_PARTY")
	await click("PARTY_CREATE")
	check("party creato", await until(PartyManager.in_party, 5.0), PartyManager.party.get("code", ""))
	share("party", PartyManager.party.get("code", ""))
	check("il secondo giocatore entra ed è pronto", await until(func() -> bool: return PartyManager.members().size() == 2 and PartyManager.members().all(func(m: Dictionary) -> bool: return m.ready or m.id == PartyManager.party.leader), 30.0))
	await pause(0.4)
	await snap("party")
	await click("PARTY_PLAY")
	if not check("ingresso nel server dedicato", await enter_world(), NetworkManager.server_info.get("name", "")):
		return false
	var w := world()
	var c := w.client
	check("compagno nello stesso server", await until(func() -> bool: return mates_in(c) == 1, 30.0))
	var id := int(c.party.filter(func(m: Dictionary) -> bool: return int(m.id) != c.my_id)[0].id) if mates_in(c) else 0
	check("compagno vicino e visibile", await until(func() -> bool: return c.entities.has(id), 6.0), "%.0f unità" % (c.entities[id].pos.distance_to(c.render_pos) if c.entities.has(id) else -1.0))
	await key(KEY_C, true)
	await pause(0.4)
	check("ruota di comunicazione aperta", w._wheel.visible)
	w._wheel._index = 1
	await key(KEY_C, false)
	await roam(5.0, true)
	await snap("match")
	share("a_played", c.my_mass)
	check("crescita online", c.my_mass > 10.0 and c.my_xp > 0.0, "massa %.1f, xp %.0f" % [c.my_mass, c.my_xp])
	await shared("b_resumed", 30.0)
	await leave_online()
	check("progressi salvati sul backend", await until(func() -> bool: return AccountManager.profile.xp > 0, 6.0), "xp %d dna %d" % [AccountManager.profile.xp, AccountManager.dna()])

	# Amicizia: richiesta con il codice.
	var code: Variant = await shared("b_code", 20.0)
	await click("NAV_FRIENDS")
	await pause(0.5)
	await focus_field()
	await type(str(code))
	await key(KEY_ENTER)
	check("amicizia accettata", await until(func() -> bool: return PartyManager.data.friends.size() == 1, 25.0))
	await snap("friends")

	# Da ospite a registrato, poi uscita e rientro con la password: nulla va perso.
	var before := [AccountManager.profile.id, AccountManager.profile.xp, AccountManager.dna(), AccountManager.profile.creatures.size()]
	await click("NAV_PROFILE")
	await click("TAB_ACCOUNT")
	await click("ACC_REGISTER_GO")
	await pause(0.5)
	var secret := "Prova-%d" % (randi() % 900000 + 100000)
	await _credentials("Alfa_%d" % (randi() % 1000), secret)
	await click("ACC_SAVED_IT", 8.0)
	var after := [AccountManager.profile.id, AccountManager.profile.xp, AccountManager.dna(), AccountManager.profile.creatures.size()]
	check("ospite registrato", not AccountManager.profile.guest, AccountManager.profile.name)
	# L'ultima ricompensa della partita può arrivare anche adesso: si può solo guadagnare.
	check("nulla è andato perso", before[0] == after[0] and range(1, 4).all(func(i: int) -> bool: return after[i] >= before[i]), "%s → %s" % [before.slice(1), after.slice(1)])
	var user: String = _user
	await AccountManager.logout()
	SceneManager.go("onboarding", {"step": "account"})
	await screen_is("onboarding")
	await click("ONB_LOGIN", 10.0)
	await pause(0.5)
	await _credentials(user, secret)
	check("rientro con nome e password", await until(func() -> bool: return AccountManager.mode == AccountManager.Mode.ONLINE and AccountManager.profile.id == before[0], 8.0))
	return true


var _user := ""


func _credentials(user: String, secret: String) -> void:
	_user = user
	var modal: Control = SceneManager._stack.back()
	(await focus_field(0, modal)).text = user
	var p := await focus_field(1, modal)
	p.text = secret
	await key(KEY_ENTER)


func run_online_b() -> bool:
	if not await sign_in("Beta"):
		return false
	share("b_code", AccountManager.profile.friend_code)
	var code: Variant = await shared("party", 40.0)
	await click("NAV_PARTY")
	await pause(0.5)
	await focus_field()
	await type(str(code))
	await key(KEY_ENTER)
	check("ingresso nel party con il codice", await until(PartyManager.in_party, 6.0), code)
	await click("READY_SET")
	check("avviso: il capogruppo è in partita", await until(func() -> bool: return PartyManager.party.get("server", "") != "", 40.0))
	await until(SceneManager.has_modal, 5.0)
	await click("JOIN", 5.0)
	if not check("ingresso nel server del capogruppo", await enter_world()):
		return false
	var w := world()
	var c := w.client
	check("party sincronizzato in partita", await until(func() -> bool: return mates_in(c) == 1, 10.0))
	check("messaggio rapido ricevuto dal compagno", await until(func() -> bool: return w.overlay.pings().size() > 0, 12.0))
	await shared("a_played", 30.0)
	await roam(2.0)
	var mine := [c.my_id, c.my_mass]
	c.debug_drop()
	var seen := await until(func() -> bool: return c.phase == GameClient.Phase.RECONNECTING if "RECONNECTING" in GameClient.Phase else c.phase != GameClient.Phase.PLAYING, 5.0)
	check("connessione caduta segnalata", seen)
	await snap("reconnect")
	check("riconnessione con lo stesso organismo", await until(func() -> bool: return c.phase == GameClient.Phase.PLAYING and c.my_id == mine[0], 12.0), "massa %.1f → %.1f" % [mine[1], c.my_mass])
	share("b_resumed", true)
	await roam(1.0)
	await leave_online()
	await click("NAV_FRIENDS")
	check("richiesta di amicizia ricevuta", await until(func() -> bool: return PartyManager.data.incoming.size() == 1, 30.0))
	await pause(0.6)
	await click("ACCEPT")
	check("amico aggiunto", await until(func() -> bool: return PartyManager.data.friends.size() == 1, 6.0))
	await click("NAV_PLAY")
	await click("MODE_BROWSER")
	check("elenco dei server reali", await until(func() -> bool: return find("JOIN") != null, 8.0))
	await snap("browser")
	return true


# --- partite tra amici ------------------------------------------------------------------------

## Profilo locale, codice scritto nella finestra vera, ingresso.
func join_room(player: String) -> bool:
	SettingsManager.write("move_mode", "keys")
	AccountManager.create_local(player)
	AccountManager.save_creature(Blueprint.default_creature(player, "omni"), true)
	SceneManager.go("menu", {"page": "play"})
	await screen_is("menu")
	await click("MODE_FRIENDS")
	await pause(0.5)
	await focus_field(0, SceneManager._stack.back())
	await type(OS.get_environment("MV_FLOW_CODE") if OS.has_environment("MV_FLOW_CODE") else "prova7")
	if player == "Alfa":
		await snap("dialog")
	await click("FR_ENTER")
	return check("ingresso nella stanza", await enter_world(40.0), NetworkManager.room.role if NetworkManager.room else "")


## Dopo l'uscita di chi ospitava: stesso posto, stessa massa, in pochi secondi. was: [posizione, massa, istante].
func same_life(was: Array) -> void:
	var c := world().client
	check("la vita continua dallo stesso punto", c.render_pos.distance_to(was[0]) < 900.0 and c.my_mass > float(was[1]) * 0.9, "%.0f unità più in là, massa %.1f → %.1f" % [c.render_pos.distance_to(was[0]), was[1], c.my_mass])


## Tiene aggiornato dove si è finché il mondo è vivo, e misura quanto dura l'interruzione.
func watch_life(old: int, seconds: float) -> Array:
	var last := [Vector2.ZERO, 0.0, Time.get_ticks_msec()]
	var ok := await until(func() -> bool:
		var w := world()
		if w == null or w.client == null or not is_instance_valid(w.client):
			return false
		if w.client.get_instance_id() == old:
			if w.client.phase == GameClient.Phase.PLAYING:
				last[0] = w.client.render_pos
				last[1] = w.client.my_mass
				if w.client._since_recv < 0.5:
					last[2] = Time.get_ticks_msec()
			return false
		return w.controls.enabled and w._ready_world and w.client.phase == GameClient.Phase.PLAYING, seconds)
	last.append(ok)
	last.append((Time.get_ticks_msec() - int(last[2])) / 1000.0)
	return last


func rejoined(old: int, seconds: float) -> bool:
	return await until(func() -> bool:
		var w := world()
		return w != null and w.client != null and w.client.get_instance_id() != old and w.controls.enabled and w._ready_world and w.client.phase == GameClient.Phase.PLAYING, seconds)


func run_friends_a() -> bool:
	if not await join_room("Alfa"):
		return false
	var w := world()
	var c := w.client
	check("il primo che entra ospita", NetworkManager.is_host())
	share("a_in", c.world.seed_value)
	check("due amici in squadra", await until(func() -> bool: return mates_in(c) == 2, 60.0), mates_in(c))
	await key(KEY_ESCAPE)
	await pause(0.5)
	await snap("pause")
	var t := NetworkManager.server.sim.time
	await pause(0.6)
	check("la pausa di chi ospita non ferma gli altri", NetworkManager.server.sim.time > t and w.panel_id == "pause")
	await key(KEY_ESCAPE)
	for role: String in ["b", "c"]:
		check("%s ha giocato" % role, await shared(role + "_played", 60.0) != null)
	await pause(0.3)
	await snap("match")
	await leave_online()
	check("chi ospitava torna al menu", await screen_is("menu"))
	return true


func run_friends_b() -> bool:
	return await _friend("b", "Beta")


func run_friends_c() -> bool:
	return await _friend("c", "Gamma")


## Due amici in stadi diversi: chi è ospite passa in mare, chi ospita resta nella goccia e poi esce.
func run_crossing_a() -> bool:
	if not await join_room("Alfa"):
		return false
	var c := world().client
	share("a_in", c.world.seed_value)
	check("l'amico è arrivato", await until(func() -> bool: return mates_in(c) == 1, 60.0))
	var guest: Session = NetworkManager.server.sessions.values().filter(func(s: Session) -> bool: return s.creature != me())[0]
	guest.creature.protect_until = INF
	TestKit.travelled(guest.creature, NetworkManager.server.world_at(0).world)
	guest.creature.mass = float(Catalog.stage(0).ascend) - 0.2
	check("l'amico passa in mare", await until(func() -> bool: return guest.stage == 1, 45.0), "massa %.1f" % guest.creature.mass)
	check("chi ospita resta nella goccia, con due mondi vivi", c.stage == 0 and me().alive and NetworkManager.server.sims.size() == 2)
	check("i due non sono nello stesso mondo", not c.entities.has(guest.creature.id) or c.entities[guest.creature.id].name != "Beta")
	check("l'amico resta nella squadra, segnato in mare", await until(func() -> bool: return c.party.any(func(m: Dictionary) -> bool: return int(m.get("st", 0)) == 1), 5.0), c.party)
	var t := NetworkManager.server.world_at(1).time
	await graze(func() -> bool: return false, 4.0)
	check("entrambi i mondi avanzano", NetworkManager.server.world_at(1).time > t + 2.0, "%.1f ms per tick" % NetworkManager.server.metrics().tick_ms)
	await snap("host")
	check("l'amico ha giocato in mare", await shared("b_sea", 40.0) != null)
	await leave_online()
	return true


func run_crossing_b() -> bool:
	var seed_value: Variant = await shared("a_in", 60.0)
	if not await join_room("Beta"):
		return false
	var w := world()
	var c := w.client
	check("ospite nella goccia", not NetworkManager.is_host() and c.stage == 0)
	check("si cresce fino alla metamorfosi", await graze(func() -> bool: return w.panel_id == "editor", 45.0))
	if not await pick_trait(w._panel_root, 1, 1) or not await until(func() -> bool: return w._panel_root is CreatureEditor, 6.0):
		return false
	await pause(0.6)
	await click("MORPH_SUGGEST")
	await pause(0.4)
	await click("ED_CONFIRM")
	check("il corpo nuovo porta nel mondo successivo", await until(func() -> bool: return c.stage == 1, 12.0))
	check("il mare è lo stesso per tutti", c.world.seed_value == int(seed_value) and c.world.stage == 1 and c.world.radius > 10000.0, c.world.radius)
	check("comandi di nuovo attivi", await until(func() -> bool: return w._swell < 0.0 and w.controls.enabled, 10.0))
	await graze(func() -> bool: return false, 5.0)
	check("si nuota e si vedono altre creature", c.entities.size() > 1, c.entities.size())
	await snap("guest")
	var mass := c.my_mass
	share("b_sea", mass)
	check("l'host esce: si rientra da soli, in mare", await rejoined(c.get_instance_id(), 60.0) and world().client.stage == 1, world().client.stage if world() and world().client else -1)
	c = world().client
	check("massa conservata", c.my_mass > mass * 0.9 and c.shown_mass() >= 280.0, "%.1f → %.1f" % [mass, c.my_mass])
	check("ora ospita chi è rimasto", NetworkManager.is_host())
	await leave_online()
	check("metamorfosi salvata sul dispositivo dell'ospite", AccountManager.stage_open(1), AccountManager.profile.stats.get("ascensions", 0.0))
	return true


func _friend(role: String, player: String) -> bool:
	var seed_value: Variant = await shared("a_in", 60.0)
	if not await join_room(player):
		return false
	var w := world()
	var c := w.client
	check("collegato a chi ospita", not NetworkManager.is_host() and NetworkManager.server == null)
	check("stesso mondo di chi ospita", c.world.seed_value == int(seed_value))
	check("compagni visibili", await until(func() -> bool: return mates_in(c) == 2, 40.0), mates_in(c))
	await graze(func() -> bool: return c.my_xp > 1.0, 14.0)
	check("ricompense salvate sul proprio dispositivo", await until(func() -> bool: return AccountManager.profile.xp > 0, 25.0), "xp %d" % AccountManager.profile.xp)
	var mass := c.my_mass
	share(role + "_played", mass)
	var gap := await watch_life(c.get_instance_id(), 60.0)
	check("l'host esce: si rientra da soli in fretta", gap[3] and gap[4] < 12.0, "%s, interruzione %.1f s" % [NetworkManager.room.role if NetworkManager.room else "", gap[4]])
	if world() == null or world().client == null:
		return false
	c = world().client
	same_life(gap)
	check("stesso mondo dopo il passaggio", c.world.seed_value == int(seed_value), c.world.seed_value)
	check("massa conservata", c.my_mass > 9.0 and c.my_mass > mass * 0.6, "%.1f → %.1f" % [mass, c.my_mass])
	check("di nuovo insieme", await until(func() -> bool: return mates_in(c) == 1, 40.0), mates_in(c))
	share(role + "_role", "host" if NetworkManager.is_host() else "guest")
	if NetworkManager.is_host():
		await pause(60.0)      # la prova chiude questo processo di colpo
		return false
	gap = await watch_life(c.get_instance_id(), 60.0)
	check("l'host sparisce di colpo: si continua", gap[3] and gap[4] < 16.0, "%s, interruzione %.1f s" % [NetworkManager.room.role if NetworkManager.room else "", gap[4]])
	same_life(gap)
	check("ora ospita chi è rimasto", NetworkManager.is_host())
	var xp: int = AccountManager.profile.xp
	c = world().client
	await graze(func() -> bool: return c.my_xp > 1.0, 14.0)
	await snap("alone")
	var earned := c.my_xp      # quanto cibo capita vicino non è garantito
	await leave_online()
	check("progressi salvati all'uscita", AccountManager.profile.xp >= xp + int(earned), "xp %d → %d" % [xp, AccountManager.profile.xp])
	return true


# --- «Gioca»: partita aperta a tutti -------------------------------------------------------------

func _newcomer(player: String) -> void:
	SettingsManager.write("move_mode", "keys")
	AccountManager.create_local(player)
	AccountManager.save_creature(Blueprint.default_creature(player, "omni"), true)


func people(c: GameClient) -> int:
	return c.people().size()


## Con tests/web_serve.py: apre la partita sul computer e aspetta che qualcuno entri dal browser, poi gli lascia il mondo.
## Un minuto di clic di fila: quanti se ne perdono (misura della prova, non del gioco).
func run_clicks() -> bool:
	_newcomer("Clic")
	var lost := 0
	var end := Time.get_ticks_msec() + 55000
	var n := 0
	while Time.get_ticks_msec() < end:
		n += 1
		SceneManager.go("menu", {"page": "play"})
		await screen_is("menu")
		await click("MODE_FRIENDS")
		await pause(0.3)
		if SceneManager.has_modal():
			SceneManager.close_all()
			await pause(0.3)
		else:
			lost += 1
	check("clic arrivati", lost == 0, "%d persi su %d" % [lost, n])
	return true


func run_web_host() -> bool:
	_newcomer("Computer")
	if not check("partita aperta sul computer", await press_play() and NetworkManager.is_host()):
		return false
	var c := world().client
	if not check("qualcuno entra dal browser", await until(func() -> bool: return people(c) == 2, 150.0), people(c)):
		return false
	var other: SimCreature = NetworkManager.server.sessions.values().filter(func(x: Session) -> bool: return x.creature != null and x.creature.id != c.my_id)[0].creature
	var from := other.pos()
	check("e si muove", await until(func() -> bool: return other.pos().distance_to(from) > 60.0, 60.0), other.pos().distance_to(from))
	await snap("with_browser")
	await pause(15.0)
	check("collegamento stabile", people(c) == 2, NetworkManager.server.sessions.values().map(func(x: Session) -> float: return x.rtt))
	await leave_online()
	return true


## Con tests/web_serve.py: la partita è aperta nel browser e qui si entra; quando la scheda si nasconde si continua da soli.
func run_web_guest() -> bool:
	_newcomer("Computer")
	if not check("si entra nella partita aperta nel browser", await press_play() and not NetworkManager.is_host()):
		return false
	var c := world().client
	check("ci siamo tutti e due", await until(func() -> bool: return people(c) == 2, 10.0), people(c))
	var from := c.snapshots
	await pause(10.0)
	check("il mondo arriva con regolarità", c.snapshots - from > 120, [(c.snapshots - from) / 10.0, roundi(c.ping_ms)])
	await snap("in_browser_world")
	check("la scheda si nasconde: la partita passa al computer", await until(func() -> bool: return NetworkManager.is_host() and world() != null and world().client != null and world().client.phase == GameClient.Phase.PLAYING, 90.0))
	await pause(2.0)
	await leave_online()
	return true


## Apre la partita, la mette in pausa da solo, qualcuno entra e il mondo riparte. Poi esce e rientra da ospite.
func run_open_a() -> bool:
	_newcomer("Alfa")
	if not check("«Gioca» senza nessuno: si apre una partita", await press_play() and NetworkManager.is_host() and NetworkManager.is_open()):
		return false
	var w := world()
	var c := w.client
	var code: String = NetworkManager.server_info.code
	check("i bot riempiono il mondo", NetworkManager.server.sim.creatures.size() > 20, NetworkManager.server.sim.creatures.size())
	await key(KEY_ESCAPE)
	await pause(0.5)
	var t := NetworkManager.server.sim.time
	await pause(0.8)
	check("da solo la pausa ferma il mondo", w.panel_id == "pause" and is_equal_approx(t, NetworkManager.server.sim.time) and _panel_text().contains(tr("PAUSE_ALONE")))
	await snap("pause_alone")
	share("a_open", c.world.seed_value)
	check("qualcuno entra e il mondo riparte", await until(func() -> bool: return NetworkManager.server.sessions.size() > 1 and NetworkManager.server.sim.time > t + 0.5, 40.0), NetworkManager.server.sessions.size())
	check("la pausa avvisa che si è vulnerabili", await until(func() -> bool: return _panel_text().contains(tr("PAUSE_ONLINE")), 3.0))
	await key(KEY_ESCAPE)
	check("tutti e tre nella stessa partita", await until(func() -> bool: return people(c) == 3, 60.0), people(c))
	check("ognuno per sé: nessuna squadra", mates_in(c) == 0)
	for role: String in ["b", "c"]:
		check("%s ha giocato" % role, await shared(role + "_played", 60.0) != null)
	await pause(0.4)
	await snap("three")
	await key(KEY_P)
	await pause(0.5)
	check("elenco dei giocatori, senza segnalazioni finte", _panel_text().contains("Beta") and _panel_text().contains("Gamma") and find("REPORT", w._panel_root) == null)
	await snap("players")
	await key(KEY_ESCAPE)
	await pause(0.3)
	# Il telefono di chi ospita finisce in tasca: gli altri continuano, e lui li ritrova quando lo riprende.
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
	var next: Variant = await shared("bc_again", 60.0)
	var here := [c.render_pos, c.my_mass]
	var was := c.get_instance_id()
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_RESUMED)
	check("telefono ripreso: si rientra da soli", await rejoined(was, 40.0) and not NetworkManager.is_host() and world().client.world.seed_value == int(next), NetworkManager.room.role if NetworkManager.room else "")
	same_life(here)
	check("e si è di nuovo in tre", await until(func() -> bool: return people(world().client) == 3, 20.0), people(world().client))
	await leave_online()
	check("ricompense di chi ospitava salvate", not AccountManager.local.d.matches.is_empty())
	check("chi era uscito preme «Gioca» e ritrova gli altri", await press_play() and not NetworkManager.is_host() and world().client.world.seed_value == int(next), NetworkManager.room.role if NetworkManager.room else "")
	check("di nuovo in tre", await until(func() -> bool: return people(world().client) == 3, 20.0), people(world().client))
	share("a_again", code)
	await leave_online()
	return true


func _panel_text() -> String:
	var out := PackedStringArray()
	if world() and world()._panel_root:
		for l: Label in world()._panel_root.find_children("*", "Label", true, false):
			out.append(tr(l.text))
	return " | ".join(out)


func run_open_b() -> bool:
	return await _joiner("b", "Beta")


func run_open_c() -> bool:
	return await _joiner("c", "Gamma")


func _joiner(role: String, player: String) -> bool:
	var seed_value: Variant = await shared("a_open", 60.0)
	_newcomer(player)
	if not check("«Gioca» porta nella partita già aperta", await press_play() and not NetworkManager.is_host() and NetworkManager.is_open(), NetworkManager.room.role if NetworkManager.room else ""):
		return false
	var w := world()
	var c := w.client
	check("stesso mondo di chi ospita", c.world.seed_value == int(seed_value))
	check("ci sono tutti", await until(func() -> bool: return people(c) == 3, 60.0), people(c))
	await graze(func() -> bool: return c.my_xp > 1.0, 14.0)
	check("ricompense salvate sul proprio profilo", await until(func() -> bool: return AccountManager.profile.xp > 0, 25.0), "xp %d" % AccountManager.profile.xp)
	var mass := c.my_mass
	share(role + "_played", mass)
	var gap := await watch_life(c.get_instance_id(), 60.0)
	check("chi ospitava esce: si continua in fretta", gap[3] and gap[4] < 12.0, "%s, interruzione %.1f s" % [NetworkManager.room.role if NetworkManager.room else "", gap[4]])
	if world() == null or world().client == null:
		return false
	c = world().client
	same_life(gap)
	check("stesso mondo dopo il passaggio", c.world.seed_value == int(seed_value), c.world.seed_value)
	check("massa conservata", c.my_mass > 9.0 and c.my_mass > mass * 0.6, "%.1f → %.1f" % [mass, c.my_mass])
	check("di nuovo insieme in due", await until(func() -> bool: return people(c) == 2, 40.0), people(c))
	if NetworkManager.is_host():
		await pause(2.0)      # la rubrica viene a sapere quanti siamo con il battito successivo
		share("bc_again", c.world.seed_value)
	check("chi era uscito è tornato", await shared("a_again", 60.0) != null)
	await pause(2.0 if NetworkManager.is_host() else 0.2)
	await leave_online()
	return true


# --- amici con il codice --------------------------------------------------------------------------

func _signed_up(player: String) -> bool:
	_newcomer(player)
	_secret = "Segreta-%d" % (randi() % 900000 + 100000)
	var res := await AccountManager.register("%s%d" % [player, randi() % 9000000 + 1000000], _secret)
	SceneManager.go("menu", {})
	return check("account creato", res.ok and await screen_is("menu") and await until(func() -> bool: return AccountManager.friends.code != "", 12.0), AccountManager.friends.shown_code())


func _page_text() -> String:
	var out := PackedStringArray()
	for l: Label in SceneManager.current.page.find_children("*", "Label", true, false):
		out.append(tr(l.text))
	return " | ".join(out)


func _erase_account() -> void:
	# Le prove dal vivo non lasciano account in giro.
	var res := await AccountManager.cloud.erase(_secret)
	check("account di prova cancellato", res.ok, res.get("error", ""))


## Due persone, due dispositivi: codice amico, richiesta, conferma, presenza, «Raggiungi», rimozione.
func run_mates_a() -> bool:
	if not await _signed_up("Alfa"):
		return false
	share("a_code", AccountManager.friends.shown_code())
	await click("NAV_FRIENDS")
	await pause(0.4)
	check("il proprio codice è in cima alla pagina", _page_text().contains(AccountManager.friends.shown_code()))
	check("arriva la richiesta", await until(func() -> bool: return AccountManager.friends.incoming.size() == 1, 40.0))
	var who: String = AccountManager.friends.incoming[0].name if not AccountManager.friends.incoming.is_empty() else ""
	await pause(0.3)
	await snap("request")
	await click("ACCEPT")
	check("ora è nella lista, online", await until(func() -> bool: return AccountManager.friends.friends.size() == 1 and AccountManager.friends.friends[0].on and _page_text().contains(who), 12.0), _page_text().left(160))
	await snap("list")
	await click("NAV_PLAY")
	check("si ospita una partita aperta", await press_play() and NetworkManager.is_host())
	share("a_playing", NetworkManager.server_info.code)
	check("l'amico è arrivato dalla lista", await until(func() -> bool: return people(world().client) == 2, 60.0), people(world().client))
	check("ha visto e fatto tutto", await shared("b_done", 60.0) != null)
	await leave_online()
	await _erase_account()
	return true


func run_mates_b() -> bool:
	if not await _signed_up("Beta"):
		return false
	var net := AccountManager.friends
	var theirs: Variant = await shared("a_code", 60.0)
	await click("NAV_FRIENDS")
	await pause(0.4)
	var field: LineEdit = SceneManager.current.page.find_children("*", "LineEdit", true, false)[0]
	field.text = net.shown_code()
	await click("FRIEND_ADD")
	check("il proprio codice viene rifiutato", await until(func() -> bool: return _toast_text().contains(tr("ERR_SELF")), 6.0), _toast_text())
	field = SceneManager.current.page.find_children("*", "LineEdit", true, false)[0]
	field.text = "ZZZZ-ZZZZ"
	await click("FRIEND_ADD")
	check("un codice inventato non trova nessuno", await until(func() -> bool: return _toast_text().contains(tr("ERR_FRIEND_CODE")), 6.0), _toast_text())
	field = SceneManager.current.page.find_children("*", "LineEdit", true, false)[0]
	field.text = str(theirs).to_lower()      # come lo si scrive sul telefono
	await click("FRIEND_ADD")
	check("richiesta inviata", await until(func() -> bool: return net.outgoing.size() == 1, 8.0))
	check("prima della conferma non si vede nulla dell'altro", net.friends.is_empty())
	check("accettata: compare da sola", await until(func() -> bool: return net.friends.size() == 1 and net.outgoing.is_empty(), 40.0))
	check("si vede che è in partita", await shared("a_playing", 60.0) != null and await until(func() -> bool: return net.friends[0].place.has("room"), 45.0), net.friends[0].place)
	await pause(0.4)
	await snap("joinable")
	await click("FRIEND_JOIN")
	check("«Raggiungi» porta nella sua partita", await until(func() -> bool: return world() != null and world().client != null and world()._ready_world and world().controls.enabled, 30.0) and not NetworkManager.is_host())
	check("sono nella stessa partita", await until(func() -> bool: return people(world().client) == 2, 20.0), people(world().client))
	await leave_online()
	await screen_is("menu")
	await click("NAV_FRIENDS")
	await pause(0.4)
	await click("FRIEND_REMOVE")
	await until(SceneManager.has_modal, 4.0)
	await click("FRIEND_REMOVE")
	check("amico rimosso", await until(func() -> bool: return net.friends.is_empty(), 10.0))
	share("b_done", true)
	await _erase_account()
	return true


## Il tasto giusto nella riga di una persona, nell'elenco dei giocatori.
func _of_person(who: String, text: String) -> BaseButton:
	for l: Label in world()._panel_root.find_children("*", "Label", true, false):
		if not l.text.begins_with(who):      # chi ha un account porta dietro al nome le cifre del nome utente
			continue
		var n: Node = l.get_parent()
		for up in 4:
			var b := find(text, n)
			if b:
				return b
			n = n.get_parent()
	return null


func _ask_person(who: String, text: String) -> void:
	if world().panel_id != "party":
		await key(KEY_P)
	await pause(0.5)
	var got := await until(func() -> bool: return _of_person(who, text) != null, 25.0)
	check("nell'elenco si può chiedere a %s: %s" % [who, tr(text)], got)
	if got:
		var at := _of_person(who, text).get_global_rect().get_center()
		await mouse(at)
		await mouse(at, true)
		await mouse(at, false)


## Una richiesta arriva mentre si nuota: si risponde dal riquadro, con il tasto o con il puntatore.
func _get_asked(kind: String, who: String, by_key: bool) -> bool:
	var w := world()
	var came := await until(func() -> bool: return w._asks.open() and w._asks._list[0].k == kind, 40.0)
	check("arriva la richiesta (%s), si continua a giocare" % kind, came and w.panel_id == "" and w.client.phase == GameClient.Phase.PLAYING and w._asks._text.text.contains(who), w._asks._text.text)
	if not came:
		return false
	await pause(0.4)
	await snap("ask_" + kind)
	if by_key:
		await key(KEY_Y)
	else:
		var at: Vector2 = (w._asks.find_child("Yes", true, false) as Control).get_global_rect().get_center()
		await mouse(at)
		await mouse(at, true)
		await mouse(at, false)
	return check("risposto: il riquadro si chiude", await until(func() -> bool: return not w._asks.open(), 3.0))


## Chi ospita chiede amicizia e party senza uscire dalla partita; Gamma non ha un account.
func run_asks_a() -> bool:
	if not await _signed_up("Alfa") or not check("si ospita una partita aperta", await press_play() and NetworkManager.is_host()):
		return false
	var w := world()
	var c := w.client
	share("a_open", c.world.seed_value)
	check("tutti e tre nella stessa partita", await until(func() -> bool: return people(c) == 3, 60.0), people(c))
	for s: Variant in NetworkManager.server.sessions.values():
		s.creature.protect_until = INF      # la prova riguarda le richieste, non la sopravvivenza
	check("di ognuno si conosce la posizione", c.people().all(func(p: Dictionary) -> bool: return p.has("x") and p.has("y")))
	share("a_ready", true)
	await _ask_person("Beta", "ASK_FRIEND")
	await snap("asked")
	check("Beta accetta: siamo amici", await until(func() -> bool: return AccountManager.friends.friends.size() == 1, 40.0), _toast_text())
	check("l'elenco lo mostra", await until(func() -> bool: return _panel_text().contains(tr("ASK_IS_FRIEND")), 10.0))
	await _ask_person("Beta", "ASK_PARTY")
	check("Beta entra nel party", await until(func() -> bool: return c.team != "" and mates_in(c) == 1, 40.0), mates_in(c))
	await _ask_person("Gamma", "ASK_PARTY")
	check("anche Gamma: party di tre", await until(func() -> bool: return mates_in(c) == 2, 40.0), mates_in(c))
	await _ask_person("Gamma", "ASK_FRIEND")
	check("Gamma non ha un account: lo si viene a sapere", await until(func() -> bool: return _toast_text().contains(tr("ASK_NO_ACCOUNT") % "Gamma"), 40.0), _toast_text())
	if w.panel_id != "":
		await key(KEY_ESCAPE)
	await pause(0.4)
	await snap("party")
	check("gli altri sono pronti", await shared("b_party", 40.0) != null and await shared("c_party", 40.0) != null)
	await leave_online()
	check("amico ancora nella lista", AccountManager.friends.friends.size() == 1)
	await shared("b_done", 60.0)
	await _erase_account()
	return true


func run_asks_b() -> bool:
	return await _signed_up("Beta") and await _asked_player("b", "Beta")


func run_asks_c() -> bool:
	return await _asked_player("c", "Gamma")


func _asked_player(role: String, player: String) -> bool:
	await shared("a_open", 60.0)
	if role == "c":
		_newcomer(player)
	if not check("si entra nella partita aperta", await press_play() and not NetworkManager.is_host()):
		return false
	var w := world()
	var c := w.client
	await shared("a_ready", 60.0)
	if role == "b":
		await _get_asked("friend", "Alfa", true)
		check("amici da entrambe le parti", await until(func() -> bool: return AccountManager.friends.friends.size() == 1, 15.0), _toast_text())
		await _get_asked("party", "Alfa", false)
	else:
		await _get_asked("party", "Alfa", true)
		check("party di tre", await until(func() -> bool: return mates_in(c) == 2, 15.0), mates_in(c))
		await _get_asked("friend", "Alfa", false)
		check("senza account lo si dice", await until(func() -> bool: return _toast_text().contains(tr("ASK_NEEDS_ACCOUNT")), 5.0), _toast_text())
	check("party di tre, senza essere mai usciti", await until(func() -> bool: return mates_in(c) == 2, 40.0) and w == world(), mates_in(c))
	var team := c.team
	await pause(0.5)
	await snap("party")
	await key(KEY_M)
	await pause(0.6)
	await snap("map")
	await key(KEY_ESCAPE)
	share(role + "_party", team)
	var gap := await watch_life(c.get_instance_id(), 60.0)
	check("chi ospitava esce: si continua", gap[3], NetworkManager.room.role if NetworkManager.room else "")
	if world() == null or world().client == null:
		return false
	c = world().client
	check("il party resta unito", await until(func() -> bool: return c.team == team and mates_in(c) == 1, 40.0), "%s %d" % [c.team == team, mates_in(c)])
	share(role + "_done", true)
	await shared(("c" if role == "b" else "b") + "_done", 40.0)
	await pause(1.0 if NetworkManager.is_host() else 0.2)
	await leave_online()
	if role == "b":
		await _erase_account()
	return true


func _toast_text() -> String:
	var out := PackedStringArray()
	for l: Label in SceneManager._toasts.find_children("*", "Label", true, false):
		out.append(tr(l.text))
	return " | ".join(out)


# --- account in rete ----------------------------------------------------------------------------

## Finge un altro dispositivo: profilo e sessione propri, come dopo aver riaperto il gioco.
func device(n: int) -> String:
	LocalAccount.testing_path = "user://test_%s_%d_profile.json" % [tag, n]
	AccountManager.session_path = "user://test_%s_%d_session.cfg" % [tag, n]
	AccountManager.profile = {}
	AccountManager.local = null
	AccountManager.mode = AccountManager.Mode.NONE
	AccountManager.cloud.resume(ConfigFile.new())
	return await AccountManager.restore()


func cloud_is(s: CloudAccount.State, seconds: float = 12.0) -> bool:
	return await until(func() -> bool: return AccountManager.cloud.state == s and not AccountManager.cloud._busy, seconds)


## Guadagna qualcosa come farebbe una partita.
func _earn(xp: int) -> void:
	AccountManager.local.commit("prova%d:1" % (randi() % 1000000), {"dna": 5, "xp": xp, "counters": {"kills": 1.0}, "discoveries": [], "creature": ""})
	AccountManager.refresh()


func _start_choice() -> void:
	SceneManager.go("onboarding", {"step": "account"})
	await screen_is("onboarding")
	await pause(0.5)


func run_account() -> bool:
	for n in [1, 2]:
		for p: String in ["profile.json", "profile.json.bak", "profile.json.old", "session.cfg"]:
			var file := "user://test_%s_%d_%s" % [tag, n, p]
			if FileAccess.file_exists(file):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	var cloud := AccountManager.cloud
	var user := "Prova%d" % (randi() % 9000000 + 1000000)
	var secret := "Segreta-%d" % (randi() % 900000 + 100000)

	check("primo dispositivo, nessun profilo", await device(1) == "")
	await _start_choice()
	await snap("choice")
	await click("ONB_REGISTER")
	await pause(0.5)
	await _credentials(user, "corta")
	check("password troppo corta: rifiutata", await until(func() -> bool: return _modal_text().contains(tr("ERR_PASSWORD")), 4.0))
	await _credentials(user, secret)
	check("account creato, codice di recupero mostrato", await until(func() -> bool: return _modal_text().contains(tr("ACC_RECOVERY_TITLE")), 15.0), _modal_text().left(80))
	var recovery := ""
	for l: Label in SceneManager._stack.back().find_children("*", "Label", true, false):
		if l.text.length() == 17 and l.text.count("-") == 2:
			recovery = l.text
	check("codice di recupero leggibile", recovery != "")
	var friend_code := AccountManager.friends.shown_code()
	check("accanto c'è il codice amico, diverso", friend_code.length() == 9 and _modal_text().contains(friend_code) and not recovery.contains(friend_code), friend_code)
	await snap("codes")
	await click("ACC_SAVED_IT")
	await until(func() -> bool: return SceneManager.current.step == "path", 4.0)
	await choose_race()
	check("si prosegue con il DNA iniziale", await until(func() -> bool: return SceneManager.current.step == "dna", 4.0) and AccountManager.dna() == 2000 and AccountManager.profile.name == user)
	await click("ONB_CREATE")
	await screen_is("editor")
	await pause(0.5)
	await click("ED_CONFIRM")
	check("creatura salvata", await screen_is("menu") and AccountManager.profile.creatures.size() == 1)
	if await until(SceneManager.has_modal, 3.0):
		await click("TUT_SKIP")
	check("progressi copiati in rete da soli", await cloud_is(CloudAccount.State.SAVED) and cloud._rev >= 2, "revisione %d" % cloud._rev)
	_earn(700)
	check("anche i nuovi progressi", await until(func() -> bool: return not cloud._dirty, 12.0))
	var one := [AccountManager.profile.xp, AccountManager.dna(), AccountManager.profile.creatures[0].id]
	await click("NAV_PROFILE")
	await click("TAB_ACCOUNT")
	await pause(0.5)
	check("il codice amico si rivede in Profilo → Account", SceneManager.current.page.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == friend_code))
	await snap("account")
	await click("TAB_BOARDS")
	check("classifica vera, con il proprio nome", await until(func() -> bool: return SceneManager.current.page.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.contains(user)), 8.0))
	await snap("board")

	check("secondo dispositivo, nessun profilo", await device(2) == "")
	await _start_choice()
	await click("ONB_LOGIN")
	await pause(0.5)
	await _credentials(user, secret + "x")
	check("password sbagliata: rifiutata", await until(func() -> bool: return _modal_text().contains(tr("ERR_LOGIN")), 8.0))
	await _credentials(user.to_lower(), secret)
	check("accesso dal secondo dispositivo", await screen_is("menu", 12.0) and cloud.state == CloudAccount.State.SAVED)
	check("stessi progressi", one == [AccountManager.profile.xp, AccountManager.dna(), AccountManager.profile.creatures[0].id], one)
	_earn(300)
	check("il secondo dispositivo salva", await until(func() -> bool: return not cloud._dirty and not cloud._busy, 12.0), "xp %d" % AccountManager.profile.xp)
	var two: int = AccountManager.profile.xp

	check("si torna al primo dispositivo", await device(1) == "local" and AccountManager.profile.xp == one[0])
	check("prende da solo i progressi più recenti", await until(func() -> bool: return AccountManager.profile.xp == two, 12.0) and cloud.state == CloudAccount.State.SAVED, AccountManager.profile.xp)
	await device(2)
	await cloud_is(CloudAccount.State.SAVED)
	await until(func() -> bool: return cloud._checked, 12.0)
	_earn(111)
	await until(func() -> bool: return not cloud._dirty and not cloud._busy, 12.0)
	var net: int = AccountManager.profile.xp
	await device(1)
	SceneManager.go("menu", {"page": "play"})
	_earn(50)      # giocato qui prima di sapere dell'altro dispositivo
	check("progressi diversi: si chiede quali tenere", await until(func() -> bool: return SceneManager.current_id == "menu" and _modal_text().contains(tr("CLOUD_PICK_TITLE")), 15.0), _modal_text().left(60))
	await pause(1.2)
	await snap("pick")
	await click("CLOUD_PICK_NET")
	check("scelti quelli in rete, gli altri restano in una copia", await until(func() -> bool: return AccountManager.profile.xp == net and cloud.state == CloudAccount.State.SAVED, 8.0) and FileAccess.file_exists(LocalAccount.testing_path + ".old"), AccountManager.profile.xp)

	await pause(0.5)
	await click("NAV_PROFILE")
	await click("TAB_ACCOUNT")
	await click("ACC_LOGOUT")
	await pause(0.5)
	await click("ACC_LOGOUT")
	check("uscita: si torna alla scelta iniziale", await screen_is("onboarding", 12.0) and not cloud.linked() and not LocalAccount.exists())
	await pause(0.5)
	await click("ONB_LOGIN")
	await pause(0.5)
	await click("ACC_FORGOT")
	await pause(0.4)
	var modal: Control = SceneManager._stack.back()
	var fresh := secret + "-nuova"
	(await focus_field(0, modal)).text = user
	(await focus_field(1, modal)).text = recovery
	(await focus_field(2, modal)).text = fresh
	await key(KEY_ENTER)
	check("password cambiata con il codice di recupero", await until(func() -> bool: return _modal_text().contains(tr("ACC_RECOVERY_TITLE")), 12.0), _modal_text().left(80))
	await click("ACC_SAVED_IT")
	check("rientro con tutti i progressi", await screen_is("menu", 8.0) and AccountManager.profile.xp == net, AccountManager.profile.xp)

	# L'altro dispositivo aveva la sessione precedente: deve accorgersene senza perdere nulla.
	await device(2)
	_earn(10)
	check("sessione scaduta segnalata, si continua a giocare", await cloud_is(CloudAccount.State.EXPIRED) and AccountManager.profile.xp == net + 10, AccountManager.profile.xp)
	check("con la sessione scaduta non si esce: si perderebbero i progressi", (await AccountManager.logout()).get("error", "") == "CLOUD_EXPIRED" and cloud.linked())
	check("nuovo accesso: i progressi fatti nel frattempo valgono", (await AccountManager.login(user, fresh)).ok and await until(func() -> bool: return cloud.state == CloudAccount.State.SAVED and not cloud._dirty, 12.0) and AccountManager.profile.xp == net + 10, AccountManager.profile.xp)

	# Profilo truccato: il servizio non lo accetta.
	AccountManager.local.d.dna += 50000
	AccountManager.local.save_to_disk()
	check("DNA inventato: rifiutato dal servizio", await cloud_is(CloudAccount.State.REFUSED), cloud.state)
	AccountManager.local.d.dna -= 50000
	AccountManager.local.save_to_disk()
	check("tornato regolare: accettato", await cloud.push())

	SceneManager.go("menu", {"page": "profile"})
	await screen_is("menu")
	await click("TAB_ACCOUNT")
	await click("ACC_DELETE")
	await pause(0.5)
	(await focus_field(0, SceneManager._stack.back())).text = fresh
	await click("ACC_DELETE")
	check("account cancellato, progressi ancora qui", await until(func() -> bool: return not cloud.linked(), 10.0) and AccountManager.profile.xp == net + 10 and LocalAccount.exists())
	check("l'account non esiste più", (await AccountManager.login(user, fresh)).get("error", "") == "ERR_LOGIN")
	return true
