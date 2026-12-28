extends Node
## Durata degli scontri e numeri di vita e attacco. Per ogni mondo: pari taglia, preda metà, nemico sei volte più grande, guardiano; con i potenziamenti UPS.
func _ready() -> void:
	var ups := int(OS.get_environment("UPS")) if OS.has_environment("UPS") else 0
	var tracks := {}
	for t in Upgrades.TRACKS:
		tracks[t] = ups
	print("potenziamenti ", ups)
	for stage in Catalog.stages.size():
		var line := "stadio %d:" % stage
		for diet: String in ["herb", "omni", "carn"]:
			var sim := SimWorld.new({"seed": 6, "stage": stage, "bots": 0, "fauna": 0, "food": 0, "events": false})
			var bp := CreatureGenerator.random(77 + stage, 6 + stage * 12, "hunter", {}, stage)
			bp.diet = diet
			bp = Blueprint.sanitize(bp)
			var c := sim.add_player("a", "A", bp, 60, "", -1.0, tracks)
			c.mass = float(sim.rules.start) * 3.0
			c.health = c.stats.max_health(c.mass)
			line += "  %s vita %s att %s |" % [diet, Progression.short(c.stats.max_health(c.mass)), Progression.short(c.stats.attack_power(c.mass))]
			for ratio: float in [0.5, 1.0, 6.0]:
				var foe := sim.spawn_custom(CreatureGenerator.random(91, 6 + stage * 12, "hunter", {}, stage), c.mass * ratio, c.pos() + Vector2(400, 0), SimCreature.Kind.FAUNA, AiBrain.Mode.DUMMY)
				line += " %.1f:%s" % [ratio, _fight(sim, c, foe)]
			sim.dispose()
		print(line)
	get_tree().quit()


## Secondi per abbatterlo premendo sempre, e quanti colpi.
func _fight(sim: SimWorld, c: SimCreature, foe: SimCreature) -> String:
	var n := 0
	for i in 20 * 60:
		c.motion.pos = foe.pos() - Vector2.from_angle(c.motion.angle) * (foe.radius() + c.radius() * 0.9)
		c.motion.vel = Vector2.ZERO
		c.health = c.stats.max_health(c.mass)
		c.energy = c.stats.max_energy()
		Strikes.hold(sim, c, i % 4 < 2)
		sim.tick(0.05)
		for e: Dictionary in sim.out:
			if e.t == "fx" and e.k == "bite" and e.id == c.id:
				n += 1
		sim.out.clear()
		if not foe.alive:
			return "%.1fs/%d" % [i * 0.05, n]
	return ">60s(%d%%)" % roundi(100.0 * foe.health / foe.stats.max_health(foe.mass))
