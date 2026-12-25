extends SceneTree
## Molti client reali in un solo processo, collegati via ENet a un server separato.
## Argomenti: url=... n=16 secs=25. Stampa traffico e correzioni medie per client.

var a := {"url": "", "n": "16", "secs": "25"}
var clients: Array[GameClient] = []
var t := 0.0
var rate := 0.0
var peak := 0.0
var samples := 0
var corr := 0.0
var reported := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else ""
	Engine.max_fps = 60
	for i in int(a.n):
		var c := GameClient.new()
		root.add_child(c)
		c.game_event.connect(func(e: Dictionary) -> void:
			if e.t == "dead":
				c.request({"r": "respawn"}))
		c.start_url(a.url, {"name": "Carico%d" % i, "blueprint": Blueprint.default_creature("Carico"), "party": "G%d" % (i / 4)})
		clients.append(c)


func _process(delta: float) -> bool:
	t += delta
	for c in clients:
		if c.phase != GameClient.Phase.PLAYING:
			continue
		if c.food_pos.is_empty() or (Engine.get_process_frames() + clients.find(c) * 3) % 24 != 0:
			continue
		var best := INF
		var goal := Vector2.RIGHT
		for id: int in c.food_pos:
			if c.my_stats and SimWorld.food_efficiency_of(c.my_stats, Catalog.foods[Catalog.food_ids[c.food_type[id]]].kind) < 0.05:
				continue
			var d: float = c.food_pos[id].distance_squared_to(c.render_pos)
			if d < best:
				best = d
				goal = c.food_pos[id] - c.render_pos
		c.input_dir = goal.normalized()
		if t > 6.0:
			rate += c.bytes_in_rate
			peak = maxf(peak, c.bytes_in_rate)
			corr += c.corrections
			samples += 1
	if t > float(a.secs) and not reported:
		reported = true
		var playing := clients.filter(func(c: GameClient) -> bool: return c.phase in [GameClient.Phase.PLAYING, GameClient.Phase.DEAD]).size()
		print("REPORT ", JSON.stringify({"playing": playing, "kbps_avg": snappedf(rate / maxi(samples, 1) / 1024.0, 0.01), "kbps_peak": snappedf(peak / 1024.0, 0.01), "correction": snappedf(corr / maxi(samples, 1), 0.01), "client_fps": Engine.get_frames_per_second()}))
		for c in clients:
			c.stop()
		quit(0)
	return false
