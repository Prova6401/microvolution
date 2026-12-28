class_name WorldDef
extends RefCounted
## Mondo statico generato da (seme, bioma, raggio, stadio). Deterministico: server e client costruiscono
## la stessa geometria senza trasmetterla, anche su dispositivi diversi (telefono, Windows, Mac, browser).
## Per questo ogni posizione è arrotondata a una griglia esatta e ogni confronto usa numeri doppi: seno e
## coseno possono differire nell'ultima cifra da un sistema all'altro, un quarto di unità no.

const CELL := 420.0
const GRID := 0.25                       ## passo delle posizioni generate
const PURE := 600.0                      ## lato delle celle in cui il bioma si ricorda
const CHAMBER_CLEAR := 420.0
const ROCK_REACH := 240.0                ## ingombro massimo di una creatura contro gli scogli
const KINDS := ["rich", "contested", "hidden"]
## Profilo ecologico di un punto, ogni voce da 0 a 1: luce, vegetazione, fondale raggiungibile, mare aperto, profondità,
## nutrienti disciolti, temperatura, sedimento in sospensione.
enum Eco { LIGHT, VEG, BOTTOM, PELAGIC, DEPTH, NUTRIENTS, TEMP, SILT }
const ECO_KEYS := ["", "veg", "bottom", "pelagic", "depth", "nutrients", "temp", "silt"]

var seed_value := 1
var stage := 0
var scale := 1.0                         ## massa mostrata = massa di simulazione × scale
var view := 1.0                          ## ampiezza della visuale rispetto al primo stadio
var lens := 574.0                        ## semi-larghezza visibile alla massa iniziale dello stadio
var widen := 0.2                         ## quanto si allarga la visuale crescendo
var start_mass := 10.0
var main_biome := "surface"
var radius := 5200.0
var sites: Array[Dictionary] = []        ## {biome, pos, bias}
var rocks: Array[Dictionary] = []        ## {pos, r, seed}
var thickets: Array[Dictionary] = []     ## rifugi vegetali {pos, r, seed, biome}
var _regions: Array[String] = []
var hotspots: Array[Dictionary] = []     ## {pos, r, w, kind}: rich | contested | hidden
var chambers: PackedVector2Array = []
var chamber_r := 190.0
var vents: PackedVector2Array = []
var inertia := 0.0                       ## quanto la mole toglie a virata e ripartenza (vedi Motion)
var blend := 700.0                       ## larghezza del passaggio tra biomi
var signature := 0                       ## impronta della geometria: client e server la confrontano
var event_flow := Vector2.ZERO           ## corrente temporanea (evento)
var event_flow_pos := Vector2.ZERO
var event_flow_radius := 0.0
var event_spin := 0.0                    ## vortice: velocità di rotazione, il segno dice il verso

var _rock_grid := {}
var _thicket_grid := {}
var _chamber_grid := {}
var _vent_grid := {}
var _k := Vector4.ZERO
var _site_pos := PackedVector2Array()
var _site_bias := PackedFloat32Array()
var _pure := {}                          ## cella -> indice del sito, o -1 dove passa un confine
var _alone := {}                         ## come sopra, ma lontano anche dalla fascia in cui due zone si mescolano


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
	w.lens = st.lens
	w.widen = st.widen
	w.start_mass = st.start
	w.view = w.lens / float(Catalog.stage(0).lens)
	w.blend = st.blend
	w.inertia = st.inertia
	w.chamber_r = Catalog.num("chamber/radius") * float(st.rock_size)
	w.main_biome = biome if Catalog.biomes.has(biome) and Catalog.biome_in(biome, w.stage) else str(st.main)
	w.radius = p_radius
	w._generate()
	return w


## Tipi di regione presenti in questo mondo.
func regions() -> Array[String]:
	if _regions.is_empty():
		for s: Dictionary in sites:
			if not _regions.has(str(s.biome)) and biome_at(s.pos) == s.biome:
				_regions.append(str(s.biome))
		_regions.sort()
	return _regions


## Semi-larghezza visibile (unità mondo) per una creatura di questa massa.
func view_half(mass: float) -> float:
	return Protocol.view_half(mass, stage)


## Quanto lontano arrivano i sensi rispetto al primo stadio: chi è più grande vede più lontano.
func sight_scale(mass: float) -> float:
	return pow(view_half(mass) / 574.0, 0.75)


static func _polar(a: float, r: float) -> Vector2:
	return Vector2(snappedf(cos(a) * r, GRID), snappedf(sin(a) * r, GRID))


static func _dist(a: Vector2, b: Vector2) -> float:
	var dx := a.x - b.x
	var dy := a.y - b.y
	return sqrt(dx * dx + dy * dy)


## Ogni gruppo di elementi ha la propria sequenza di numeri casuali: aggiungerne o toglierne uno non sposta gli altri.
func _rng(kind: int, i: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 1000003 + kind * 15485863 + i * 7919 + stage * 104729
	return rng


func _generate() -> void:
	var st := Catalog.stage(stage)
	var k := radius / float(st.radius)       # mondi ridotti (allenamento, prove): gli elementi calano con l'area
	var area := k * k
	var rng := _rng(0, 0)
	_k = Vector4(rng.randf_range(0, TAU), rng.randf_range(0, TAU), rng.randf_range(0, TAU), rng.randf_range(0, TAU))
	var turn := rng.randf_range(0, TAU)
	_place_sites(int(st.patches), turn)

	# Camere Evolutive sparse con l'angolo aureo: ovunque si sia, ce n'è una raggiungibile.
	var docks := maxi(roundi(float(st.chambers) * area), 5)
	for i in docks:
		var p := _polar(turn + 1.1 + i * 2.39996323, radius * 0.92 * sqrt((i + 0.35) / docks))
		chambers.append(p)
		_index(_chamber_grid, p, CHAMBER_CLEAR + chamber_r, i)

	for i in maxi(roundi(float(st.rich) * area), 4):
		var r := _rng(1, i)
		hotspots.append({"pos": _free_pos(r, 0.93), "r": snappedf(r.randf_range(320, 520) * view, 1.0), "w": 1.0, "kind": "rich"})
	for i in maxi(roundi(float(st.rich) * area * 0.12), 2):
		hotspots.append({"pos": _free_pos(_rng(2, i), 0.7), "r": snappedf(450.0 * view, 1.0), "w": 2.0, "kind": "contested"})

	# Nicchie nascoste: anelli di roccia con varchi accessibili solo agli organismi piccoli.
	for i in maxi(roundi(float(st.niches) * area), 2):
		var r := _rng(3, i)
		var c := _free_pos(r, 0.9)
		var ring := snappedf(r.randf_range(170, 220) * view, 1.0)
		var rock_r := ring * 0.34202 - 21.0 * view      # nove rocce: il varco resta di 42 unità × visuale
		for n in 9:
			_add_rock(c + _polar(TAU * n / 9.0 + i, ring), snappedf(rock_r * r.randf_range(0.97, 1.0), 0.01), r.randi() % 1000)
		hotspots.append({"pos": c, "r": ring * 0.5, "w": 0.5, "kind": "hidden"})

	var plots := (radius / 5200.0) * (radius / 5200.0)
	var big := float(st.rock_size)
	for i in int(150 * plots * float(st.rocks)):
		var r := _rng(4, i)
		var p := _free_pos(r, 0.97)
		if r.randf() > float(Catalog.biomes[biome_at(p)].rocks) / 1.7:
			continue
		var a := r.randf_range(0, TAU)
		var size := snappedf(r.randf_range(38, 105) * big, 0.01)
		for n in r.randi_range(1, 4):
			_add_rock(p, size, r.randi() % 1000)
			a += r.randf_range(-0.6, 0.6)
			var next := snappedf(clampf(size * r.randf_range(0.65, 1.1), 32 * big, 120 * big), 0.01)
			p += _polar(a, (size + next) * 0.86)
			size = next

	for i in int(190 * plots * float(st.thickets)):
		var r := _rng(5, i)
		var p := _free_pos(r, 0.97)
		var id := biome_at(p)
		if r.randf() <= float(Catalog.biomes[id].plants) / 2.2:
			_add_thicket(p, snappedf(r.randf_range(105, 215) * float(st.thicket_size), 0.1), r.randi() % 1000, id)

	var spread := radius / sqrt(float(sites.size()))
	for i in sites.size():
		if sites[i].biome == "volcanic":
			var r := _rng(6, i)
			for n in 7:
				var p: Vector2 = sites[i].pos + _polar(r.randf_range(0, TAU), r.randf_range(100, spread * 0.6))
				if _dist(p, Vector2.ZERO) < radius * 0.94:
					vents.append(p)
					_index(_vent_grid, p, 260.0, vents.size() - 1)

	# Sorgenti anche altrove, più rade: gli adattamenti al calore servono in tutti i mondi.
	for i in sites.size():
		var share := float(Catalog.biomes[sites[i].biome].get("vents", 0.0))
		if share > 0.0:
			var r := _rng(9, i)
			for n in maxi(roundi(7.0 * share), 1):
				var p: Vector2 = sites[i].pos + _polar(r.randf_range(0, TAU), r.randf_range(100, spread * 0.6))
				if _dist(p, Vector2.ZERO) < radius * 0.94 and _chamber_within(p, chamber_r + 320.0) < 0:
					vents.append(p)
					_index(_vent_grid, p, 260.0, vents.size() - 1)

	_sign()


func _sign() -> void:
	var print := PackedVector2Array(chambers)
	print.append_array(vents)
	for rock in rocks:
		print.append(rock.pos)
		print.append(Vector2(rock.r, 0))
	for t in thickets:
		print.append(t.pos)
	signature = hash(print)


## La geometria esatta di questo mondo, da mandare a chi l'ha calcolata diversa (vedi signature).
func pack() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	for list: Array in [sites, hotspots, rocks, thickets]:
		b.put_u16(list.size())
	b.put_u16(chambers.size())
	b.put_u16(vents.size())
	var spot := func(p: Vector2, r: float) -> void:
		b.put_float(p.x)
		b.put_float(p.y)
		b.put_float(r)
	for s in sites:
		spot.call(s.pos, s.bias)
		b.put_u8(Catalog.biome_ids.find(s.biome))
	for h in hotspots:
		spot.call(h.pos, h.r)
		b.put_float(h.w)
		b.put_u8(KINDS.find(h.kind))
	for o in rocks:
		spot.call(o.pos, o.r)
		b.put_u16(o.seed)
	for t in thickets:
		spot.call(t.pos, t.r)
		b.put_u16(t.seed)
		b.put_u8(Catalog.biome_ids.find(t.biome))
	for p in chambers:
		spot.call(p, 0.0)
	for p in vents:
		spot.call(p, 0.0)
	return b.data_array.compress(FileAccess.COMPRESSION_DEFLATE)


## Lo stesso mondo con la geometria ricevuta. null se i dati non sono plausibili: chi ospita può essere chiunque.
func with_geometry(packed: PackedByteArray) -> WorldDef:
	var raw := packed.decompress_dynamic(1 << 20, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() < 12:
		return null
	var b := StreamPeerBuffer.new()
	b.data_array = raw
	var n := []
	for i in 6:
		n.append(b.get_u16())
	if n[0] < 1 or raw.size() != 12 + n[0] * 13 + n[1] * 17 + n[2] * 14 + n[3] * 15 + (n[4] + n[5]) * 12:
		return null
	var w := WorldDef.new()
	for key: String in ["seed_value", "stage", "scale", "view", "lens", "widen", "start_mass", "inertia", "main_biome", "radius", "blend", "chamber_r", "_k"]:
		w.set(key, get(key))
	var sane := [true]
	var spot := func() -> Array:
		var p := Vector2(b.get_float(), b.get_float())
		var r := b.get_float()
		if not p.is_finite() or not is_finite(r) or p.length() > radius * 1.1 or absf(r) > radius:
			sane[0] = false
			return [Vector2.ZERO, 0.0]
		return [p, r]
	var biome := func() -> String: return Catalog.biome_ids[mini(b.get_u8(), Catalog.biome_ids.size() - 1)]
	for i: int in n[0]:
		var s: Array = spot.call()
		w.sites.append({"biome": biome.call(), "pos": s[0], "bias": s[1]})
		w._site_pos.append(s[0])
		w._site_bias.append(s[1])
	for i: int in n[1]:
		var h: Array = spot.call()
		var weight := b.get_float()
		w.hotspots.append({"pos": h[0], "r": h[1], "w": clampf(weight, 0.0, 4.0) if is_finite(weight) else 1.0, "kind": KINDS[mini(b.get_u8(), KINDS.size() - 1)]})
	for i: int in n[2]:
		var o: Array = spot.call()
		w.rocks.append({"pos": o[0], "r": o[1], "seed": b.get_u16()})
	for i: int in n[3]:
		var t: Array = spot.call()
		var shape := b.get_u16()
		w.thickets.append({"pos": t[0], "r": t[1], "seed": shape, "biome": biome.call()})
	for i: int in n[4]:
		w.chambers.append(spot.call()[0])
	for i: int in n[5]:
		w.vents.append(spot.call()[0])
	# Oggetti smisurati riempirebbero la griglia: nessuno di quelli veri è così grande.
	if not sane[0] or (w.rocks + w.thickets).any(func(o: Dictionary) -> bool: return o.r <= 0.0 or o.r > 4000.0):
		return null
	for i in w.chambers.size():
		w._index(w._chamber_grid, w.chambers[i], CHAMBER_CLEAR + chamber_r, i)
	for i in w.rocks.size():
		w._index(w._rock_grid, w.rocks[i].pos, w.rocks[i].r + (150.0 if stage == 0 else 240.0), i)
	for i in w.thickets.size():
		w._index(w._thicket_grid, w.thickets[i].pos, w.thickets[i].r, i)
	for i in w.vents.size():
		w._index(w._vent_grid, w.vents[i], 260.0, i)
	w._sign()
	return w


## Macchie di bioma: quello principale al centro, i più difficili verso il largo. Tutti quelli dello stadio sono presenti.
func _place_sites(count: int, turn: float) -> void:
	var others := Array(Catalog.biome_ids).filter(func(b: String) -> bool: return b != main_biome and Catalog.biome_in(b, stage))
	var rank := {}      # a parità di difficoltà vale l'ordine dei dati: deciso prima di riordinare, uguale ovunque
	for i in others.size():
		rank[others[i]] = int(Catalog.biomes[others[i]].difficulty) * 100 + i
	others.sort_custom(func(a: String, b: String) -> bool: return rank[a] < rank[b])
	count = maxi(count, others.size() + 1)
	var rng := _rng(7, 0)
	var spacing := radius / sqrt(float(count))
	sites.append({"biome": main_biome, "pos": Vector2.ZERO, "bias": snappedf(spacing * 0.55, 1.0)})
	var list := [main_biome] + others
	var used := {}
	for i in range(1, count):
		var far := sqrt(float(i) / (count - 1))
		var pick := clampi(int(floorf(far * list.size() + rng.randf_range(-1.6, 1.0))), 0, list.size() - 1)
		if pick == 0 and far < 0.6:
			pick = 1 + rng.randi() % others.size()       # il bioma di partenza ricompare solo più al largo
		used[pick] = int(used.get(pick, 0)) + 1
		sites.append({"biome": list[pick], "pos": _polar(turn + i * 2.39996323, radius * 0.9 * far), "bias": snappedf(rng.randf_range(-0.18, 0.18) * spacing, 1.0)})
	for want in range(1, list.size()):
		if used.has(want):
			continue
		# Un bioma rimasto fuori prende il posto di un doppione, alla distanza che gli spetta.
		var best := -1
		var score := INF
		for i in range(1, sites.size()):
			var have := list.find(sites[i].biome)
			var off := absf(sqrt(float(i) / (count - 1)) - (want + 0.5) / list.size())
			if int(used.get(have, 0)) > 1 and off < score:
				score = off
				best = i
		if best > 0:
			used[list.find(sites[best].biome)] -= 1
			used[want] = 1
			sites[best].biome = list[want]
	for s in sites:
		_site_pos.append(s.pos)
		_site_bias.append(s.bias)


func _free_pos(rng: RandomNumberGenerator, reach: float) -> Vector2:
	var p := Vector2.ZERO
	for attempt in 12:
		p = _polar(rng.randf_range(0, TAU), sqrt(rng.randf()) * radius * reach)
		if _chamber_within(p, CHAMBER_CLEAR + chamber_r - 190.0) < 0:
			break
	return p


## Camera più vicina entro la distanza data, o -1.
func _chamber_within(p: Vector2, reach: float) -> int:
	for i: int in _chamber_grid.get(cell_of(p), PackedInt32Array()):
		if _dist(chambers[i], p) < reach:
			return i
	return -1


func _add_rock(p: Vector2, r: float, s: int) -> void:
	if _dist(p, Vector2.ZERO) + r > radius or _chamber_within(p, chamber_r + 70.0 + r) >= 0:
		return
	rocks.append({"pos": p, "r": r, "seed": s})
	_index(_rock_grid, p, r + (150.0 if stage == 0 else ROCK_REACH), rocks.size() - 1)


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


## Sito più vicino. x = indice, y = distacco dal primo sito di un altro bioma.
func _nearest_site(p: Vector2) -> Vector2:
	var d1 := INF
	var d2 := INF
	var best := 0
	for i in _site_pos.size():
		var d := _dist(p, _site_pos[i]) - _site_bias[i]
		if d < d1:
			if sites[i].biome != sites[best].biome:
				d2 = d1
			d1 = d
			best = i
		elif d < d2 and sites[i].biome != sites[best].biome:
			d2 = d
	return Vector2(best, d2 - d1)


func biome_at(p: Vector2) -> String:
	var key := Vector2i(floori(p.x / PURE), floori(p.y / PURE))
	var known: int = _pure.get(key, -2)
	if known == -2:
		var n := _nearest_site((Vector2(key) + Vector2(0.5, 0.5)) * PURE)
		known = int(n.x) if n.y > PURE * 1.5 else -1
		_pure[key] = known
	return sites[known].biome if known >= 0 else sites[int(_nearest_site(p).x)].biome


## Pesi normalizzati dei due biomi più vicini, per fondere palette e audio al confine.
func biome_blend(p: Vector2) -> Array:
	var d1 := INF
	var d2 := INF
	var a := 0
	var b := 0
	for i in _site_pos.size():
		var d := _dist(p, _site_pos[i]) - _site_bias[i]
		if d < d1:
			d2 = d1
			b = a
			d1 = d
			a = i
		elif d < d2:
			d2 = d
			b = i
	var k := clampf(0.5 - (d2 - d1) / blend, 0.0, 0.5)
	return [[sites[a].biome, 1.0 - k], [sites[b].biome, k]]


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
	var dock := _chamber_within(p, chamber_r * 1.5)
	if dock >= 0:
		strength *= smoothstep(chamber_r, chamber_r * 1.5, p.distance_to(chambers[dock]))
	var out := v * strength
	if event_flow_radius > 0.0:
		var d := p.distance_to(event_flow_pos)
		if d < event_flow_radius:
			out += event_flow * (1.0 - d / event_flow_radius)
			if event_spin != 0.0:
				# Gira più forte a mezza strada, risucchia piano verso il centro e lì si calma: ci si entra e se ne esce.
				var u := d / event_flow_radius
				var n := (p - event_flow_pos) / maxf(d, 1.0)
				out += (Vector2(-n.y, n.x) * event_spin - n * absf(event_spin) * 0.34) * sin(PI * u)
	return out


## Dentro i confini, lasciando libero un margine.
func within(p: Vector2, margin: float) -> bool:
	return p.length_squared() < (radius - margin) * (radius - margin)


## Acqua libera: dentro i confini e fuori dalle rocce, senza spostare nulla.
func is_open(p: Vector2, r: float) -> bool:
	if not within(p, r + 40.0):
		return false
	for i in rocks_near(p):
		if p.distance_to(rocks[i].pos) < float(rocks[i].r) + r:
			return false
	return true


## Spinge un cerchio fuori dalle rocce e dentro i confini del mondo.
func resolve(p: Vector2, r: float) -> Vector2:
	var ids: Variant = _rock_grid.get(cell_of(p))
	if ids != null:
		for i: int in ids:
			var rock := rocks[i]
			var delta: Vector2 = p - rock.pos
			var min_d: float = rock.r + minf(r, ROCK_REACH)      # i colossi sfiorano gli scogli invece di restarci incastrati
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
	for i: int in _vent_grid.get(cell_of(p), PackedInt32Array()):
		var d2 := p.distance_squared_to(vents[i])
		if d2 < 67600.0:
			heat = maxf(heat, 1.0 - sqrt(d2) / 260.0)
	return heat


static var _eco := {}


static func biome_eco(id: String) -> PackedFloat32Array:
	if not _eco.has(id):
		var b: Dictionary = Catalog.biomes[id]
		var out := PackedFloat32Array([float(b.light_level)])
		for i in range(1, ECO_KEYS.size()):
			out.append(float(b.eco[ECO_KEYS[i]]))
		_eco[id] = out
	return _eco[id]


## Profilo ecologico qui: sfuma da un ambiente all'altro e tiene conto di piante, ombra, scogli e sorgenti calde.
func eco_at(p: Vector2, cover: float = -1.0) -> PackedFloat32Array:
	var out: PackedFloat32Array
	var key := Vector2i(floori(p.x / PURE), floori(p.y / PURE))
	var known: int = _alone.get(key, -2)
	if known == -2:
		var n := _nearest_site((Vector2(key) + Vector2(0.5, 0.5)) * PURE)
		known = int(n.x) if n.y > PURE * 1.5 + blend else -1
		_alone[key] = known
	if known >= 0:
		out = biome_eco(sites[known].biome).duplicate()
	else:
		out = _eco_between(p)
	if cover < 0.0:
		cover = cover_at(p)
	if cover > 0.0:
		out[Eco.VEG] = maxf(out[Eco.VEG], 0.35 + 0.65 * cover)
		out[Eco.LIGHT] *= 1.0 - float(Catalog.genetics.light.shade) * cover
		out[Eco.PELAGIC] *= 1.0 - cover
	var heat := vent_heat(p)
	if heat > 0.0:
		out[Eco.TEMP] = maxf(out[Eco.TEMP], heat)
	return out


## Al confine tra due o più zone ognuna pesa quanto è vicina: nessuno scalino, nemmeno dove se ne incontrano tre.
func _eco_between(p: Vector2) -> PackedFloat32Array:
	var gaps := PackedFloat32Array()
	var near := INF
	for i in _site_pos.size():
		var d := _dist(p, _site_pos[i]) - _site_bias[i]
		gaps.append(d)
		near = minf(near, d)
	var out := PackedFloat32Array()
	var total := 0.0
	for i in gaps.size():
		var w := 1.0 - (gaps[i] - near) / blend
		if w <= 0.0:
			continue
		var eco := biome_eco(sites[i].biome)
		if out.is_empty():
			out.resize(eco.size())
		for k in eco.size():
			out[k] += eco[k] * w
		total += w
	for k in out.size():
		out[k] = clampf(out[k] / total, 0.0, 1.0)
	return out


func light_at(p: Vector2) -> float:
	return eco_at(p)[Eco.LIGHT]


## Quanto spazio tolgono gli scogli qui attorno: 0 acqua libera, 1 a contatto.
func clutter_at(p: Vector2, r: float) -> float:
	var best := 0.0
	var room := 60.0 * view + r
	for i in rocks_near(p):
		var gap := p.distance_to(rocks[i].pos) - float(rocks[i].r) - r
		if gap < room:
			best = maxf(best, 1.0 - maxf(gap, 0.0) / room)
	return best


func chamber_at(p: Vector2) -> int:
	return _chamber_within(p, chamber_r)


func nearest_chamber(p: Vector2) -> int:
	var best := INF
	var out := -1
	for i in chambers.size():
		var d := chambers[i].distance_squared_to(p)
		if d < best:
			best = d
			out = i
	return out
