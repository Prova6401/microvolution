extends SceneTree
## Client di test headless, in un processo separato dal server.
## Argomenti: url=... name=... secs=... [party=CODE] [lag=ms] [jitter=ms] [loss=0..1] [drop=s] [ticket=...] [out=file]
## Gioca davvero (insegue il cibo) e scrive un rapporto JSON.

var a := {}
var client: GameClient
var t := 0.0
var seen_players := {}
var seen_bots := {}
var log_events := {}
var max_err := 0.0
var err_sum := 0.0
var err_n := 0
var dropped := false
var resumed := false
var report := {}
var start_pos := Vector2.INF
var travelled := 0.0
var last := Vector2.ZERO
var mates := 0
var dna_account := -1


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else ""
	client = GameClient.new()
	root.add_child(client)
	client.welcomed.connect(func(w: Dictionary) -> void:
		report["welcome"] = true
		if w.resumed: resumed = true)
	client.rejected.connect(func(e: String) -> void:
		report["rejected"] = e
		_finish())
	client.connection_lost.connect(func() -> void: report["lost"] = true)
	client.creature_known.connect(func(id: int) -> void:
		var e: GameClient.Entity = client.entities[id]
		if e.kind == SimCreature.Kind.PLAYER and id != client.my_id:
			seen_players[e.name] = true
		elif e.kind == SimCreature.Kind.BOT:
			seen_bots[e.name] = true)
	client.game_event.connect(func(e: Dictionary) -> void:
		log_events[e.t] = int(log_events.get(e.t, 0)) + 1
		if e.t == "account": dna_account = int(e.dna)
		if e.t == "dead":
			report["death"] = e
			client.request({"r": "respawn"}))
	client.party_changed.connect(func(l: Array) -> void: mates = maxi(mates, l.size() - 1))
	var hello := {"name": a.get("name", "Test"), "blueprint": Blueprint.default_creature(a.get("name", "Test")), "party": a.get("party", "")}
	if a.has("ticket"):
		hello["ticket"] = a.ticket
	var lag := {}
	if a.has("lag"):
		lag = {"latency": float(a.lag), "jitter": float(a.get("jitter", 0)), "loss": float(a.get("loss", 0))}
	client.start_url(a.url, hello, lag)


func _process(delta: float) -> bool:
	t += delta
	if client.phase == GameClient.Phase.PLAYING:
		if start_pos == Vector2.INF:
			start_pos = client.render_pos
			last = start_pos
		travelled += last.distance_to(client.render_pos) if last.distance_to(client.render_pos) < 200.0 else 0.0
		last = client.render_pos
		var best := INF
		var goal := client.render_pos + Vector2.from_angle(t * 0.4) * 300.0
		var look := 700.0
		if a.has("meet"):
			# Lontani ci si raggiunge; vicini si mangia, perché il bonus conta solo i compagni attivi.
			for m: Dictionary in client.party:
				if int(m.id) != client.my_id:
					goal = Vector2(m.x, m.y)
					look = 700.0 if goal.distance_to(client.render_pos) < 600.0 else 180.0
		for id: int in client.food_pos:
			var d: float = client.food_pos[id].distance_to(client.render_pos)
			if client.my_stats and SimWorld.food_efficiency_of(client.my_stats, Catalog.foods[Catalog.food_ids[client.food_type[id]]].kind) < 0.05:
				continue
			if d < best and d < look:
				best = d
				goal = client.food_pos[id]
		client.input_dir = (goal - client.render_pos).normalized()
		client.input_sprint = fmod(t, 6.0) < 1.0
		err_sum += client.corrections
		err_n += 1
		max_err = maxf(max_err, client._err.length())
	if a.has("drop") and not dropped and t > float(a.drop):
		dropped = true
		client.debug_drop()
	if t > float(a.get("secs", 10)):
		_finish()
	return false


func _finish() -> void:
	report.merge({"name": a.get("name", ""), "phase": client.phase, "players": seen_players.keys(), "bots": seen_bots.size(), "mass": snappedf(client.my_mass, 0.1), "dna": snappedf(client.my_dna, 0.1), "xp": snappedf(client.my_xp, 0.1),
		"travelled": roundi(travelled), "snapshots": client.snapshots, "ping": roundi(client.ping_ms), "avg_correction": snappedf(err_sum / maxi(err_n, 1), 0.01), "max_correction": snappedf(max_err, 0.1),
		"kbps_in": snappedf(client.bytes_in_rate / 1024.0, 0.1), "events": log_events, "resumed": resumed, "mates": mates, "food_visible": client.food_pos.size(), "account_dna": dna_account})
	print("REPORT " + JSON.stringify(report))
	if a.has("out"):
		var f := FileAccess.open(a.out, FileAccess.WRITE)
		f.store_string(JSON.stringify(report))
	client.stop()
	quit(0 if report.get("welcome", false) else 1)
