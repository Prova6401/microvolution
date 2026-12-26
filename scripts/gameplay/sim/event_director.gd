class_name EventDirector
extends RefCounted
## Eventi dinamici decisi dal server. Ogni evento ha posizione, raggio e durata.

var enabled := true
var active: Array[Dictionary] = []     ## {id, type, pos, r, until, boss, joined}
var _sim_ref: WeakRef
var _sim: SimWorld:
	get: return _sim_ref.get_ref()
var _next := 0.0
var _serial := 1


func _init(sim: SimWorld) -> void:
	_sim_ref = weakref(sim)
	_next = float(Catalog.events.first)


func update(dt: float) -> void:
	for i in range(active.size() - 1, -1, -1):
		var e := active[i]
		var boss_dead: bool = e.boss > 0 and not _sim.creatures.has(e.boss)
		if _sim.time > float(e.until) or boss_dead:
			_finish(e, boss_dead)
			active.remove_at(i)
			continue
		if e.type == "eruption" and _sim.tick_count % 10 == 0:
			for c: SimCreature in _sim.grid.query(e.pos, float(e.r)):
				if c.alive and not c.docked and c.pos().distance_to(e.pos) < float(e.r) * 0.45:
					c.health -= c.stats.max_health(c.mass) * float(Catalog.events.types.eruption.damage) * 0.01 * (1.0 - c.stats.resist)
		if _sim.tick_count % 20 == 0:
			for c: SimCreature in _sim.grid.query(e.pos, float(e.r)):
				if c.kind == SimCreature.Kind.PLAYER and not e.joined.has(c.id) and c.pos().distance_to(e.pos) < float(e.r) and _sim.time - c.last_activity < 15.0:
					e.joined[c.id] = true
					c.count("events_joined")
					c.life.events += 1
					_sim.gain_xp(c, 30.0)
	if enabled and _sim.players > 0 and _sim.time > _next and active.size() < 2:
		_next = _sim.time + _sim.rng.randf_range(Catalog.events.interval[0], Catalog.events.interval[1])
		_start_random()


func _start_random() -> void:
	# L'evento nasce a distanza raggiungibile da un giocatore, non addosso a lui.
	var anchors := []
	for c: SimCreature in _sim.creatures.values():
		if c.kind == SimCreature.Kind.PLAYER:
			anchors.append(c)
	var anchor: SimCreature = anchors[_sim.rng.randi() % anchors.size()]
	var reach := _sim.world.view_half(anchor.mass)
	var p := _sim._around(anchor.pos(), 1.75 * reach, 3.2 * reach, 60.0)
	var pool: Array = Catalog.biomes[_sim.world.biome_at(p)].events
	start(pool[_sim.rng.randi() % pool.size()], p)


func start(type: String, p: Vector2) -> Dictionary:
	var def: Dictionary = Catalog.events.types[type]
	var e := {"id": _serial, "type": type, "pos": p, "r": float(def.radius) * _sim.world.view, "until": _sim.time + float(def.duration), "boss": 0, "joined": {}}
	_serial += 1
	var rng := _sim.rng
	if def.has("food"):
		for i in int(def.amount):
			_sim.add_food(_sim.scatter(p, Vector2(rng.randfn(), rng.randfn()) * float(e.r) * 0.45, 12.0), def.food)
	match type:
		"migration":
			var bp := CreatureGenerator.random(rng.randi(), 5 + _sim.world.stage * 5, "grazer", {}, _sim.world.stage)
			var heading := Vector2.from_angle(rng.randf() * TAU)
			for i in int(def.herd):
				var c := _sim.spawn_custom(bp, rng.randf_range(_sim.rules.herd[0], _sim.rules.herd[1]), p + Vector2(rng.randfn(), rng.randfn()) * 130.0 * _sim.world.view, SimCreature.Kind.FAUNA, AiBrain.Mode.FAUNA, "migration_%d" % e.id)
				c.brain.home = _sim.world.resolve(p + heading * 1700.0 * _sim.world.view, 80.0)
		"shoal":
			var bp := CreatureGenerator.random(rng.randi(), 12, "shoal", {}, 2)
			var heading := Vector2.from_angle(rng.randf() * TAU)
			for i in int(def.herd):
				var c := _sim.spawn_custom(bp, rng.randf_range(_sim.rules.shoal[0], _sim.rules.shoal[1]), p + Vector2(rng.randfn(), rng.randfn()) * 150.0 * _sim.world.view, SimCreature.Kind.FAUNA, AiBrain.Mode.FAUNA, "migration_%d" % e.id)
				c.brain.home = _sim.world.resolve(p + heading * 2400.0 * _sim.world.view, 80.0)
		"predator":
			var bp := CreatureGenerator.random(rng.randi(), 28, "hunter", {}, _sim.world.stage)
			var mass := float(_sim.rules.boss) * (1.0 + 0.18 * maxi(_sim.players - 1, 0))
			var boss := _sim.spawn_custom(bp, mass, p, SimCreature.Kind.BOSS, AiBrain.Mode.BOSS)
			boss.pace *= 0.8
			e.boss = boss.id
		"current":
			_sim.world.event_flow = Vector2.from_angle(rng.randf() * TAU) * float(def.force)
			_sim.world.event_flow_pos = p
			_sim.world.event_flow_radius = float(e.r)
	active.append(e)
	_sim.out.append({"t": "event", "on": true, "e": public_info(e)})
	return e


func _finish(e: Dictionary, boss_dead: bool) -> void:
	if e.type == "current":
		_sim.world.event_flow_radius = 0.0
	if e.boss > 0 and not boss_dead:
		_sim.remove_creature(e.boss)
	_sim.out.append({"t": "event", "on": false, "e": public_info(e), "won": boss_dead})


func public_info(e: Dictionary) -> Dictionary:
	var info := {"id": e.id, "type": e.type, "x": e.pos.x, "y": e.pos.y, "r": e.r, "left": maxf(float(e.until) - _sim.time, 0.0)}
	if e.type == "current":
		info["fx"] = _sim.world.event_flow.x
		info["fy"] = _sim.world.event_flow.y
	return info


func visibility_at(p: Vector2) -> float:
	for e in active:
		if e.type == "murk" and p.distance_to(e.pos) < float(e.r):
			return 0.55
	return 1.0
