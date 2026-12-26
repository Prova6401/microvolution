class_name WorldDef
extends RefCounted
## Mondo statico generato da (seed, bioma, raggio). Deterministico: server e client
## costruiscono la stessa geometria senza doverla trasmettere.

const CELL := 420.0

static var CALM := Catalog.num("chamber/radius")

var seed_value := 1
var stage := 0
var scale := 1.0                         ## massa mostrata = massa di simulazione × scale
var view := 1.0                          ## ampiezza della visuale rispetto al primo stadio
var main_biome := "surface"
var radius := 5200.0
var sites: Array[Dictionary] = []        ## {biome, pos, bias}
var rocks: Array[Dictionary] = []        ## {pos, r, seed}
var thickets: Array[Dictionary] = []     ## rifugi vegetali {pos, r, seed, biome}
var hotspots: Array[Dictionary] = []     ## {pos, r, w, kind}: rich | contested | hidden
var chambers: PackedVector2Array = []
var vents: PackedVector2Array = []
var blend := 700.0                       ## larghezza del passaggio tra biomi
var event_flow := Vector2.ZERO           ## corrente temporanea (evento)
var event_flow_pos := Vector2.ZERO
var event_flow_radius := 0.0

var _rock_grid := {}
var _thicket_grid := {}
var _k := Vector4.ZERO


## Generazione su un altro thread: il gioco continua mentre il mondo successivo prende forma.
class Job extends RefCounted:
	var key: Array
	var _box := []
	var _task := -1

	func _init(p_seed: int, biome: String, p_radius: float, p_stage: int) -> void:
		key = [p_seed, biome, roundi(p_radius), p_stage]
		var box := _box
		_task = WorkerThreadPool.add_task(func() -> void: box.append(WorldDef.generate(p_seed, biome, p_radius, p_stage)))

	func ready() -> bool:
		return _task < 0 or WorkerThreadPool.is_task_completed(_task)

	func take() -> WorldDef:
		if _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
		return _box[0]

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)      # metamorfosi interrotta: il thread va comunque raccolto


static func generate(p_seed: int, biome: String, p_radius: float, p_stage: int = 0) -> WorldDef:
	var w := WorldDef.new()
	var st := Catalog.stage(p_stage)
	w.seed_value = p_seed
	w.stage = clampi(p_stage, 0, Catalog.stages.size() - 1)
	w.scale = st.scale
	w.view = st.view
	w.blend = st.blend
	w.main_biome = biome if Catalog.biomes.has(biome) and Catalog.biome_stage(biome) == w.stage else str(st.main)
	w.radius = p_radius
	w._generate()
	return w


func _generate() -> void:
	var st := Catalog.stage(stage)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_k = Vector4(rng.randf_range(0, TAU), rng.randf_range(0, TAU), rng.randf_range(0, TAU), rng.randf_range(0, TAU))
	sites.append({"biome": main_biome, "pos": Vector2.ZERO, "bias": radius * 0.5})
	var others := Array(Catalog.biome_ids).filter(func(b: String) -> bool: return b != main_biome and Catalog.biome_stage(b) == stage)
	# Biomi periferici ordinati per difficoltà a partire da un angolo casuale.
	others.sort_custom(func(a: String, b: String) -> bool: return Catalog.biomes[a].difficulty < Catalog.biomes[b].difficulty)
	var start := rng.randf() * TAU
	for i in others.size():
		sites.append({"biome": others[i], "pos": Vector2.from_angle(start + TAU * i / others.size()) * radius * 0.82, "bias": 0.0})

	var docks := int(st.chambers)
	for i in docks:
		var reach := 0.34 if i % 2 == 0 else 0.62
		if docks > 5:
			reach = lerpf(0.14, 0.78, sqrt(float(i) / (docks - 1)))      # mappa grande: sparse ovunque, così ce n'è sempre una raggiungibile
		# Con molte camere l'angolo aureo le sparge senza ammassarle.
		var turn := TAU * (i + 0.5) / docks if docks <= 5 else i * 2.39996
		chambers.append(Vector2.from_angle(start + turn) * radius * reach)

	for i in int(st.rich):
		hotspots.append({"pos": _free_pos(rng, 0.9), "r": rng.randf_range(320, 520), "w": 1.0, "kind": "rich"})
	hotspots.append({"pos": Vector2.from_angle(start) * radius * 0.12, "r": 480.0, "w": 2.2, "kind": "contested"})
	hotspots.append({"pos": Vector2.from_angle(start + 2.4) * radius * 0.45, "r": 420.0, "w": 1.8, "kind": "contested"})

	# Nicchie nascoste: anelli di roccia con varchi accessibili solo agli organismi piccoli.
	for i in int(st.niches):
		var c := _free_pos(rng, 0.85)
		var ring := rng.randf_range(170, 220)
		var n := 9
		var rock_r := ring * sin(PI / n) - 21.0
		for k in n:
			_add_rock(c + Vector2.from_angle(TAU * k / n + i) * ring, rock_r * rng.randf_range(0.97, 1.0), rng.randi() % 1000)
		hotspots.append({"pos": c, "r": ring * 0.5, "w": 0.5, "kind": "hidden"})

	var area := (radius / 5200.0) * (radius / 5200.0)
	var big := float(st.rock_size)
	for i in int(150 * area * float(st.rocks)):
		var p := _free_pos(rng, 0.97)
		var b: Dictionary = Catalog.biomes[biome_at(p)]
		if rng.randf() > float(b.rocks) / 1.7:
			continue
		var arc := rng.randi_range(1, 4)
		var a := rng.randf() * TAU
		var r := rng.randf_range(38, 105) * big
		for k in arc:
			_add_rock(p, r, rng.randi() % 1000)
			a += rng.randf_range(-0.6, 0.6)
			var nr := clampf(r * rng.randf_range(0.65, 1.1), 32 * big, 120 * big)
			p += Vector2.from_angle(a) * (r + nr) * 0.86
			r = nr

	for i in int(190 * area * float(st.thickets)):
		var p := _free_pos(rng, 0.97)
		var id := biome_at(p)
		if rng.randf() > float(Catalog.biomes[id].plants) / 2.2:
			continue
		_add_thicket(p, rng.randf_range(105, 215) * float(st.thicket_size), rng.randi() % 1000, id)

	for i in sites.size():
		if sites[i].biome == "volcanic":
			for k in 7:
				var p: Vector2 = sites[i].pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(100, radius * (0.2 if i > 0 else 0.45))
				if p.length() < radius * 0.94:
					vents.append(p)


func _free_pos(rng: RandomNumberGenerator, reach: float) -> Vector2:
	for attempt in 12:
		var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * radius * reach
		var ok := true
		for c in chambers:
			if c.distance_to(p) < 420.0:
				ok = false
		if ok:
			return p
	return Vector2.from_angle(rng.randf() * TAU) * radius * 0.7


func _add_rock(p: Vector2, r: float, s: int) -> void:
	if p.length() + r > radius:
		return
	for c in chambers:
		if c.distance_to(p) < 260.0 + r:
			return
	rocks.append({"pos": p, "r": r, "seed": s})
	_index(_rock_grid, p, r + 150.0 * minf(view, 1.3), rocks.size() - 1)


func _add_thicket(p: Vector2, r: float, s: int, biome: String) -> void:
	thickets.append({"pos": p, "r": r, "seed": s, "biome": biome})
	_index(_thicket_grid, p, r, thickets.size() - 1)


func _index(grid: Dictionary, p: Vector2, r: float, id: int) -> void:
	var a := cell_of(p - Vector2(r, r))
	var b := cell_of(p + Vector2(r, r))
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var key := Vector2i(x, y)
			if not grid.has(key):
				grid[key] = PackedInt32Array()
			grid[key].append(id)


static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


func biome_at(p: Vector2) -> String:
	var best := INF
	var out := main_biome
	for s in sites:
		var d: float = p.distance_to(s.pos) - float(s.bias)
		if d < best:
			best = d
			out = s.biome
	return out


## Pesi normalizzati dei due biomi più vicini, per fondere palette e audio al confine.
func biome_blend(p: Vector2) -> Array:
	var d1 := INF
	var d2 := INF
	var a := main_biome
	var b := main_biome
	for s in sites:
		var d: float = p.distance_to(s.pos) - float(s.bias)
		if d < d1:
			d2 = d1
			b = a
			d1 = d
			a = s.biome
		elif d < d2:
			d2 = d
			b = s.biome
	var k := clampf(0.5 - (d2 - d1) / blend, 0.0, 0.5)
	return [[a, 1.0 - k], [b, k]]


## Corrente ambientale: rotore di una funzione di flusso, quindi senza accumuli artificiali.
func current_at(p: Vector2, time: float) -> Vector2:
	var f := 0.0011
	var x := p.x * f
	var y := p.y * f
	var s := time * 0.02
	var v := Vector2(cos(x * 1.3 + _k.x) * cos(y * 0.9 + _k.y + s) + 0.6 * cos(y * 2.1 + _k.z),
		sin(y * 1.1 + _k.w) * sin(x * 0.8 + _k.y - s) + 0.6 * sin(x * 1.9 + _k.x))
	var strength := float(Catalog.biomes[biome_at(p)].current)
	# Acqua calma nelle Camere Evolutive: bisogna poterci restare fermi.
	for c in chambers:
		var near := p.distance_squared_to(c)
		if near < CALM * CALM * 2.25:
			strength *= smoothstep(CALM, CALM * 1.5, sqrt(near))
			break
	var out := v * strength
	if event_flow_radius > 0.0:
		var d := p.distance_to(event_flow_pos)
		if d < event_flow_radius:
			out += event_flow * (1.0 - d / event_flow_radius)
	return out


## Spinge un cerchio fuori dalle rocce e dentro i confini del mondo.
func resolve(p: Vector2, r: float) -> Vector2:
	var ids: Variant = _rock_grid.get(cell_of(p))
	if ids != null:
		for i: int in ids:
			var rock := rocks[i]
			var delta: Vector2 = p - rock.pos
			var min_d: float = rock.r + r
			var d2 := delta.length_squared()
			if d2 < min_d * min_d:
				var d := sqrt(d2)
				p = rock.pos + (delta / d if d > 0.01 else Vector2.RIGHT) * min_d
	var limit := radius - r
	if p.length_squared() > limit * limit:
		p = p.normalized() * limit
	return p


func rocks_near(p: Vector2) -> PackedInt32Array:
	var ids: Variant = _rock_grid.get(cell_of(p))
	return ids if ids != null else PackedInt32Array()


## Copertura vegetale nel punto: 0 scoperto, 1 pieno centro del rifugio.
func cover_at(p: Vector2) -> float:
	var ids: Variant = _thicket_grid.get(cell_of(p))
	var best := 0.0
	if ids != null:
		for i: int in ids:
			var t := thickets[i]
			var d := p.distance_to(t.pos) / float(t.r)
			if d < 1.0:
				best = maxf(best, minf((1.0 - d) * 2.5, 1.0))
	return best


func nearest_thicket(p: Vector2, reach: float) -> Vector2:
	var best := reach * reach
	var out := Vector2.INF
	var a := cell_of(p - Vector2(reach, reach))
	var b := cell_of(p + Vector2(reach, reach))
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			for i: int in _thicket_grid.get(Vector2i(x, y), PackedInt32Array()):
				var d := p.distance_squared_to(thickets[i].pos)
				if d < best:
					best = d
					out = thickets[i].pos
	return out


func vent_heat(p: Vector2) -> float:
	var heat := 0.0
	for v in vents:
		var d2 := p.distance_squared_to(v)
		if d2 < 67600.0:
			heat = maxf(heat, 1.0 - sqrt(d2) / 260.0)
	return heat


func chamber_at(p: Vector2) -> int:
	var r := Catalog.num("chamber/radius")
	for i in chambers.size():
		if chambers[i].distance_squared_to(p) < r * r:
			return i
	return -1
