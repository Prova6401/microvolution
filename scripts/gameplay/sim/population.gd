class_name Population
extends RefCounted
## Chi vive nel mondo, ovunque sia. Ogni concorrente e ogni branco ha un posto suo nella mappa, viaggia per conto suo
## e ci resta anche quando nessuno lo guarda. Vicino a un giocatore diventa una creatura vera, lontano da tutti torna
## un appunto di poche righe. Nessuno viene mai portato verso chi gioca: chi si vuole ritrovare bisogna cercarlo.

const ROUND := 30                       ## in quanti tick si passano in rassegna tutti gli appunti


class Soul:
	var pos := Vector2.ZERO
	var goal := Vector2.ZERO
	var mass := 1.0
	var speed := 100.0
	var live := 0                       ## concorrente: id della creatura vera; branco: quanti componenti sono presenti
	var queued := false
	var until := 0.0                    ## poi lascia il posto a qualcun altro, altrove
	var seed := 0
	var level := 1
	var era := 0
	var kind := ""
	var pace := 1.0
	var bp := {}
	var folk := ""                      ## animale vero (vedi Species); "" = creatura inventata
	var model := {}                     ## corpo del giocatore di cui è un simile; vuoto = nessuno
	var genes := PackedStringArray()    ## caratteri genetici: dipendono dal seme, quindi tornano sempre uguali
	# concorrente
	var name := ""
	var limit := 0.0
	var fierce := false
	var health := 1.0
	var kills := 0
	var rival_of := 0
	var ratio := 1.0
	# branco
	var herd := false
	var stats: CreatureStats
	var n := 0                          ## componenti rimasti
	var full := 0
	var todo := 0                       ## componenti da far comparire


var bots: Array[Soul] = []
var herds: Array[Soul] = []
var zones := 1.0                        ## quante zone vive starebbero nella mappa
var want_bots := 0
var want_herds := 0
var _sim_ref: WeakRef
var _sim: SimWorld:
	get: return _sim_ref.get_ref()
var _kinds: Array[Dictionary] = []      ## {k: tipo di branco, i, n: componenti medi}
var _arrivals: Array[Soul] = []
var _near := PackedVector3Array()       ## zone vive di adesso: x, y, raggio al quadrato
var _cursor := 0
var _masses := PackedFloat32Array()
var _sorted := PackedFloat32Array()     ## masse di chi è lontano, in ordine
var _top: Array[Soul] = []
var _roam := 0.0
var _graze := 0.0
var _rarity := 0.0
var _life: Array
var _rival_next := {}                   ## giocatore -> quando può arrivare il prossimo rivale


## here: quanti concorrenti e quanti animali si vogliono, in media, nella zona viva attorno a un giocatore.
func _init(sim: SimWorld, bots_here: float, fauna_here: float) -> void:
	_sim_ref = weakref(sim)
	_roam = Catalog.num("world/roam_speed")
	_graze = Catalog.num("world/graze_speed")
	_rarity = Catalog.num("world/giants_rarity")
	_life = Catalog.balance.world.life_s
	var st := sim.rules
	zones = maxf(pow(sim.world.radius / sim.bubble(float(st.start) * 3.0), 2.0), 1.0)
	var members := 0.0
	for kind: Dictionary in st.herds:
		for i in int(kind.n):
			var n := maxf(float(kind.share) / float(kind.n) * float(st.school), 1.0)
			_kinds.append({"k": kind, "i": i, "n": n})
			members += n
	want_bots = mini(roundi(bots_here * zones), int(Catalog.num("world/bots_max")))
	want_herds = mini(roundi(fauna_here * zones * _kinds.size() / members), int(Catalog.num("world/herds_max")))
	look()


# --- anagrafe -------------------------------------------------------------------

## Mancano ancora abitanti, o qualcuno deve ancora comparire attorno al punto di partenza.
func busy() -> bool:
	return bots.size() < want_bots or herds.size() < want_herds


func waiting() -> bool:
	return not _arrivals.is_empty()


func populate(many: int) -> void:
	for i in many:
		var s := Soul.new()
		if herds.size() < want_herds:
			s.herd = true
			herds.append(s)
		elif bots.size() < want_bots:
			bots.append(s)
			_masses.append(0.0)
		else:
			break
		_birth(s, true)
		if not s.herd:
			_masses[-1] = s.mass
		_notice(s)
	if not busy():
		_census()


## Una vita nuova, in un punto qualunque della mappa ma lontano dai giocatori.
func _birth(s: Soul, first: bool = false) -> void:
	var rng := _sim.rng
	var st := _sim.rules
	var grown := _sim.swell(_sim._anchor().z)
	s.seed = rng.randi()
	s.bp = {}
	s.genes = PackedStringArray()
	s.folk = ""
	s.model = {}
	s.live = 0
	s.rival_of = 0
	s.pos = _place(first)
	s.until = _sim.time + rng.randf_range(_life[0], _life[1]) * (rng.randf() if first else 1.0)
	if s.herd:
		var pick := _kinds[rng.randi() % _kinds.size()]
		var kind: Dictionary = pick.k
		s.kind = kind.kinds[int(pick.i) % (kind.kinds as Array).size()]
		s.era = int(kind.era)
		s.level = rng.randi_range(int(kind.level[0]), int(kind.level[1]))
		s.mass = rng.randf_range(kind.mass[0], kind.mass[1]) * grown
		s.pace = float(kind.get("pace", 1.0))
		s.full = clampi(roundi(float(pick.n) * rng.randf_range(0.5, 1.5)), 1, 16)
		s.n = s.full
		s.stats = null
		s.speed = _graze
	else:
		var roll := rng.randf()
		var group: Dictionary = st.crowd[0]
		for g: Dictionary in st.crowd:
			roll -= float(g.share)
			if roll <= 0.0:
				group = g
				break
		var kinds: Array = group.get("kinds", [""])
		s.era = int(group.era)
		s.kind = kinds[rng.randi() % kinds.size()]
		s.level = clampi(int(1 + absf(rng.randfn(0.0, 7.0)) * _sim.difficulty) + s.era * 6, 1, 40)
		s.name = CreatureGenerator.random_name(rng)
		s.pace = float(group.get("pace", 1.0))
		s.fierce = group.get("fierce", false)
		s.health = 1.0
		s.kills = 0
		s.speed = _roam * rng.randf_range(0.7, 1.3)
		# I giganti sono pochi in tutta la mappa: ogni taglia è tanto più rara quanto più è grande.
		var place := maxf(rng.randf() * maxi(want_bots, 1), 1.0)
		s.limit = maxf(float(st.bot_max) * pow(place, -_rarity), float(st.start) * 0.7) * grown
		s.mass = clampf(grown * float(group.mass[0]) * exp(absf(rng.randfn(0.0, float(group.mass[1]) * (1.0 if first else 0.6)))), 1.5, s.limit)
	s.goal = s.pos      # la meta si sceglie al primo passo
	var people := _sim._people
	var own := RandomNumberGenerator.new()      # chi è lo decide il suo seme: il resto del mondo non se ne accorge
	own.seed = s.seed
	if not people.is_empty() and own.randf() < Catalog.num("species/kin_share"):
		_follow(s, people[own.randi() % people.size()])
	elif own.randf() < Catalog.num("species/real_share"):
		s.folk = Species.pick(own, _sim.world.stage, s.era, "hunter" if s.fierce else s.kind, s.mass, _sim.world.biome_at(s.pos), _diet(own, s))
		if s.herd and s.folk != "":
			s.full = clampi(roundi(s.full * float(Catalog.species[s.folk].herd)), 1, 16)
			s.n = s.full


## Che cosa mangia chi nasce: le proporzioni sono quelle delle creature inventate, così i mondi non diventano più feroci.
func _diet(rng: RandomNumberGenerator, s: Soul) -> String:
	var mix: Dictionary = Catalog.balance.species.herd_diets if s.herd or not s.fierce else Catalog.balance.species.diets
	var roll := rng.randf()
	for id: String in mix:
		roll -= float(mix[id])
		if roll <= 0.0:
			return id
	return "omni"


## Diventa un simile di chi gioca: stessa stirpe, stessa razza, taglia non troppo lontana.
func _follow(s: Soul, c: SimCreature) -> void:
	s.model = c.blueprint
	s.folk = c.folk
	s.era = c.era()
	s.bp = {}
	s.stats = null
	s.genes = PackedStringArray()
	if s.herd:
		var range_: Array = Catalog.balance.species.kin_mass
		s.mass = c.mass * _sim.rng.randf_range(range_[0], range_[1])
		s.full = _sim.rng.randi_range(2, 4)
		s.n = s.full


## Arriva qualcuno: qualche branco nei dintorni è della sua stirpe, gli altri sono sparsi per la mappa.
func greet(c: SimCreature) -> void:
	var free := herds.filter(func(s: Soul) -> bool: return s.live == 0 and not s.queued and s.model.is_empty())
	var want := mini(_sim.kin_near, free.size())
	var near := PackedFloat32Array()
	for s: Soul in free:
		near.append(s.pos.distance_squared_to(c.pos()))
	var by := range(free.size())
	by.sort_custom(func(a: int, b: int) -> bool: return near[a] < near[b])
	for i in want:
		var s: Soul = free[by[i]]
		_follow(s, c)
		var far := _sim.bubble(c.mass) * 0.7      # fuori dallo schermo, ma non lontano
		if near[by[i]] > far * far:
			s.pos = _sim._around(c.pos(), _sim.world.view_half(c.mass) * 1.4, far, 60.0)
			s.goal = s.pos
	for i in int(free.size() * Catalog.num("species/kin_share")):
		_follow(free[_sim.rng.randi() % free.size()], c)


## Il corpo di questo abitante: un simile di chi gioca, un animale vero o una creatura inventata.
func _body_of(s: Soul) -> Dictionary:
	if not s.model.is_empty():
		return Species.relative(s.model, s.seed)
	if s.folk != "":
		return Species.individual(s.folk, s.seed)
	return CreatureGenerator.random(s.seed, s.level, s.kind, {}, s.era)


## Chi è un simile di chi gioca non è mai cannibale: con lui la pace vale da entrambe le parti.
func _genes_of(s: Soul, bp: Dictionary, kind: SimCreature.Kind) -> PackedStringArray:
	var out := _sim._inborn(bp, s.pos, kind, s.seed)
	if not s.model.is_empty():
		for i in range(out.size() - 1, -1, -1):
			if out[i] == "carn_cannibal":
				out.remove_at(i)
	return out


## Metà della vita si raccoglie attorno ai luoghi ricchi, il resto è sparso: tra un posto e l'altro c'è mare vuoto.
func _place(first: bool = false) -> Vector2:
	var rng := _sim.rng
	var spots := _sim.world.hotspots
	var p := Vector2.ZERO
	for i in 10:
		if not spots.is_empty() and rng.randf() < 0.5:
			var h := spots[rng.randi() % spots.size()]
			p = h.pos + Vector2(rng.randfn(), rng.randfn()) * float(h.r) * 1.2
		else:
			p = Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * _sim.world.radius * 0.95
		p = p.limit_length(_sim.world.radius * 0.95)
		if first or not _alive_at(p, 1.2):
			return p
	return p if not _sim._is_visible(p) else -p.normalized() * _sim.world.radius * 0.8


func _next_goal(s: Soul) -> Vector2:
	var rng := _sim.rng
	if s.herd:
		return (s.pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(800.0, 4000.0) * _sim.world.view).limit_length(_sim.world.radius * 0.93)
	# Anche lontano dagli occhi ognuno va dove il suo corpo sta meglio: tra qualche meta possibile sceglie la più adatta.
	var wants := PackedStringArray()
	for id in s.genes:
		for what: String in Genetics.def(id).likes:
			if what != "life" and not wants.has(what):
				wants.append(what)
	if not wants.is_empty():
		var best := Vector2.INF
		var most := -1.0
		for i in 4:
			var p := _sim.near_hotspot(s.pos)
			var v := rng.randf() * 0.25
			for what in wants:
				v += Genetics.suits(_sim.world.biome_at(p), what) / wants.size()
			if v > most:
				most = v
				best = p
		return best + Vector2(rng.randfn(), rng.randfn()) * 300.0
	return _sim.near_hotspot(s.pos) + Vector2(rng.randfn(), rng.randfn()) * 300.0


# --- vicino e lontano -----------------------------------------------------------

## Dove si sta giocando adesso. Senza giocatori la vita si prepara attorno al punto di partenza.
func look() -> void:
	_near.clear()
	for c in _sim._people:
		var r := _sim.bubble(c.mass)
		_near.append(Vector3(c.motion.pos.x, c.motion.pos.y, r * r))
	if _near.is_empty():
		var r := _sim.bubble(float(_sim.rules.start))
		_near.append(Vector3(_sim._focus.x, _sim._focus.y, r * r))


func _alive_at(p: Vector2, slack: float = 1.0) -> bool:
	for z in _near:
		if (z.x - p.x) * (z.x - p.x) + (z.y - p.y) * (z.y - p.y) < z.z * slack * slack:
			return true
	return false


func _notice(s: Soul) -> bool:
	if s.queued or s.live > 0 or not _alive_at(s.pos):
		return false
	s.queued = true
	s.todo = s.n
	_arrivals.append(s)
	return true


## A ogni tick una fetta di appunti: chi è lontano cammina, invecchia, e quando qualcuno gli si avvicina prende corpo.
func tick(dt: float) -> void:
	look()
	arrive(2)
	var all := bots.size() + herds.size()
	if all == 0:
		return
	for i in ceili(all / float(ROUND)):
		if _cursor >= all:
			_cursor = 0
			_census()
		_step(_cursor, dt * ROUND)
		_cursor += 1


func _step(at: int, dt: float) -> void:
	var s := bots[at] if at < bots.size() else herds[at - bots.size()]
	if not s.herd:
		_masses[at] = 0.0 if s.live > 0 else s.mass
	if s.queued or s.live > 0:
		return
	var to := s.goal - s.pos
	var d := to.length()
	var step := s.speed * dt
	if d <= step:
		s.goal = _next_goal(s)
	else:
		s.pos += to * (step / d)
	if s.herd:
		if s.n < s.full and _sim.rng.randf() < dt / Catalog.num("world/herd_regrow_s"):
			s.n += 1
	elif s.rival_of > 0:
		var top: SimCreature = _sim.creatures.get(s.rival_of)
		if top == null or top.kind != SimCreature.Kind.PLAYER:
			s.rival_of = 0
			s.until = _sim.time
		else:
			s.mass = maxf(s.mass, minf(s.mass * 1.12, top.mass * s.ratio))
	else:
		s.health = minf(s.health + dt * 0.01, 1.0)
	if not _notice(s) and _sim.time > s.until and s.rival_of == 0:
		_birth(s)


## Fa comparire qualcuno di chi è in attesa, mai sotto gli occhi di un giocatore.
func arrive(places: int) -> void:
	var tries := mini(_arrivals.size(), maxi(places * 3, 1))
	while tries > 0 and not _arrivals.is_empty() and places > 0:
		tries -= 1
		var s: Soul = _arrivals.pop_front()
		if not _alive_at(s.pos, 1.15):
			s.queued = false
			continue
		if not s.herd:
			if _sim._is_visible(s.pos):
				_arrivals.append(s)
				continue
			s.queued = false
			_embody(s)
			places -= 1
			continue
		if s.live >= s.n:
			s.queued = false
			if s.n <= 0:
				_birth(s)
			continue
		if _join(s):
			places -= 1
			s.todo -= 1
		if s.todo > 0:
			_arrivals.insert(0 if places <= 0 else _arrivals.size(), s)
		else:
			s.queued = false


func _embody(s: Soul) -> void:
	if s.goal == s.pos:
		s.goal = _next_goal(s)
	var c := SimCreature.new()
	c.kind = SimCreature.Kind.BOT
	c.level = s.level
	c.upgrades = _sim.wild
	c.habitat = _sim.world.stage
	var bp := s.bp if not s.bp.is_empty() else _body_of(s)
	if s.genes.is_empty():
		s.genes = _genes_of(s, bp, SimCreature.Kind.BOT)
	c.genes = s.genes
	c.folk = s.folk
	c.set_blueprint(bp)
	c.name = s.name
	c.blueprint["name"] = s.name
	c.mass = s.mass
	c.limit = s.limit
	c.pace = s.pace
	c.motion.pos = _sim.world.resolve(s.pos, c.radius())
	c.motion.angle = (s.goal - s.pos).angle()
	c.brain = AiBrain.new(_sim.rng, AiBrain.Mode.BOT, _sim.difficulty)
	if s.fierce:       # predatori: cercano prede invece di brucare
		c.brain.aggression = _sim.rng.randf_range(0.8, 1.0)
	c.brain.travel(s.goal, _sim.time + 14.0)
	_sim._register(c)
	c.health *= s.health
	c.life.kills = s.kills
	if s.rival_of > 0:
		c.rival_of = s.rival_of
		c.rival_ratio = s.ratio
		c.mark = SimCreature.MARK_RIVAL
		c.stride = float(_sim.rules.stride)
	c.soul = s
	s.live = c.id


func _join(s: Soul) -> bool:
	var rng := _sim.rng
	var p := Vector2.INF
	for i in 5:
		var q := _sim.world.resolve(s.pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 260.0 * _sim.world.view), 20.0)
		if not _sim._is_visible(q):
			p = q
			break
	if p == Vector2.INF:
		return false
	if s.stats == null:
		s.bp = _body_of(s)
		s.stats = StatsCalculator.compute(s.bp)
		s.genes = _genes_of(s, s.bp, SimCreature.Kind.FAUNA)
	var c := SimCreature.new()
	c.kind = SimCreature.Kind.FAUNA
	c.party = "herd_%d" % s.get_instance_id()
	c.upgrades = _sim.wild
	c.habitat = _sim.world.stage
	c.genes = s.genes
	c.folk = s.folk
	c.set_blueprint(s.bp, s.stats)
	c.name = s.bp.name
	c.pace = s.pace
	c.mass = s.mass * rng.randf_range(0.8, 1.25)
	c.motion.pos = p
	c.motion.angle = rng.randf() * TAU
	c.brain = AiBrain.new(rng, AiBrain.Mode.FAUNA, _sim.difficulty)
	c.brain.home = s.pos
	_sim._register(c)
	c.soul = s
	s.live += 1
	return true


## Lontano da tutti: torna un appunto, nel punto in cui si trova e com'è ridotto.
func settle(c: SimCreature) -> void:
	var s: Soul = c.soul
	c.soul = null
	if s.herd:
		s.live -= 1
		s.pos = c.pos() if s.live == 0 else s.pos
	else:
		s.live = 0
		s.pos = c.pos()
		s.mass = c.mass
		s.health = c.health / c.stats.max_health(c.mass)
		s.kills = int(c.life.get("kills", 0))
		if c.level != s.level:
			s.level = c.level
			s.bp = c.blueprint
		s.goal = c.brain.target_pos if c.brain.goal == AiBrain.Goal.MIGRATE else _next_goal(s)
	_sim.remove_creature(c.id)


## Mangiato, morto o passato oltre: al suo posto nasce qualcun altro, altrove.
func lost(c: SimCreature) -> void:
	var s: Soul = c.soul
	c.soul = null
	if s.herd:
		s.live -= 1
		s.n -= 1
		if s.n <= 0 and s.live <= 0 and not s.queued:
			_birth(s)
	else:
		_birth(s)


# --- classifica e rivali ----------------------------------------------------------

func _census() -> void:
	_sorted = _masses.duplicate()
	_sorted.sort()
	_top.clear()
	if bots.is_empty():
		return
	var least := _sorted[maxi(_sorted.size() - 10, 0)]
	for i in bots.size():
		if _masses[i] >= least and _masses[i] > 0.0:
			_top.append(bots[i])
	_top.sort_custom(func(a: Soul, b: Soul) -> bool: return a.mass > b.mass)
	_top = _top.slice(0, 10)
	if _sim.rules.has("endless"):
		_call_rivals()


## I più grandi tra chi è lontano, nella forma della classifica.
func top() -> Array:
	return _top.filter(func(s: Soul) -> bool: return s.live == 0).map(func(s: Soul) -> Dictionary: return {"i": -1 - bots.find(s), "n": s.name, "m": floorf(s.mass * _sim.world.scale), "b": true, "k": s.kills})


func above(mass: float) -> int:
	return _sorted.size() - _sorted.bsearch(mass, false)


## Chi supera tutti ha comunque qualcuno alla sua altezza, da qualche parte nell'oceano: pochi rivali che crescono con lui.
func _call_rivals() -> void:
	var most := int(Catalog.num("mass/rivals"))
	var range_: Array = Catalog.balance.mass.rival_mass
	for p in _sim._people:
		if p.mass < float(_sim.rules.endless) * 1.2 or _sim.time < float(_rival_next.get(p.id, 0.0)) or bots.is_empty():
			continue
		if bots.filter(func(s: Soul) -> bool: return s.rival_of == p.id).size() >= most:
			continue
		_rival_next[p.id] = _sim.time + Catalog.num("mass/rival_every_s")
		var s := bots[_sim.rng.randi() % bots.size()]
		if s.live > 0 or s.queued or s.rival_of > 0:
			continue
		_birth(s)
		s.era = _sim.world.stage
		s.kind = ["hunter", "hunter", "tank", "drifter"][_sim.rng.randi() % 4]
		s.level = 30
		s.fierce = true
		s.pace = 1.0
		s.limit = INF
		s.rival_of = p.id
		s.ratio = _sim.rng.randf_range(range_[0], range_[1])
		s.mass = p.mass * s.ratio


## Rivali presenti: crescono a vista d'occhio meno di quando sono lontani.
func match_rivals() -> void:
	for c: SimCreature in _sim.creatures.values():
		if c.rival_of == 0:
			continue
		var top: SimCreature = _sim.creatures.get(c.rival_of)
		if top == null or top.kind != SimCreature.Kind.PLAYER:
			continue
		var goal := top.mass * c.rival_ratio
		if goal > c.mass:
			var cap := c.stats.max_health(c.mass)
			c.mass = minf(c.mass * (1.12 if c.far else 1.06), goal)
			c.health *= c.stats.max_health(c.mass) / cap
