class_name Carcasses
extends RefCounted
## Resti organici: ogni carcassa ha un'origine, una quantità e un'età. Prima è carne fresca, poi si decompone, diventa
## detrito e quel che avanza si scioglie in nutrienti per le acque attorno. In tutto non rende mai più di quanto c'era.

enum Phase { FRESH, ROTTEN, DETRITUS }


class Body:
	var id := 0
	var pos := Vector2.ZERO
	var born := 0.0
	var phase := Phase.FRESH
	var diet := ""                       ## gruppo biologico di chi era ("" = resti senza nome, come una balena caduta)
	var kind := 0                        ## SimCreature.Kind di chi era
	var budget := 0.0                    ## massa iniziale
	var left := 0.0                      ## massa che può ancora dare, qualunque moltiplicatore abbia chi mangia
	var bits := {}                       ## pezzi presenti (id degli alimenti)


var bodies := {}                         ## id -> Body
var _serial := 1
var _queue: Array[int] = []
var _sim_ref: WeakRef
var _sim: SimWorld:
	get: return _sim_ref.get_ref()


func _init(sim: SimWorld) -> void:
	_sim_ref = weakref(sim)


## Lascia i resti di una creatura. budget: massa che chi li mangia può ricavarne in tutto.
func leave(c: SimCreature, budget: float) -> void:
	var share := Catalog.num("mass/remains_fraction")
	var pieces := clampi(int(2.0 + sqrt(c.mass) * 0.9), 2, 16)
	var worth := minf(c.mass * share, budget) / (pieces * float(Catalog.foods.remains.mass))
	if worth <= 0.0:
		return
	var b := _new(c.pos(), budget)
	b.diet = str(c.blueprint.get("diet", ""))
	b.kind = c.kind
	for i in pieces:
		_bit(b, _sim.scatter(c.pos(), Vector2.from_angle(_sim.rng.randf() * TAU) * c.radius() * _sim.rng.randf_range(0.1, 1.3), 10.0), "remains", maxf(worth, 0.05) if c.kind == SimCreature.Kind.PLAYER else maxf(worth, 0.4))


## Una grande carcassa caduta dall'alto (evento): resta senza nome, ma si decompone come le altre.
func fall(p: Vector2, r: float, pieces: int, tight: float = 0.45) -> void:
	var b := _new(p, INF)
	for i in pieces:
		_bit(b, _sim.scatter(p, Vector2(_sim.rng.randfn(), _sim.rng.randfn()) * r * tight, 12.0), "remains", 1.0)


func _new(p: Vector2, budget: float) -> Body:
	var b := Body.new()
	b.id = _serial
	_serial += 1
	b.pos = p
	b.born = _sim.time
	b.budget = budget
	b.left = budget
	bodies[b.id] = b
	_queue.append(b.id)
	if bodies.size() > int(Catalog.num("carcass/most")):
		_dissolve(bodies[_queue[0]])
	return b


func _bit(b: Body, p: Vector2, kind: String, amount: float) -> void:
	var id := _sim.add_food(p, kind, amount)
	if id >= 0:
		_sim.foods.source[id] = b.id
		b.bits[id] = true


func of(food_id: int) -> Body:
	return bodies.get(_sim.foods.source[food_id])


## Un pezzo è stato mangiato e ha reso questa massa.
func eaten(b: Body, food_id: int, gain: float) -> void:
	b.bits.erase(food_id)
	b.left = maxf(b.left - gain, 0.0)


func tick() -> void:
	if _queue.is_empty():
		return
	var id: int = _queue.pop_front()
	var b: Body = bodies.get(id)
	if b == null:
		return
	# I pezzi spariti altrove (appezzamenti chiusi) non contano più.
	for f: int in b.bits.keys():
		if _sim.foods.alive[f] == 0 or _sim.foods.source[f] != b.id:
			b.bits.erase(f)
	if b.bits.is_empty():
		bodies.erase(id)
		return
	_queue.append(id)
	var t: Dictionary = Catalog.balance.carcass
	var age := _sim.time - b.born
	if b.phase == Phase.FRESH and age > float(t.fresh_s):
		_turn(b, Phase.ROTTEN, "carrion")
	elif b.phase == Phase.ROTTEN and age > float(t.fresh_s) + float(t.rotten_s):
		_turn(b, Phase.DETRITUS, "detritus")
	elif b.phase == Phase.DETRITUS and age > float(t.fresh_s) + float(t.rotten_s) + float(t.detritus_s):
		_dissolve(b)


## Passa alla fase successiva: gli stessi pezzi, un po' più piccoli.
func _turn(b: Body, phase: Phase, kind: String) -> void:
	b.phase = phase
	var fade := Catalog.num("carcass/fade")
	var from := b.bits.keys()
	b.bits.clear()
	b.left *= lerpf(fade, 1.0, 0.4)
	for f: int in from:
		var p := _sim.foods.pos[f]
		var amount := _sim.foods.value[f] * float(Catalog.foods[Catalog.food_ids[_sim.foods.type[f]]].mass) / float(Catalog.foods[kind].mass) * fade
		_sim.foods.remove(f)
		_bit(b, p, kind, amount)


## Quel che resta si scioglie: fertilizza l'appezzamento, in piccola parte.
func _dissolve(b: Body) -> void:
	var rest := 0.0
	for f: int in b.bits:
		if _sim.foods.alive[f] == 1 and _sim.foods.source[f] == b.id:
			rest += _sim.foods.value[f] * float(Catalog.foods[Catalog.food_ids[_sim.foods.type[f]]].mass)
			_sim.foods.remove(f)
	_sim.pastures.enrich(b.pos, minf(rest, b.left) * float(Catalog.genetics.nutrients.decay_share) / float(Catalog.genetics.nutrients.unit))
	bodies.erase(b.id)
	_queue.erase(b.id)


## La carcassa ancora commestibile più vicina, INF se non ce n'è entro quella distanza.
func nearest(p: Vector2, reach: float) -> Vector2:
	var best := reach * reach
	var out := Vector2.INF
	for b: Body in bodies.values():
		var d := b.pos.distance_squared_to(p)
		if d < best and b.phase != Phase.DETRITUS and b.bits.size() > 1:
			best = d
			out = b.pos
	return out
