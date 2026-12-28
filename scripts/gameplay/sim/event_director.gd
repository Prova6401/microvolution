class_name EventDirector
extends RefCounted
## Eventi e minigiochi decisi dal server. Ogni evento ha posizione, raggio e durata; i minigiochi hanno anche
## un punteggio per ogni partecipante, un minimo da raggiungere e premi per i primi arrivati.
## Nascono in un punto qualunque della mappa e lì aspettano: cominciano quando qualcuno ci arriva, oppure svaniscono.

var enabled := true
var active: Array[Dictionary] = []     ## {id, type, pos, r, until, asleep, boss, joined, score, …}
var _sim_ref: WeakRef
var _sim: SimWorld:
	get: return _sim_ref.get_ref()
var _next := 0.0
var _serial := 1
var _last := ""                        ## ultimo tipo proposto: non si ripete due volte di fila


func _init(sim: SimWorld) -> void:
	_sim_ref = weakref(sim)


func update(dt: float) -> void:
	for i in range(active.size() - 1, -1, -1):
		var e := active[i]
		if e.asleep:
			if _sim.time > float(e.until):
				active.remove_at(i)
				_sim.out.append({"t": "event", "on": false, "e": public_info(e), "won": false})
			elif (_sim.tick_count + i) % 10 == 0:
				for c in _sim._people:
					if c.alive and not c.docked and c.pos().distance_to(e.pos) < _sim.world.view_half(c.mass) * float(Catalog.events.wake) + float(e.r):
						_wake(e, c)
						break
			continue
		var gone: bool = e.boss > 0 and not _sim.creatures.has(e.boss)
		if _sim.time > float(e.until) or gone or e.get("over", false):
			_finish(e, gone)
			active.remove_at(i)
			continue
		if e.type == "eruption" and _sim.tick_count % 10 == 0:
			for c: SimCreature in _sim.grid.query(e.pos, float(e.r)):
				if c.alive and not c.docked and c.pos().distance_to(e.pos) < float(e.r) * 0.45:
					c.health -= c.stats.max_health(c.mass) * float(Catalog.events.types.eruption.damage) * 0.01 * (1.0 - c.stats.resist)
		if e.game:
			_play(e, dt)
		if _sim.tick_count % 20 == 0:
			for c in _sim._people:
				if c.alive and not e.joined.has(c.id) and c.pos().distance_to(e.pos) < float(e.r) and _sim.time - c.last_activity < 15.0:
					_join(e, c)
	if enabled and _sim.players > 0 and _sim.time > _next:
		var pause: Array = Catalog.events.every_s
		var first := _next == 0.0
		_next = _sim.time + _sim.rng.randf_range(pause[0], pause[1])
		var most: Array = Catalog.events.count
		var want := clampi(roundi(_sim.souls.zones * float(Catalog.events.per_zone)), int(most[0]), int(most[1]))
		for i in (want if first else 1):
			if active.size() < want:
				_announce(first)


func _join(e: Dictionary, c: SimCreature) -> void:
	e.joined[c.id] = true
	c.count("events_joined")
	c.life.events += 1
	_sim.gain_xp(c, 30.0)
	if e.game:
		c.count("games_played")


## Un evento in un punto qualunque della mappa, lontano dagli altri e mai sotto gli occhi di qualcuno.
func _announce(first: bool) -> void:
	var rng := _sim.rng
	var p := Vector2.INF
	var best := -INF
	for i in 6:
		var q := _sim.random_open_pos(60.0, 0.9)
		var gap := _sim.world.radius
		for e in active:
			gap = minf(gap, q.distance_to(e.pos))
		if not _sim._is_visible(q) and gap > best:
			best = gap
			p = q
	if p == Vector2.INF:
		return
	var flowing := active.any(func(e: Dictionary) -> bool: return e.type in ["current", "vortex"])      # una corrente alla volta
	var game := rng.randf() < float(Catalog.events.game_share)
	var pool: Array = Catalog.events.games if game else (Catalog.events.everywhere if rng.randf() < 0.55 else Catalog.biomes[_sim.world.biome_at(p)].events)
	pool = pool.filter(func(t: String) -> bool: return t != _last and not (flowing and t in ["current", "vortex"]))
	if pool.is_empty():
		return
	_last = pool[rng.randi() % pool.size()]
	var wait: Array = Catalog.events.wait_s
	var e := _new(_last, p, _nearest(p))
	e.asleep = true
	e.until = _sim.time + rng.randf_range(wait[0], wait[1]) * (rng.randf_range(0.5, 1.0) if first else 1.0)
	active.append(e)
	_sim.out.append({"t": "event", "on": true, "e": public_info(e)})


func _nearest(p: Vector2) -> SimCreature:
	var best: SimCreature = null
	for c in _sim._people:
		if c.alive and (best == null or c.pos().distance_squared_to(p) < best.pos().distance_squared_to(p)):
			best = c
	return best


## Le aree seguono lo sguardo di chi le ha vicine: un colosso non deve stare più largo del cerchio in cui gioca.
func _reach(type: String, who: SimCreature) -> float:
	var world := _sim.world
	return float(Catalog.events.types[type].radius) * maxf(world.view, world.view_half(who.mass if who else float(_sim.rules.start)) / 640.0)


func _new(type: String, p: Vector2, who: SimCreature) -> Dictionary:
	var def: Dictionary = Catalog.events.types[type]
	_serial += 1
	return {"id": _serial - 1, "type": type, "pos": p, "r": _reach(type, who), "until": 0.0, "asleep": false, "boss": 0, "joined": {},
		"game": bool(def.get("game", false)), "score": {}, "names": {}, "anchor": 0}


## Fa cominciare un evento qui e adesso.
func start(type: String, p: Vector2, who: SimCreature = null) -> Dictionary:
	var e := _new(type, p, who if who else _nearest(p))
	active.append(e)
	_wake(e, who if who else _nearest(p))
	return e


func _wake(e: Dictionary, who: SimCreature) -> void:
	var type: String = e.type
	var def: Dictionary = Catalog.events.types[type]
	var p: Vector2 = e.pos
	var world := _sim.world
	var mass := who.mass if who else float(_sim.rules.start)
	var grown := _sim.swell(mass)
	e.r = _reach(type, who)
	# Chi l'ha svegliato deve ancora arrivarci: il tempo del gioco parte con qualche secondo in più.
	e.until = _sim.time + float(def.duration) + (float(Catalog.events.approach_s) if e.asleep and e.game else 0.0)
	e.asleep = false
	e.anchor = who.id if who else 0
	var rng := _sim.rng
	for pair: Array in [["food", "amount"], ["also", "more"]]:
		if def.has(pair[0]):
			for i in int(def[pair[1]]):
				_sim.add_food(_sim.scatter(p, Vector2(rng.randfn(), rng.randfn()) * float(e.r) * float(def.get("tight", 0.45)), 12.0), def[pair[0]])
	if def.has("carcass"):
		_sim.carcasses.fall(p, float(e.r), int(def.carcass))
	for i in int(def.get("boosts", 0)):
		_sim.add_boost(_sim.scatter(p, Vector2(rng.randfn(), rng.randfn()) * float(e.r) * 0.42, 30.0))
	match type:
		"migration":
			_herd(e, CreatureGenerator.random(rng.randi(), 5 + world.stage * 5, "grazer", {}, world.stage), int(def.herd), _sim.rules.herd, grown, 130.0, 1700.0)
		"shoal":
			_herd(e, CreatureGenerator.random(rng.randi(), 12, "shoal", {}, 2), int(def.herd), _sim.rules.shoal, grown, 150.0, 2400.0)
		"predator":
			var bp := CreatureGenerator.random(rng.randi(), 28, "hunter", {}, world.stage)
			var big := float(_sim.rules.boss) if grown <= 1.0 else maxf(float(_sim.rules.boss), mass * 1.35)
			var boss := _sim.spawn_custom(bp, big * (1.0 + 0.18 * maxi(_sim.players - 1, 0)), p, SimCreature.Kind.BOSS, AiBrain.Mode.BOSS)
			boss.pace *= 0.8
			e.boss = boss.id
		"current":
			world.event_flow = Vector2.from_angle(rng.randf() * TAU) * float(def.force)
			world.event_spin = 0.0
			world.event_flow_pos = p
			world.event_flow_radius = float(e.r)
		"vortex":
			world.event_flow = Vector2.ZERO
			world.event_spin = float(def.spin) * (1.0 if rng.randf() < 0.5 else -1.0)
			world.event_flow_pos = p
			world.event_flow_radius = float(e.r)
		"golden":
			var fish := _sim.spawn_custom(CreatureGenerator.random(rng.randi(), 12, "shoal", {}, maxi(world.stage, 2) if world.stage > 0 else 0), maxf(mass * float(def.mass) / maxf(float(_sim.rules.swallow_ratio) * 0.3, 1.0), 1.5), p, SimCreature.Kind.FAUNA, AiBrain.Mode.GOLDEN)
			fish.mark = SimCreature.MARK_GOLD
			fish.pace = 1.0
			fish.stride = float(_sim.rules.stride)
			fish.name = "★"
			e.boss = fish.id
		"rings":
			e["pts"] = _course(p, world.view_half(mass) * float(def.step), int(def.count), who)
			e.pos = e.pts[0]
			e["best"] = 0
		"siege":
			var most: Array = def.strength
			e["foes"] = []
			for i in int(def.hunters):
				var bp := CreatureGenerator.random(rng.randi(), 20, "hunter", {}, world.stage)
				var c := _sim.spawn_custom(bp, mass * rng.randf_range(most[0], most[1]), p + Vector2.from_angle(TAU * i / int(def.hunters)) * float(e.r) * 1.15, SimCreature.Kind.BOT, AiBrain.Mode.BOT, "siege_%d" % e.id)
				c.brain.aggression = 1.0
				c.brain.prudence = 0.0
				c.stride = float(_sim.rules.stride)
				e.foes.append(c.id)
	_sim.out.append({"t": "event", "on": true, "e": public_info(e)})


func _herd(e: Dictionary, bp: Dictionary, n: int, sizes: Array, grown: float, spread: float, trip: float) -> void:
	var rng := _sim.rng
	var view := _sim.world.view
	var heading := Vector2.from_angle(rng.randf() * TAU)
	for i in n:
		var c := _sim.spawn_custom(bp, rng.randf_range(sizes[0], sizes[1]) * grown, e.pos + Vector2(rng.randfn(), rng.randfn()) * spread * view * minf(grown, 2.5), SimCreature.Kind.FAUNA, AiBrain.Mode.FAUNA, "migration_%d" % e.id)
		c.brain.home = _sim.world.resolve(e.pos + heading * trip * view, 80.0)


## Percorso della corsa: anelli in acqua libera, ognuno a un passo dal precedente e con una curva dolce.
func _course(from: Vector2, step: float, n: int, who: SimCreature) -> Array:
	var rng := _sim.rng
	var out := [_sim.world.resolve(from, 60.0)]
	var angle := (from - who.pos()).angle() if who else rng.randf() * TAU
	for i in n - 1:
		var at: Vector2 = out[-1]
		var spot := Vector2.INF
		for k in 8:
			var a := angle + rng.randf_range(-0.9, 0.9) * (1.0 + k * 0.25)
			var q := at + Vector2.from_angle(a) * step
			if _sim.world.within(q, 400.0 * _sim.world.view) and _sim.world.is_open(q, 60.0):
				spot = q
				angle = a
				break
		if spot == Vector2.INF:
			angle = (-at).angle()
			spot = _sim.world.resolve(at + Vector2.from_angle(angle) * step, 60.0)
		out.append(spot)
	return out


func _finish(e: Dictionary, gone: bool) -> void:
	if e.type in ["current", "vortex"]:
		_sim.world.event_flow_radius = 0.0
		_sim.world.event_spin = 0.0
	if e.boss > 0 and not gone:
		_sim.remove_creature(e.boss)
	for id: int in e.get("foes", []):
		var c: SimCreature = _sim.creatures.get(id)
		if c:
			c.brain.aggression = 0.2      # finito l'assedio tornano pesci qualunque
			c.party = ""
	if e.game:
		_award(e)
	_sim.out.append({"t": "event", "on": false, "e": public_info(e), "won": gone})


func public_info(e: Dictionary) -> Dictionary:
	var info := {"id": e.id, "type": e.type, "x": e.pos.x, "y": e.pos.y, "r": e.r, "left": maxf(float(e.until) - _sim.time, 0.0)}
	if e.asleep:
		info["zz"] = true
	if e.type in ["current", "vortex"] and not e.asleep:
		info["fx"] = _sim.world.event_flow.x
		info["fy"] = _sim.world.event_flow.y
		info["spin"] = _sim.world.event_spin
	if e.has("pts"):
		info["pts"] = e.pts.map(func(p: Vector2) -> Array: return [roundi(p.x), roundi(p.y)])
	return info


# --- minigiochi ---------------------------------------------------------------

func _play(e: Dictionary, dt: float) -> void:
	var def: Dictionary = Catalog.events.types[e.type]
	match e.type:
		"golden":
			var fish: SimCreature = _sim.creatures.get(e.boss)
			if fish:
				e.pos = fish.pos()
		"rings":
			for c in _sim._people:
				if not c.alive or c.docked:
					continue
				var at := int(e.score.get(c.id, 0))
				if at < e.pts.size() and c.pos().distance_to(e.pts[at]) < float(e.r) + c.radius() * 0.4:
					if at == 0 and not e.joined.has(c.id):
						_join(e, c)
					_gain(e, c, 1.0)
					c.count("rings_passed")
					_sim.prize(c, float(def.each), 2.0, 8.0)
					_sim.out.append({"t": "ring", "id": c.id, "n": at + 1, "of": e.pts.size(), "x": roundi(e.pts[at].x), "y": roundi(e.pts[at].y)})
					if at + 1 >= e.pts.size():
						e.best += 1
						_prize(e, c, e.best)
		"king", "siege":
			if _sim.tick_count % 4 == 0:
				for c: SimCreature in _sim.grid.query(e.pos, float(e.r)):
					if c.alive and not c.docked and c.pos().distance_to(e.pos) < float(e.r) and (c.kind == SimCreature.Kind.PLAYER or (e.type == "king" and c.kind == SimCreature.Kind.BOT)):
						_gain(e, c, dt * 4.0)
	if e.type in ["king", "frenzy"] and _sim.tick_count % 30 == 0:
		_lure(e)
	elif e.type == "siege" and _sim.tick_count % 30 == 0:
		for id: int in e.foes:
			var c: SimCreature = _sim.creatures.get(id)
			var prey := _nearest(e.pos)
			if c and prey and prey.pos().distance_to(e.pos) < float(e.r) * 1.3:
				c.brain.lure(prey.pos(), _sim.time + 2.0)
	if _sim.tick_count % 10 == e.id % 10:
		_tell(e)


## Un gioco attira anche i concorrenti: chi è nei dintorni va a prenderne parte.
func _lure(e: Dictionary) -> void:
	for c: SimCreature in _sim.grid.query(e.pos, float(e.r) * 2.6):
		if c.kind == SimCreature.Kind.BOT and c.brain and c.pos().distance_to(e.pos) > float(e.r) * 0.6 and _sim.rng.randf() < 0.5:
			c.brain.lure(e.pos + Vector2.from_angle(_sim.rng.randf() * TAU) * float(e.r) * _sim.rng.randf_range(0.0, 0.6), _sim.time + 4.0)


func _gain(e: Dictionary, c: SimCreature, amount: float) -> void:
	e.score[c.id] = float(e.score.get(c.id, 0.0)) + amount
	e.names[c.id] = c.name


## Un boccone: conta per la gara di chi mangia di più.
func ate(c: SimCreature) -> void:
	for e in active:
		if e.type == "frenzy" and not e.asleep and c.pos().distance_to(e.pos) < float(e.r):
			_gain(e, c, 1.0)
			if c.kind == SimCreature.Kind.PLAYER and not e.joined.has(c.id):
				_join(e, c)


## Qualcuno ha preso qualcun altro: se era il pesce d'oro, ha vinto.
func caught(by: SimCreature, prey: SimCreature) -> void:
	if prey.mark & SimCreature.MARK_GOLD == 0 or by.kind != SimCreature.Kind.PLAYER:
		return
	for e in active:
		if e.boss == prey.id and not e.asleep and e.type == "golden":
			by.count("golden_caught")
			_gain(e, by, 1.0)
			_prize(e, by, 1)


## Dentro un banchetto tutto vale il doppio.
func doubles(p: Vector2) -> bool:
	for e in active:
		if e.type == "feast" and not e.asleep and p.distance_to(e.pos) < float(e.r):
			return true
	return false


func _ranking(e: Dictionary) -> Array:
	var list: Array = e.score.keys()
	list.sort_custom(func(a: int, b: int) -> bool: return e.score[a] > e.score[b] or (e.score[a] == e.score[b] and a < b))
	return list


## Punteggio e classifica a chi sta giocando o ha il gioco in vista.
func _tell(e: Dictionary) -> void:
	var list := _ranking(e)
	var top := list.slice(0, 3).map(func(id: int) -> Array: return [str(e.names.get(id, "")), snappedf(float(e.score[id]), 0.1), id])
	for c in _sim._people:
		if not e.joined.has(c.id) and c.pos().distance_to(e.pos) > _sim.world.view_half(c.mass) * 6.0:
			continue
		_sim.out.append({"t": "game", "id": c.id, "e": e.id, "s": snappedf(float(e.score.get(c.id, 0.0)), 0.1), "n": list.find(c.id) + 1, "of": list.size(), "top": top,
			"x": roundi(e.pos.x), "y": roundi(e.pos.y), "left": snappedf(maxf(float(e.until) - _sim.time, 0.0), 0.1)})


## Fine del gioco: premi ai primi che hanno raggiunto il minimo. Anelli e pesce d'oro si pagano al momento.
func _award(e: Dictionary) -> void:
	if e.type in ["rings", "golden"]:
		return
	var need := float(Catalog.events.types[e.type].get("need", 0))
	var place := 0
	for id: int in _ranking(e):
		if float(e.score[id]) < need:
			break
		place += 1
		var c: SimCreature = _sim.creatures.get(id)
		if c and c.alive and c.kind == SimCreature.Kind.PLAYER:
			_prize(e, c, place)


func _prize(e: Dictionary, c: SimCreature, place: int) -> void:
	var def: Dictionary = Catalog.events.types[e.type]
	var places: Array = Catalog.events.places
	var k := float(places[place - 1]) if place <= places.size() else 0.2
	var points := _sim.prize(c, float(def.prize) * k, float(def.dna) * k, float(def.xp) * k)
	c.last_activity = _sim.time
	if place == 1:
		c.count("games_won")
	if place <= places.size():      # sul podio: la sfida conta per il passaggio al mondo successivo
		_sim.trial(c)
	_sim.out.append({"t": "prize", "id": c.id, "k": e.type, "place": place, "m": roundf(points), "dna": roundi(float(def.dna) * k), "xp": roundi(float(def.xp) * k)})


func visibility_at(p: Vector2) -> float:
	for e in active:
		if e.type == "murk" and not e.asleep and p.distance_to(e.pos) < float(e.r):
			return 0.55
	return 1.0
