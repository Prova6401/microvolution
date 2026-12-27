extends Node
## Misura della crescita in un mondo normale. Args: tipo (grazer, hunter…), minuti, seme, stadio, pilota (1 = si comporta come una persona, 0 = IA dei bot), massa iniziale mostrata.
var _scared := 0
var _looks := 0
var _was := Vector2.INF
var _detour := 0
var _goal := Vector2.INF
var _avoid := {}                       ## boccone irraggiungibile -> fino a quando ignorarlo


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
	var start := float(sim.rules.start)
	var c := sim.add_player("p", "P", bp, 6)
	if a.size() > 5:
		start = float(a[5]) / sim.world.scale
		c.mass = start
	var human := a.size() > 4 and a[4] == "1"
	if not human:
		c.brain = AiBrain.new(sim.rng, AiBrain.Mode.BOT, 1.2)
	var deaths := 0
	var line := "%s seme %d stadio %d (creato in %d ms):" % [arch, world_seed, stage, made]
	var tally := {}
	var parts := [0.0, 0.0, 0.0, 0.0, 0.0]
	var near := 0.0
	var t0 := Time.get_ticks_msec()
	var from := {"prede": 0.0, "premi": 0.0, "altro": 0.0}      # da dove arrivano i punti, in raddoppi della massa
	for i in int(minutes * 1200):
		var was := c.mass
		if human:
			_drive(sim, c, i)
			sim.step_motion(c, c.dir, c.want_sprint, 0.05)
		sim.tick(0.05)
		for k in 5:
			parts[k] += sim.timings[k] * 0.001
		if not c.far:
			near += sim.creatures.values().filter(func(o: SimCreature) -> bool: return not o.far).size()
		c.energy = maxf(c.energy, 30.0)
		var left := c.mass - was
		for e: Dictionary in sim.out:
			var got := 0.0
			if e.t == "death" and e.by == c.id:
				got = float(e.get("m", 0.0))
				from.prede += log(1.0 + got / was) / log(2.0)
			elif e.t == "prize" and e.id == c.id:
				got = float(e.m) / sim.world.scale
				from.premi += log(1.0 + got / was) / log(2.0)
			left -= got
		from.altro += log(maxf(1.0 + left / was, 0.5)) / log(2.0)
		sim.out.clear()
		sim.foods.flush()
		if not c.alive:
			deaths += 1
			var m := c.mass
			c = sim.add_player("p", "P", bp, 6, "", start + minf(m * 0.05, start * 1.4))
			if not human:
				c.brain = AiBrain.new(sim.rng, AiBrain.Mode.BOT, 1.2)
		for k: String in c.counters:
			tally[k] = float(tally.get(k, 0.0)) + float(c.counters[k])
		c.counters.clear()
		if i % 1200 == 1199:
			line += " %.1f'=%d" % [(i + 1) / 1200.0, roundi(sim.shown(c))]
	line += "  raddoppi: " + str(from).replace('"', "")
	var top := 0.0
	for o: SimCreature in sim.creatures.values():
		if o != c:
			top = maxf(top, o.mass)
	print(line, "  morti ", deaths, "  altro più grande ", roundi(top), "  ms/tick %.2f" % ((Time.get_ticks_msec() - t0) / (minutes * 1200)))
	print("   ", ["swallowed", "fish_eaten", "kills", "food_eaten"].map(func(k: String) -> String: return "%s=%d" % [k, tally.get(k, 0)]), "  dna %d xp %d" % [c.life.dna, c.life.xp], "  ms: ia/moto/cibo/contatti/vita ", parts.map(func(x: float) -> float: return snappedf(x / (minutes * 1200), 0.01)), " minacciato %d%%, vicine %.0f di %d, cibo %d" % [100 * _scared / maxi(_looks, 1), near / (minutes * 1200), sim.creatures.size(), sim.foods.count])
	get_tree().quit()


## Un giocatore attento ma non perfetto: decide cinque volte al secondo, va al boccone più conveniente che vede, scappa da chi è più grosso.
func _drive(sim: SimWorld, c: SimCreature, i: int) -> void:
	if i % 4 != 0 or i < _detour:
		return
	var here := c.pos()
	if i % 40 == 0:
		if here.distance_to(_was) < c.radius() * 0.6:      # incastrato contro qualcosa: gira al largo per un po'
			c.dir = Vector2.from_angle(sim.rng.randf() * TAU)
			_detour = i + 30
			_avoid[_goal] = i + 400
			for p: Vector2 in _avoid.keys():
				if _avoid[p] < i:
					_avoid.erase(p)
		_was = here
	var view := sim.world.view_half(c.mass) * 0.8
	var best := 0.0
	var goal := Vector2.INF
	var flee := Vector2.ZERO
	for o: SimCreature in sim.grid.query(here, view):
		if o == c or not o.alive:
			continue
		var d := maxf(here.distance_to(o.pos()) - c.radius() - o.radius(), 1.0)
		if o.mass > c.mass * 1.35 and o.stats.diet.meat > 0.5 and d < c.radius() * 6.0:
			flee += (here - o.pos()).normalized() / d
		elif o.mass < c.mass * 0.6 and c.stats.diet.meat > 0.3 and sim.hostile(c, o):
			var score := minf(o.mass * 0.3, c.mass * 0.06) / (d + 260.0)
			if score > best:
				best = score
				goal = o.pos()
	for id in sim.foods.ids_near(here, view):
		if not sim.foods.alive[id] or _avoid.keys().any(func(p: Vector2) -> bool: return p.distance_to(sim.foods.pos[id]) < 130.0):
			continue
		var food: Dictionary = Catalog.foods[Catalog.food_ids[sim.foods.type[id]]]
		var gain := c.mass * 0.03 if food.kind == "boost" else float(food.mass) * sim.foods.value[id] * SimWorld.food_efficiency(c, food.kind)
		var score := gain / (here.distance_to(sim.foods.pos[id]) + 40.0)
		if score > best:
			best = score
			goal = sim.foods.pos[id]
	_goal = goal
	_looks += 1
	_scared += int(flee != Vector2.ZERO)
	c.want_sprint = flee != Vector2.ZERO and c.energy > 20.0
	if flee != Vector2.ZERO:
		c.dir = flee.normalized()
	elif goal != Vector2.INF:
		c.dir = (goal - here).normalized()
		if best > 0.0 and here.distance_to(goal) < c.radius() * 1.8:
			sim.try_attack(c)
	elif i % 200 == 0:
		c.dir = Vector2.from_angle(sim.rng.randf() * TAU)
