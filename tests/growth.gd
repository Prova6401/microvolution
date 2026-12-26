extends Node
## Misura della crescita: un giocatore guidato dall'IA in un mondo normale. Args: dieta, minuti, seme, stadio.
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var arch: String = a[0]
	var minutes := float(a[1])
	var world_seed := int(a[2])
	var stage := int(a[3]) if a.size() > 3 else 0
	var t := Time.get_ticks_msec()
	var sim := SimWorld.new({"seed": world_seed, "stage": stage, "ascension": false})
	var made := Time.get_ticks_msec() - t
	var bp := CreatureGenerator.random(world_seed + 5, 6 + stage * 6, arch, {}, stage)
	var c := sim.add_player("p", "P", bp, 6)
	c.brain = AiBrain.new(sim.rng, AiBrain.Mode.BOT, 1.2)
	var deaths := 0
	var line := "%s seme %d stadio %d (creato in %d ms):" % [arch, world_seed, stage, made]
	var tally := {}
	var parts := [0.0, 0.0, 0.0, 0.0, 0.0]
	var near := 0.0
	var t0 := Time.get_ticks_msec()
	for i in int(minutes * 1200):
		sim.tick(0.05)
		for k in 5:
			parts[k] += sim.timings[k] * 0.001
		if not c.far:
			near += sim.creatures.values().filter(func(o: SimCreature) -> bool: return not o.far).size()
		c.energy = maxf(c.energy, 30.0)
		sim.out.clear()
		sim.foods.flush()
		if not c.alive:
			deaths += 1
			var m := c.mass
			c = sim.add_player("p", "P", bp, 6, "", minf(10.0 + m * 0.05, 24.0))
			c.brain = AiBrain.new(sim.rng, AiBrain.Mode.BOT, 1.2)
		for k: String in c.counters:
			tally[k] = float(tally.get(k, 0.0)) + float(c.counters[k])
		c.counters.clear()
		if i % 1800 == 1799:
			line += " %.1f'=%d" % [(i + 1) / 1200.0, roundi(c.mass)]
	var top := 0.0
	for o: SimCreature in sim.creatures.values():
		if o != c:
			top = maxf(top, o.mass)
	print(line, "  morti ", deaths, "  altro più grande ", roundi(top), "  ms/tick %.2f" % ((Time.get_ticks_msec() - t0) / (minutes * 1200)))
	print("   ", ["swallowed", "fish_eaten", "kills", "food_eaten"].map(func(k: String) -> String: return "%s=%d" % [k, tally.get(k, 0)]), "  dna %d xp %d" % [c.life.dna, c.life.xp], "  ms: ia/moto/cibo/contatti/vita ", parts.map(func(x: float) -> float: return snappedf(x / (minutes * 1200), 0.01)), " vicine %.0f di %d, cibo %d" % [near / (minutes * 1200), sim.creatures.size(), sim.foods.count])
	get_tree().quit()
