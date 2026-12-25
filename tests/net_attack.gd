extends SceneTree
## Client ostile: prova a barare contro un server vero. Argomenti: url=... ticket=... other=<id creatura altrui>
## Il server deve ignorare o respingere tutto restando in piedi. Stampa un rapporto JSON.

var a := {}
var report := {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else ""
	_main.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _client(hello: Dictionary) -> GameClient:
	var c := GameClient.new()
	root.add_child(c)
	c.rejected.connect(func(e: String) -> void: c.set_meta("rejected", e))
	c.start_url(a.url, hello)
	var end := Time.get_ticks_msec() + 5000
	while c.phase != GameClient.Phase.PLAYING and not c.has_meta("rejected") and Time.get_ticks_msec() < end:
		await process_frame
	return c


func _main() -> void:
	# Ingresso senza biglietto e con un biglietto inventato.
	for t: String in ["", "f".repeat(64)]:
		var c := await _client({"name": "Pirata", "ticket": t})
		report["biglietto_falso_%d" % t.length()] = c.get_meta("rejected", "ACCETTATO")
		c.stop()
		c.queue_free()
	# Biglietto valido, ma con un blueprint pieno di parti mai acquistate.
	var bp := Blueprint.default_creature("Pirata")
	for id: String in ["shell_dome", "armor_plate", "spike_quill"]:
		bp.parts.append(Blueprint.new_part(id, 0.5, 0.5, Blueprint.SYM_BILATERAL))
	var c := await _client({"name": "Pirata", "ticket": a.ticket, "blueprint": bp, "level": 100, "dna": 999999, "party": "RUBATO"})
	report["dentro"] = c.phase == GameClient.Phase.PLAYING
	await _wait(0.6)
	report["parti_in_gioco"] = c.entities[c.my_id].blueprint.parts.size() if c.entities.has(c.my_id) else -1
	report["nome"] = c.entities[c.my_id].name if c.entities.has(c.my_id) else ""
	# Lo stesso biglietto una seconda volta.
	var twin := await _client({"name": "Gemello", "ticket": a.ticket})
	report["biglietto_riusato"] = twin.get_meta("rejected", "ACCETTATO")
	twin.stop()
	# Comandi riservati, evoluzioni fuori dalla camera, creature di altri, tipi sbagliati.
	var mass := c.my_mass
	for m: Dictionary in [{"r": "dev", "cmd": "mass", "v": 2000}, {"r": "dev", "cmd": "tp", "x": 0, "y": 0}, {"r": "evolve", "creature": a.get("other", "")}, {"r": "undock"}, {"r": "dock"}, {"r": "respawn", "creature": a.get("other", "")},
			{"r": "ping", "k": {}, "x": {}, "y": []}, {"r": "ping", "k": "food", "x": "a", "y": null}, {"r": "report", "id": {}}, {"r": "info", "id": "x"}, {"r": 5}, {"r": "respawn", "party": {}, "creature": []}, {"r": "dna", "v": 999999}, {}]:
		c.request(m)
		await _wait(0.12)
	await _wait(0.5)
	report["massa"] = [snappedf(mass, 0.1), snappedf(c.my_mass, 0.1)]
	report["parti_dopo"] = c.entities[c.my_id].blueprint.parts.size() if c.entities.has(c.my_id) else -1
	# Pacchetti rovinati e bomba di decompressione.
	var bomb := PackedByteArray([Protocol.REQ, 1, 0, 0, 0, 0])
	bomb.encode_u32(2, 0x7FFFFFFF)
	bomb.append_array(PackedByteArray([1, 2, 3, 4, 5]))
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 1
	for i in 60:
		var junk := PackedByteArray()
		junk.resize(rnd.randi_range(0, 60))
		for j in junk.size():
			junk[j] = rnd.randi() & 255
		if i % 10 == 0:
			junk = bomb
		elif i % 3 == 0 and junk.size() > 0:
			junk[0] = Protocol.INPUT
		c._transport.send(1, junk, true)
		if i % 6 == 0:
			await _wait(0.05)
	report["ancora_connesso"] = c.phase == GameClient.Phase.PLAYING
	# Velocità truccata: sei volte i comandi consentiti per tre secondi.
	c.set_process(false)
	var from := Vector2.INF
	var peak := 0.0
	var seq := c._seq + 1
	var end := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < end:
		for burst in 6:
			var b := StreamPeerBuffer.new()
			b.put_u8(Protocol.INPUT)
			b.put_u16(c._last_snap)
			b.put_u8(4)
			for i in 4:
				b.put_u16(seq & 0xFFFF)
				b.put_8(127)
				b.put_8(0)
				b.put_u8(0)
				seq += 1
			c._transport.send(1, b.data_array, false)
		c._transport.poll()
		for pack: Array in c._transport.inbox:
			c._receive(pack[1])
		c._transport.inbox.clear()
		if from == Vector2.INF:
			from = c.me.pos
		peak = maxf(peak, c.me.pos.distance_to(from))
		await _wait(0.05)
	report["spostamento_3s"] = roundi(peak)
	report["limite_onesto_3s"] = roundi(c.my_stats.max_speed(c.my_mass) * 3.0 * 1.25 + 60.0)
	print("REPORT " + JSON.stringify(report))
	c.stop()
	quit(0)
