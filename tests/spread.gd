extends Node
## Come è distribuita la vita: quanto si vede sullo schermo, quanto c'è in tutta la mappa, quanto costa.
##   godot --headless res://tests/spread.tscn -- stadio [secondi] [massa] [passi per volta]

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var stage := int(a[0]) if a.size() > 0 else 0
	var seconds := float(a[1]) if a.size() > 1 else 60.0
	var t := Time.get_ticks_usec()
	var w := WorldDef.generate(7, str(Catalog.stage(stage).main), float(Catalog.stage(stage).radius), stage)
	var made := Time.get_ticks_usec() - t
	t = Time.get_ticks_usec()
	var sim := SimWorld.new({"seed": 7, "stage": stage, "world": w, "ascension": false})
	print("stadio %d: mappa %d ms, vita %d ms; zone %.0f, concorrenti %d, branchi %d, presenti %d, cibo %d" % [stage, made / 1000, (Time.get_ticks_usec() - t) / 1000, sim.souls.zones, sim.souls.bots.size(), sim.souls.herds.size(), sim.creatures.size(), sim.foods.count])
	var c := sim.add_player("a", "A", Blueprint.sanitize(Blueprint.recast(Blueprint.default_creature("A"), stage)), 5)
	if a.size() > 2 and float(a[2]) > 0.0:
		c.mass = float(a[2])
	c.protect_until = INF
	var mass := c.mass
	var seen := []
	var food := []
	var empty := 0
	var near_event := []
	var worst := 0
	var total := 0
	var ticks := int(seconds * 20.0)
	var way := Vector2.from_angle(0.7)
	var walked := 0.0
	var cruise := c.stats.max_speed(c.mass) * c.speed_mult(0.0)
	for i in ticks:
		c.mass = mass      # la visuale resta la stessa per tutta la misura
		c.energy = 60.0
		c.health = 1e6
		if c.pos().length() > sim.world.radius * 0.85:
			way = -c.pos().normalized().rotated(0.6)
		var was := c.pos()
		var dir := TestKit.around_rocks(sim, c, way)
		sim.step_motion(c, dir, false, 0.05)
		walked += was.distance_to(c.pos())
		t = Time.get_ticks_usec()
		sim.tick(0.05)
		t = Time.get_ticks_usec() - t
		sim.out.clear()
		sim.foods.flush()
		worst = maxi(worst, t)
		total += t
		if i % 20 == 0 and i > 40:
			var half := sim.world.view_half(c.mass)
			var box := Rect2(c.pos() - Vector2(half, half * 0.5625), Vector2(half, half * 0.5625) * 2.0)
			var n := sim.creatures.values().filter(func(o: SimCreature) -> bool: return o != c and box.has_point(o.pos())).size()
			seen.append(n)
			empty += 1 if n == 0 else 0
			food.append(Array(sim.foods.ids_near(c.pos(), half)).filter(func(id: int) -> bool: return box.has_point(sim.foods.pos[id])).size())
			var d := INF
			for e in sim.events.active:
				if e.game or e.type == "predator":
					d = minf(d, c.pos().distance_to(e.pos))
			near_event.append(d)
	seen.sort()
	food.sort()
	near_event.sort()
	var mid := func(l: Array, k: float) -> float: return float(l[int((l.size() - 1) * k)]) if not l.is_empty() else -1.0
	print("  sullo schermo: creature mediana %d (dal 10%% %d al 90%% %d), schermo vuoto %d%%; cibo mediana %d (%d..%d)" % [mid.call(seen, 0.5), mid.call(seen, 0.1), mid.call(seen, 0.9), 100 * empty / maxi(seen.size(), 1), mid.call(food, 0.5), mid.call(food, 0.1), mid.call(food, 0.9)])
	print("  sfida più vicina: mediana %d unità, cioè %d s di nuoto; eventi %d; velocità %d, percorsi %d" % [mid.call(near_event, 0.5), mid.call(near_event, 0.5) / cruise, sim.events.active.size(), cruise, walked])
	print("  presenti %d, tick medio %.2f ms, peggiore %.1f ms, classifica %s" % [sim.creatures.size(), total / 1000.0 / ticks, worst / 1000.0, sim.leaderboard(8).map(func(r: Dictionary) -> int: return int(r.m))])
	sim.dispose()
	get_tree().quit()
