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
var food_target := 900
var rewards_enabled := true
var friendly_fire := false
var difficulty := 1.0
var players := 0
var timings := PackedInt32Array()      ## microsecondi dell'ultimo tick: IA, moto, cibo, contatti, vita
var ai_time_us := 0                     ## tempo IA dell'ultimo tick (debug)
var view_range := 1500.0

var _next_id := 1
var _herds: Array[Dictionary] = []
var _respawns: Array[Dictionary] = []
var _names := {}


func _init(config: Dictionary = {}) -> void:
	var w: Dictionary = Catalog.balance.world
	rng.seed = int(config.get("seed", randi()))
	world = WorldDef.generate(int(config.get("seed", 1)), str(config.get("biome", "surface")), float(config.get("radius", w.radius)))
	bots_target = int(config.get("bots", w.bots))
	fauna_target = int(config.get("fauna", w.fauna))
	food_target = int(config.get("food", w.food_target))
	rewards_enabled = bool(config.get("rewards", true))
	friendly_fire = bool(config.get("friendly_fire", false))
	difficulty = float(config.get("difficulty", 1.0))
	view_range = Catalog.num("net/view_base") + 500.0
	events = EventDirector.new(self)
	events.enabled = bool(config.get("events", true))
	for i in food_target:
		_spawn_food()
	foods.flush()
	for i in 7:
		_herds.append({"bp": CreatureGenerator.random(rng.randi(), rng.randi_range(1, 6), ["grazer", "cleaner", "drifter", "grazer"][i % 4]), "home": random_open_pos(60.0), "mass": rng.randf_range(4.5, 13.0)})
	for i in fauna_target:
		_spawn_fauna()
	for i in bots_target:
		_spawn_bot(true)


# --- popolazione --------------------------------------------------------------

func _register(c: SimCreature) -> SimCreature:
	c.id = _next_id
	_next_id = _next_id % 65000 + 1
	while creatures.has(_next_id):
		_next_id = _next_id % 65000 + 1
	c.health = c.stats.max_health(c.mass)
	c.energy = c.stats.max_energy()
	c.last_tier = Progression.tier_of(c.mass)
	c.reset_life(time)
	creatures[c.id] = c
	return c


func add_player(account: String, display: String, bp: Dictionary, level: int, party: String = "", start_mass: float = -1.0) -> SimCreature:
	var c := SimCreature.new()
	c.kind = SimCreature.Kind.PLAYER
	c.account = account
	c.name = display
	c.level = level
	c.party = party
	c.set_blueprint(bp)
	c.mass = start_mass if start_mass > 0.0 else Catalog.num("mass/start")
	c.motion.pos = spawn_point(party)
	c.motion.angle = rng.randf() * TAU
	c.protect_until = time + Catalog.num("combat/spawn_protection")
	_register(c)
	players += 1
	return c


func remove_creature(id: int) -> void:
	var c: SimCreature = creatures.get(id)
	if c == null:
		return
	if c.kind == SimCreature.Kind.PLAYER:
		players -= 1
	creatures.erase(id)


## Punto di ingresso: vicino ai compagni di party se presenti, altrimenti zona tranquilla del bioma principale.
func spawn_point(party: String = "") -> Vector2:
	if party != "":
		for c: SimCreature in creatures.values():
			if c.party == party and c.alive and c.kind == SimCreature.Kind.PLAYER:
				var spread := Catalog.num("party/spawn_spread")
				return world.resolve(c.pos() + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(spread * 0.4, spread), 30.0)
	var best := Vector2.ZERO
	var best_score := -INF
	for i in 14:
		var p := random_open_pos(40.0, 0.55)
		var score := 0.0
		for c: SimCreature in creatures.values():
			if c.mass > 24.0:
				var d := c.pos().distance_to(p)
				if d < 900.0:
					score -= (900.0 - d) * c.mass * 0.01
		if score > best_score:
			best_score = score
			best = p
	return best


func random_open_pos(r: float, reach: float = 0.95) -> Vector2:
	var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * world.radius * reach
	return world.resolve(world.resolve(p, r), r)


func _spawn_bot(initial: bool = false) -> void:
	var c := SimCreature.new()
	c.kind = SimCreature.Kind.BOT
	c.level = clampi(int(1 + absf(rng.randfn(0.0, 7.0)) * difficulty), 1, 40)
	c.set_blueprint(CreatureGenerator.random(rng.randi(), c.level))
	c.name = c.blueprint.name
	# Distribuzione di massa a coda lunga: molti piccoli, pochi dominanti.
	c.mass = clampf(9.0 * exp(absf(rng.randfn(0.0, 1.15 if initial else 0.45))), 8.0, 420.0)
	c.motion.pos = _hidden_spawn(c.radius(), 0.25 if c.mass > 90.0 else 0.0)
	c.motion.angle = rng.randf() * TAU
	c.brain = AiBrain.new(rng, AiBrain.Mode.BOT, difficulty)
	_register(c)


func _spawn_fauna() -> void:
	var index := rng.randi() % _herds.size()
	var herd := _herds[index]
	var c := SimCreature.new()
	c.kind = SimCreature.Kind.FAUNA
	c.party = "herd_%d" % index
	c.set_blueprint(herd.bp)
	c.name = herd.bp.name
	c.mass = float(herd.mass) * rng.randf_range(0.8, 1.25)
	c.motion.pos = world.resolve(herd.home + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0, 260), 20.0)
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
		if c.kind == SimCreature.Kind.PLAYER and c.pos().distance_squared_to(p) < margin * margin:
			return true
	return false


func _hidden_spawn(r: float, min_reach: float = 0.0) -> Vector2:
	for i in 10:
		var p := random_open_pos(r)
		if p.length() > world.radius * min_reach and not _is_visible(p):
			return p
	return random_open_pos(r)


func _balance_population() -> void:
	var bots := 0
	var fauna := 0
	for c: SimCreature in creatures.values():
		if c.kind == SimCreature.Kind.BOT:
			bots += 1
		elif c.kind == SimCreature.Kind.FAUNA:
			fauna += 1
	var want := maxi(bots_target - players, bots_target / 3)
	if bots < want:
		_spawn_bot()
	elif bots > want:
		# Riduzione graduale: si ritira solo un bot lontano da tutti i giocatori.
		for c: SimCreature in creatures.values():
			if c.kind == SimCreature.Kind.BOT and c.far:
				remove_creature(c.id)
				break
	if fauna < fauna_target:
		_spawn_fauna()


# --- cibo ---------------------------------------------------------------------

func _spawn_food() -> void:
	var p: Vector2
	if rng.randf() < 0.62 and not world.hotspots.is_empty():
		var total := 0.0
		for h in world.hotspots:
			total += h.w
		var pick := rng.randf() * total
		var spot: Dictionary = world.hotspots[0]
		for h in world.hotspots:
			pick -= h.w
			if pick <= 0.0:
				spot = h
				break
		p = spot.pos + Vector2(rng.randfn(), rng.randfn()) * float(spot.r) * 0.5
		if spot.kind == "hidden" and rng.randf() < 0.25:
			add_food(world.resolve(p, 12.0), "nectar")
			return
	else:
		p = random_open_pos(12.0, 0.98)
	p = world.resolve(p, 12.0)
	var biome: Dictionary = Catalog.biomes[world.biome_at(p)]
	if rng.randf() > float(biome.density):
		return
	var roll := rng.randf()
	for id: String in biome.food:
		roll -= float(biome.food[id])
		if roll <= 0.0:
			add_food(p, id)
			return
	add_food(p, "algae")


func add_food(p: Vector2, id: String, amount: float = 1.0) -> int:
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
		var def: Dictionary = Catalog.foods[Catalog.food_ids[foods.type[id]]]
		var eff := food_efficiency(c, def.kind)
		if eff < 0.05:
			continue
		_consume(c, id, def, eff)
		ate += 1
		if ate >= 5:
			break


static func food_efficiency(c: SimCreature, kind: String) -> float:
	return food_efficiency_of(c.stats, kind)


static func food_efficiency_of(stats: CreatureStats, kind: String) -> float:
	return 1.0 if kind == "any" else float(stats.diet.get(kind, 0.0))


func _consume(c: SimCreature, id: int, def: Dictionary, eff: float) -> void:
	var amount := foods.value[id]
	eaten[id] = c.id
	foods.remove(id)
	add_mass(c, float(def.mass) * amount * eff)
	c.energy = minf(c.energy + float(def.energy) * lerpf(0.5, 1.0, minf(eff, 1.0)), c.stats.max_energy())
	if c.kind != SimCreature.Kind.PLAYER:
		return
	c.last_activity = time
	c.count("food_eaten")
	c.count(def.stat)
	c.life.food += 1
	gain_dna(c, float(def.dna))
	gain_xp(c, float(def.xp))
	if _active_party(c) > 1:
		c.count("party_food")


func add_mass(c: SimCreature, amount: float) -> void:
	var cap := c.stats.max_health(c.mass)
	c.mass += amount / (1.0 + c.mass / Catalog.num("mass/gain_falloff"))
	c.health *= c.stats.max_health(c.mass) / cap      # crescere non fa perdere vita in proporzione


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
	killer.life.kills += 1
	killer.last_activity = time


# --- combattimento ------------------------------------------------------------

func hostile(a: SimCreature, b: SimCreature) -> bool:
	if a == b or not a.alive or not b.alive or a.docked or b.docked:
		return false
	if a.party != "" and a.party == b.party:
		return friendly_fire
	return time >= a.protect_until and time >= b.protect_until


func try_attack(c: SimCreature) -> bool:
	if not _pay(c, "bite"):
		return false
	c.attack_until = time + 0.38
	c.protect_until = minf(c.protect_until, time)
	c.hide_until = 0.0
	c.motion.vel += Vector2.from_angle(c.motion.angle) * Catalog.num("combat/bite_lunge") * minf(c.stats.speed, 1.2)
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
		"hide":
			c.hide_until = time + float(def.duration)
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
					damage(c, o, float(def.damage) * pow(c.mass / 10.0, 0.3) * (1.0 - 0.4 * o.stats.resist))
		"cloud":
			clouds.append({"pos": p, "r": float(def.range) + r, "until": time + float(def.duration), "slow": float(def.slow), "owner": c.id})
		"heal":
			for o: SimCreature in grid.query(p, float(def.range) + r):
				if o == c or (c.party != "" and o.party == c.party):
					var cap := o.stats.max_health(o.mass)
					o.health = minf(o.health + cap * float(def.fraction) * (1.0 + c.stats.support), cap)
	if id != "hide":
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
	var swallow: bool = a.mass > b.mass * float(cb.swallow_ratio) and a.stats.diet.meat > 0.3
	amount = minf(amount, cap * float(cb.swallow_hit_fraction if swallow else cb.max_hit_fraction))
	b.health -= amount
	b.last_combat = time
	a.last_combat = time
	if a.kind == SimCreature.Kind.PLAYER:
		a.last_activity = time
	b.hide_until = 0.0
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
	var p := c.pos()
	var sa := c.stats.body_scale(c.mass)
	var ra := c.stats.bound * sa
	for o: SimCreature in grid.query(p, ra + 190.0):
		if o.id <= c.id or not o.alive or o.docked:
			continue
		var sb := o.stats.body_scale(o.mass)
		var rb := o.stats.bound * sb
		var delta := o.pos() - p
		var reach := ra + rb + 40.0
		if delta.length_squared() > reach * reach:
			continue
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


## Sovrapposizione tra catene di cerchi. x = profondità massima (<= 0 nessun contatto).
func _overlap(a: SimCreature, sa: float, b: SimCreature, sb: float) -> Vector2:
	var best := -INF
	for i in a.stats.hit_radii.size():
		var pa := a.motion.pos + (a.stats.hit_centers[i] * sa).rotated(a.motion.angle)
		var r1 := a.stats.hit_radii[i] * sa
		for k in b.stats.hit_radii.size():
			var pb := b.motion.pos + (b.stats.hit_centers[k] * sb).rotated(b.motion.angle)
			best = maxf(best, r1 + b.stats.hit_radii[k] * sb - pa.distance_to(pb))
	return Vector2(best, 0.0)


func _distance_to_body(p: Vector2, b: SimCreature, sb: float) -> float:
	var best := INF
	for k in b.stats.hit_radii.size():
		var pb := b.motion.pos + (b.stats.hit_centers[k] * sb).rotated(b.motion.angle)
		best = minf(best, p.distance_to(pb) - b.stats.hit_radii[k] * sb)
	return best


func _strike(a: SimCreature, sa: float, b: SimCreature, sb: float, touching: bool) -> void:
	if time < a.contact_ready or time < a.stun_until:
		return
	var cb: Dictionary = Catalog.balance.combat
	var attacking := time < a.attack_until
	var total := 0.0
	var origin := a.pos()
	var mouth := a.pos() + (a.stats.mouth_offset * sa).rotated(a.motion.angle)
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
			total += float(w.dmg) * 7.0 * pow(a.mass / 10.0, 0.34) * (0.55 + minf(closing / 220.0, 1.4))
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
			var back := reflect * (float(cb.spike_reflect) * total + 5.0 * pow(b.mass / 10.0, 0.34))
			a.health -= minf(back, a.stats.max_health(a.mass) * 0.2)
			a.damagers[b.id] = [float((a.damagers.get(b.id, [0.0, time]) as Array)[0]) + back, time]
			out.append({"t": "fx", "k": "hit", "id": a.id, "p": origin, "v": roundi(back), "a": b.id})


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
		_reward_kill(killer, c)
		if c.kind == SimCreature.Kind.BOSS:
			_reward_boss(c)
	# I resti restano nel mondo: la massa torna all'ecosistema.
	var pieces := clampi(int(2.0 + sqrt(c.mass) * 0.9), 2, 16)
	var worth := c.mass * Catalog.num("mass/remains_fraction") / (pieces * float(Catalog.foods.remains.mass))
	for i in pieces:
		add_food(world.resolve(c.pos() + Vector2.from_angle(rng.randf() * TAU) * c.radius() * rng.randf_range(0.1, 1.3), 10.0), "remains", clampf(worth, 0.4, 12.0))
	out.append({"t": "death", "id": c.id, "p": c.pos(), "by": killer.id if killer else 0, "name": c.name, "killer": ("boss" if killer.kind == SimCreature.Kind.BOSS else killer.name) if killer else "", "cause": cause})
	if c.kind == SimCreature.Kind.PLAYER:
		players -= 1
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
	var watchers := PackedVector2Array()
	for c: SimCreature in list:
		grid.insert(c.motion.pos, c)
		if c.kind == SimCreature.Kind.PLAYER:
			watchers.append(c.motion.pos)
	var t0 := Time.get_ticks_usec()
	for c: SimCreature in list:
		if c.brain:
			if (tick_count + c.id) % 10 == 0:
				c.far = _far_from(watchers, c.motion.pos)
			c.brain.update(self, c, dt)
	ai_time_us = Time.get_ticks_usec() - t0
	var t1 := Time.get_ticks_usec()
	for c: SimCreature in list:
		if c.brain:
			# LOD di simulazione: gli organismi lontani avanzano a un terzo della frequenza.
			if not c.far:
				_move(c, dt)
			elif (tick_count + c.id) % 3 == 0:
				_move(c, dt * 3.0)
	var t2 := Time.get_ticks_usec()
	for c: SimCreature in list:
		if c.alive and not c.docked and (not c.far or (tick_count + c.id) % 3 == 0):
			_feed(c)
	var t3 := Time.get_ticks_usec()
	for c: SimCreature in list:
		if c.alive and not c.far:
			_contacts(c)
	var t4 := Time.get_ticks_usec()
	for c: SimCreature in list:
		if c.alive:
			if not c.far:
				_vitals(c, dt)
			elif (tick_count + c.id) % 3 == 0:
				_vitals(c, dt * 3.0)
	var t5 := Time.get_ticks_usec()
	timings = PackedInt32Array([ai_time_us, t2 - t1, t3 - t2, t4 - t3, t5 - t4])
	_update_clouds()
	events.update(dt)
	for i in 8:
		if foods.count < food_target:
			_spawn_food()
	if tick_count % 20 == 0:
		_balance_population()


func _far_from(watchers: PackedVector2Array, p: Vector2) -> bool:
	for w in watchers:
		if w.distance_squared_to(p) < view_range * view_range:
			return false
	return true


func _move(c: SimCreature, dt: float) -> void:
	step_motion(c, c.dir, c.want_sprint, dt)


## Un passo di moto con contabilità dell'energia. Usato anche per gli input dei giocatori.
func step_motion(c: SimCreature, dir: Vector2, sprint: bool, dt: float) -> void:
	if not c.alive or c.docked:
		return
	c.sprinting = sprint and dir.length() > 0.1 and c.energy > (2.0 if c.sprinting else 12.0)
	if c.sprinting:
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
	if c.mass > float(m.decay_start) and c.kind != SimCreature.Kind.BOSS:
		c.mass -= (c.mass - float(m.decay_start)) * float(m.decay_rate) * dt
	if c.health <= 0.0:
		_die(c, "combat" if time - c.last_combat < 6.0 else "starvation")
		return
	if c.kind == SimCreature.Kind.PLAYER:
		_player_progress(c, dt)
	elif c.kind == SimCreature.Kind.BOT:
		var tier := Progression.tier_of(c.mass)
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
	c.count_max("max_mass", c.mass)
	c.life.max_mass = maxf(c.life.max_mass, c.mass)
	if time - c.last_activity < 45.0:
		gain_dna(c, float(e.survival_dna_per_minute) / 60.0 * dt)
		gain_xp(c, float(e.survival_xp_per_minute) / 60.0 * dt)
		if tick_count % 20 == 0 and _active_party(c) > 1:
			c.count("party_s", dt * 20.0)
	var tier := Progression.tier_of(c.mass)
	if tier != c.last_tier:
		if tier > c.last_tier:
			gain_xp(c, 25.0 * tier)
			out.append({"t": "tier", "id": c.id, "tier": tier, "p": c.pos()})
		c.last_tier = tier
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
		res.append({"i": c.id, "n": c.name, "m": roundi(c.mass), "b": c.kind == SimCreature.Kind.BOT, "k": int(c.life.get("kills", 0))})
	return res


func rank_of(c: SimCreature) -> int:
	var rank := 1
	for o: SimCreature in creatures.values():
		if (o.kind == SimCreature.Kind.PLAYER or o.kind == SimCreature.Kind.BOT) and o.mass > c.mass:
			rank += 1
	return rank


## Interrompe i riferimenti ciclici: da chiamare quando il mondo non serve più.
func dispose() -> void:
	creatures.clear()
	grid.clear()
	events = null
