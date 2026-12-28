class_name Pastures
extends RefCounted
## Il cibo appartiene al posto, non a chi gioca. La mappa è divisa in appezzamenti: molti quasi vuoti, qualcuno ricco,
## e i luoghi segnati sulla mappa hanno di più. Ciò che si mangia ricresce piano: chi resta fermo resta a digiuno.

var side := 900.0
var plots := {}                         ## appezzamenti presenti: Vector2i -> {cap, next, spots}
var _known := {}                        ## già visitati e lasciati: Vector2i -> [quanto restava, quando, ultimo potenziamento]
var _broth := {}                        ## nutrienti degli appezzamenti lasciati diversi dal solito: Vector2i -> [quanti, quando]
var _spots := {}                        ## Vector2i -> luoghi che ci cadono dentro
var _due: Array[Vector2i] = []
var _density := 0.0
var _cells := 3
var _turn := 0
var _sim_ref: WeakRef
var _sim: SimWorld:
	get: return _sim_ref.get_ref()


func _init(sim: SimWorld, density: float) -> void:
	_sim_ref = weakref(sim)
	_density = density
	_cells = maxi(3, roundi(3.0 * sim.world.view))      # un numero intero di celle del cibo: contarlo costa poco
	side = _cells * FoodField.CELL
	for h in sim.world.hotspots:
		var key := plot_of(h.pos)
		if not _spots.has(key):
			_spots[key] = []
		_spots[key].append(h)


func plot_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / side), floori(p.y / side))


func busy() -> bool:
	return not _due.is_empty()


func tick() -> void:
	if _sim.tick_count % 10 == 0:
		survey()
	for i in mini(3, _due.size()):
		open_next()
	_regrow()
	if _sim.tick_count % 20 == 0:
		for c: SimCreature in _sim._people:
			if c.alive and not c.docked:
				_strand(c)
	if _sim.tick_count % int(Catalog.num("world/browse_ticks")) == 0:
		for c: SimCreature in _sim._people:
			if c.alive and float(c.stats.diet.meat) < 0.3:
				_sprout(c)


## Quali appezzamenti servono adesso. Quelli lontani da tutti si chiudono ricordando quanto cibo restava.
func survey() -> void:
	if _density <= 0.0:
		return
	var here: Array = _sim._people.map(func(c: SimCreature) -> Vector3: return Vector3(c.motion.pos.x, c.motion.pos.y, _sim._pasture(c.mass)))
	if here.is_empty():
		here = [Vector3(_sim._focus.x, _sim._focus.y, _sim._pasture(float(_sim.rules.start)))]
	_due.clear()
	for z: Vector3 in here:
		var a := plot_of(Vector2(z.x - z.z, z.y - z.z))
		var b := plot_of(Vector2(z.x + z.z, z.y + z.z))
		for y in range(a.y, b.y + 1):
			for x in range(a.x, b.x + 1):
				var key := Vector2i(x, y)
				if not plots.has(key) and not _due.has(key) and _gap(key, Vector2(z.x, z.y)) < z.z:
					_due.append(key)
	for key: Vector2i in plots.keys():
		if here.all(func(z: Vector3) -> bool: return _gap(key, Vector2(z.x, z.y)) > z.z * 1.3 + 300.0):
			_close(key)


## Distanza tra un punto e il bordo di un appezzamento.
func _gap(key: Vector2i, p: Vector2) -> float:
	var at := Vector2(key) * side
	return p.distance_to(p.clamp(at, at + Vector2(side, side)))


## Quanto è ricco un appezzamento dipende solo dal mondo: per tutti è sempre lo stesso.
func richness(key: Vector2i) -> float:
	var u := float(hash(Vector3i(key.x, key.y, _sim.world.seed_value)) & 0xffff) / 65535.0
	for step: Array in Catalog.balance.world.food_mix:
		u -= float(step[0])
		if u <= 0.0:
			return maxf(float(step[1]), float(_sim.rules.get("barren", 0.0)))
	return 1.0


## Quanto cibo ci si può aspettare qui attorno: quello presente dove qualcuno guarda, quello solito altrove.
func plenty(p: Vector2, r: float) -> float:
	var n := 0.0
	var a := plot_of(p - Vector2(r, r))
	var b := plot_of(p + Vector2(r, r))
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var key := Vector2i(x, y)
			if plots.has(key):
				n += count(key)
				continue
			var mid := (Vector2(key) + Vector2(0.5, 0.5)) * side
			var left := 1.0
			if _known.has(key):
				left = minf(float(_known[key][0]) + (_sim.time - float(_known[key][1])) / Catalog.num("world/food_regrow_s"), 1.0)
			n += side * side * 1e-6 * _density * richness(key) * float(Catalog.biomes[_sim.world.biome_at(mid.limit_length(_sim.world.radius * 0.99))].density) * left
			for h: Dictionary in _spots.get(key, []):
				n += float(Catalog.balance.world.food_spots[h.kind]) * left
	return n / pow((b.x - a.x + 1) * side / (2.0 * r), 2.0)


func open_next() -> void:
	var key: Vector2i = _due.pop_front()
	var rng := _sim.rng
	var mid := (Vector2(key) + Vector2(0.5, 0.5)) * side
	var spots: Array = _spots.get(key, [])
	var base := 0
	if mid.length() < _sim.world.radius + side * 0.5:
		base = roundi(side * side * 1e-6 * _density * richness(key) * float(Catalog.biomes[_sim.world.biome_at(mid.limit_length(_sim.world.radius * 0.99))].density))
	var extra := 0
	for h: Dictionary in spots:
		extra += int(Catalog.balance.world.food_spots[h.kind])
	var regrow := Catalog.num("world/food_regrow_s")
	var share := 1.0
	var last := -INF
	if _known.has(key):
		var was: Array = _known[key]
		share = minf(float(was[0]) + (_sim.time - float(was[1])) / regrow, 1.0)
		last = float(was[2])
		_known.erase(key)
	var plot := {"cap": base + extra, "extra": extra, "next": _sim.time + rng.randf() * regrow / maxf((base + extra) / 3.5, 1.0), "spots": spots, "boost": last}
	_dissolve(plot, mid, _broth.get(key, []))
	_broth.erase(key)
	plots[key] = plot
	var left := roundi(base * share)
	for i in 40:
		if left <= 0:
			break
		left -= maxi(_clump(_inside(key), left), 1)
	for h: Dictionary in spots:
		left = roundi(float(Catalog.balance.world.food_spots[h.kind]) * share)
		if h.kind == "hidden" and share >= 1.0:
			for i in 2:
				_drop(_around(h), str(_sim.rules.rare))
		for i in 30:
			if left <= 0:
				break
			left -= maxi(_clump(_around(h), left), 1)
	if _sim.time - last > regrow * 1.5:
		var chance: Dictionary = Catalog.balance.world.boost_chance
		var odds := float(chance.plot)
		var at := _inside(key)
		for h: Dictionary in spots:
			odds = maxf(odds, float(chance.get(h.kind, 0.0)))
			at = _around(h)
		if rng.randf() < odds and _sim.world.is_open(at, 40.0) and _sim.world.within(at, 200.0):
			_sim.add_boost(at)
			plot.boost = _sim.time


func _inside(key: Vector2i) -> Vector2:
	return (Vector2(key) + Vector2(_sim.rng.randf(), _sim.rng.randf())) * side


func _around(h: Dictionary) -> Vector2:
	return h.pos + Vector2(_sim.rng.randfn(), _sim.rng.randfn()) * float(h.r) * 0.45


func _drop(p: Vector2, id: String) -> void:
	if _sim.world.is_open(p, 12.0):
		_sim.add_food(p, id)


## Una chiazza di alimenti dello stesso tipo. Restituisce quanti ne ha messi.
func _clump(p: Vector2, room: int, unseen: bool = false) -> int:
	var rng := _sim.rng
	var world := _sim.world
	# Le acque di confine sono povere: spingersi contro il bordo non conviene a nessuno.
	var shore := (world.radius - p.length()) / (900.0 * world.view)
	if shore < 0.15 or rng.randf() > shore + 0.1 or (unseen and _sim._in_sight(p)):
		return 0
	var biome: Dictionary = Catalog.biomes[world.biome_at(p)]
	var roll := rng.randf()
	var type := "algae"
	for id: String in biome.food:
		roll -= float(biome.food[id])
		if roll <= 0.0:
			type = id
			break
	var many := 1 if Catalog.foods[type].rare else mini(rng.randi_range(2, 5), room)
	var put := 0
	for i in many:
		var q := p + Vector2(rng.randfn(), rng.randfn()) * (58.0 * world.view if i > 0 else 0.0)
		if world.is_open(q, 12.0) and (i == 0 or not unseen or not _sim._in_sight(q)):
			_sim.add_food(q, type)
			put += 1
	return put


func count(key: Vector2i) -> int:
	var n := 0
	for y in _cells:
		for x in _cells:
			var list: Variant = _sim.foods.cells.get(Vector2i(key.x * _cells + x, key.y * _cells + y))
			if list != null:
				n += (list as PackedInt32Array).size()
	return n


## Nessuno comincia a digiuno: se attorno a chi arriva non c'è niente per la sua bocca, spunta qualche boccone adatto.
func welcome(c: SimCreature) -> void:
	if _density <= 0.0:
		return
	var view := _sim.world.view
	var near := 0
	for id in _sim.foods.ids_near(c.pos(), 480.0 * view):
		near += 1 if SimWorld.food_efficiency(c, Catalog.foods[Catalog.food_ids[_sim.foods.type[id]]].kind) >= 0.6 else 0
	if near >= 6:
		return
	var here := _sim.world.biome_at(c.pos())
	var best := 0.0
	var type := ""
	for biome: String in [here] + _sim.world.regions():
		for id: String in Catalog.biomes[biome].food:
			var eff := SimWorld.food_efficiency(c, Catalog.foods[id].kind)
			if not Catalog.foods[id].rare and eff > best * 1.15:
				best = eff
				type = id
		if best >= 0.6:
			break
	for i in (9 - near) if type != "" else 0:
		_drop(c.pos() + Vector2.from_angle(i / 3 * 2.1 + _sim.rng.randf() * 0.5) * _sim.rng.randf_range(150.0, 430.0) * view, type)


## Chi mangia solo piante non ha prede: attorno a lui le piante ricrescono in fretta, sempre oltre ciò che vede.
func _sprout(c: SimCreature) -> void:
	if _density <= 0.0:
		return
	var sight := _sim.world.view_half(c.mass) * minf(c.stats.field(), 1.0)
	var near := 0
	for id in _sim.foods.ids_near(c.pos(), sight * 1.7):
		if SimWorld.food_efficiency(c, Catalog.foods[Catalog.food_ids[_sim.foods.type[id]]].kind) >= 0.6:
			near += 1
			if near >= int(Catalog.num("world/browse_near")):
				return
	var ahead := c.motion.vel.angle() if c.motion.vel.length() > 20.0 else _sim.rng.randf() * TAU
	var p := c.pos() + Vector2.from_angle(ahead + _sim.rng.randfn() * 0.8) * sight * _sim.rng.randf_range(1.15, 1.6)
	if not _sim.world.within(p, 200.0) or not _sim.world.is_open(p, 20.0):
		return
	var type := ""
	for biome: String in [_sim.world.biome_at(p), str(_sim.rules.main)] + _sim.world.regions():
		var kinds: Array = Catalog.biomes[biome].food.keys().filter(func(id: String) -> bool: return Catalog.foods[id].kind == "plant")
		if not kinds.is_empty():
			type = kinds[_sim.rng.randi() % kinds.size()]
			break
	for i in _sim.rng.randi_range(2, 4) if type != "" else 0:
		_drop(p + Vector2(_sim.rng.randfn(), _sim.rng.randfn()) * 58.0 * _sim.world.view, type)


## Un filamento di DNA ogni tanto, appena oltre ciò che si vede e sulla strada di chi gioca. Solo a chi si muove: aspettare
## fermi non serve.
func _strand(c: SimCreature) -> void:
	if _density <= 0.0:
		return
	var w: Dictionary = Catalog.balance.world
	if c.strand_at < 0.0:
		c.strand_at = _sim.time + float(w.strand_first_s)
		c.strand_from = c.pos()
	if _sim.time < c.strand_at:
		return
	var sight := _sim.world.view_half(c.mass) * minf(c.stats.field(), 1.0)
	if c.strand_from.distance_to(c.pos()) < sight * 1.2:
		return
	var ahead := c.motion.vel.angle() if c.motion.vel.length() > 20.0 else _sim.rng.randf() * TAU
	var p := c.pos() + Vector2.from_angle(ahead + _sim.rng.randfn() * 0.6) * sight * _sim.rng.randf_range(1.15, 1.6)
	if not _sim.world.within(p, 300.0) or not _sim.world.is_open(p, 40.0):
		return
	var along := Vector2.from_angle(_sim.rng.randf() * TAU)
	var n := int(w.strand_size) + _sim.world.stage
	for i in n:
		_drop(p + (along * (i - (n - 1) * 0.5) * 52.0 + along.orthogonal() * sin(i * 1.7) * 20.0) * _sim.world.view, "helix")
	c.strand_at = _sim.time + float(w.strand_every_s) * _sim.rng.randf_range(0.75, 1.25)
	c.strand_from = c.pos()


## Un appezzamento per volta: se manca qualcosa rispunta una chiazza, dove nessuno la vede nascere.
func _regrow() -> void:
	if plots.is_empty():
		return
	var keys := plots.keys()
	_turn = (_turn + 1) % keys.size()
	var key: Vector2i = keys[_turn]
	var plot: Dictionary = plots[key]
	if int(plot.cap) <= 0 or _sim.time < float(plot.next):
		return
	plot.next = _sim.time + Catalog.num("world/food_regrow_s") / maxf(int(plot.cap) / 3.5, 1.0)
	if count(key) < int(plot.cap):
		var spots: Array = plot.spots
		var p := _around(spots[_sim.rng.randi() % spots.size()]) if not spots.is_empty() and _sim.rng.randf() * int(plot.cap) < int(plot.extra) else _inside(key)
		_clump(p, 4, true)


# --- nutrienti disciolti ------------------------------------------------------------

## Ogni appezzamento ha la sua concentrazione naturale: chi li assorbe li consuma, le carcasse decomposte li aumentano,
## il tempo li riporta al valore di partenza. Esistono solo dove c'è qualcuno.
func _dissolve(plot: Dictionary, mid: Vector2, was: Array) -> void:
	var natural := WorldDef.biome_eco(_sim.world.biome_at(mid.limit_length(_sim.world.radius * 0.99)))[WorldDef.Eco.NUTRIENTS]
	plot["rich"] = natural
	plot["nut"] = natural
	plot["nut_at"] = _sim.time
	if not was.is_empty():
		plot.nut = was[0]
		plot.nut_at = was[1]


func _settle(plot: Dictionary) -> void:
	var back := 1.0 - exp(-(_sim.time - float(plot.nut_at)) / float(Catalog.genetics.nutrients.regrow_s))
	plot.nut = lerpf(plot.nut, plot.rich, back)
	plot.nut_at = _sim.time


## Concentrazione qui, da 0 a 1 e poco oltre dove si è decomposto qualcosa di grosso.
func nutrients(p: Vector2) -> float:
	var plot: Variant = plots.get(plot_of(p))
	if plot == null:
		return 0.0
	_settle(plot)
	return plot.nut


## Ne porta via una quantità; restituisce quanta ce n'era davvero.
func drink(p: Vector2, amount: float) -> float:
	var plot: Variant = plots.get(plot_of(p))
	if plot == null:
		return 0.0
	var got := minf(amount, float(plot.nut))
	plot.nut -= got
	return got


func enrich(p: Vector2, amount: float) -> void:
	var plot: Variant = plots.get(plot_of(p))
	if plot != null:
		_settle(plot)
		plot.nut = minf(float(plot.nut) + amount, maxf(float(Catalog.genetics.nutrients.cap), float(plot.nut)))


# --- orientarsi ---------------------------------------------------------------------

## Luogo naturale in cui ci si trova: un posto segnato sulla mappa o una Camera Evolutiva. INF se non ce n'è.
func landmark(p: Vector2) -> Vector2:
	var key := plot_of(p)
	for y in range(-1, 2):
		for x in range(-1, 2):
			for h: Dictionary in _spots.get(key + Vector2i(x, y), []):
				if p.distance_to(h.pos) < maxf(float(h.r), 260.0 * _sim.world.view) * 1.2:
					return h.pos
	var dock := _sim.world.chamber_at(p)
	return _sim.world.chambers[dock] if dock >= 0 else Vector2.INF


## Appezzamento con più piante entro una distanza (solo quelli aperti), INF se non ce n'è uno ricco.
func greenest(p: Vector2, reach: float) -> Vector2:
	var best := 5
	var out := Vector2.INF
	for key: Vector2i in plots:
		if _gap(key, p) > reach:
			continue
		var n := 0
		var sum := Vector2.ZERO
		for y in _cells:
			for x in _cells:
				var list: Variant = _sim.foods.cells.get(Vector2i(key.x * _cells + x, key.y * _cells + y))
				if list != null:
					for id in (list as PackedInt32Array):
						if Catalog.food_plant[_sim.foods.type[id]] == 1:
							n += 1
							sum += _sim.foods.pos[id]
		if n > best:
			best = n
			out = sum / n
	return out


func _close(key: Vector2i) -> void:
	var plot: Dictionary = plots[key]
	_known[key] = [minf(count(key) / maxf(float(plot.cap), 1.0), 1.0), _sim.time, plot.boost]
	if absf(float(plot.nut) - float(plot.rich)) > 0.05:
		_broth[key] = [plot.nut, _sim.time]
	plots.erase(key)
	for y in _cells:
		for x in _cells:
			var list: Variant = _sim.foods.cells.get(Vector2i(key.x * _cells + x, key.y * _cells + y))
			if list != null:
				for id in (list as PackedInt32Array).duplicate():
					_sim.foods.remove(id)
