extends Node
## Gioca davvero attraverso l'interfaccia: tasti, clic, trascinamenti e tocchi passano dal normale
## percorso degli input. Scenario come argomento: first_run | match | touch | sea | store | online_<ruolo>.
## Usa profili temporanei propri, mai quello del giocatore.

var failed := 0
var tag := "flow"
var _held := {}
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
	for key: String in SettingsManager.DEFAULTS:
		if key != "quality" and not key.begins_with("q_") and not key in ["render_scale", "vsync", "fps_cap", "window"]:
			SettingsManager.write(key, SettingsManager.DEFAULTS[key])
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
	# Con due finestre aperte il fuoco può passare all'altra a metà clic: solo in quel caso si ripete.
	for attempt in 3:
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
		if focused and DisplayServer.window_is_focused():
			break
		print("   clic su «%s» perso con il fuoco, ripeto" % text)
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
	for id: int in c.food_pos:
		var kind: String = Catalog.foods[Catalog.food_ids[c.food_type[id]]].kind
		if kind != "any" and c.my_stats and c.my_stats.diet[kind] < 0.6:
			continue
		var d: Vector2 = c.food_pos[id] - c.render_pos
		if d.length_squared() < best:
			best = d.length_squared()
			out = d.normalized()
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
	check("offline è il primo tasto della scelta iniziale", _first_button(onb._box) == tr("ONB_LOCAL"), _first_button(onb._box))
	await snap("choice")
	await click("ONB_LOCAL")
	await until(func() -> bool: return onb.step == "name", 3.0)
	await pause(0.3)
	await type("Nilo")
	await key(KEY_ENTER)
	check("profilo locale creato", await until(func() -> bool: return AccountManager.profile.get("name", "") == "Nilo" and onb.step == "dna", 3.0), AccountManager.profile.get("name", ""))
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
	var prey: SimCreature
	for o: SimCreature in NetworkManager.server.sim.creatures.values():
		if o != me() and o.mass < me().mass and (prey == null or o.motion.pos.distance_to(me().motion.pos) < prey.motion.pos.distance_to(me().motion.pos)):
			prey = o
	me().motion.pos = prey.motion.pos + Vector2(60, 0)
	me().protect_until = 0.0
	end = Time.get_ticks_msec() + 14000
	while not passed.call("bite").call() and Time.get_ticks_msec() < end:
		me().health = me().stats.max_health(me().mass)
		var near := INF
		var dir := Vector2.ZERO
		for id: int in c.entities:
			if id != c.my_id:
				var d: Vector2 = c.entities[id].pos - c.render_pos
				if d.length() < near:
					near = d.length()
					dir = d.normalized()
		steer(dir)
		await mouse(w.get_global_rect().get_center() + Vector2(0, 160), true)
		await mouse(w.get_global_rect().get_center() + Vector2(0, 160), false)
	halt()
	check("tutorial: morso a segno", passed.call("bite").call())
	check("tutorial: crescita", await graze(passed.call("grow"), 25.0), "massa %.1f" % c.my_mass)
	return true


## Dalla Camera Evolutiva al ritorno nel menu: evoluzione, pannelli, pausa, morte, rientro, salvataggio.
func run_match() -> bool:
	SettingsManager.write("move_mode", "keys")      # il cursore reale di chi usa il PC non deve guidare la creatura
	AccountManager.create_local("Nilo")
	AccountManager.save_creature(Blueprint.default_creature("Primordia"), true)
	SceneManager.go("world", {"offline": {"bots": 16, "difficulty": 0.6, "biome": "surface"}, "tutorial": true})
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
	check("camera evolutiva: attivazione e attracco", await until(func() -> bool: return w.panel_id == "editor", 8.0), [seen, me().dock_progress, w._dock_start, w.panel_id, w.controls.enabled])
	check("creatura intoccabile in attracco", me().docked)

	# Evoluzione in partita.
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
	var keys := ["MODE_OFFLINE", "MODE_FRIENDS", "MODE_QUICK", "MODE_BROWSER", "MODE_PARTY", "MODE_SANDBOX"] if prefix != "" else []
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


func _press_offline() -> void:
	SceneManager.go("menu", {"page": "play"})
	await screen_is("menu")
	await pause(0.6)
	check("offline è il primo tasto di Gioca", _first_button(SceneManager.current._body if "_body" in SceneManager.current else SceneManager.current, "MODE_") == tr("MODE_OFFLINE"))
	await snap("play_page")
	await click("MODE_OFFLINE")
	await pause(0.5)


func _modal_text() -> String:
	var out := PackedStringArray()
	if SceneManager.has_modal():
		for l: Label in SceneManager._stack.back().find_children("*", "Label", true, false):
			out.append(tr(l.text))
	return " | ".join(out)


## Dalla goccia al mare: crescita, metamorfosi, prede da un boccone, morte e ritorno, partenza diretta dal mare.
func run_sea() -> bool:
	SettingsManager.write("move_mode", "keys")
	_hunter()
	await _press_offline()
	check("il mare è chiuso finché non lo si raggiunge", _modal_text().contains(tr("STAGE_LOCKED")) and find("STAGE_SEA") == null)
	await click("START")
	if not check("ingresso nella goccia", await enter_world()):
		return false
	var w := world()
	var c := w.client
	check("si comincia nella goccia", c.stage == 0 and c.world.scale == 1.0)
	var drop_radius := c.world.radius
	me().protect_until = INF
	me().mass = float(Catalog.stage(0).ascend) - 0.4
	await pause(0.8)
	var view_before := w.size.x / w._zoom / me().radius()
	check("mangiando si supera il livello massimo e parte la metamorfosi", await graze(func() -> bool: return w._swell >= 0.0, 40.0), "massa %.1f" % c.my_mass)
	var old_dna := c.my_dna
	await until(func() -> bool: return w._surge.material.get_shader_parameter("cover") > 0.4, 5.0)
	await snap("surge")
	var frames := {"worst": 0, "last": Time.get_ticks_usec(), "at": 0}
	check("arrivo in mare", await until(func() -> bool:
		var now := Time.get_ticks_usec()
		if now - frames.last > frames.worst:
			frames.worst = now - frames.last
			frames.at = c.stage
		frames.last = now
		return c.stage == 1 and w._swell < 0.0, 12.0), "stadio %d" % c.stage)
	check("nessun blocco sensibile durante la metamorfosi", frames.worst < 250000, "pausa massima %d ms (stadio %d)" % [frames.worst / 1000, frames.at])
	await until(func() -> bool: return absf(w._zoom - w._target_zoom()) < 0.02, 6.0)
	await snap("arrived")
	check("mappa molto più grande", c.world.radius > drop_radius * 2.0, "%d → %d" % [drop_radius, c.world.radius])
	check("ambiente marino", Catalog.biome_stage(w._biome) == 1, w._biome)
	check("la massa mostrata prosegue", c.shown_mass() >= 500.0 and w._hud._tier.text == tr("TIER_SEABORN"), "%.0f %s" % [c.shown_mass(), w._hud._tier.text])
	var view_now := w.size.x / w._zoom / me().radius()
	check("inquadratura molto più ampia rispetto al corpo", view_now > view_before * 1.6, "%.0f → %.0f raggi" % [view_before, view_now])
	check("comandi attivi e vista pulita", w.controls.enabled and not w._surge.visible)
	check("il DNA guadagnato non si perde", c.my_dna >= old_dna + Catalog.num("ascend/dna") - 1.0, "%.0f → %.0f" % [old_dna, c.my_dna])
	check("pesci e piccole prede attorno", NetworkManager.server.world_at(1).creatures.values().filter(func(o: SimCreature) -> bool: return o.fish and o.pos().distance_to(me().pos()) < 2500.0).size() >= 3)

	# Caccia con la tastiera: solo contatto, nessun tasto d'attacco.
	var mouthful := func() -> bool: return float(me().counters.get("swallowed", 0.0)) + float(me().life.get("gulps", 0.0)) > 0.0 or AccountManager.profile.get("stats", {}).get("swallowed", 0.0) > 0.0
	var end := Time.get_ticks_msec() + 45000
	while not mouthful.call() and Time.get_ticks_msec() < end:
		var near := INF
		var dir := Vector2.ZERO
		for id: int in c.entities:
			var e: GameClient.Entity = c.entities[id]
			if id != c.my_id and e.mass * float(Catalog.stage(1).swallow_ratio) < c.my_mass * 0.95:
				var d: Vector2 = e.pos + Vector2.from_angle(e.angle) * e.speed * 0.3 - c.render_pos
				if d.length() < near:
					near = d.length()
					dir = d.normalized()
		steer(dir if near < INF else food_dir(c), near < 420.0 and c.my_energy > 25.0)
		await get_tree().process_frame
	halt()
	check("preda ingoiata in un boccone, solo toccandola", mouthful.call())
	await snap("hunt")

	await key(KEY_M)
	await pause(0.6)
	check("mappa del mare", w.panel_id == "map")
	await snap("map")
	await key(KEY_ESCAPE)
	await pause(0.4)
	me().protect_until = 0.0
	me().health = -9999.0
	check("morte in mare", await until(func() -> bool: return w.panel_id == "death", 6.0))
	await pause(0.4)
	await snap("death")
	await click("RESPAWN")
	check("si rinasce in mare", await until(func() -> bool: return c.phase == GameClient.Phase.PLAYING and w.controls.enabled and me().health > 0.0, 5.0) and c.stage == 1 and c.shown_mass() >= 499.0, "stadio %d, massa %.0f" % [c.stage, c.shown_mass()])
	await pause(0.4)
	await key(KEY_ESCAPE)
	await click("LEAVE_MATCH")
	await screen_is("menu")
	var stats: Dictionary = AccountManager.profile.stats
	check("metamorfosi e massa registrate", stats.get("ascensions", 0.0) == 1.0 and stats.get("max_mass", 0.0) >= 500.0, stats.get("max_mass", 0.0))

	await _press_offline()
	await click("STAGE_SEA")
	await pause(0.3)
	await snap("choice")
	await click("START")
	check("ora si può cominciare direttamente dal mare", await enter_world() and world().client.stage == 1, world().client.stage if world() and world().client else -1)
	check("un solo mondo attivo", NetworkManager.server.sims.size() == 1)
	return true


## Proposta d'acquisto: su Android quando mancano DNA o livelli, mai su PC, e senza mai accreditare nulla.
func run_store() -> bool:
	OS.set_environment("MV_TEST_STORE", "android")
	_hunter()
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


## Comandi touch: due dita insieme, pulsanti e disposizione personalizzata.
func run_touch() -> bool:
	SettingsManager.write("touch", "on")
	AccountManager.create_local("Nilo")
	AccountManager.save_creature(Blueprint.default_creature("Primordia"), true)
	SceneManager.go("world", {"offline": {"bots": 10, "seed": 4242, "difficulty": 0.3}})
	if not check("ingresso nel mondo", await enter_world()):
		return false
	var w := world()
	var c := w.client
	var s := w.size
	check("interfaccia ingrandita per il tocco", is_equal_approx(get_tree().root.content_scale_factor, 1.25), "%s" % s)
	var from := c.render_pos
	var base := Vector2(s.x * 0.15, s.y * 0.7)
	await touch(0, base, true)
	await drag(0, base + Vector2(90, 0), Vector2(90, 0))
	check("joystick: la creatura nuota a destra", await until(func() -> bool: return c.input_dir.x > 0.8 and c.render_pos.x > from.x + 60.0, 2.0), "%.0f unità" % (c.render_pos.x - from.x))
	var energy := c.my_energy
	await touch(1, w._touch._spot("sprint"), true)
	await pause(0.9)
	check("due dita: joystick e scatto insieme", c.input_sprint and c.input_dir.x > 0.8 and c.my_energy < energy, "energia %.0f → %.0f" % [energy, c.my_energy])
	await snap("sprint")
	await touch(1, w._touch._spot("sprint"), false)
	await touch(1, w._touch._spot("attack"), true)
	await pause(0.3)
	check("pulsante attacco", c.my_cooldowns[0] > 0.0)
	await touch(1, w._touch._spot("attack"), false)
	await touch(0, base + Vector2(90, 0), false)
	await pause(0.4)
	check("rilascio: la creatura si ferma", c.input_dir.length() < 0.1)
	# Modifica della disposizione.
	w.open_panel("pause")
	await pause(0.4)
	await click("TOUCH_EDIT")
	await pause(0.4)
	var spot := w._touch._spot("attack")
	await touch(0, spot, true)
	for i in 5:
		await drag(0, spot + Vector2(-30, -20) * (i + 1), Vector2(-30, -20))
	await touch(0, spot + Vector2(-150, -100), false)
	await pause(0.2)
	await snap("edit")
	check("comando spostato e salvato", w._touch._spot("attack").distance_to(spot + Vector2(-150, -100)) < 12.0 and SettingsManager.read("touch_layout").has("attack"))
	await click("DONE_EDIT")
	check("fine disposizione", await until(func() -> bool: return not w._touch.editing, 2.0))
	# Tasto Indietro di Android: apre la pausa e la richiude.
	if world() and world().panel_id == "":
		SceneManager.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
		check("tasto Indietro apre la pausa", await until(func() -> bool: return world().panel_id == "pause", 3.0), world().panel_id)
		await pause(0.4)
		SceneManager.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
		check("tasto Indietro chiude la pausa", await until(func() -> bool: return world().panel_id == "", 3.0), world().panel_id)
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
	check("ospite creato sul backend", await until(func() -> bool: return AccountManager.mode == AccountManager.Mode.ONLINE and SceneManager.current.step == "dna", 6.0), AccountManager.profile.get("name", ""))
	check("2000 DNA verificati dal backend", AccountManager.dna() == 2000, AccountManager.dna())
	await click("ONB_CREATE")
	await screen_is("editor")
	await pause(0.5)
	await click("ED_CONFIRM")
	check("prima creatura salvata online", await screen_is("menu") and AccountManager.profile.creatures.size() == 1)
	await click("TUT_SKIP")
	await pause(0.6)
	check("offline è il primo tasto anche con l'account online", _first_button(SceneManager.current, "MODE_") == tr("MODE_OFFLINE"))
	await snap("menu")
	return true


func roam(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end and world() and world().client and world().client.phase == GameClient.Phase.PLAYING:
		steer(food_dir(world().client))
		await get_tree().process_frame
	halt()


func mates_in(c: GameClient) -> int:
	return c.party.filter(func(m: Dictionary) -> bool: return int(m.id) != c.my_id and m.s != "away").size()


func leave_online() -> void:
	await key(KEY_ESCAPE)
	await click("LEAVE_MATCH")
	await pause(0.4)
	await click("LEAVE_MATCH")
	check("uscita confermata, ritorno al menu", await screen_is("menu"))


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
	await roam(5.0)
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
	check("nulla è andato perso", before == after, "%s → %s" % [before.slice(1), after.slice(1)])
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
	AccountManager.save_creature(Blueprint.default_creature(player), true)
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
	check("si cresce fino alla metamorfosi", await graze(func() -> bool: return c.stage == 1, 45.0))
	check("il mare è lo stesso per tutti", c.world.seed_value == int(seed_value) and c.world.stage == 1 and c.world.radius > 10000.0, c.world.radius)
	check("comandi di nuovo attivi", await until(func() -> bool: return w._swell < 0.0 and w.controls.enabled, 10.0))
	await graze(func() -> bool: return false, 5.0)
	check("si nuota e si vedono altre creature", c.entities.size() > 1, c.entities.size())
	await snap("guest")
	var mass := c.my_mass
	share("b_sea", mass)
	check("l'host esce: si rientra da soli, in mare", await rejoined(c.get_instance_id(), 60.0) and world().client.stage == 1, world().client.stage if world() and world().client else -1)
	c = world().client
	check("massa conservata", c.my_mass > mass * 0.6 and c.shown_mass() >= 400.0, "%.1f → %.1f" % [mass, c.my_mass])
	check("ora ospita chi è rimasto", NetworkManager.is_host())
	await leave_online()
	check("metamorfosi salvata sul dispositivo dell'ospite", AccountManager.sea_open(), AccountManager.profile.stats.get("ascensions", 0.0))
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
	check("l'host esce: si rientra da soli", await rejoined(c.get_instance_id(), 60.0), NetworkManager.room.role if NetworkManager.room else "")
	if world() == null or world().client == null:
		return false
	c = world().client
	check("stesso mondo dopo il passaggio", c.world.seed_value == int(seed_value), c.world.seed_value)
	check("massa conservata", c.my_mass > 9.0 and c.my_mass > mass * 0.6, "%.1f → %.1f" % [mass, c.my_mass])
	check("di nuovo insieme", await until(func() -> bool: return mates_in(c) == 1, 40.0), mates_in(c))
	share(role + "_role", "host" if NetworkManager.is_host() else "guest")
	if NetworkManager.is_host():
		await pause(60.0)      # la prova chiude questo processo di colpo
		return false
	check("l'host sparisce di colpo: si continua", await rejoined(c.get_instance_id(), 60.0), NetworkManager.room.role if NetworkManager.room else "")
	check("ora ospita chi è rimasto", NetworkManager.is_host())
	var xp: int = AccountManager.profile.xp
	c = world().client
	await graze(func() -> bool: return c.my_xp > 1.0, 14.0)
	await snap("alone")
	var earned := c.my_xp      # quanto cibo capita vicino non è garantito
	await leave_online()
	check("progressi salvati all'uscita", AccountManager.profile.xp >= xp + int(earned), "xp %d → %d" % [xp, AccountManager.profile.xp])
	return true
