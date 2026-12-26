extends Node
## Cerca i picchi della simulazione. Args: stadio, secondi simulati[, moltiplicatore del passo dei lontani: 2 = telefono]
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var sim := SimWorld.new({"seed": 5, "stage": int(a[0]), "ascension": false, "lod": float(a[2]) if a.size() > 2 else 1.0})
	var c := sim.add_player("p", "P", CreatureGenerator.random(9, 12, "hunter", {}, int(a[0])), 12)
	c.brain = AiBrain.new(sim.rng, AiBrain.Mode.BOT, 1.2)
	var worst := []
	for i in int(a[1]) * 20:
		var t := Time.get_ticks_usec()
		sim.tick(0.05)
		var d := (Time.get_ticks_usec() - t) / 1000.0
		worst.append([snappedf(d, 0.1), i % 20, Array(sim.timings).map(func(x: int) -> float: return snappedf(x / 1000.0, 0.1))])
		sim.out.clear()
		sim.foods.flush()
		if not c.alive:
			c = sim.add_player("p", "P", c.blueprint, 12)
			c.brain = AiBrain.new(sim.rng, AiBrain.Mode.BOT, 1.2)
	var mean := 0.0
	for x: Array in worst: mean += float(x[0]) / worst.size()
	print("media %.1f ms, creature %d, vicine %d" % [mean, sim.creatures.size(), sim.creatures.values().filter(func(x: SimCreature) -> bool: return not x.far).size()])
	worst.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	print("peggiori: ", worst.slice(0, 8), "  p99 ", worst[worst.size() / 100][0])
	var t0 := Time.get_ticks_usec()
	for i in 20: CreatureGenerator.random(i, 8, "grazer")
	var t1 := Time.get_ticks_usec()
	var bp := CreatureGenerator.random(3, 8, "grazer")
	for i in 20: StatsCalculator.compute(bp)
	var t2 := Time.get_ticks_usec()
	print("generazione %.2f ms, statistiche %.2f ms" % [(t1 - t0) / 20000.0, (t2 - t1) / 20000.0])
	get_tree().quit()
