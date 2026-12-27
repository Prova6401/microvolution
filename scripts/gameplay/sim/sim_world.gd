class_name SimWorld
extends RefCounted
## Simulazione autorevole dell'ecosistema. Nessuna dipendenza da nodi, rete o interfaccia:
## la usano sia il server dedicato sia la modalità offline, attraverso GameServer.

var world: WorldDef
var time := 0.0
var tick_count := 0
var creatures := {}                     ## id -> SimCreature
var foods := FoodField.new()
var grid := SpatialHash.new()
var events: EventDirector
var rng := RandomNumberGenerator.new()
var out: Array[Dictionary] = []         ## eventi di gioco da recapitare ai client
var eaten := {}                         ## id cibo -> id creatura (per l'animazione lato client)
var clouds: Array[Dictionary] = []      ## {pos, r, until, slow, owner}
var bots_target := 34
var fauna_target := 46
var _every := 5                          ## ogni quanti tick si muove chi è lontano da tutti (sul telefono il doppio)
var food_target := 900                  ## alimenti presenti, ricalcolati dalla densità e da chi gioca
var food_density := 28.0                ## alimenti per milione di unità quadrate, attorno a chi gioca
var rewards_enabled := true
var friendly_fire := false
var difficulty := 1.0
var ascension := true                   ## false: si può crescere senza limiti nello stesso stadio (misure)
var players := 0
var timings := PackedInt32Array()      ## microsecondi dell'ultimo tick: IA, moto, cibo, contatti, vita
var ai_time_us := 0                     ## tempo IA dell'ultimo tick (debug)
var rules: Dictionary = {}              ## stadio del mondo (data/stages.json)

var _next_id := 1
var _herds: Array[Dictionary] = []
var _herd_total := 0.0
var _people: Array[SimCreature] = []     ## giocatori presenti, aggiornati a ogni tick
var _spots: Array[Dictionary] = []      ## zone ricche a portata di qualcuno
var _groups := 1                        ## gruppi di giocatori lontani tra loro: ognuno ha la sua popolazione
var _to_fill := Vector4i.ZERO           ## cibo, branchi, fauna e bot ancora da creare
var _fauna_due := 0
var _focus := Vector2.ZERO              ## centro della popolazione quando non ci sono giocatori
var _respawns: Array[Dictionary] = []
var _names := {}
var _rival_next := {}                    ## giocatore -> quando può arrivare il prossimo rivale
var _boost_ids := {}                     ## potenziamenti presenti: id cibo -> true
var _boost_next := 5.0


func _init(config: Dictionary = {}) -> void:
	var stage := int(config.get("stage", 0))
	rules = Catalog.stage(stage)
	rng.seed = int(config.get("seed", randi()))
	world = config.get("world")
	if world == null:
		world = WorldDef.generate(int(config.get("seed", 1)), str(config.get("biome", rules.main)), float(config.get("radius", rules.radius)), stage)
	bots_target = int(config.get("bots", rules.bots))
	fauna_target = int(config.get("fauna", rules.fauna))
	food_density = float(config.get("food", rules.food))
	_every = maxi(1, roundi(float(rules.lod) * float(config.get("lod", 2.0 if OS.has_feature("mobile") or OS.has_feature("web") else 1.0))))
	rewards_enabled = bool(config.get("rewards", true))
	friendly_fire = bool(config.get("friendly_fire", false))
	difficulty = float(config.get("difficulty", 1.0))
	events = EventDirector.new(self)
	events.enabled = bool(config.get("events", true))
	ascension = bool(config.get("ascension", true))
	var best := -INF
	for i in 24:
		var p := random_open_pos(60.0, 0.6)
		var good := _welcoming(p)
		if good > best:
			best = good
			_focus = p
	_survey()
	for kind: Dictionary in rules.herds:
		for i in int(kind.n):
			_herds.append({"kind": kind, "i": i, "w": float(kind.share) / float(kind.n)})
			_herd_total += float(kind.share) / float(kind.n)
	_to_fill = Vector4i(food_target, _herds.size() if fauna_target > 0 else 0, fauna_target, bots_target)
	if not config.get("lazy", false):
		fill(0)


## Popola il mondo: cibo, branchi, fauna, bot. Con un tempo massimo (µs) si ferma e riprende la volta dopo.
func fill(budget_us: int) -> void:
	var end := Time.get_ticks_usec() + budget_us
	while filling() and (budget_us <= 0 or Time.get_ticks_usec() < end):
		if _to_fill.x > 0:
			for i in 6:
				_spawn_food()
			_to_fill.x = maxi(_to_fill.x - 24, 0) if foods.count < food_target else 0
			if players == 0:
				foods.flush()
		elif _to_fill.y > 0:
			_to_fill.y -= 1
			_renew_herd(_herds[_to_fill.y])
		elif _to_fill.z > 0:
			_to_fill.z -= 1
			_spawn_fauna()
		else:
			_to_fill.w -= 1
			_spawn_bot(true)


func filling() -> bool:
	return _to_fill != Vector4i.ZERO


# --- popolazione --------------------------------------------------------------

func _register(c: SimCreature) -> SimCreature:
	c.id = _next_id
	_next_id = _next_id % 65000 + 1
	while creatures.has(_next_id):
		_next_id = _next_id % 65000 + 1
	c.health = c.stats.max_health(c.mass)
	c.energy = c.stats.max_energy()
	c.last_tier = Progression.tier_of(shown(c))
	c.pace *= float(rules.pace)
	c.stride = float(rules.stride) * (1.0 if c.kind == SimCreature.Kind.PLAYER else 0.5)
	c.stride_from = float(rules.start)
	c.reset_life(time)
	c.life.max_mass = shown(c)
	creatures[c.id] = c
	return c


## Massa mostrata al giocatore: continua a crescere da uno stadio all'altro.
func shown(c: SimCreature) -> float:
	return c.mass * world.scale


## Le creature attorno a chi sta per cambiare stadio, da ritrovare dall'altra parte ormai piccole.
func neighbours(c: SimCreature) -> Array:
	var near := []
	for o: SimCreature in grid.query(c.pos(), world.view_half(c.mass)):
		if o.alive and o.kind in [SimCreature.Kind.BOT, SimCreature.Kind.FAUNA] and o.mass < c.mass * 0.75:
			near.append({"bp": o.blueprint, "m": shown(o), "at": (o.pos() - c.pos()) / c.radius(), "a": o.motion.angle, "p": o.party})
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at.length_squared() < b.at.length_squared())
	return near.slice(0, 12)


## Porta in questo mondo un giocatore che ha compiuto la metamorfosi: conserva massa, ricompense e statistiche di vita.
## near: le creature che aveva attorno, nelle stesse posizioni e proporzioni.
func adopt(old: SimCreature, from: SimWorld, near: Array = []) -> SimCreature:
	var mass := maxf(from.shown(old) / world.scale, float(rules.start) * 0.6)
	var c := add_player(old.account, old.name, old.blueprint, old.level, old.party, mass)
	c.life = old.life
	c.born = time - (from.time - old.born)
	c.counters = old.counters
	c.pending_dna = old.pending_dna
	c.pending_xp = old.pending_xp
	c.match_dna = old.match_dna
	c.last_activity = time
	c.motion.angle = old.motion.angle
	c.protect_until = time + Catalog.num("ascend/protect_s")
	c.life.max_mass = maxf(c.life.max_mass, shown(c))
	for n: Dictionary in near:
		var o := spawn_custom(n.bp, maxf(float(n.m) / world.scale, 1.2), c.pos() + (n.at as Vector2) * c.radius(), SimCreature.Kind.FAUNA, AiBrain.Mode.FAUNA, "near_%d_%s" % [c.id, n.p])
		o.motion.angle = n.a
		o.pace *= 0.7
	return c


func add_player(account: String, display: String, bp: Dictionary, level: int, party: String = "", start_mass: float = -1.0) -> SimCreature:
	var c := SimCreature.new()
	c.kind = SimCreature.Kind.PLAYER
	c.account = account
	c.name = display
	c.level = level
	c.party = party
	c.set_blueprint(bp)
	c.mass = start_mass if start_mass > 0.0 else float(rules.start)
	_survey()
	c.motion.pos = spawn_point(party)
	c.motion.angle = rng.randf() * TAU
	c.protect_until = time + Catalog.num("combat/spawn_protection")
	_register(c)
	players += 1
	_people.append(c)
	_survey()
	return c


func remove_creature(id: int) -> void:
	var c: SimCreature = creatures.get(id)
	if c == null:
		return
	if c.kind == SimCreature.Kind.PLAYER:
		_leave(c)
	creatures.erase(id)


## Punto di ingresso: vicino ai compagni di party se presenti, altrimenti in una zona tranquilla non lontana dagli altri.
func spawn_point(party: String = "") -> Vector2:
	if party != "":
		for c in _people:
			if c.party == party and c.alive:
				var spread := Catalog.num("party/spawn_spread") * world.view
				return world.resolve(c.pos() + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(spread * 0.4, spread), 30.0)
	var best := Vector2.ZERO
	var best_score := -INF
	var a := _anchor()
	var reach := bubble(a.z)
	var fear := 900.0 * world.view
	for i in 14:
		var p := _around(Vector2(a.x, a.y), 0.0 if players == 0 else reach * 0.3, reach * (0.3 if players == 0 else 0.7), 40.0)
		var score := _welcoming(p) * 700.0 * world.view
		for c: SimCreature in creatures.values():
			if c.mass > float(rules.start) * 1.6:
				var d := c.pos().distance_to(p)
				var wide := fear + c.radius() * 4.0
				if d < wide:
					score -= (wide - d) * minf(c.mass / float(rules.start), 9.0)
		if score > best_score:
			best_score = score
			best = p
	return best


## Quanto è adatto un posto a chi comincia: acqua libera attorno, ambiente facile, cibo vicino.
func _welcoming(p: Vector2) -> float:
	var open := 0
	for k in 16:
		if world.is_open(p + Vector2.from_angle(k * 2.39996323) * (160.0 + 40.0 * k) * world.view, 40.0):
			open += 1
	var biome := world.biome_at(p)
	var score := open / 16.0 * 4.0 - (float(Catalog.biomes[biome].difficulty) - 1.0) * 0.8 + (1.0 if biome == world.main_biome else 0.0)
	var near := 1100.0 * world.view
	for h in world.hotspots:
		if h.kind == "rich":
			near = minf(near, p.distance_to(h.pos))
	return score + 1.5 * (1.0 - near / (1100.0 * world.view))


func random_open_pos(r: float, reach: float = 0.95) -> Vector2:
	var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * world.radius * reach
	return world.resolve(world.resolve(p, r), r)


## Raggio della zona viva attorno a un giocatore: quel che c'è oltre nasce quando ci si avvicina.
func bubble(mass: float) -> float:
	return minf(world.view_half(mass) * 2.3 + 900.0, world.radius)


## Raggio entro cui cresce il cibo.
func _pasture(mass: float) -> float:
	return minf(world.view_half(mass) * 1.25 + 700.0, world.radius)


## Un giocatore a caso, o il centro iniziale: x e y il posto, z la massa.
func _anchor() -> Vector3:
	if _people.is_empty():
		return Vector3(_focus.x, _focus.y, float(rules.start))
	var c := _people[rng.randi() % _people.size()]
	return Vector3(c.motion.pos.x, c.motion.pos.y, c.mass)


## Un giocatore se ne va: se era l'ultimo, la vita resta attorno al punto in cui si trovava.
func _leave(c: SimCreature) -> void:
	players -= 1
	_people.erase(c)
	_focus = c.pos()


## Quanto cibo serve, quali zone ricche sono a portata e quanti gruppi separati di giocatori ci sono.
func _survey() -> void:
	var spots := _people.map(func(c: SimCreature) -> Vector3: return Vector3(c.motion.pos.x, c.motion.pos.y, c.mass))
	if spots.is_empty():
		spots = [Vector3(_focus.x, _focus.y, float(rules.start))]
	var area := 0.0
	_groups = 0
	_spots.clear()
	for i in spots.size():
		var p := Vector2(spots[i].x, spots[i].y)
		var reach := _pasture(spots[i].z)
		var before := 0
		var inside := 0
		for k in 24:      # vicino al confine metà del pascolo è fuori: conta solo l'acqua che c'è
			if world.within(p + Vector2.from_angle(k * 2.39996323) * reach * sqrt((k + 0.5) / 24.0), 300.0 * world.view):
				inside += 1
		for k in i:
			if p.distance_to(Vector2(spots[k].x, spots[k].y)) < reach:
				before += 1
		area += PI * reach * reach * inside / 24.0 / (1.0 + before)
		_groups += 1 if before == 0 else 0
		for h in world.hotspots:
			if p.distance_to(h.pos) < reach and not _spots.has(h):
				_spots.append(h)
	food_target = mini(int(area * food_density * 1e-6), 9000)


## Un punto a caso nell'anello attorno a center. Ciò che cadrebbe oltre il confine si sorteggia di nuovo verso l'interno:
## riportarlo sul bordo ammucchierebbe tutto lì.
func _around(center: Vector2, lo: float, hi: float, r: float) -> Vector2:
	for i in 6:
		var p := center + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf_range(lo * lo, hi * hi))
		if world.within(p, r + 60.0 * world.view):
			return world.resolve(world.resolve(p, r), r)
	var inward := (-center).angle() + rng.randf_range(-1.0, 1.0)
	return world.resolve((center + Vector2.from_angle(inward) * rng.randf_range(lo, hi)).limit_length(world.radius * 0.96), r)


## Un punto libero vicino a center: se cade oltre il confine o dentro un sasso prova dalla parte opposta.
func scatter(center: Vector2, offset: Vector2, r: float) -> Vector2:
	for k: float in [1.0, -1.0, 0.4, -0.4]:
		if world.is_open(center + offset * k, r):
			return center + offset * k
	return world.resolve(center, r)


## Zona ricca verso cui migrare, tra quelle raggiungibili.
func near_hotspot(p: Vector2) -> Vector2:
	if not _spots.is_empty() and rng.randf() < 0.8:
		return _spots[rng.randi() % _spots.size()].pos
	return _around(p, 400.0, 1500.0 * world.view, 60.0)


func _renew_herd(herd: Dictionary) -> void:
	var kind: Dictionary = herd.kind
	var a := _anchor()
	var reach := bubble(a.z)
	herd["bp"] = CreatureGenerator.random(rng.randi(), rng.randi_range(int(kind.level[0]), int(kind.level[1])), kind.kinds[int(herd.i) % (kind.kinds as Array).size()], {}, int(kind.era))
	herd["stats"] = StatsCalculator.compute(herd.bp)
	herd["home"] = _around(Vector2(a.x, a.y), 300.0 if players == 0 else minf(world.view_half(a.z) * 1.2, reach * 0.7), reach, 60.0)
	herd["mass"] = rng.randf_range(kind.mass[0], kind.mass[1]) * swell(a.z)


## Concorrenti: ogni stadio mescola creature del proprio tempo, ritardatarie e giganti (stages.json, crowd).
func _spawn_bot(initial: bool = false) -> void:
	var pick := rng.randf()
	var group: Dictionary = rules.crowd[0]
	for g: Dictionary in rules.crowd:
		pick -= float(g.share)
		if pick <= 0.0:
			group = g
			break
	var era := int(group.era)
	var c := SimCreature.new()
	c.kind = SimCreature.Kind.BOT
	c.level = clampi(int(1 + absf(rng.randfn(0.0, 7.0)) * difficulty) + era * 6, 1, 40)
	var kinds: Array = group.get("kinds", [""])
	c.set_blueprint(CreatureGenerator.random(rng.randi(), c.level, kinds[rng.randi() % kinds.size()], {}, era))
	c.name = c.blueprint.name
	# Distribuzione di massa a coda lunga: molti piccoli, pochi dominanti.
	var a := _anchor()
	var grown := swell(a.z)
	c.limit = maxf(float(rules.bot_max), float(group.mass[0]) * 1.5) * grown
	c.mass = clampf(grown * float(group.mass[0]) * exp(absf(rng.randfn(0.0, float(group.mass[1]) * (1.0 if initial else 0.6)))), 1.5, c.limit)
	c.pace = float(group.get("pace", 1.0))
	c.motion.pos = _hidden_spawn(c.radius(), a)
	c.motion.angle = rng.randf() * TAU
	c.brain = AiBrain.new(rng, AiBrain.Mode.BOT, difficulty)
	if group.get("fierce", false):       # predatori: cercano prede invece di brucare
		c.brain.aggression = rng.randf_range(0.8, 1.0)
	_register(c)


func _spawn_fauna() -> void:
	var pick := rng.randf() * _herd_total
	var index := 0
	while index < _herds.size() - 1 and pick > float(_herds[index].w):
		pick -= float(_herds[index].w)
		index += 1
	var herd := _herds[index]
	var c := SimCreature.new()
	c.kind = SimCreature.Kind.FAUNA
	c.party = "herd_%d" % index
	c.set_blueprint(herd.bp, herd.stats)
	c.name = herd.bp.name
	c.pace = float(herd.kind.get("pace", 1.0))
	c.mass = float(herd.mass) * rng.randf_range(0.8, 1.25)
	c.motion.pos = world.resolve(herd.home + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0, 260 * world.view), 20.0)
	if _is_visible(c.motion.pos):
		c.motion.pos = _hidden_spawn(20.0)
	c.motion.angle = rng.randf() * TAU
	c.brain = AiBrain.new(rng, AiBrain.Mode.FAUNA, difficulty)
	c.brain.home = herd.home
	_register(c)


func spawn_custom(bp: Dictionary, mass: float, p: Vector2, kind: SimCreature.Kind, mode: AiBrain.Mode, party: String = "") -> SimCreature:
	var c := SimCreature.new()
	c.kind = kind
	c.party = party
	c.set_blueprint(bp)
	c.name = bp.name
	c.mass = mass
	c.motion.pos = world.resolve(p, c.radius())
	c.brain = AiBrain.new(rng, mode, difficulty)
	c.brain.home = p
	return _register(c)


func _is_visible(p: Vector2) -> bool:
	var margin := Catalog.num("world/despawn_visible_margin")
	for c: SimCreature in creatures.values():
		if c.kind == SimCreature.Kind.PLAYER:
			var near := maxf(margin, world.view_half(c.mass) + 300.0)
			if c.pos().distance_squared_to(p) < near * near:
				return true
	return false


func _hidden_spawn(r: float, a: Vector3 = Vector3.INF) -> Vector2:
	if a == Vector3.INF:
		a = _anchor()
	var center := Vector2(a.x, a.y)
	var reach := bubble(a.z)
	for i in 10:
		var p := _around(center, 0.0 if players == 0 else reach * 0.5, reach, r)
		if not _is_visible(p):
			return p
	return _around(center, reach * 0.85, reach * 1.1, r)


func _balance_population() -> void:
	_survey()
	var bots := 0
	var fauna := 0
	for c: SimCreature in creatures.values():
		if c.kind == SimCreature.Kind.BOT:
			bots += 1
		elif c.kind == SimCreature.Kind.FAUNA:
			fauna += 1
	var more := minf(1.0 + 0.6 * (_groups - 1), 3.0)      # chi gioca lontano dagli altri trova comunque un mondo vivo
	var want := maxi(int(bots_target * more) - players, bots_target / 3)
	if bots < want:
		_spawn_bot()
	elif bots > want:
		# Riduzione graduale: si ritira solo un bot lontano da tutti i giocatori.
		for c: SimCreature in creatures.values():
			if c.kind == SimCreature.Kind.BOT and c.far:
				remove_creature(c.id)
				break
	_fauna_due = clampi(int(fauna_target * more) - fauna, 0, 6)
	if players > 0:
		_follow_players()
	if rules.has("endless"):
		_match_rivals()
	if float(rules.ascend) > 0.0:
		# Anche gli altri giganti lasciano questo stadio, appena nessuno li guarda.
		for c: SimCreature in creatures.values():
			if c.kind == SimCreature.Kind.BOT and c.far and c.era() == world.stage and shown(c) > float(rules.ascend):
				remove_creature(c.id)
				break


## Nell'ultimo mare non c'è una taglia finale: prede e concorrenti crescono con chi hanno attorno, ma più piano di lui,
## così ogni passo avanti costa un po' di più senza fermarsi mai.
func swell(mass: float) -> float:
	var from := float(rules.get("endless", 0.0))
	return pow(mass / from, Catalog.num("mass/swell_exponent")) if from > 0.0 and mass > from else 1.0


## Una porzione: l'unità dei premi. Vale quanto un buon boccone per chi la riceve.
func portion(mass: float) -> float:
	var from := float(rules.get("endless", mass))
	return minf(mass, from) * swell(mass) * float(Catalog.events.portion)


## Chi supera tutti ha comunque pari peso attorno: pochi rivali che crescono insieme a lui e non si lasciano ingoiare.
func _match_rivals() -> void:
	var from := float(rules.endless)
	var range_: Array = Catalog.balance.mass.rival_mass
	var kept := {}
	for c: SimCreature in creatures.values():
		if c.rival_of == 0:
			continue
		var top: SimCreature = creatures.get(c.rival_of)
		if top == null or top.kind != SimCreature.Kind.PLAYER:
			if c.far:
				remove_creature(c.id)
			continue
		kept[c.rival_of] = int(kept.get(c.rival_of, 0)) + 1
		var goal := top.mass * c.rival_ratio
		if goal > c.mass:
			var cap := c.stats.max_health(c.mass)
			c.mass = minf(c.mass * (1.12 if c.far else 1.06), goal)
			c.health *= c.stats.max_health(c.mass) / cap
	for p in _people:
		if p.mass < from * 1.2 or int(kept.get(p.id, 0)) >= int(Catalog.num("mass/rivals")) or time < float(_rival_next.get(p.id, 0.0)):
			continue
		_rival_next[p.id] = time + Catalog.num("mass/rival_every_s")
		var kinds := ["hunter", "hunter", "tank", "drifter"]
		var bp := CreatureGenerator.random(rng.randi(), 30, kinds[rng.randi() % kinds.size()], {}, world.stage)
		var ratio := rng.randf_range(range_[0], range_[1])
		var at := Vector3(p.motion.pos.x, p.motion.pos.y, p.mass)
		var c := spawn_custom(bp, p.mass * ratio, _hidden_spawn(p.radius(), at), SimCreature.Kind.BOT, AiBrain.Mode.BOT)
		c.level = 30
		c.limit = INF
		c.rival_of = p.id
		c.rival_ratio = ratio
		c.mark = SimCreature.MARK_RIVAL
		c.stride = float(rules.stride)
		c.brain.aggression = rng.randf_range(0.7, 1.0)


# --- potenziamenti --------------------------------------------------------------

## Ogni tanto ne compare uno a portata di qualcuno, fuori dalla sua vista.
func _place_boosts() -> void:
	for id: int in _boost_ids.keys():
		if foods.alive[id] == 0 or Catalog.foods[Catalog.food_ids[foods.type[id]]].kind != "boost":
			_boost_ids.erase(id)
	if _people.is_empty() or time < _boost_next:
		return
	var b: Dictionary = Catalog.boosts
	_boost_next = time + rng.randf_range(b.every_s[0], b.every_s[1]) / _people.size()
	var a := _anchor()
	var here := Vector2(a.x, a.y)
	var reach := _pasture(a.z)
	var near := 0
	for id: int in _boost_ids:
		if foods.pos[id].distance_to(here) < reach:
			near += 1
	if near < int(b.near):
		for i in 6:
			var p := _around(here, world.view_half(a.z) * 0.8, reach, 40.0)
			if not _in_sight(p) and world.is_open(p, 40.0):
				add_boost(p)
				return


func add_boost(p: Vector2, id: String = "") -> void:
	if id == "":
		var total := 0.0
		for k: String in Catalog.boosts:
			if Catalog.boosts[k] is Dictionary:
				total += float(Catalog.boosts[k].weight)
		var pick := rng.randf() * total
		for k: String in Catalog.boosts:
			if Catalog.boosts[k] is Dictionary:
				id = k
				pick -= float(Catalog.boosts[k].weight)
				if pick <= 0.0:
					break
	var at := add_food(p, id)
	if at >= 0:
		_boost_ids[at] = true


func _take_boost(c: SimCreature, id: int) -> void:
	var kind := Catalog.food_ids[foods.type[id]]
	var food: Dictionary = Catalog.foods[kind]
	var def: Dictionary = Catalog.boosts[kind]
	eaten[id] = c.id
	foods.remove(id)
	c.last_activity = time
	c.energy = minf(c.energy + float(food.energy), c.stats.max_energy())
	c.count("boosts_taken")
	gain_dna(c, float(food.dna))
	gain_xp(c, float(food.xp))
	if float(def.s) > 0.0:
		c.boosts[kind] = maxf(float(c.boosts.get(kind, 0.0)), time) + float(def.s)      # due uguali si sommano
	match kind:
		"feast":
			var best := "algae"
			var most := 0.0
			for f: String in ["algae", "remains", "detritus"]:
				var eff := food_efficiency(c, Catalog.foods[f].kind)
				if eff > most:
					most = eff
					best = f
			var half := world.view_half(c.mass)
			for i in int(def.amount):
				add_food(scatter(c.pos(), Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(c.radius() * 1.4, half * 0.62), 12.0), best)
		"wave":
			var half := world.view_half(c.mass) * float(def.reach)
			for o: SimCreature in grid.query(c.pos(), half):
				if o != c and o.alive and not o.docked and not (c.party != "" and o.party == c.party):
					var away := o.pos() - c.pos()
					if away.length() < half:
						o.motion.vel += away.normalized() * float(def.push) * minf(world.sight_scale(c.mass), 2.0)
						_slow(o, float(def.slow), float(def.slow_s))
	out.append({"t": "boost", "id": c.id, "k": kind, "s": maxf(float(c.boosts.get(kind, 0.0)) - time, 0.0), "p": c.pos(), "r": world.view_half(c.mass) * float(def.get("reach", 0.3))})


## Calamita: ciò che si può mangiare vola verso la bocca da tutto intorno.
func _pull(c: SimCreature) -> void:
	var def: Dictionary = Catalog.boosts.magnet
	var reach := world.view_half(c.mass) * float(def.reach)
	var taken := 0
	for id in foods.ids_near(c.pos(), reach):
		if foods.pos[id].distance_squared_to(c.pos()) > reach * reach:
			continue
		var food: Dictionary = Catalog.foods[Catalog.food_ids[foods.type[id]]]
		if food.kind == "boost":
			_take_boost(c, id)
		else:
			var eff := maxf(food_efficiency(c, food.kind), 0.35)      # la calamita rende utile anche ciò che di solito si scarta
			_consume(c, id, food, eff)
		taken += 1
		if taken >= int(def.per_tick):
			return


## Punti doppi: per il potenziamento o perché si è dentro un banchetto.
func _times(c: SimCreature) -> float:
	return float(Catalog.boosts.double.times) if c.boosted("double", time) or (c.kind == SimCreature.Kind.PLAYER and events.doubles(c.pos())) else 1.0


## Premio di un evento o di un gioco: punti in proporzione a chi li riceve, più DNA ed esperienza.
func prize(c: SimCreature, portions: float, dna: float = 0.0, xp: float = 0.0) -> float:
	var gain := portion(c.mass) * portions
	var cap := c.stats.max_health(c.mass)
	c.mass += gain
	c.health *= c.stats.max_health(c.mass) / cap
	gain_dna(c, dna)
	gain_xp(c, xp)
	return gain * world.scale


## Un branco rimasto troppo indietro si rinnova più avanti, lungo il cammino dei giocatori.
func _check_herd(herd: Dictionary) -> void:
	if herd.has("home") and _lost(herd.home, 1.25):
		_renew_herd(herd)


## Fuori dalla portata di tutti i giocatori. slack: quante volte il raggio della zona viva.
func _lost(p: Vector2, slack: float) -> bool:
	for c in _people:
		var limit := bubble(c.mass) * slack
		if c.motion.pos.distance_squared_to(p) < limit * limit:
			return false
	return not _people.is_empty()


## Chi resta troppo lontano da tutti i giocatori ricompare lungo il loro cammino; il cibo irraggiungibile si dissolve.
func _follow_players() -> void:
	for i in mini(foods.pos.size(), 260):
		var id := rng.randi() % foods.pos.size()
		if foods.alive[id] == 0:
			continue
		var gone := true
		for c in _people:
			var limit := _pasture(c.mass) * 1.3
			if c.motion.pos.distance_squared_to(foods.pos[id]) < limit * limit:
				gone = false
				break
		if gone:
			foods.remove(id)
	for c: SimCreature in creatures.values():
		if not c.far or not _lost(c.pos(), 1.3):
			continue
		if c.kind == SimCreature.Kind.FAUNA:
			remove_creature(c.id)
		elif c.kind == SimCreature.Kind.BOT:
			c.motion.pos = _hidden_spawn(c.radius())
			c.motion.vel = Vector2.ZERO
			c.brain.home = Vector2.ZERO


# --- cibo ---------------------------------------------------------------------

## Una chiazza di alimenti dello stesso tipo, dove c'è qualcuno che può mangiarla ma non la vede spuntare.
func _spawn_food() -> void:
	var a := _anchor()
	var p: Vector2
	if not _spots.is_empty() and rng.randf() < minf(_spots.size() * 0.14, 0.45):
		var total := 0.0
		for h in _spots:
			total += h.w
		var pick := rng.randf() * total
		var spot := _spots[0]
		for h in _spots:
			pick -= h.w
			if pick <= 0.0:
				spot = h
				break
		p = spot.pos + Vector2(rng.randfn(), rng.randfn()) * float(spot.r) * 0.5
		if spot.kind == "hidden" and rng.randf() < 0.1:
			if not _in_sight(p) and world.is_open(p, 12.0):
				add_food(p, rules.rare)
			return
	else:
		p = _around(Vector2(a.x, a.y), 0.0, _pasture(a.z), 12.0)
	if _in_sight(p):
		return
	# Le acque di confine sono povere: spingersi contro il bordo non conviene a nessuno.
	var shore := (world.radius - p.length()) / (900.0 * world.view)
	if shore < 0.15 or rng.randf() > shore + 0.1:
		return
	var biome: Dictionary = Catalog.biomes[world.biome_at(p)]
	if rng.randf() > float(biome.density):
		return
	var roll := rng.randf()
	var type := "algae"
	for id: String in biome.food:
		roll -= float(biome.food[id])
		if roll <= 0.0:
			type = id
			break
	var many := 1 if Catalog.foods[type].rare else rng.randi_range(2, 6)
	for i in many:
		var q := p + Vector2(rng.randfn(), rng.randfn()) * (58.0 * world.view if i > 0 else 0.0)
		if world.is_open(q, 12.0) and (i == 0 or not _in_sight(q)):
			add_food(q, type)


## Dentro l'inquadratura di qualcuno (l'altezza segue gli schermi più quadrati).
func _in_sight(p: Vector2) -> bool:
	for c in _people:
		var half := world.view_half(c.mass) + 60.0
		if absf(p.x - c.motion.pos.x) < half and absf(p.y - c.motion.pos.y) < half * 0.76:
			return true
	return false


## Gli alimenti di base cambiano aspetto e sostanza con lo stadio: alghe → posidonia, resti → carne.
func add_food(p: Vector2, id: String, amount: float = 1.0) -> int:
	id = rules.swap.get(id, id)
	return foods.add(p, Catalog.food_ids.find(id), amount)


func _feed(c: SimCreature) -> void:
	var scale := c.stats.body_scale(c.mass)
	var mouth := c.pos() + (c.stats.mouth_offset * scale).rotated(c.motion.angle)
	var reach := c.radius() * 0.5 * c.stats.filter_radius * (1.0 + c.stats.reach * 0.6) + 9.0
	var ate := 0
	var far2 := (reach + Catalog.food_reach) * (reach + Catalog.food_reach)
	for id in foods.ids_near(mouth, reach + Catalog.food_reach):
		var d2 := foods.pos[id].distance_squared_to(mouth)
		if d2 > far2:
			continue
		var r := reach + Catalog.food_radius[foods.type[id]]
		if d2 > r * r:
			continue
		var food: Dictionary = Catalog.foods[Catalog.food_ids[foods.type[id]]]
		if food.kind == "boost":
			if c.kind == SimCreature.Kind.PLAYER:
				_take_boost(c, id)
			continue
		var eff := food_efficiency(c, food.kind)
		if eff < 0.05:
			continue
		_consume(c, id, food, eff)
		ate += 1
		if ate >= 5:
			break


static func food_efficiency(c: SimCreature, kind: String) -> float:
	return food_efficiency_of(c.stats, kind)


static func food_efficiency_of(stats: CreatureStats, kind: String) -> float:
	return 1.0 if kind == "any" else float(stats.diet.get(kind, 0.0))


func _consume(c: SimCreature, id: int, food: Dictionary, eff: float) -> void:
	var amount := foods.value[id]
	eaten[id] = c.id
	foods.remove(id)
	add_mass(c, float(food.mass) * amount * eff * (_times(c) if c.kind == SimCreature.Kind.PLAYER else 1.0))
	c.energy = minf(c.energy + float(food.energy) * lerpf(0.5, 1.0, minf(eff, 1.0)), c.stats.max_energy())
	if c.kind != SimCreature.Kind.PLAYER:
		return
	c.last_activity = time
	c.count("food_eaten")
	c.count(food.stat)
	c.life.food += 1
	events.ate(c)
	gain_dna(c, float(food.dna))
	gain_xp(c, float(food.xp))
	if _active_party(c) > 1:
		c.count("party_food")


func add_mass(c: SimCreature, amount: float) -> void:
	var cap := c.stats.max_health(c.mass)
	if c.kind == SimCreature.Kind.BOT and c.mass > maxf(c.limit, float(rules.bot_max)):
		amount *= 0.12      # nessun concorrente cresce all'infinito
	amount *= float(rules.gain) * swell(c.mass)
	c.mass += amount / (1.0 + minf(c.mass, float(rules.get("endless", INF))) / Catalog.num("mass/gain_falloff"))
	c.health *= c.stats.max_health(c.mass) / cap      # crescere non fa perdere vita in proporzione


## Preda mangiata al primo morso: un giocatore prende tutti i suoi punti, senza sconti.
func _take_all(c: SimCreature, prey: SimCreature) -> void:
	var cap := c.stats.max_health(c.mass)
	c.mass += prey.mass * _times(c)
	c.health *= c.stats.max_health(c.mass) / cap


# --- ricompense ---------------------------------------------------------------

func gain_dna(c: SimCreature, amount: float) -> void:
	if not rewards_enabled or c.kind != SimCreature.Kind.PLAYER:
		return
	var e: Dictionary = Catalog.balance.economy
	if c.match_dna > float(e.match_dna_soft_cap):
		amount *= float(e.match_dna_over_cap_factor)
	c.match_dna += amount
	c.pending_dna += amount
	c.life.dna += amount


func gain_xp(c: SimCreature, amount: float) -> void:
	if not rewards_enabled or c.kind != SimCreature.Kind.PLAYER:
		return
	var members := _active_party(c)
	var bonus := float(Catalog.balance.party.xp_bonus.get(str(members), 0.0))
	var total := amount * (1.0 + bonus)
	c.pending_xp += total
	c.life.xp += total
	if bonus > 0.0:
		c.count("party_xp", total)
		c.life.party_xp += amount * bonus


## Membri del party realmente attivi e vicini, incluso c. Chi è inattivo non conta e non riceve bonus.
func _active_party(c: SimCreature) -> int:
	if c.party == "" or c.kind != SimCreature.Kind.PLAYER:
		return 1
	var p: Dictionary = Catalog.balance.party
	var window := float(p.activity_window_s)
	if time - c.last_activity > window:
		return 1
	var n := 1
	for o: SimCreature in creatures.values():
		if o != c and o.kind == SimCreature.Kind.PLAYER and o.party == c.party and o.alive and not o.docked \
				and time - o.last_activity <= window and o.pos().distance_to(c.pos()) < float(p.active_range):
			n += 1
	return mini(n, int(p.max_members))


func _reward_kill(killer: SimCreature, victim: SimCreature) -> void:
	if victim.party != "" and victim.party == killer.party:
		return
	var e: Dictionary = Catalog.balance.economy
	var ratio := victim.mass / maxf(killer.mass, 1.0)
	var band: Array = e.kill_dna.equal
	if ratio < float(e.kill_small_ratio):
		band = e.kill_dna.small
	elif ratio > float(e.kill_large_ratio):
		band = e.kill_dna.larger
	var dna := rng.randf_range(band[0], band[1])
	var xp := 8.0 + 22.0 * minf(sqrt(ratio), 2.5)
	if victim.kind == SimCreature.Kind.FAUNA:
		dna *= 0.4
		xp *= 0.4
	if victim.kind == SimCreature.Kind.BOSS:
		dna = float(Catalog.events.types.predator.dna)
		xp = float(Catalog.events.types.predator.xp)
	# Anti-farm: eliminazioni ripetute dello stesso account rendono molto meno.
	var key := victim.account if victim.account != "" else "bot_%d" % victim.id
	if time - float(killer.recent_kills.get(key, -INF)) < float(e.repeat_kill_window_s):
		dna *= float(e.repeat_kill_factor)
		xp *= float(e.repeat_kill_factor)
	killer.recent_kills[key] = time
	gain_dna(killer, dna)
	gain_xp(killer, xp)
	killer.count("kills")
	if victim.era() >= 3:
		killer.count("fish_eaten")
	killer.life.kills += 1
	killer.last_activity = time


# --- combattimento ------------------------------------------------------------

func hostile(a: SimCreature, b: SimCreature) -> bool:
	if a == b or not a.alive or not b.alive or a.docked or b.docked:
		return false
	if a.ascend_at >= 0.0 or b.ascend_at >= 0.0:
		return false      # durante la metamorfosi non si tocca nessuno
	if a.party != "" and a.party == b.party:
		return friendly_fire
	if (a.mark | b.mark) & SimCreature.MARK_GOLD and a.kind != SimCreature.Kind.PLAYER and b.kind != SimCreature.Kind.PLAYER:
		return false      # il pesce d'oro è in palio solo per chi gioca
	return time >= a.protect_until and time >= b.protect_until


func try_attack(c: SimCreature) -> bool:
	if not _pay(c, "bite"):
		return false
	c.attack_until = time + 0.38
	c.protect_until = minf(c.protect_until, time)
	c.motion.vel += Vector2.from_angle(c.motion.angle) * Catalog.num("combat/bite_lunge") * minf(c.stats.speed, 1.2) * minf(world.sight_scale(c.mass), 1.7)
	out.append({"t": "fx", "k": "bite", "id": c.id, "p": c.pos()})
	return true


func _pay(c: SimCreature, ability: String) -> bool:
	if not c.alive or c.docked or time < c.stun_until or time < float(c.cooldowns.get(ability, 0.0)):
		return false
	var def: Dictionary = Catalog.abilities[ability]
	if c.energy < float(def.energy):
		return false
	c.energy -= float(def.energy)
	c.cooldowns[ability] = time + float(def.cooldown)
	return true


func try_ability(c: SimCreature, slot: int) -> bool:
	if slot < 0 or slot >= c.stats.abilities.size():
		return false
	var id := c.stats.abilities[slot]
	if not _pay(c, id):
		return false
	var def: Dictionary = Catalog.abilities[id]
	var p := c.pos()
	var r := c.radius()
	c.count("abilities_used")
	c.last_activity = time
	match id:
		"jet":
			c.motion.vel += Vector2.from_angle(c.motion.angle) * float(def.impulse)
		"fortify":
			c.fortify_until = time + float(def.duration)
		"surge":
			c.surge_until = time + float(def.duration)
		"grab":
			var best: SimCreature = null
			var best_d := float(def.range) + r
			for o: SimCreature in grid.query(p, best_d + 160.0):
				if hostile(c, o) and absf(angle_difference((o.pos() - p).angle(), c.motion.angle)) < 0.9:
					var d := o.pos().distance_to(p) - o.radius()
					if d < best_d:
						best_d = d
						best = o
			if best:
				best.motion.vel += (p - best.pos()).normalized() * float(def.pull) * clampf(c.mass / best.mass, 0.3, 1.3)
				_slow(best, float(def.slow), float(def.duration))
				damage(c, best, 4.0 * c.stats.attack_power(c.mass))
		"shock":
			for o: SimCreature in grid.query(p, float(def.range) + r + 160.0):
				if hostile(c, o) and o.pos().distance_to(p) < float(def.range) + r + o.radius():
					o.stun_until = time + float(def.stun) * (1.0 - o.stats.resist)
					damage(c, o, float(def.damage) * pow(CreatureStats.heft(c.mass) / 10.0, 0.3) * (1.0 - 0.4 * o.stats.resist))
		"cloud":
			clouds.append({"pos": p, "r": float(def.range) + r, "until": time + float(def.duration), "slow": float(def.slow), "owner": c.id})
		"heal":
			for o: SimCreature in grid.query(p, float(def.range) + r):
				if o == c or (c.party != "" and o.party == c.party):
					var cap := o.stats.max_health(o.mass)
					o.health = minf(o.health + cap * float(def.fraction) * (1.0 + c.stats.support), cap)
	c.protect_until = minf(c.protect_until, time)
	out.append({"t": "fx", "k": id, "id": c.id, "p": p, "r": r})
	return true


func _slow(c: SimCreature, amount: float, duration: float) -> void:
	c.slow_amount = maxf(amount * (1.0 - c.stats.resist), c.slow_amount if time < c.slow_until else 0.0)
	c.slow_until = maxf(c.slow_until, time + duration)


## Danno grezzo da a verso b, applicando difesa del settore colpito e limiti anti-eliminazione istantanea.
func damage(a: SimCreature, b: SimCreature, raw: float, origin: Vector2 = Vector2.INF) -> float:
	var cb: Dictionary = Catalog.balance.combat
	var from := origin if origin != Vector2.INF else a.pos()
	var sector := StatsCalculator.sector_of((from - b.pos()).rotated(-b.motion.angle))
	var guard := b.stats.sector_defense[sector]
	if time < b.fortify_until:
		guard = maxf(guard, 0.0) + float(Catalog.abilities.fortify.defense) * (1.0 - maxf(guard, 0.0))
	var amount := raw * (1.0 - clampf(guard, -0.3, 0.88))
	var cap := b.stats.max_health(b.mass)
	if b.boosted("shield", time):
		out.append({"t": "fx", "k": "block", "id": b.id, "p": from.lerp(b.pos(), 0.5), "a": a.id})
		return 0.0
	var tiny := a.mass > b.mass * float(rules.swallow_ratio)
	if tiny and b.kind != SimCreature.Kind.PLAYER and b.kind != SimCreature.Kind.BOSS:
		amount = cap                  # chi è tanto più piccolo cade al primo morso
	else:
		amount = minf(amount, cap * (0.5 if tiny and a.stats.diet.meat > 0.3 else float(cb.max_hit_fraction)))
	b.one_blow = a.id if b.damagers.is_empty() and amount >= b.health else 0
	b.health -= amount
	b.last_combat = time
	a.last_combat = time
	if a.kind == SimCreature.Kind.PLAYER:
		a.last_activity = time
	var rec: Array = b.damagers.get(a.id, [0.0, time])
	b.damagers[a.id] = [float(rec[0]) + amount, time]
	if b.brain:
		b.brain.on_hurt(a.id, time)
	if a.stats.drain > 0.0:
		a.health = minf(a.health + amount * a.stats.drain, a.stats.max_health(a.mass))
	if a.stats.slow > 0.0:
		_slow(b, a.stats.slow, 1.2)
	out.append({"t": "fx", "k": "hit", "id": b.id, "p": from.lerp(b.pos(), 0.5), "v": roundi(amount), "a": a.id})
	return amount


func _contacts(c: SimCreature) -> void:
	# Ogni coppia è valutata una volta sola, dalla più grande: così si cerca entro il doppio del proprio
	# ingombro e non entro quello del gigante più grosso del mondo.
	var p := c.motion.pos
	var ra := c.girth
	var sa := c.stats.body_scale(c.mass)
	for o: SimCreature in grid.query(p, ra * 2.0 + 40.0):
		var rb := o.girth
		if rb > ra or (rb == ra and o.id <= c.id) or not o.alive or o.docked:
			continue
		var delta := o.motion.pos - p
		var reach := ra + rb + 40.0
		if delta.length_squared() > reach * reach:
			continue
		var sb := o.stats.body_scale(o.mass)
		var hit := _overlap(c, sa, o, sb)
		if hit.x > 0.0:
			var n := delta.normalized() if delta.length_squared() > 1.0 else Vector2.RIGHT
			var share := o.mass / (c.mass + o.mass)
			var push := minf(hit.x, 14.0) * 0.45
			if not c.docked:
				c.motion.pos = world.resolve(c.motion.pos - n * push * share, c.radius() * 0.72)
			o.motion.pos = world.resolve(o.motion.pos + n * push * (1.0 - share), o.radius() * 0.72)
		if hostile(c, o):
			_strike(c, sa, o, sb, hit.x > 0.0)
			if o.alive and c.alive:
				_strike(o, sb, c, sa, hit.x > 0.0)


func _overlap(a: SimCreature, sa: float, b: SimCreature, sb: float) -> Vector2:
	var best := -INF
	var ha := _hits(a, sa)
	var hb := _hits(b, sb)
	var ra := a.stats.hit_radii
	var rb := b.stats.hit_radii
	var delta := a.motion.pos - b.motion.pos
	for i in ha.size():
		var pa := delta + ha[i]
		var r1 := ra[i] * sa
		for k in hb.size():
			best = maxf(best, r1 + rb[k] * sb - pa.distance_to(hb[k]))
	return Vector2(best, 0.0)


## Cerchi del corpo ruotati e in scala, calcolati una volta per tick.
func _hits(c: SimCreature, s: float) -> PackedVector2Array:
	if c.hits_tick != tick_count:
		c.hits_tick = tick_count
		c.hits = Transform2D(c.motion.angle, Vector2(s, s), 0.0, Vector2.ZERO) * PackedVector2Array(c.stats.hit_centers)
	return c.hits


func _distance_to_body(p: Vector2, b: SimCreature, sb: float) -> float:
	var best := INF
	var hb := _hits(b, sb)
	var rb := b.stats.hit_radii
	var q := p - b.motion.pos
	for k in hb.size():
		best = minf(best, q.distance_to(hb[k]) - rb[k] * sb)
	return best


func _strike(a: SimCreature, sa: float, b: SimCreature, sb: float, touching: bool) -> void:
	if time < a.contact_ready or time < a.stun_until:
		return
	var cb: Dictionary = Catalog.balance.combat
	var attacking := time < a.attack_until
	var total := 0.0
	var origin := a.pos()
	var mouth := a.pos() + (a.stats.mouth_offset * sa).rotated(a.motion.angle)
	if _can_swallow(a, b) and _distance_to_body(mouth, b, sb) < a.radius() * (0.5 + 0.4 * a.stats.reach) + 5.0:
		a.contact_ready = time + 0.14
		_swallow(a, b)
		return
	var bite_reach := a.radius() * (0.32 + 0.4 * a.stats.reach) * (float(cb.bite_range) if attacking else 0.8)
	if _distance_to_body(mouth, b, sb) < bite_reach and (attacking or a.stats.diet.meat > 0.3):
		var ratio := clampf(pow(a.mass / b.mass, 0.35), float(cb.mass_ratio_min), float(cb.mass_ratio_max))
		total += float(cb.bite_damage) * a.stats.attack_power(a.mass) * ratio * (1.0 if attacking else 0.5)
		origin = mouth
	# Armi posizionali: contano solo se la punta raggiunge davvero il bersaglio.
	for w in a.stats.weapons:
		var tip: Vector2 = a.pos() + ((w.pos + w.dir * w.reach) * sa).rotated(a.motion.angle)
		if _distance_to_body(tip, b, sb) < 6.0 + a.radius() * 0.12:
			var closing := maxf((a.motion.vel - b.motion.vel).dot((w.dir as Vector2).rotated(a.motion.angle)), 0.0)
			total += float(w.dmg) * 7.0 * pow(CreatureStats.heft(a.mass) / 10.0, 0.34) * (0.55 + minf(closing / 220.0, 1.4))
			origin = tip
	if total <= 0.0:
		return
	a.contact_ready = time + float(cb.contact_interval)
	damage(a, b, total, origin)
	# Difese attive: aculei e spine restituiscono parte del danno a chi le tocca.
	if touching or attacking:
		var sector := StatsCalculator.sector_of((origin - b.pos()).rotated(-b.motion.angle))
		var reflect := b.stats.sector_reflect[sector]
		if reflect > 0.02 and a.alive:
			var back := reflect * (float(cb.spike_reflect) * total + 5.0 * pow(CreatureStats.heft(b.mass) / 10.0, 0.34))
			a.health -= minf(back, a.stats.max_health(a.mass) * 0.2)
			a.damagers[b.id] = [float((a.damagers.get(b.id, [0.0, time]) as Array)[0]) + back, time]
			out.append({"t": "fx", "k": "hit", "id": a.id, "p": origin, "v": roundi(back), "a": b.id})


## Boccone unico: preda molto più piccola e bocca adatta alla carne. Chi è minuscolo finisce in qualunque bocca.
## Un giocatore può essere mangiato in un colpo solo da un altro giocatore, mai da un animale del gioco.
func _can_swallow(a: SimCreature, b: SimCreature) -> bool:
	if (b.kind == SimCreature.Kind.PLAYER and a.kind != SimCreature.Kind.PLAYER) or b.kind == SimCreature.Kind.BOSS or time < b.fortify_until or b.boosted("shield", time):
		return false
	if b.mark & SimCreature.MARK_GOLD:
		return a.kind == SimCreature.Kind.PLAYER      # si prende con qualunque bocca
	return a.mass > b.mass * (float(rules.swallow_ratio) if float(a.stats.diet.meat) > 0.3 else 12.0)


func _swallow(a: SimCreature, b: SimCreature) -> void:
	b.alive = false
	if a.kind == SimCreature.Kind.PLAYER:
		_take_all(a, b)
	else:
		add_mass(a, minf(b.mass * Catalog.num("mass/remains_fraction") * clampf(float(a.stats.diet.meat), 0.45, 1.4), a.mass * float(rules.meal_max)))
	a.energy = minf(a.energy + 9.0, a.stats.max_energy())
	if a.kind == SimCreature.Kind.PLAYER:
		a.last_activity = time
		a.count("swallowed")
		a.count("food_eaten")
		a.count("meat_eaten")
		a.life.food += 1
		events.ate(a)
		events.caught(a, b)
		if b.kind == SimCreature.Kind.FAUNA:
			if b.era() >= 3:
				a.count("fish_eaten")
			gain_dna(a, Catalog.num("combat/swallow_dna"))
			gain_xp(a, Catalog.num("combat/swallow_xp"))
		else:
			_reward_kill(a, b)
	out.append({"t": "death", "id": b.id, "p": b.pos(), "by": a.id, "name": b.name, "killer": a.name, "cause": "swallow", "m": b.mass if a.kind == SimCreature.Kind.PLAYER else 0.0})
	if b.kind == SimCreature.Kind.PLAYER:
		_leave(b)
		b.count_max("best_life_s", time - b.born)
	creatures.erase(b.id)


func _die(c: SimCreature, cause: String) -> void:
	c.alive = false
	var killer: SimCreature = null
	var best := 0.0
	var window := Catalog.num("combat/assist_window")
	for id: int in c.damagers:
		var rec: Array = c.damagers[id]
		var o: SimCreature = creatures.get(id)
		if o and time - float(rec[1]) < window and float(rec[0]) > best:
			best = rec[0]
			killer = o
	if killer:
		events.caught(killer, c)
		_reward_kill(killer, c)
		if c.kind == SimCreature.Kind.BOSS:
			_reward_boss(c)
	# I resti restano nel mondo: la massa torna all'ecosistema. Abbattuto al primo colpo: va tutto a chi l'ha colpito.
	var whole := killer != null and killer.kind == SimCreature.Kind.PLAYER and killer.alive and c.one_blow == killer.id
	if whole:
		_take_all(killer, c)
	var pieces := clampi(int(2.0 + sqrt(c.mass) * 0.9), 2, 16) if not whole else 0
	var worth := c.mass * Catalog.num("mass/remains_fraction") / (pieces * float(Catalog.foods.remains.mass))
	for i in pieces:
		add_food(scatter(c.pos(), Vector2.from_angle(rng.randf() * TAU) * c.radius() * rng.randf_range(0.1, 1.3), 10.0), "remains", maxf(worth, 0.4))
	out.append({"t": "death", "m": c.mass if whole else 0.0, "id": c.id, "p": c.pos(), "by": killer.id if killer else 0, "name": c.name, "killer": ("boss" if killer.kind == SimCreature.Kind.BOSS else killer.name) if killer else "", "cause": cause})
	if c.kind == SimCreature.Kind.PLAYER:
		_leave(c)
		c.count_max("best_life_s", time - c.born)
	creatures.erase(c.id)


## Contributo minimo richiesto: niente ricompense per presenza simbolica.
func _reward_boss(boss: SimCreature) -> void:
	var total := 0.0
	for id: int in boss.damagers:
		total += float(boss.damagers[id][0])
	var def: Dictionary = Catalog.events.types.predator
	for id: int in boss.damagers:
		var o: SimCreature = creatures.get(id)
		var share := float(boss.damagers[id][0]) / maxf(total, 1.0)
		if o and o.kind == SimCreature.Kind.PLAYER and share >= 0.08:
			gain_dna(o, float(def.dna) * share)
			gain_xp(o, float(def.xp) * (0.4 + 0.6 * share))
			if _active_party(o) > 1:
				o.count("party_boss")


# --- camere evolutive ---------------------------------------------------------

func begin_dock(c: SimCreature) -> String:
	if world.chamber_at(c.pos()) < 0:
		return "ERR_DOCK_ZONE"
	if c.ascend_at >= 0.0:
		return "ERR_DOCK_ASCEND"
	if time - c.last_combat < Catalog.num("combat/combat_timer"):
		return "ERR_DOCK_COMBAT"
	c.dock_progress = 0.0
	return ""


func undock(c: SimCreature) -> void:
	c.docked = false
	c.dock_progress = -1.0
	c.protect_until = time + Catalog.num("chamber/leave_protection_s")


func evolve(c: SimCreature, bp: Dictionary) -> void:
	c.set_blueprint(bp)
	c.health = minf(c.health, c.stats.max_health(c.mass))
	c.cooldowns.clear()
	c.count("evolutions")
	gain_xp(c, 40.0)
	out.append({"t": "evolve", "id": c.id, "p": c.pos()})


# --- ciclo principale ---------------------------------------------------------

func tick(dt: float) -> void:
	time += dt
	tick_count += 1
	eaten.clear()
	grid.clear()
	var list: Array = creatures.values()
	var watchers := PackedVector3Array()      # posizione e quadrato della vista di ogni giocatore
	_people.clear()
	for c: SimCreature in list:
		grid.insert(c.motion.pos, c)
		c.girth = c.stats.bound * c.stats.body_scale(c.mass)
		if c.kind == SimCreature.Kind.PLAYER:
			var sight := maxf(1200.0, world.view_half(c.mass) + 330.0)
			watchers.append(Vector3(c.motion.pos.x, c.motion.pos.y, sight * sight))
			_people.append(c)
	# LOD di simulazione: gli organismi lontani avanzano solo ogni tanto, a turno e con un passo più lungo.
	var every := _every
	var due: Array[SimCreature] = []
	for c: SimCreature in list:
		if c.brain and (tick_count + c.id) % 10 == 0:
			c.far = _far_from(watchers, c.motion.pos)
		if not c.far or (tick_count + c.id) % every == 0:
			due.append(c)
	var t0 := Time.get_ticks_usec()
	for c in due:
		if c.brain:
			c.brain.update(self, c, dt * every if c.far else dt)
	ai_time_us = Time.get_ticks_usec() - t0
	var t1 := Time.get_ticks_usec()
	for c in due:
		if c.brain:
			step_motion(c, c.dir, c.want_sprint, dt * every if c.far else dt)
	var t2 := Time.get_ticks_usec()
	for c in due:
		if c.alive and not c.docked:
			_feed(c)
			if c.kind == SimCreature.Kind.PLAYER and c.boosted("magnet", time):
				_pull(c)
	var t3 := Time.get_ticks_usec()
	for c in due:
		if c.alive and not c.far:
			_contacts(c)
	var t4 := Time.get_ticks_usec()
	for c in due:
		if c.alive:
			_vitals(c, dt * every if c.far else dt)
	var t5 := Time.get_ticks_usec()
	timings = PackedInt32Array([ai_time_us, t2 - t1, t3 - t2, t4 - t3, t5 - t4])
	_update_clouds()
	events.update(dt)
	for i in 4:
		if foods.count < food_target:
			_spawn_food()
	# Il lavoro di popolazione è sparso su più tick: tutto insieme si sentirebbe come uno scatto.
	if filling():
		fill(3000)
	elif tick_count % 20 == 0:
		_balance_population()
		_place_boosts()
	elif _fauna_due > 0 and tick_count % 3 == 0:
		_fauna_due -= 1
		_spawn_fauna()
	elif players > 0 and fauna_target > 0 and tick_count % 2 == 0:
		_check_herd(_herds[tick_count / 2 % _herds.size()])


func _far_from(watchers: PackedVector3Array, p: Vector2) -> bool:
	for w in watchers:
		if (w.x - p.x) * (w.x - p.x) + (w.y - p.y) * (w.y - p.y) < w.z:
			return false
	return true


## Un passo di moto con contabilità dell'energia. Usato anche per gli input dei giocatori.
func step_motion(c: SimCreature, dir: Vector2, sprint: bool, dt: float) -> void:
	if not c.alive or c.docked:
		return
	c.sprinting = sprint and dir.length() > 0.1 and c.energy > (2.0 if c.sprinting else 12.0)
	if c.sprinting and not c.boosted("turbo", time):
		c.energy -= Catalog.num("motion/sprint_energy") * c.stats.upkeep * dt
	var before := c.motion.pos
	Motion.step(c.motion, dir, c.sprinting, c.stats, c.mass, c.speed_mult(time), world, time, dt)
	if c.kind == SimCreature.Kind.PLAYER:
		c.count("distance", before.distance_to(c.motion.pos))


func _vitals(c: SimCreature, dt: float) -> void:
	var v: Dictionary = Catalog.balance.vitals
	var cap := c.stats.max_health(c.mass)
	var emax := c.stats.max_energy()
	c.cover = world.cover_at(c.pos()) if (tick_count + c.id) % 4 == 0 else c.cover
	if c.docked:
		c.health = minf(c.health + cap * 0.04 * dt, cap)
		return
	c.energy -= c.stats.upkeep_per_s(c.mass) * dt
	# Riserva metabolica: l'energia risale da sola solo fino a una quota minima.
	if c.energy < emax * 0.35 and not c.sprinting:
		c.energy += float(v.energy_regen) * 0.5 * c.stats.regen * dt
	if (tick_count + c.id) % 5 == 0:
		_environment(c, dt * 5.0, cap, emax)
	if c.energy <= 0.0:
		c.energy = 0.0
		c.health -= cap * float(v.starve_damage) * dt
	elif time - c.last_combat > float(v.health_regen_delay) and c.health < cap:
		var heal := cap * float(v.health_regen) * c.stats.regen * dt
		c.health = minf(c.health + heal, cap)
		c.energy -= 0.6 * dt
	c.energy = clampf(c.energy, 0.0, emax)
	var m: Dictionary = Catalog.balance.mass
	if float(rules.decay) > 0.0 and c.mass > float(rules.decay) and c.kind != SimCreature.Kind.BOSS:
		c.mass -= (c.mass - float(rules.decay)) * float(m.decay_rate) * dt
	if c.health <= 0.0:
		_die(c, "combat" if time - c.last_combat < 6.0 else "starvation")
		return
	if c.kind == SimCreature.Kind.PLAYER:
		_player_progress(c, dt)
	elif c.kind == SimCreature.Kind.BOT:
		var tier := Progression.tier_of(shown(c))
		if tier > c.last_tier:
			c.last_tier = tier
			c.level += 2
			c.set_blueprint(CreatureGenerator.evolve(c.blueprint, rng, c.level))
			out.append({"t": "evolve", "id": c.id, "p": c.pos()})


## Effetti ambientali: luce, sorgenti termiche, pericoli dei biomi, nubi.
func _environment(c: SimCreature, dt: float, cap: float, emax: float) -> void:
	var p := c.pos()
	var id := world.biome_at(p)
	var biome: Dictionary = Catalog.biomes[id]
	if c.stats.light_energy > 0.0:
		c.energy = minf(c.energy + c.stats.light_energy * float(biome.light_level) * dt, emax)
		add_mass(c, c.stats.light_mass * float(biome.light_level) * dt * 2.0)
	var heat := world.vent_heat(p) if id == "volcanic" else 0.0
	if heat > 0.0:
		if c.stats.vent_energy > 0.0:
			c.energy = minf(c.energy + c.stats.vent_energy * heat * dt, emax)
			add_mass(c, c.stats.vent_mass * heat * dt * 3.0)
		elif heat > 0.55:
			c.health -= cap * 0.02 * heat * (1.0 - c.stats.resist) * dt
	if float(biome.hazard) > 0.0 and c.kind == SimCreature.Kind.PLAYER:
		c.energy -= float(biome.hazard) * (1.0 - c.stats.resist) * 0.5 * dt
	if c.stats.aura_heal > 0.0 and c.party != "":
		for o: SimCreature in grid.query(p, 260.0):
			if o != c and o.party == c.party and o.alive:
				o.health = minf(o.health + o.stats.max_health(o.mass) * c.stats.aura_heal * dt, o.stats.max_health(o.mass))
	for cloud in clouds:
		if cloud.owner != c.id and p.distance_to(cloud.pos) < float(cloud.r):
			var owner: SimCreature = creatures.get(cloud.owner)
			if owner == null or hostile(owner, c):
				_slow(c, cloud.slow, 0.6)
	if c.kind == SimCreature.Kind.PLAYER:
		c.count("biome_%s_s" % id, dt)
		if not c.seen_biomes.has(id):
			c.seen_biomes[id] = true
			c.life.biomes = c.seen_biomes.size()
			out.append({"t": "biome", "id": c.id, "biome": id})
		for i in world.hotspots.size():
			if not c.visited.has(i) and p.distance_to(world.hotspots[i].pos) < float(world.hotspots[i].r):
				c.visited[i] = true
				c.count("zones_found")
				gain_xp(c, 15.0)
				out.append({"t": "zone", "id": c.id, "kind": world.hotspots[i].kind})


func _player_progress(c: SimCreature, dt: float) -> void:
	var e: Dictionary = Catalog.balance.economy
	c.count("survival_s", dt)
	c.count_max("max_mass", shown(c))
	c.life.max_mass = maxf(c.life.max_mass, shown(c))
	if time - c.last_activity < 45.0:
		gain_dna(c, float(e.survival_dna_per_minute) / 60.0 * dt)
		gain_xp(c, float(e.survival_xp_per_minute) / 60.0 * dt)
		if tick_count % 20 == 0 and _active_party(c) > 1:
			c.count("party_s", dt * 20.0)
	var tier := Progression.tier_of(shown(c))
	if tier != c.last_tier:
		if tier > c.last_tier:
			gain_xp(c, 25.0 * tier)
			out.append({"t": "tier", "id": c.id, "tier": tier, "p": c.pos()})
		c.last_tier = tier
	if ascension and float(rules.ascend) > 0.0 and c.ascend_at < 0.0 and shown(c) >= float(rules.ascend):
		c.ascend_at = time + Catalog.num("ascend/swell_s")
		c.dock_progress = -1.0
		c.count("ascensions")
		c.count_max("world", world.stage + 1.0)
		gain_dna(c, Catalog.num("ascend/dna"))
		gain_xp(c, Catalog.num("ascend/xp"))
		out.append({"t": "ascend_begin", "id": c.id, "s": Catalog.num("ascend/swell_s")})
	elif c.ascend_at >= 0.0:
		c.health = c.stats.max_health(c.mass)
		if time >= c.ascend_at:
			c.ascend_at = INF      # da qui in poi se ne occupa chi gestisce i mondi
			c.docked = true        # chiusa in sé stessa: nessuno può toccarla mentre cambia
			c.motion.vel = Vector2.ZERO
			out.append({"t": "ascend", "id": c.id})
	if c.dock_progress >= 0.0:
		if world.chamber_at(c.pos()) < 0 or time - c.last_combat < 1.0:
			c.dock_progress = -1.0
			out.append({"t": "dock_cancel", "id": c.id})
		else:
			c.dock_progress += dt
			if c.dock_progress >= Catalog.num("chamber/activation_s"):
				c.dock_progress = -1.0
				c.docked = true
				c.motion.vel = Vector2.ZERO
				out.append({"t": "docked", "id": c.id})


func _update_clouds() -> void:
	for i in range(clouds.size() - 1, -1, -1):
		if time > float(clouds[i].until):
			clouds.remove_at(i)


## Classifica della partita per massa: [{id, name, mass, bot}].
func leaderboard(n: int = 8) -> Array:
	var list := []
	for c: SimCreature in creatures.values():
		if c.kind == SimCreature.Kind.PLAYER or c.kind == SimCreature.Kind.BOT:
			list.append(c)
	list.sort_custom(func(a: SimCreature, b: SimCreature) -> bool: return a.mass > b.mass)
	var res := []
	for i in mini(n, list.size()):
		var c: SimCreature = list[i]
		res.append({"i": c.id, "n": c.name, "m": floorf(shown(c)), "b": c.kind == SimCreature.Kind.BOT, "k": int(c.life.get("kills", 0))})
	return res


## Quanti superano questa massa, a parte except.
func above(mass: float, except: SimCreature = null) -> int:
	var n := 0
	for o: SimCreature in creatures.values():
		if o != except and (o.kind == SimCreature.Kind.PLAYER or o.kind == SimCreature.Kind.BOT) and o.mass > mass:
			n += 1
	return n


## Interrompe i riferimenti ciclici: da chiamare quando il mondo non serve più.
func dispose() -> void:
	creatures.clear()
	grid.clear()
	events = null
