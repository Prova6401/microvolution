extends SceneTree
## Benchmark headless della simulazione. Uso: --script res://tests/bench_sim.gd -- [giocatori] [secondi simulati]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var n_players := int(args[0]) if args.size() > 0 else 16
	var seconds := float(args[1]) if args.size() > 1 else 60.0
	var t0 := Time.get_ticks_msec()
	var sim := SimWorld.new({"seed": 42})
	print("generazione %d ms, rocce %d, rifugi %d, cibo %d, creature %d" % [Time.get_ticks_msec() - t0, sim.world.rocks.size(), sim.world.thickets.size(), sim.foods.count, sim.creatures.size()])
	var ps: Array[SimCreature] = []
	for i in n_players:
		var p := sim.add_player("acc_%d" % i, "P%d" % i, CreatureGenerator.random(i, 3), 3)
		p.brain = AiBrain.new(sim.rng, AiBrain.Mode.BOT, 1.0)
		ps.append(p)
	var worst := 0
	var parts := [0, 0, 0, 0, 0]
	var total := 0
	var samples := PackedInt32Array()
	var deaths := 0
	var causes := {}
	for i in int(seconds * 20):
		var a := Time.get_ticks_usec()
		sim.tick(0.05)
		var us := Time.get_ticks_usec() - a
		samples.append(us)
		for k in 5:
			parts[k] += sim.timings[k]
		total += us
		worst = maxi(worst, us)
		for e in sim.out:
			if e.t == "death":
				deaths += 1
				causes[e.cause] = int(causes.get(e.cause, 0)) + 1
		sim.out.clear()
		sim.foods.flush()
	samples.sort()
	print("tick medio %.2f ms, p95 %.2f ms, p99 %.2f ms, max %.2f ms (budget 50 ms)" % [total / 1000.0 / samples.size(), samples[int(samples.size() * 0.95)] / 1000.0, samples[int(samples.size() * 0.99)] / 1000.0, worst / 1000.0])
	print("per fase (ms): IA %.2f  moto %.2f  cibo %.2f  contatti %.2f  vita %.2f" % parts.map(func(v: int) -> float: return v / 1000.0 / samples.size()))
	print("morti %d %s, creature %d, cibo %d, eventi attivi %d" % [deaths, causes, sim.creatures.size(), sim.foods.count, sim.events.active.size()])
	for p in ps.slice(0, 6):
		print("  %s vivo=%s massa=%.1f max=%.1f dna=%.0f xp=%.0f cibo=%d kill=%d vita=%.0fs" % [p.name, p.alive, p.mass, p.life.max_mass, p.life.dna, p.life.xp, p.life.food, p.life.kills, sim.time - p.born])
	print("classifica: ", sim.leaderboard(5))
	quit()
