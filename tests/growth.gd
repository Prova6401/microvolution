extends Node
## Misura della crescita in un mondo normale. Args: tipo (grazer, hunter…, nuovo = corpo iniziale; con -herb, -omni o -carn la razza), UPS = grado di ogni potenziamento, GENES = caratteri (una cifra 0-3 per passaggio, per esempio 0123, oppure gli identificativi), minuti, seme, stadio, pilota (1 = una persona che mangia ciò che trova, 2 = una persona che esplora e va alle sfide, 3 = una persona che resta ferma, 0 = IA dei bot), massa iniziale mostrata.
var _scared := 0
var _looks := 0
var _was := Vector2.INF
var _detour := 0
var _goal := Vector2.INF
var _tour := false                     ## pilota 2: segue il cammino verso il mondo successivo
var _aim := Vector2.INF
var _avoid := {}                       ## boccone irraggiungibile -> fino a quando ignorarlo


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var arch: String = a[0].get_slice("-", 0)
	var race: String = a[0].get_slice("-", 1) if a[0].contains("-") else ""
	var ups := {}
	for t in Upgrades.TRACKS:
		ups[t] = int(OS.get_environment("UPS"))
	var minutes := float(a[1])
	var world_seed := int(a[2])
	var stage := int(a[3]) if a.size() > 3 else 0
	var t := Time.get_ticks_msec()
	var sim := SimWorld.new({"seed": world_seed, "stage": stage, "ascension": false})
	var made := Time.get_ticks_msec() - t
	var bp := CreatureGenerator.random(world_seed + 5, 6 + stage * 6, arch, {}, stage)
	if arch == "nuovo":      # il corpo con cui comincia chi apre il gioco per la prima volta
		bp = Blueprint.sanitize(Blueprint.recast(Blueprint.default_creature("P", race), stage))
	if race != "":
		bp.diet = race
	var start := float(sim.rules.start)
	var genes := _genes(str(bp.diet), stage)
	var c := sim.add_player("p", "P", bp, 6, "", -1.0, ups, genes)
	if a.size() > 5:
		start = float(a[5]) / sim.world.scale
		c.mass = start
	var human := a.size() > 4 and a[4] in ["1", "2", "3"]
	_tour = human and a[4] == "2"
	if not human:
		c.brain = AiBrain.new(sim.rng, AiBrain.Mode.BOT, 1.2)
	var deaths := 0
	var reached := {}                  # requisito del passaggio -> minuto in cui è stato raggiunto
	var line := "%s seme %d stadio %d (creato in %d ms):" % [a[0], world_seed, stage, made]
	var tally := {}
	var parts := [0.0, 0.0, 0.0, 0.0, 0.0]
	var near := 0.0
	var t0 := Time.get_ticks_msec()
	var from := {"prede": 0.0, "premi": 0.0, "altro": 0.0}      # da dove arrivano i punti, in raddoppi della massa
	for i in int(minutes * 1200):
		var was := c.mass
		if human:
			if a[4] != "3":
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
			_aim = Vector2.INF
			var path := c.path
			var seen := c.visited
			c = sim.add_player("p", "P", bp, 6, "", SimWorld.reborn(sim.rules, m), ups, genes)
			c.path = path
			c.visited = seen
			if not human:
				c.brain = AiBrain.new(sim.rng, AiBrain.Mode.BOT, 1.2)
		for k: String in c.counters:
			tally[k] = float(tally.get(k, 0.0)) + float(c.counters[k])
		c.counters.clear()
		if i % 1200 == 1199:
			line += " %.1f'=%d" % [(i + 1) / 1200.0, roundi(sim.shown(c))]
			for k: String in Passage.progress(sim.world, c.path, sim.shown(c)):
				var p: Array = Passage.progress(sim.world, c.path, sim.shown(c))[k]
				if p[0] >= p[1] and not reached.has(k):
					reached[k] = roundi((i + 1) / 1200.0)
	line += "  raddoppi: " + str(from).replace('"', "")
	var top := 0.0
	for o: SimCreature in sim.creatures.values():
		if o != c:
			top = maxf(top, o.mass)
	print(line, "  morti ", deaths, "  passaggio ", reached, " ", Passage.progress(sim.world, c.path, sim.shown(c)), "  altro più grande ", roundi(top), "  ms/tick %.2f" % ((Time.get_ticks_msec() - t0) / (minutes * 1200)))
	print("   ", ["swallowed", "fish_eaten", "kills", "food_eaten"].map(func(k: String) -> String: return "%s=%d" % [k, tally.get(k, 0)]), "  dna %d xp %d" % [c.life.dna, c.life.xp], "  ms: ia/moto/cibo/contatti/vita ", parts.map(func(x: float) -> float: return snappedf(x / (minutes * 1200), 0.01)), " minacciato %d%%, vicine %.0f di %d, cibo %d" % [100 * _scared / maxi(_looks, 1), near / (minutes * 1200), sim.creatures.size(), sim.foods.count])
	get_tree().quit()


## Il genoma di prova: quello di chi è arrivato fin qui.
func _genes(diet: String, stage: int) -> PackedStringArray:
	var want := OS.get_environment("GENES")
	if want == "" or not want.is_valid_int():
		return want.split(",", false)
	var out := PackedStringArray()
	for step in range(1, stage + 1):
		out.append(Genetics.options(diet, step)[int(want[mini(step - 1, want.length() - 1)])])
	return out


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
	var view := sim.world.view_half(c.mass) * minf(c.stats.field(), 1.0) * 0.9      # vede solo entro il suo campo visivo
	if _tour and (i % 20 == 0 or _aim == Vector2.INF):
		_aim = _target(sim, c)
	if i % 400 == 0 and OS.has_environment("TRACE"):
		printerr("%d s m %.0f pos %s aim %s dist %.0f eventi %s vivo %s en %.0f cibo in vista %d" % [i / 20, c.mass, here, _aim, here.distance_to(_aim), sim.events.active.filter(func(e: Dictionary) -> bool: return e.pos == _aim).map(func(e: Dictionary) -> String: return "%s z%s" % [e.type, e.asleep]), c.alive, c.energy, sim.foods.ids_near(here, view).size()])
	var best := 0.0
	var goal := Vector2.INF
	var prey := 0.0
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
				prey = o.radius()
	for id in sim.foods.ids_near(here, view * (0.75 if _aim != Vector2.INF else 1.0)):      # in viaggio si raccoglie solo ciò che è di strada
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
	elif _aim != Vector2.INF and (goal == Vector2.INF or here.distance_to(_aim) < view * 0.6 or (goal - here).normalized().dot((_aim - here).normalized()) < -0.1):
		c.dir = (_aim - here).normalized()
	elif goal != Vector2.INF:
		c.dir = (goal - here).normalized()
		if best > 0.0 and here.distance_to(goal) - prey < c.radius() * 1.8:
			sim.try_attack(c)
	elif i % 200 == 0:
		c.dir = Vector2.from_angle(sim.rng.randf() * TAU)
	if _aim != Vector2.INF or goal != Vector2.INF or flee != Vector2.ZERO:
		c.dir = TestKit.around_rocks(sim, c, c.dir)


## Dove andrebbe chi segue l'elenco del passaggio: a una sfida vicina, a una regione che manca, al luogo non visto più vicino.
func _target(sim: SimWorld, c: SimCreature) -> Vector2:
	var here := c.pos()
	var points := []
	var steps := Passage.progress(sim.world, c.path, sim.shown(c))
	if steps.has("g") and steps.g[0] < steps.g[1]:
		# Dalla mappa si vede dove aspettano le sfide: si va alla più vicina, se si fa in tempo.
		var near := Vector2.INF
		for e: Dictionary in sim.events.active:
			var far := here.distance_to(e.pos)
			if Catalog.events.types[e.type].get("game", false) and far / maxf(c.stats.max_speed(c.mass) * c.speed_mult(sim.time), 1.0) < e.until - sim.time and (near == Vector2.INF or far < here.distance_to(near)):
				near = e.pos
		if near != Vector2.INF:
			return near
	if steps.has("b") and steps.b[0] < steps.b[1]:
		points += sim.world.sites.filter(func(s: Dictionary) -> bool: return not c.path.b.has(s.biome) and sim.world.biome_at(s.pos) == s.biome).map(func(s: Dictionary) -> Vector2: return s.pos)
	if steps.has("z") and steps.z[0] < steps.z[1]:
		for i in sim.world.hotspots.size():
			if not c.visited.has(i) and sim.world.hotspots[i].kind != "hidden":
				points.append(sim.world.hotspots[i].pos)
	var best := Vector2.INF
	for p: Vector2 in points:
		if not _avoid.has(p) and (best == Vector2.INF or here.distance_squared_to(p) < here.distance_squared_to(best)):
			best = p
	return best
