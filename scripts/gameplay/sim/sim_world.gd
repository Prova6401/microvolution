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
var carcasses: Carcasses
var rng := RandomNumberGenerator.new()
var out: Array[Dictionary] = []         ## eventi di gioco da recapitare ai client
var eaten := {}                         ## id cibo -> id creatura (per l'animazione lato client)
var clouds: Array[Dictionary] = []      ## {pos, r, until, slow, owner}
var wild := {}                          ## potenziamenti di chi abita questo mondo
var widest := 0.0                       ## ingombro della creatura più grande presente
var kin_near := 0                       ## branchi di simili messi vicino a chi arriva
var souls: Population                   ## chi vive nel mondo, anche dove nessuno guarda
var pastures: Pastures                  ## il cibo, che appartiene ai luoghi
var _every := 5                          ## ogni quanti tick si muove chi è lontano da tutti (sul telefono il doppio)
var rewards_enabled := true
var friendly_fire := false
var difficulty := 1.0
var ascension := true                   ## false: si può crescere senza limiti nello stesso stadio (misure)
var players := 0
var timings := PackedInt32Array()      ## microsecondi dell'ultimo tick: IA, moto, cibo, contatti, vita
var ai_time_us := 0                     ## tempo IA dell'ultimo tick (debug)
var rules: Dictionary = {}              ## stadio del mondo (data/stages.json)

var _next_id := 1
var _people: Array[SimCreature] = []     ## giocatori presenti, aggiornati a ogni tick
var _focus := Vector2.ZERO              ## centro della popolazione quando non ci sono giocatori
var _names := {}


func _init(config: Dictionary = {}) -> void:
	var stage := int(config.get("stage", 0))
	rules = Catalog.stage(stage)
	wild = Upgrades.wild(stage)
	rng.seed = int(config.get("seed", randi()))
	world = config.get("world")
	if world == null:
		world = WorldDef.generate(int(config.get("seed", 1)), str(config.get("biome", rules.main)), float(config.get("radius", rules.radius)), stage)
	_every = maxi(1, roundi(float(rules.lod) * float(config.get("lod", 2.0 if OS.has_feature("mobile") or OS.has_feature("web") else 1.0))))
	rewards_enabled = bool(config.get("rewards", true))
	kin_near = int(config.get("kin_near", Catalog.num("species/kin_near")))
	friendly_fire = bool(config.get("friendly_fire", false))
	difficulty = float(config.get("difficulty", 1.0))
	carcasses = Carcasses.new(self)
	events = EventDirector.new(self)
	events.enabled = bool(config.get("events", true))
	ascension = bool(config.get("ascension", true))
	pastures = Pastures.new(self, float(config.get("food", rules.food)))
	var best := -INF
	for i in 24:
		var p := random_open_pos(60.0, 0.6)
		var good := _welcoming(p)
		if good > best:
			best = good
			_focus = p
	souls = Population.new(self, float(config.get("bots", rules.bots)), float(config.get("fauna", rules.fauna)))
	pastures.survey()
	if not config.get("lazy", false):
		fill(0)


## Prepara il mondo: prima chi ci vive, ovunque sia, poi il cibo e le creature attorno al punto di partenza.
## Con un tempo massimo (µs) si ferma e riprende la volta dopo.
func fill(budget_us: int) -> void:
	var end := Time.get_ticks_usec() + budget_us
	while filling() and (budget_us <= 0 or Time.get_ticks_usec() < end):
		if souls.busy():
			souls.populate(20)
		elif pastures.busy():
			pastures.open_next()
			foods.flush()
		else:
			souls.arrive(1)


func filling() -> bool:
	return souls.busy() or (players == 0 and (pastures.busy() or souls.waiting()))


# --- popolazione --------------------------------------------------------------

func _register(c: SimCreature) -> SimCreature:
	c.id = _next_id
	_next_id = _next_id % 65000 + 1
	while creatures.has(_next_id):
		_next_id = _next_id % 65000 + 1
	c.grade = world.scale
	c.stats.grade = world.scale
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
			near.append({"bp": o.blueprint, "f": o.folk, "m": shown(o), "at": (o.pos() - c.pos()) / c.radius(), "a": o.motion.angle, "p": o.party})
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at.length_squared() < b.at.length_squared())
	return near.slice(0, 12)


## Porta in questo mondo un giocatore che ha compiuto la metamorfosi: conserva massa, ricompense e statistiche di vita.
## near: le creature che aveva attorno, nelle stesse posizioni e proporzioni.
func adopt(old: SimCreature, from: SimWorld, near: Array = []) -> SimCreature:
	var mass := maxf(from.shown(old) / world.scale, float(rules.start) * 0.6)
	var c := add_player(old.account, old.name, old.blueprint, old.level, old.party, mass, old.upgrades, old.genes)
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
		o.folk = n.f
		o.pace *= 0.7
	return c


func add_player(account: String, display: String, bp: Dictionary, level: int, party: String = "", start_mass: float = -1.0, upgrades: Dictionary = {}, genes: PackedStringArray = []) -> SimCreature:
	var c := SimCreature.new()
	c.kind = SimCreature.Kind.PLAYER
	c.account = account
	c.name = display
	c.level = level
	c.party = party
	c.upgrades = upgrades
	c.genes = genes
	c.habitat = world.stage
	c.set_blueprint(bp)
	c.mass = start_mass if start_mass > 0.0 else float(rules.start)
	c.landed = time
	c.motion.pos = spawn_point(party)
	c.motion.angle = rng.randf() * TAU
	c.protect_until = time + Catalog.num("combat/spawn_protection")
	_register(c)
	players += 1
	_people.append(c)
	pastures.survey()
	while pastures.busy():      # chi arriva trova il cibo già al suo posto
		pastures.open_next()
	pastures.welcome(c)
	souls.greet(c)
	return c


func remove_creature(id: int) -> void:
	var c: SimCreature = creatures.get(id)
	if c == null:
		return
	if c.kind == SimCreature.Kind.PLAYER:
		_leave(c)
	creatures.erase(id)
	_gone(c)


## Il posto di chi non c'è più passa a qualcun altro, altrove.
func _gone(c: SimCreature) -> void:
	if c.soul:
		souls.lost(c)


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
	var near := Catalog.num("world/home_near") * world.view
	for i in 20:
		var p := _around(Vector2(a.x, a.y), 0.0 if players == 0 else reach * 0.3, reach * (0.3 if players == 0 else 0.7), 40.0)
		var home := world.chambers[world.nearest_chamber(p)]
		if i % 2 == 0:      # metà dei tentativi accanto alla Camera Evolutiva più vicina: chi comincia la trova subito
			p = world.resolve(home + (p - home).normalized() * (world.chamber_r + rng.randf_range(0.35, 0.7) * near), 40.0)
		var score := _welcoming(p) * 700.0 * world.view
		score += (1.0 - smoothstep(near, near * 2.5, p.distance_to(home))) * 900.0 * world.view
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
	return score + 3.0 * minf(pastures.plenty(p, 600.0 * world.view) / 18.0, 1.0)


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


## Un luogo ricco verso cui migrare: uno dei più vicini a chi viaggia, dovunque siano i giocatori.
func near_hotspot(p: Vector2) -> Vector2:
	var best := Vector2.INF
	for i in 14:
		if world.hotspots.is_empty():
			break
		var at: Vector2 = world.hotspots[rng.randi() % world.hotspots.size()].pos
		var d := at.distance_squared_to(p)
		if d > 1.0e6 * world.view * world.view and (best == Vector2.INF or d < best.distance_squared_to(p)):
			best = at
	return best if best != Vector2.INF else _around(p, 400.0, 1500.0 * world.view, 60.0)


func spawn_custom(bp: Dictionary, mass: float, p: Vector2, kind: SimCreature.Kind, mode: AiBrain.Mode, party: String = "") -> SimCreature:
	var c := SimCreature.new()
	c.kind = kind
	c.party = party
	c.upgrades = wild
	c.habitat = world.stage
	c.genes = _inborn(bp, p, kind)
	c.set_blueprint(bp)
	c.name = bp.name
	c.mass = mass
	c.motion.pos = world.resolve(p, c.radius())
	c.brain = AiBrain.new(rng, mode, difficulty)
	c.brain.home = p
	return _register(c)


## Caratteri di chi nasce qui: concorrenti e capi ne hanno uno per ogni passaggio, gli animali qualunque solo l'ultimo.
func _inborn(bp: Dictionary, p: Vector2, kind: SimCreature.Kind, seed_value: int = -1) -> PackedStringArray:
	var all := Genetics.wild(seed_value if seed_value >= 0 else rng.randi(), str(bp.diet), world.stage if kind != SimCreature.Kind.FAUNA else mini(world.stage, int(bp.get("era", 0))), world.biome_at(p))
	return all.slice(-1) if kind == SimCreature.Kind.FAUNA else all


## Qualcuno lo vedrebbe spuntare. Chi è appena arrivato no: il suo schermo si sta ancora aprendo.
func _is_visible(p: Vector2) -> bool:
	var margin := Catalog.num("world/despawn_visible_margin")
	for c in _people:
		var near := maxf(margin, world.view_half(c.mass) + 300.0)
		if time - c.landed > 1.5 and c.pos().distance_squared_to(p) < near * near:
			return true
	return false


## Chi è rimasto lontano da tutti torna un appunto; chi non ha un posto suo (creature di un evento) sparisce.
func _tidy() -> void:
	var leaving := float(rules.ascend) > 0.0
	for c: SimCreature in creatures.values():
		if c.kind == SimCreature.Kind.PLAYER or not c.far:
			continue
		if leaving and c.kind == SimCreature.Kind.BOT and c.era() == world.stage and shown(c) > float(rules.ascend):
			remove_creature(c.id)      # anche gli altri giganti passano oltre, appena nessuno li guarda
		elif _lost(c.pos(), 1.3):
			if c.soul:
				souls.settle(c)
			elif c.kind != SimCreature.Kind.BOSS and c.mark & SimCreature.MARK_GOLD == 0:
				remove_creature(c.id)
	if rules.has("endless"):
		souls.match_rivals()


## Nell'ultimo mare non c'è una taglia finale: prede e concorrenti crescono con chi hanno attorno, ma più piano di lui,
## così ogni passo avanti costa un po' di più senza fermarsi mai.
func swell(mass: float) -> float:
	var from := float(rules.get("endless", 0.0))
	return pow(mass / from, Catalog.num("mass/swell_exponent")) if from > 0.0 and mass > from else 1.0


## Una porzione: l'unità dei premi. Vale quanto un buon boccone per chi la riceve.
func portion(mass: float) -> float:
	var from := float(rules.get("endless", mass))
	return minf(mass, from) * swell(mass) * float(Catalog.events.portion)


# --- potenziamenti --------------------------------------------------------------

func add_boost(p: Vector2, id: String = "") -> void:
	if id == "":
		var kinds: Array = Catalog.boosts.keys()
		var total := 0.0
		for k: String in kinds:
			total += float(Catalog.boosts[k].weight)
		var pick := rng.randf() * total
		for k: String in kinds:
			id = k
			pick -= float(Catalog.boosts[k].weight)
			if pick <= 0.0:
				break
	add_food(p, id)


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
			var eff := maxf(food_efficiency(c, food.kind) * Biology.savour(c, foods.type[id], food, _origin(id)), 0.35)      # la calamita rende utile anche ciò che di solito si scarta
			_consume(c, id, food, eff)
		taken += 1
		if taken >= int(def.per_tick):
			return


## Punti doppi: per il potenziamento o perché si è dentro un banchetto.
func _times(c: SimCreature) -> float:
	return float(Catalog.boosts.double.times) if c.boosted("double", time) or (c.kind == SimCreature.Kind.PLAYER and events.doubles(c.pos())) else 1.0


## Premio di un evento o di un gioco: punti in proporzione a chi li riceve, più DNA ed esperienza.
func prize(c: SimCreature, portions: float, dna: float = 0.0, xp: float = 0.0) -> float:
	var gain := portion(c.mass) * portions * float(rules.prize) * maxf(appetite(c.mass), 0.25) * c.stats.growth
	c.swell_by(gain)
	gain_dna(c, dna)
	gain_xp(c, xp)
	return gain * world.scale


## Fuori dalla portata di tutti i giocatori. slack: quante volte il raggio della zona viva.
func _lost(p: Vector2, slack: float) -> bool:
	for c in _people:
		var limit := bubble(c.mass) * slack
		if c.motion.pos.distance_squared_to(p) < limit * limit:
			return false
	return not _people.is_empty()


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
	# Con la bocca si prende ciò che si tocca; chi ha un filtro trattiene anche le particelle sospese attorno, fin dove
	# arriva l'acqua che riesce a far passare: tante al secondo, di più nuotando.
	var filter := c.stats.filter_radius
	var width := c.radius() * 0.5 * (1.0 + c.stats.reach * 0.6)
	var touch := width * lerpf(1.0, filter, 0.4) * c.bio.gather + 9.0
	var sieve := width * filter * 1.35 + 14.0 if filter > 1.0 else touch
	var reach := maxf(touch, sieve)
	var ate := 0
	var far2 := (reach + Catalog.food_reach) * (reach + Catalog.food_reach)
	for id in foods.ids_near(mouth, reach + Catalog.food_reach):
		var d2 := foods.pos[id].distance_squared_to(mouth)
		if d2 > far2:
			continue
		var type := foods.type[id]
		var r := touch + Catalog.food_radius[type]
		var strained := false
		if d2 > r * r:
			r = sieve + Catalog.food_radius[type]
			if Catalog.food_drift[type] == 0 or c.bio.sieve < 1.0 or d2 > r * r:
				continue
			strained = true
		var food: Dictionary = Catalog.foods[Catalog.food_ids[type]]
		if food.kind == "boost":
			if c.kind == SimCreature.Kind.PLAYER:
				_take_boost(c, id)
			continue
		var eff := food_efficiency(c, food.kind)
		if eff < 0.05:
			continue
		if strained:
			c.bio.sieve -= 1.0
			c.bio.sieved += 0.35
		_consume(c, id, food, eff * Biology.savour(c, type, food, _origin(id)))
		ate += 1
		if ate >= 5:
			break


static func food_efficiency(c: SimCreature, kind: String) -> float:
	return food_efficiency_of(c.stats, kind)


static func food_efficiency_of(stats: CreatureStats, kind: String) -> float:
	return 1.0 if kind == "any" else float(stats.diet.get(kind, 0.0))


## Gruppo biologico di chi era questa carne, "" se non viene da una carcassa.
func _origin(id: int) -> String:
	if foods.source[id] == 0:
		return ""
	var body := carcasses.of(id)
	return body.diet if body else ""


func _consume(c: SimCreature, id: int, food: Dictionary, eff: float) -> void:
	var amount := foods.value[id]
	var body := carcasses.of(id) if foods.source[id] > 0 else null
	eaten[id] = c.id
	foods.remove(id)
	var worth := Catalog.num("mass/food_worth")
	var gain := add_mass(c, float(food.mass) * worth * amount * eff * c.stats.meal * (_times(c) if c.kind == SimCreature.Kind.PLAYER else 1.0), body.left if body else INF)
	Biology.fed(c, gain)
	Biology.remember_meal(c, food.kind, amount)
	if body:
		carcasses.eaten(body, id, gain)
	c.energy = minf(c.energy + float(food.energy) * worth * lerpf(0.5, 1.0, minf(eff, 1.0)), c.stats.max_energy())
	if c.kind != SimCreature.Kind.PLAYER:
		return
	c.last_activity = time
	c.count("food_eaten")
	c.count(food.stat)
	c.life.food += 1
	events.ate(c)
	gain_dna(c, float(food.dna) * worth)
	gain_xp(c, float(food.xp) * worth)
	if _active_party(c) > 1:
		c.count("party_food")


## Quanto nutre un boccone nel mondo attuale: chi è appena arrivato cresce in fretta, poi le stesse prede saziano sempre meno.
func appetite(mass: float) -> float:
	return minf(pow(float(rules.start) / mass, float(rules.slow)), 1.0)


## most: massa che non si può superare, qualunque moltiplicatore ci sia. Restituisce quella presa davvero.
func add_mass(c: SimCreature, amount: float, most: float = INF) -> float:
	var cap := c.stats.max_health(c.mass)
	if c.kind == SimCreature.Kind.PLAYER:
		amount *= float(rules.graze) * appetite(c.mass) * c.stats.growth * c.bio.growth
	if c.kind == SimCreature.Kind.BOT and c.mass > maxf(c.limit, float(rules.bot_max)):
		amount *= 0.12      # nessun concorrente cresce all'infinito
	amount *= float(rules.gain) * swell(c.mass)
	var gain := minf(amount / (1.0 + minf(c.mass, float(rules.get("endless", INF))) / Catalog.num("mass/gain_falloff")), most)
	c.mass += gain
	c.health *= c.stats.max_health(c.mass) / cap      # crescere non fa perdere vita in proporzione
	return gain


## Preda mangiata al primo morso. Da una persona si prende tutto ciò che perde davvero, mai di più: la parte che le resta
## tornando in vita non può finire anche in bocca a qualcun altro. Da bot e animali la parte che nutre, che cala crescendo:
## altrimenti un solo branco basterebbe a cambiare mondo. part: resa di chi non è fatto per la carne. Restituisce la massa presa.
func _take_all(c: SimCreature, prey: SimCreature, part: float = 1.0) -> float:
	var gain := prey.mass * _times(c) * Biology.prey_yield(c, prey) * part
	if prey.kind == SimCreature.Kind.PLAYER:
		gain = minf(gain, lost_by(prey))
	else:
		gain = minf(minf(gain * float(rules.feed) * appetite(c.mass) * c.stats.meal, c.mass * 0.12) * c.stats.growth * c.bio.growth, prey.mass)
	c.swell_by(gain)
	Biology.fed(c, gain)
	Biology.remember_meal(c, "meat", 1.0)
	return gain


## Massa che una creatura perde davvero morendo. Un giocatore ne conserva una parte per la vita dopo: quella non è di nessuno.
func lost_by(c: SimCreature) -> float:
	if c.kind != SimCreature.Kind.PLAYER:
		return c.mass
	return maxf(c.mass - reborn(rules, maxf(c.mass, float(c.life.max_mass) / world.scale)), 0.0)


## Massa con cui si torna in vita: una parte di quella raggiunta resta, perché i mondi durano a lungo.
static func reborn(st: Dictionary, peak: float) -> float:
	return float(st.start) + maxf(peak - float(st.start), 0.0) * float(st.keep)


## Una sfida superata (minigioco o guardiano): conta per il passaggio.
func trial(c: SimCreature) -> void:
	c.count("w%d_games" % world.stage)
	c.path.g += 1
	_tell_path(c)


func _tell_path(c: SimCreature) -> void:
	out.append({"t": "path", "id": c.id, "path": Passage.told(c)})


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
	if akin(a, b) and not (cannibal(a) or cannibal(b)):
		return false
	return time >= a.protect_until and time >= b.protect_until


## Simili: stessa stirpe, oppure lo stesso animale. Tra due giocatori non vale mai: chi gioca può sempre sfidare chi gioca.
func akin(a: SimCreature, b: SimCreature) -> bool:
	if a.kind == SimCreature.Kind.PLAYER and b.kind == SimCreature.Kind.PLAYER:
		return false
	return (a.clan != "" and a.clan == b.clan) or (a.folk != "" and a.folk == b.folk)


## Solo il carattere Cannibale permette di attaccare e mangiare un proprio simile. Chi viene attaccato può difendersi.
func cannibal(c: SimCreature) -> bool:
	return c.stats.gene.has("kin_food")


## Un colpo semplice. I giocatori passano da Strikes.hold, che distingue anche la carica.
func try_attack(c: SimCreature) -> bool:
	return Strikes.launch(self, c)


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
				damage(c, best, float(def.damage) * c.stats.attack_power(c.mass))
		"shock":
			for o: SimCreature in grid.query(p, float(def.range) + r + 160.0):
				if hostile(c, o) and o.pos().distance_to(p) < float(def.range) + r + o.radius():
					o.stun_until = time + float(def.stun) * (1.0 - o.stats.resist)
					damage(c, o, float(def.damage) * c.stats.attack_power(c.mass) * (1.0 - 0.4 * o.stats.resist), Vector2.INF, 0.5)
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
	c.slow_amount = maxf(amount * (1.0 - minf(c.stats.resist + c.bio.resist, 0.85)), c.slow_amount if time < c.slow_until else 0.0)
	c.slow_until = maxf(c.slow_until, time + duration)


## Danno grezzo da a verso b, applicando difesa del settore colpito e limiti anti-eliminazione istantanea.
## pierce: parte di corazza ignorata. how: vedi Strikes.How.
func damage(a: SimCreature, b: SimCreature, raw: float, origin: Vector2 = Vector2.INF, pierce: float = 0.0, how: int = 0) -> float:
	var cb: Dictionary = Catalog.balance.combat
	var from := origin if origin != Vector2.INF else a.pos()
	var sector := StatsCalculator.sector_of((from - b.pos()).rotated(-b.motion.angle))
	var guard := b.stats.sector_defense[sector]
	if time < b.fortify_until:
		guard = maxf(guard, 0.0) + float(Catalog.abilities.fortify.defense) * (1.0 - maxf(guard, 0.0))
	pierce = 1.0 - (1.0 - pierce) * (1.0 - Biology.pierce(a))
	if guard > 0.0:
		guard *= 1.0 - pierce
	raw *= Biology.strike(self, a, b)
	var amount := raw * (1.0 - clampf(guard, -0.3, 0.88)) / lerpf(b.stats.armor, 1.0, pierce * 0.5) * (1.0 - b.bio.shell)
	var cap := b.stats.max_health(b.mass)
	if b.boosted("shield", time):
		out.append({"t": "fx", "k": "block", "id": b.id, "p": from.lerp(b.pos(), 0.5), "a": a.id})
		return 0.0
	var tiny := a.mass > b.mass * minf(swallow_need(a, b), float(rules.swallow_ratio) * b.stats.swallow_guard)
	if tiny and b.kind != SimCreature.Kind.PLAYER and b.kind != SimCreature.Kind.BOSS:
		amount = cap                  # chi è tanto più piccolo cade al primo morso
	elif b.kind == SimCreature.Kind.PLAYER:
		amount = minf(amount, cap * float(cb.max_hit_player if a.kind == SimCreature.Kind.PLAYER else cb.max_hit_by_life))      # c'è sempre il tempo di reagire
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
	out.append({"t": "fx", "k": "hit", "id": b.id, "p": from.lerp(b.pos(), 0.5), "v": snappedf(amount, 0.1), "a": a.id, "c": how})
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
			_gulp(c, o)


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


## Punto del corpo di b più vicino a p (x, y) e distanza dalla sua superficie (z).
func nearest(p: Vector2, b: SimCreature) -> Vector3:
	var best := Vector3(b.motion.pos.x, b.motion.pos.y, INF)
	var sb := b.stats.body_scale(b.mass)
	var hb := _hits(b, sb)
	var rb := b.stats.hit_radii
	var q := p - b.motion.pos
	for k in hb.size():
		var gap := q.distance_to(hb[k]) - rb[k] * sb
		if gap < best.z:
			best = Vector3(b.motion.pos.x + hb[k].x, b.motion.pos.y + hb[k].y, gap)
	return best


func mouth_of(c: SimCreature) -> Vector2:
	return c.pos() + (c.stats.mouth_offset * c.stats.body_scale(c.mass)).rotated(c.motion.angle)


## Ciò che è minuscolo rispetto a noi finisce in bocca da solo, come il cibo. Tutto il resto va attaccato (vedi Strikes).
func _gulp(a: SimCreature, b: SimCreature) -> void:
	if time < a.contact_ready or time < a.stun_until or not _can_swallow(a, b):
		return
	if b.mark & SimCreature.MARK_GOLD == 0 and a.mass < b.mass * swallow_need(a, b) * Catalog.num("combat/gulp_ratio"):
		return
	if nearest(mouth_of(a), b).z < a.radius() * (0.5 + 0.4 * a.stats.reach) * (1.0 + float(a.stats.gene.get("gulp_reach", 0.0))) + 5.0:
		a.contact_ready = time + 0.14
		_swallow(a, b)


## Quante volte più grande bisogna essere per inghiottire qualcuno: dipende da chi mangia e da chi si difende, e non scende mai
## sotto un minimo.
func swallow_need(a: SimCreature, b: SimCreature) -> float:
	return maxf(float(rules.swallow_ratio) * a.stats.swallow * b.stats.swallow_guard, Catalog.num("combat/swallow_least"))


## Boccone unico: preda molto più piccola e bocca adatta alla carne. Un giocatore erbivoro ci riesce solo di proposito, con un
## colpo caricato (heavy) e su chi è ancora più piccolo: nutre poco e non lo rende un predatore.
## Un giocatore può essere mangiato in un colpo solo da un altro giocatore, mai da un animale del gioco.
func _can_swallow(a: SimCreature, b: SimCreature, heavy: bool = false) -> bool:
	if (b.kind == SimCreature.Kind.PLAYER and a.kind != SimCreature.Kind.PLAYER) or b.kind == SimCreature.Kind.BOSS or time < b.fortify_until or b.boosted("shield", time):
		return false
	if b.mark & SimCreature.MARK_GOLD:
		return a.kind == SimCreature.Kind.PLAYER      # si prende con qualunque bocca
	if float(a.stats.diet.meat) <= 0.3:
		return a.mass > b.mass * (swallow_need(a, b) if a.kind == SimCreature.Kind.PLAYER else 12.0) and (heavy or a.kind != SimCreature.Kind.PLAYER)
	return a.mass > b.mass * swallow_need(a, b)


func _swallow(a: SimCreature, b: SimCreature) -> void:
	b.alive = false
	Biology.swallowed(self, a, b)
	var got := 0.0
	var grazer := float(a.stats.diet.meat) <= 0.3
	if a.kind == SimCreature.Kind.PLAYER:
		got = _take_all(a, b, float(Catalog.genetics.herb_gulp.yield) if grazer else 1.0)
	else:
		add_mass(a, minf(b.mass * Catalog.num("mass/remains_fraction") * clampf(float(a.stats.diet.meat), 0.45, 1.4), a.mass * float(rules.meal_max)))
	a.energy = minf(a.energy + 9.0, a.stats.max_energy())
	if a.kind == SimCreature.Kind.PLAYER:
		a.last_activity = time
		a.count("swallowed")
		a.count("food_eaten")
		if not grazer:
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
	out.append({"t": "death", "id": b.id, "p": b.pos(), "by": a.id, "name": b.name, "killer": a.name, "cause": "swallow", "m": got})
	if b.kind == SimCreature.Kind.PLAYER:
		_leave(b)
		b.count_max("best_life_s", time - b.born)
	creatures.erase(b.id)
	_gone(b)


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
	var whole: bool = killer != null and killer.kind == SimCreature.Kind.PLAYER and killer.alive and c.one_blow == killer.id and float(killer.stats.diet.meat) > 0.3
	var got := _take_all(killer, c) if whole else 0.0
	if not whole:
		carcasses.leave(c, lost_by(c))
	out.append({"t": "death", "m": got, "id": c.id, "p": c.pos(), "by": killer.id if killer else 0, "name": c.name, "killer": ("boss" if killer.kind == SimCreature.Kind.BOSS else killer.name) if killer else "", "cause": cause})
	if c.kind == SimCreature.Kind.PLAYER:
		_leave(c)
		c.count_max("best_life_s", time - c.born)
	creatures.erase(c.id)
	_gone(c)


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
			trial(o)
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
	c.wounds.clear()
	c.count("evolutions")
	gain_xp(c, 40.0)
	out.append({"t": "evolve", "id": c.id, "p": c.pos()})


## Potenziamenti nuovi per chi sta giocando: la vita persa resta la stessa in proporzione.
func raise(c: SimCreature, upgrades: Dictionary, level: int) -> void:
	var part := c.health / c.stats.max_health(c.mass)
	c.level = level
	c.upgrades = upgrades
	c.set_blueprint(c.blueprint)
	c.health = c.stats.max_health(c.mass) * part
	out.append({"t": "raise", "id": c.id, "p": c.pos()})


# --- ciclo principale ---------------------------------------------------------

func tick(dt: float) -> void:
	time += dt
	tick_count += 1
	eaten.clear()
	grid.clear()
	var list: Array = creatures.values()
	widest = 0.0
	var watchers := PackedVector3Array()      # posizione e quadrato della vista di ogni giocatore
	_people.clear()
	for c: SimCreature in list:
		grid.insert(c.motion.pos, c)
		c.girth = c.stats.bound * c.stats.body_scale(c.mass)
		widest = maxf(widest, c.girth)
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
	for c in due:
		if c.swing != "":
			Strikes.resolve(self, c)
	var t4 := Time.get_ticks_usec()
	for c in due:
		if c.alive:
			_vitals(c, dt * every if c.far else dt)
	var t5 := Time.get_ticks_usec()
	timings = PackedInt32Array([ai_time_us, t2 - t1, t3 - t2, t4 - t3, t5 - t4])
	_update_clouds()
	events.update(dt)
	pastures.tick()
	carcasses.tick()
	# Il lavoro di popolazione è sparso su più tick: tutto insieme si sentirebbe come uno scatto.
	if filling():
		fill(3000)
	else:
		souls.tick(dt)
	if tick_count % 20 == 0:
		_tidy()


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
		c.energy -= Catalog.num("motion/sprint_energy") * c.stats.upkeep * c.stats.sprint_cost * c.bio.toil * dt * pow(maxf(c.mass / world.start_mass, 1.0), world.inertia)
	var before := c.motion.pos
	Motion.step(c.motion, dir, c.sprinting, c.stats, c.mass, c.speed_mult(time), world, time, dt, c.bio.agility)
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
	# Vivere costa: poco nella goccia, un po' di più a ogni mondo. Muoversi bene in viaggio e acque a cui si è abituati aiutano.
	var burn := c.stats.upkeep_per_s(c.mass) * float(rules.hunger) * c.bio.upkeep * (1.0 + float(Catalog.genetics.stress.upkeep) * c.bio.stress)
	if c.bio.toil != 1.0:
		burn *= lerpf(1.0, c.bio.toil, clampf(c.motion.vel.length() / 120.0, 0.0, 1.0))
	c.energy -= burn * dt
	# Riserva metabolica: a pancia vuota il corpo rallenta e recupera da solo una parte di ciò che consuma, sempre meno nei
	# mondi avanzati. Le prove con creature ferme restano in vita a lungo, ma nessuno vive senza mangiare.
	if c.energy < emax * 0.35 and not c.sprinting:
		c.energy += (burn * float(rules.reserve) + 0.15 * float(v.energy_regen) * float(rules.reserve) * c.stats.regen) * dt
	if (tick_count + c.id) % 5 == 0:
		_environment(c, dt * 5.0, cap, emax)
	if not c.wounds.is_empty():
		Strikes.bleed(self, c, dt)
	if c.energy <= 0.0:
		c.energy = 0.0
		c.health -= cap * float(v.starve_damage) * dt
	elif time - c.last_combat > float(v.health_regen_delay) and c.health < cap:
		var heal := cap * float(v.health_regen) * c.stats.regen * c.bio.regen * dt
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
			var kin := Progression.tier_id(tier) == Progression.tier_id(c.last_tier)
			c.last_tier = tier
			if kin:
				return      # solo più grande: la specie è la stessa
			c.level += 1
			c.set_blueprint(CreatureGenerator.evolve(c.blueprint, rng, c.level) if c.folk == "" else c.blueprint)      # un animale vero resta com'è
			out.append({"t": "evolve", "id": c.id, "p": c.pos()})


## Effetti ambientali: luce, sorgenti termiche, pericoli dei biomi, nubi.
func _environment(c: SimCreature, dt: float, cap: float, emax: float) -> void:
	var p := c.pos()
	var id := world.biome_at(p)
	var biome: Dictionary = Catalog.biomes[id]
	Biology.sense(self, c, dt)
	var shield := 1.0 - minf(c.stats.resist + c.bio.resist, 0.85)
	var heat := world.vent_heat(p)
	if heat > 0.0:
		if c.stats.vent_energy > 0.0:
			c.energy = minf(c.energy + c.stats.vent_energy * heat * dt, emax)
			Biology.passive(c, c.stats.vent_mass, heat * dt)
		elif heat > 0.55:
			c.health -= cap * 0.02 * heat * shield * dt
	if float(biome.hazard) > 0.0 and c.kind == SimCreature.Kind.PLAYER:
		c.energy -= float(biome.hazard) * shield * (1.0 - float(c.stats.gene.get("env", 0.0))) * 0.5 * dt
	if c.stats.aura_heal > 0.0 and c.party != "":
		var wide := 260.0 * world.view
		for o: SimCreature in grid.query(p, wide):
			if o != c and o.party == c.party and o.alive and o.pos().distance_squared_to(p) < wide * wide:
				# Più guaritori attorno allo stesso compagno non si sommano: conta il migliore.
				var had := o.bio.aura if time - o.bio.aura_at < dt * 0.9 else 0.0
				if c.stats.aura_heal > had:
					o.bio.aura = c.stats.aura_heal
					o.bio.aura_at = time
					o.health = minf(o.health + o.stats.max_health(o.mass) * (c.stats.aura_heal - had) * dt, o.stats.max_health(o.mass))
	for cloud in clouds:
		if cloud.owner != c.id and p.distance_to(cloud.pos) < float(cloud.r):
			var owner: SimCreature = creatures.get(cloud.owner)
			if owner == null or hostile(owner, c):
				_slow(c, cloud.slow, 0.6)
	if c.kind == SimCreature.Kind.PLAYER:
		c.count("biome_%s_s" % id, dt)
		if not c.path.b.has(id):
			c.path.b[id] = true
			c.count("w%d_b_%s" % [world.stage, id])
			_tell_path(c)
		if not c.seen_biomes.has(id):
			c.seen_biomes[id] = true
			c.life.biomes = c.seen_biomes.size()
			out.append({"t": "biome", "id": c.id, "biome": id})
		for i in world.hotspots.size():
			if not c.visited.has(i) and p.distance_to(world.hotspots[i].pos) < float(world.hotspots[i].r):
				c.visited[i] = true
				c.count("zones_found")
				c.count("w%d_zones" % world.stage)
				c.path.z += 1
				_tell_path(c)
				c.last_activity = time      # anche esplorare è partecipare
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
			gain_xp(c, 2.0 + Catalog.num("mass/grade_xp") * tier)
			out.append({"t": "tier", "id": c.id, "tier": tier, "p": c.pos()})
		c.last_tier = tier
	if ascension and float(rules.ascend) > 0.0 and c.ascend_at < 0.0 and shown(c) >= float(rules.ascend) and Passage.open(world, c.path, shown(c)):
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
## I primi di tutto il mondo, anche se sono dall'altra parte della mappa.
func leaderboard(n: int = 8) -> Array:
	var list := []
	for c: SimCreature in creatures.values():
		if c.kind == SimCreature.Kind.PLAYER or c.kind == SimCreature.Kind.BOT:
			list.append({"i": c.id, "n": c.name, "m": floorf(shown(c)), "b": c.kind == SimCreature.Kind.BOT, "k": int(c.life.get("kills", 0))})
	list.append_array(souls.top())
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.m > b.m)
	return list.slice(0, n)


## Quanti superano questa massa, a parte except.
func above(mass: float, except: SimCreature = null) -> int:
	var n := souls.above(mass)
	for o: SimCreature in creatures.values():
		if o != except and (o.kind == SimCreature.Kind.PLAYER or o.kind == SimCreature.Kind.BOT) and o.mass > mass:
			n += 1
	return n


## Interrompe i riferimenti ciclici: da chiamare quando il mondo non serve più.
func dispose() -> void:
	creatures.clear()
	grid.clear()
	events = null
