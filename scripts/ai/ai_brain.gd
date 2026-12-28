class_name AiBrain
extends RefCounted
## Utility AI. Ogni organismo decide a intervalli irregolari usando solo ciò che può percepire:
## raggio e campo visivo derivano dalle sue statistiche, la vegetazione lo inganna.

enum Mode { BOT, FAUNA, GUARDIAN, BOSS, DUMMY, GOLDEN }
enum Goal { EXPLORE, FEED, FLEE, HUNT, REST, MIGRATE, DEFEND, GROUP }

var mode := Mode.BOT
var goal := Goal.EXPLORE
var home := Vector2.ZERO
var target_id := 0
var target_pos := Vector2.ZERO
var aggression := 0.5
var curiosity := 0.5
var prudence := 0.5
var territorial := 0.0
var cooperation := 0.3
var skill := 1.0

var _next_think := -1.0      ## < 0: appena nato, il primo pensiero cade in un istante casuale
var _goal_until := 0.0
var _wander := 0.0
var _side := 1.0
var _hurt_by := 0
var _hurt_time := -100.0
var _push := Vector2.ZERO    ## ultima correzione di evitamento
var _stuck := 0
var _last_pos := Vector2.ZERO
var _blocked := {}          ## bersagli irraggiungibili -> scadenza
var _lure := Vector2.ZERO    ## un evento che richiama fin lì
var _lure_until := -1.0
var _wait_from := -1.0       ## da quando sta in agguato
var _wait_next := 0.0        ## prima di allora non si apposta di nuovo


func _init(rng: RandomNumberGenerator, p_mode: Mode, difficulty: float) -> void:
	mode = p_mode
	aggression = rng.randf_range(0.2, 1.0)
	curiosity = rng.randf()
	prudence = rng.randf_range(0.2, 1.0)
	territorial = rng.randf() if rng.randf() < 0.3 else 0.0
	cooperation = rng.randf()
	skill = clampf(rng.randf_range(0.6, 1.0) * difficulty, 0.35, 1.4)
	_wander = rng.randf() * TAU
	_side = 1.0 if rng.randf() < 0.5 else -1.0
	match mode:
		Mode.FAUNA:
			aggression = 0.05
			skill = 0.6
		Mode.GUARDIAN, Mode.BOSS:
			aggression = 1.0
			territorial = 1.0
			prudence = 0.0


func on_hurt(by: int, time: float) -> void:
	_hurt_by = by
	_hurt_time = time
	_next_think = minf(_next_think, time + 0.12) if _next_think >= 0.0 else time + 0.12


## Richiamo di un evento: vale più del cibo qualunque, meno di una minaccia o di una preda facile.
func lure(p: Vector2, until: float) -> void:
	_lure = p
	_lure_until = until


## Continua un viaggio cominciato prima di comparire.
func travel(p: Vector2, until: float) -> void:
	goal = Goal.MIGRATE
	target_pos = p
	_goal_until = until


func update(sim: SimWorld, c: SimCreature, dt: float) -> void:
	if mode == Mode.DUMMY:
		c.dir = Vector2.ZERO
		return
	if mode == Mode.GOLDEN:
		_dart(sim, c)
		return
	if _next_think < 0.0:
		_next_think = sim.time + sim.rng.randf() * 0.5
	if sim.time >= _next_think:
		var base := 0.55 / skill if mode != Mode.FAUNA else 1.0
		_next_think = sim.time + base * sim.rng.randf_range(0.7, 1.3) * (3.0 if c.far else 1.0)
		_think(sim, c)
	_steer(sim, c, dt)


func _think(sim: SimWorld, c: SimCreature) -> void:
	var p := c.pos()
	var biome: Dictionary = Catalog.biomes[sim.world.biome_at(p)]
	var sight := c.stats.perception(float(biome.light_level)) * float(biome.visibility) * sim.events.visibility_at(p) * sim.world.sight_scale(c.mass) * c.bio.sight
	var forward := Vector2.from_angle(c.motion.angle)
	var half_fov := cos(deg_to_rad(105.0 + 70.0 * c.stats.fov))
	var hp := c.health / c.stats.max_health(c.mass)
	var hunger := 1.0 - c.energy / c.stats.max_energy()

	var threat := 0.0
	var threat_c: SimCreature = null
	var prey := 0.0
	var prey_c: SimCreature = null
	var friend: SimCreature = null
	var friend_d := INF
	var meat := float(c.stats.diet.meat)
	var gene := c.stats.gene
	var drives := _drives(c)
	var host: SimCreature = null       # un corpo grande a cui attaccarsi
	var host_d := INF
	var mates_prey := 0                # chi stanno già cacciando i compagni
	var leech := gene.has("parasite") and mode == Mode.BOT and sim.time >= c.bio.host_next and hp > 0.5
	for o: SimCreature in sim.grid.query(p, sight):
		if o == c or not o.alive or o.docked or o.mark & SimCreature.MARK_GOLD:
			continue
		var rel := o.pos() - p
		var d := rel.length()
		var limit := sight * (1.0 - o.shelter())
		if d > limit:
			continue
		if d > 1.0 and rel.dot(forward) / d < half_fov and d > limit * (0.35 + 0.4 * c.stats.sense):
			continue
		if (c.party != "" and o.party == c.party) or (c.stats.social != "" and Biology.friendly(sim, c, o)):
			if d < friend_d:
				friend_d = d
				friend = o
			if o.brain and o.brain.goal == Goal.HUNT:
				mates_prey = o.brain.target_id
			continue
		if sim.akin(c, o) and not sim.cannibal(o) and not sim.cannibal(c):
			if mode == Mode.FAUNA and o.kind == SimCreature.Kind.PLAYER and d < friend_d:
				friend_d = d      # i simili di chi gioca gli stanno volentieri vicino
				friend = o
			continue
		var near := 1.0 - d / maxf(sight, 1.0)
		var ratio := o.mass / c.mass
		if leech and d < host_d and ratio > float(Catalog.genetics.parasite.ratio) and Biology.hostable(sim, c, o):
			host = o
			host_d = d
		if ratio > 1.12 and (o.stats.diet.meat > 0.3 or (o.brain == null and o.stats.damage > 1.5)) and sim.time >= o.protect_until:
			var danger := minf((ratio - 0.9) * 0.9, 1.4) * near * (1.3 if o.brain and o.brain.target_id == c.id else 1.0)
			if danger > threat:
				threat = danger
				threat_c = o
		elif ratio < 0.92 and meat > 0.3 and sim.time >= o.protect_until and float(_blocked.get(o.id, 0.0)) < sim.time:
			var value := near * minf(ratio * 1.8 + 0.25, 1.2) * minf(meat, 1.4) * (1.0 - 0.5 * o.stats.defense)
			if gene.has("kin_food"):
				value *= 1.3 if Biology.kin(c, o) else 0.85
			if gene.has("gulp") and c.mass > o.mass * sim.swallow_need(c, o):
				value *= 1.35
			if o.id == mates_prey and gene.is_empty() == false:
				value *= 1.4
			if o.stats.gene.has("spite") or o.stats.gene.has("thorns"):
				value *= 0.8      # chi punge o è velenoso si lascia per ultimo
			if value > prey:
				prey = value
				prey_c = o
	if _hurt_by != 0 and sim.time - _hurt_time < 5.0:
		var foe: SimCreature = sim.creatures.get(_hurt_by)
		if foe and foe.alive:
			if foe.mass < c.mass * (1.0 + aggression * 0.5) and hp > 0.45 and (mode != Mode.FAUNA):
				prey = maxf(prey, 0.9)
				prey_c = foe
			else:
				threat = maxf(threat, 0.8)
				threat_c = foe

	var best := 0.14 + 0.16 * curiosity
	var next := Goal.EXPLORE
	var tid := 0
	var tpos := target_pos
	if c.bio.host > 0 or host:
		best = 0.85
		next = Goal.HUNT
		tid = c.bio.host if c.bio.host > 0 else host.id
		threat = 0.0
	elif threat_c and mode != Mode.BOSS and mode != Mode.GUARDIAN:
		var u := threat * (0.75 + 0.7 * prudence) * (1.5 - 0.5 * hp)
		if u > best:
			best = u
			next = Goal.FLEE
			tid = threat_c.id
	if prey_c:
		var u := prey * (0.35 + 0.75 * aggression + 0.5 * hunger) * clampf(hp * 1.6 - 0.2, 0.0, 1.0)
		if goal == Goal.HUNT and prey_c.id == target_id:
			u *= 1.25
		if mode == Mode.GUARDIAN and prey_c.pos().distance_to(home) > 620.0:
			u = 0.0
		if u > best:
			best = u
			next = Goal.HUNT
			tid = prey_c.id
	if hp < 0.45 and threat < 0.25 and mode == Mode.BOT:
		var u := (1.0 - hp) * (0.5 + 0.5 * prudence)
		var shelter := sim.world.nearest_thicket(p, 900.0)
		if u > best and shelter != Vector2.INF and c.mass < c.stride_from * 14.0:
			best = u
			next = Goal.REST
			tpos = shelter
	if next != Goal.FLEE and sim.time < _lure_until and best < 0.8:
		goal = Goal.MIGRATE
		target_id = 0
		target_pos = _lure
		_goal_until = _lure_until
		_abilities(sim, c, hp)
		return
	if next != Goal.FLEE:
		var food := _best_food(sim, c, minf(sight, 520.0 * sim.world.sight_scale(c.mass)))
		if food != Vector2.INF:
			var u := 0.36 + 0.5 * hunger + (0.12 if mode == Mode.FAUNA else 0.0)
			if u > best:
				best = u
				next = Goal.FEED
				tpos = food
		elif best < 0.4 and mode == Mode.BOT and sim.time > _goal_until:
			# Nessun cibo utile percepito: migrazione verso una zona ricca conosciuta.
			next = Goal.MIGRATE
			tpos = sim.near_hotspot(p) + Vector2.from_angle(sim.rng.randf() * TAU) * 150.0
			_goal_until = sim.time + clampf(p.distance_to(tpos) / 150.0, 8.0, 26.0)
		elif goal == Goal.MIGRATE and sim.time < _goal_until and best < 0.4:
			next = Goal.MIGRATE
			tpos = target_pos
	if mode == Mode.BOT and next != Goal.FLEE and not drives.is_empty():
		var wish := _instinct(sim, c, drives, next, best, hunger, prey_c)
		if wish.size() > 0:
			next = wish[0]
			tpos = wish[1]
			tid = 0
	if (mode == Mode.FAUNA or cooperation > 0.7 or c.stats.social != "") and next != Goal.REST and friend and friend_d > 170.0 and best < 0.45:
		next = Goal.GROUP
		tpos = friend.pos()
	if (mode == Mode.GUARDIAN or territorial > 0.6) and next == Goal.EXPLORE and p.distance_to(home) > 420.0 and home != Vector2.ZERO:
		next = Goal.DEFEND
		tpos = home
	if next == Goal.EXPLORE and (goal != Goal.EXPLORE or p.distance_to(target_pos) < 120.0 or sim.time > _goal_until):
		tpos = sim.random_open_pos(60.0) if mode != Mode.FAUNA else home + Vector2.from_angle(sim.rng.randf() * TAU) * sim.rng.randf_range(60, 480)
		tpos = p + (tpos - p).limit_length(1100.0 * sim.world.view)
		_goal_until = sim.time + sim.rng.randf_range(6, 12)
	goal = next
	target_id = tid
	target_pos = tpos

	# Bloccato contro un ostacolo: cambia lato di aggiramento e, se insiste, bersaglio.
	if p.distance_to(_last_pos) < 12.0 and c.dir.length() > 0.3 and not c.far:
		_stuck += 1
		_side = -_side
		if _stuck > 3:
			_blocked[target_id] = sim.time + 8.0
			target_pos = p + Vector2.from_angle(sim.rng.randf() * TAU) * 500.0
			goal = Goal.EXPLORE
			_goal_until = sim.time + 4.0
			_stuck = 0
	else:
		_stuck = 0
	_last_pos = p
	_abilities(sim, c, hp)


## Ciò che spinge questo corpo, secondo i suoi caratteri.
static func _drives(c: SimCreature) -> PackedStringArray:
	var out := PackedStringArray()
	for id in c.stats.genes:
		var what := str(Genetics.def(id).ai)
		if what != "" and not out.has(what):
			out.append(what)
	return out


## Il carattere cambia il modo di stare al mondo: chi cerca luce, chi il buio, chi una carcassa, chi un nascondiglio, chi
## i compagni. Restituisce [scopo, luogo], oppure niente se in questo momento vale quello che ha già deciso.
func _instinct(sim: SimWorld, c: SimCreature, drives: PackedStringArray, next: Goal, best: float, hunger: float, prey: SimCreature) -> Array:
	var p := c.pos()
	var view := sim.world.view
	if drives.has("carcass") and (next != Goal.HUNT or best < 0.75):
		var at := sim.carcasses.nearest(p, sim.world.view_half(c.mass) * 1.6 * (1.0 + float(c.stats.gene.get("scent_carcass", 0.0))))
		if at != Vector2.INF and at.distance_to(p) > c.radius() * 1.5:
			return [Goal.FEED, at]
	if drives.has("ambush") and sim.time >= _wait_next:
		var hidden := c.cover >= float(Catalog.genetics.ambush.cover)
		var close := prey != null and prey.pos().distance_to(p) < 240.0 * view + c.radius() + prey.radius()
		if hidden and not close and (next != Goal.FEED or hunger < 0.5):
			if _wait_from < 0.0:
				_wait_from = sim.time
			if sim.time - _wait_from < 14.0:
				return [Goal.REST, p]
			_wait_from = -1.0
			_wait_next = sim.time + 20.0
		elif not hidden and not close and next != Goal.FEED:
			var nest := sim.world.nearest_thicket(p, 1300.0 * view)
			if nest != Vector2.INF:
				return [Goal.REST, nest]
	if next != Goal.EXPLORE and next != Goal.MIGRATE:
		return []
	if goal == Goal.MIGRATE and sim.time < _goal_until and p.distance_to(target_pos) > 150.0 * view:
		return [Goal.MIGRATE, target_pos]
	for what in drives:
		match what:
			"home":
				if c.bio.home != Vector2.INF:
					home = c.bio.home
					if p.distance_to(home) > float(Catalog.genetics.home.radius) * view * 0.6:
						return [Goal.DEFEND, home]
				else:
					if sim.pastures.landmark(p) != Vector2.INF:
						return [Goal.REST, p]
					return _head_for(sim, p, sim.near_hotspot(p))
			"migrate":
				_wander += sim.rng.randf_range(-0.5, 0.5)
				var far := p + Vector2.from_angle(_wander) * 4200.0 * view
				if not sim.world.within(far, 600.0):
					_wander = (-p).angle()
					far = p + Vector2.from_angle(_wander) * 4200.0 * view
				return _head_for(sim, p, far)
			"group":
				if c.bio.allies == 0:
					var near: SimCreature = null
					for o: SimCreature in sim.grid.query(p, float(Catalog.genetics.social.range) * view * 1.7):
						if o != c and o.alive and Biology.friendly(sim, c, o) and (near == null or o.pos().distance_squared_to(p) < near.pos().distance_squared_to(p)):
							near = o
					if near:
						return [Goal.GROUP, near.pos()]
			"light", "dark", "nutrients", "bottom", "open", "detritus", "particle", "phyto", "grass", "macro", "alga", "shelled", "plant":
				var here := _worth(sim, p, what)
				if here > 0.6 and what in ["light", "nutrients"] and hunger > 0.15 and hunger < 0.8:
					return [Goal.REST, p]      # si gode ciò che ha trovato
				var most := here + 0.08
				var goal_pos := Vector2.INF
				for i in 9:      # vicino, lontano e lontanissimo: a parità conviene il più vicino
					var q := p + Vector2.from_angle(_wander + i * TAU * 0.382) * 1200.0 * pow(2.75, i % 3) * sim.rng.randf_range(0.7, 1.3) * view
					if not sim.world.within(q, 400.0):
						continue
					var v := _worth(sim, q, what) - 0.04 * (i % 3)
					if v > most:
						most = v
						goal_pos = q
				if goal_pos != Vector2.INF:
					return _head_for(sim, p, goal_pos)
	return []


func _head_for(sim: SimWorld, p: Vector2, to: Vector2) -> Array:
	_goal_until = sim.time + clampf(p.distance_to(to) / (150.0 * sim.world.view), 6.0, 60.0)
	return [Goal.MIGRATE, to]


## Quanto un luogo offre ciò che un carattere cerca, da 0 a 1.
static func _worth(sim: SimWorld, p: Vector2, what: String) -> float:
	match what:
		"light": return sim.world.light_at(p)
		"dark": return 1.0 - sim.world.light_at(p)
		"nutrients": return maxf(sim.pastures.nutrients(p), sim.world.eco_at(p)[WorldDef.Eco.NUTRIENTS] * 0.8)
		"bottom": return sim.world.eco_at(p)[WorldDef.Eco.BOTTOM]
		"open": return sim.world.eco_at(p)[WorldDef.Eco.PELAGIC]
	return minf(Genetics.share(sim.world.biome_at(p), what) * 1.6, 1.0)


## Pesce d'oro: scatta via da chi gli sta più vicino, poi rifiata. Più lo si incalza più cambia direzione.
func _dart(sim: SimWorld, c: SimCreature) -> void:
	var def: Dictionary = Catalog.events.types.golden
	var chaser: SimCreature = null
	for o in sim._people:
		if o.alive and not o.docked and (chaser == null or o.pos().distance_squared_to(c.pos()) < chaser.pos().distance_squared_to(c.pos())):
			chaser = o
	if chaser == null:
		c.dir = Vector2.from_angle(_wander) * 0.3
		return
	var away := c.pos() - chaser.pos()
	var d := away.length() - chaser.radius()
	var half := sim.world.view_half(chaser.mass)
	if sim.time > _goal_until:
		goal = Goal.FLEE if goal != Goal.FLEE and d < half * 0.75 else Goal.REST
		_goal_until = sim.time + float(def.dash_s if goal == Goal.FLEE else def.rest_s) * sim.rng.randf_range(0.8, 1.2)
		_side = -_side
		_wander = sim.rng.randf_range(0.35, 1.0) * _side
	# La velocità segue quella di chi insegue: in scatto è più rapido di lui, quando rifiata molto più lento.
	var speed := chaser.stats.max_speed(chaser.mass) * chaser.base_mult() * (float(def.pace) if goal == Goal.FLEE else 0.42)
	c.pace *= speed / maxf(c.stats.max_speed(c.mass) * c.base_mult(), 1.0)
	var dir := away.normalized().rotated(_wander)
	if sim.world.radius - c.pos().length() < 700.0 * sim.world.view:
		dir = (dir - c.pos().normalized() * 1.6).normalized()
	c.dir = (dir + _avoid(sim, c, dir)).normalized() * (1.0 if d < half * 1.6 else 0.35)


func _best_food(sim: SimWorld, c: SimCreature, reach: float) -> Vector2:
	var p := c.pos()
	var best := 0.0
	var out := Vector2.INF
	var ids := sim.foods.ids_near(p, reach * 0.75)
	var step := maxi(ids.size() / 48, 1)
	for i in range(0, ids.size(), step):
		var id := ids[i]
		var def: Dictionary = Catalog.foods[Catalog.food_ids[sim.foods.type[id]]]
		var eff := SimWorld.food_efficiency(c, def.kind)
		if eff < 0.05:
			continue
		eff *= Biology.savour(c, sim.foods.type[id], def, sim._origin(id)) * (1.5 if c.stats.filter_radius > 1.0 and Catalog.food_drift[sim.foods.type[id]] == 1 else 1.0)
		var score := eff * float(def.mass) * sim.foods.value[id] / (sim.foods.pos[id].distance_to(p) + 50.0)
		if score > best:
			best = score
			out = sim.foods.pos[id]
	return out


func _steer(sim: SimWorld, c: SimCreature, dt: float) -> void:
	var p := c.pos()
	var want := Vector2.ZERO
	var throttle := 0.75
	var sprint := false
	if goal != Goal.HUNT:
		c.charge_from = -1.0
	match goal:
		Goal.FLEE:
			var foe: SimCreature = sim.creatures.get(target_id)
			if foe:
				want = p - foe.pos()
				var d := want.length()
				throttle = 1.0
				sprint = d < 260.0 * sim.world.view + foe.radius() and c.energy > 20.0
				# Gli organismi piccoli cercano riparo nella vegetazione.
				if c.mass < c.stride_from * 11.0:
					var shelter := sim.world.nearest_thicket(p, 420.0)
					if shelter != Vector2.INF and (shelter - p).dot(want) > 0.0:
						want = want.normalized() + (shelter - p).normalized() * 1.2
			else:
				goal = Goal.EXPLORE
		Goal.HUNT:
			var prey: SimCreature = sim.creatures.get(target_id)
			if prey and prey.alive:
				var d := p.distance_to(prey.pos())
				# Anticipa la posizione futura in proporzione all'abilità del bot.
				want = prey.pos() + prey.motion.vel * clampf(d / 320.0, 0.0, 0.7) * skill - p
				throttle = 1.0
				sprint = d < 330.0 * sim.world.view + c.radius() and c.energy > 30.0
				var reach := c.radius() * 1.7 + prey.radius()
				var ahead := absf(angle_difference(want.angle(), c.motion.angle)) < 0.6
				if c.charge_from >= 0.0:
					# Un colpo potente si vede arrivare: prima si carica, poi parte.
					var held := sim.time - c.charge_from
					if held > 0.75 and d < reach * 1.5 and ahead:
						Strikes.launch(sim, c, Strikes.charge(held))
						c.charge_from = -1.0
					elif held > 1.8:
						c.charge_from = -1.0
				elif d < reach and ahead and sim.time >= float(c.cooldowns.get("bite", 0.0)):
					if c.energy > 30.0 and prey.mass * 3.0 > c.mass and sim.rng.randf() < (0.35 if mode == Mode.BOSS else 0.2 * skill):
						c.charge_from = sim.time
					else:
						sim.try_attack(c)
			else:
				_next_think = sim.time
				goal = Goal.EXPLORE
		Goal.REST:
			want = target_pos - p
			throttle = 0.8 if want.length() > 90.0 else 0.0
		_:
			want = target_pos - p
			var d := want.length()
			throttle = 0.85 if goal == Goal.MIGRATE else clampf(d / 70.0, 0.35, 0.8)
			if goal == Goal.FEED and d < c.radius() * 0.4:
				_next_think = minf(_next_think, sim.time + 0.1)
	_wander += (sim.rng.randf() - 0.5) * 3.0 * dt
	var dir := want.normalized() + Vector2.from_angle(_wander) * (0.12 if goal != Goal.EXPLORE else 0.3)
	if c.far or (sim.tick_count + c.id) % 2 == 0:
		_push = _avoid(sim, c, dir)
	dir += _push
	c.dir = dir.normalized() * throttle if throttle > 0.0 else Vector2.ZERO
	c.want_sprint = sprint


func _avoid(sim: SimWorld, c: SimCreature, dir: Vector2) -> Vector2:
	var p := c.pos()
	var r := c.radius()
	var push := Vector2.ZERO
	for i in sim.world.rocks_near(p):
		var rock := sim.world.rocks[i]
		var rel: Vector2 = p - rock.pos
		var gap: float = rel.length() - rock.r - r
		if gap < 70.0 + r * 0.5 and rel.dot(dir) < 0.0:
			var n := rel.normalized()
			var w := 1.0 - clampf(gap / (70.0 + r * 0.5), 0.0, 1.0)
			push += n * w * 0.9 + Vector2(-n.y, n.x) * _side * w * 1.1
	var edge := sim.world.radius - p.length()
	if edge < 320.0:
		push -= p.normalized() * (1.0 - edge / 320.0) * 2.0
	if c.stats.vent_energy <= 0.0 and sim.world.vent_heat(p) > 0.3:
		push += p.normalized() * -0.8
	return push


func _abilities(sim: SimWorld, c: SimCreature, hp: float) -> void:
	if c.stats.abilities.is_empty() or c.far or sim.rng.randf() > 0.55 * skill:
		return
	var foe: SimCreature = sim.creatures.get(target_id)
	var d := foe.pos().distance_to(c.pos()) - foe.radius() if foe else INF
	for i in c.stats.abilities.size():
		var use := false
		match c.stats.abilities[i]:
			"jet": use = (goal == Goal.FLEE and d < 260.0) or (goal == Goal.HUNT and d > 120.0 and d < 300.0)
			"fortify": use = goal == Goal.FLEE and d < 90.0
			"surge": use = (goal == Goal.FLEE and d < 380.0) or (goal == Goal.HUNT and d > 140.0 and d < 420.0)
			"grab": use = goal == Goal.HUNT and d < 200.0
			"shock": use = d < 90.0 + c.radius() and (goal == Goal.HUNT or goal == Goal.FLEE)
			"cloud": use = d < 170.0 and goal == Goal.FLEE
			"heal": use = hp < 0.55
		if use and sim.try_ability(c, i):
			return
