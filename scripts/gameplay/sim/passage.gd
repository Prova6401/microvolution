class_name Passage
extends RefCounted
## Che cosa serve per passare al mondo successivo: la taglia, tutte le regioni, un certo numero di luoghi e di sfide.
## Regioni, luoghi e sfide restano al giocatore anche se muore o esce; chi ha già superato un mondo ha bisogno solo della taglia.
## Il cammino è un dizionario {"b": {regione: true}, "z": luoghi, "g": sfide, "free": già superato}.


static func empty() -> Dictionary:
	return {"b": {}, "z": 0, "g": 0, "free": false}


## Cammino già fatto in un mondo, dalle statistiche del profilo.
static func from_stats(stats: Dictionary, stage: int) -> Dictionary:
	var p := empty()
	p.free = float(stats.get("world", 0.0)) > stage
	p.z = int(stats.get("w%d_zones" % stage, 0.0))
	p.g = int(stats.get("w%d_games" % stage, 0.0))
	for id: String in Catalog.biomes:
		if float(stats.get("w%d_b_%s" % [stage, id], 0.0)) > 0.0:
			p.b[id] = true
	return p


## Il cammino in tutti i mondi, uno per stadio.
static func all(stats: Dictionary) -> Array:
	return range(Catalog.stages.size()).map(func(i: int) -> Dictionary: return from_stats(stats, i))


static func clean_all(raw: Variant) -> Array:
	return range(Catalog.stages.size()).map(func(i: int) -> Dictionary: return clean(raw[i]) if raw is Array and raw.size() > i else empty())


## Cammino dichiarato da chi entra: solo forme e valori possibili.
static func clean(raw: Variant) -> Dictionary:
	var p := empty()
	if raw is Dictionary:
		p.free = raw.get("free") is bool and raw.free
		for k: String in ["z", "g"]:
			if raw.get(k) is float or raw.get(k) is int:
				p[k] = clampi(int(raw[k]), 0, 9999)
		for id: Variant in (raw.b as Dictionary) if raw.get("b") is Dictionary else {}:
			if Catalog.biomes.has(id):
				p.b[id] = true
		if raw.get("v") is Array:
			p["v"] = (raw.v as Array).filter(func(i: Variant) -> bool: return i is float or i is int).map(func(i: Variant) -> int: return int(i))
	return p


## Quanto manca: {mass, b, z, g} come coppie [fatto, richiesto]. Vuoto nell'ultimo mondo, che non ha un passaggio.
static func progress(world: WorldDef, path: Dictionary, mass: float) -> Dictionary:
	var st := Catalog.stage(world.stage)
	if float(st.ascend) <= 0.0:
		return {}
	var out := {"mass": [mass, float(st.ascend)]}
	if path.get("free", false):
		return out
	var regions := world.regions()
	out["b"] = [regions.filter(func(id: String) -> bool: return path.b.has(id)).size(), regions.size()]
	out["z"] = [int(path.z), mini(int(st.path.zones), int(world.hotspots.size() * 0.6))]
	out["g"] = [int(path.g), int(st.path.games)]
	return out


static func open(world: WorldDef, path: Dictionary, mass: float) -> bool:
	return progress(world, path, mass).values().all(func(p: Array) -> bool: return p[0] >= p[1])


## Ciò che si manda al giocatore: il cammino e i luoghi già visitati, per indicargli gli altri.
static func told(c: SimCreature) -> Dictionary:
	var p := c.path.duplicate(true)
	p["v"] = c.visited.keys()
	return p


## Da 0 a 1, per la bolla sullo schermo.
static func share(steps: Dictionary) -> float:
	var sum := 0.0
	for p: Array in steps.values():
		sum += clampf(float(p[0]) / maxf(float(p[1]), 1.0), 0.0, 1.0)
	return sum / maxf(steps.size(), 1.0)
