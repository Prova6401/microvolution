class_name Species
extends RefCounted
## Animali veri disegnati a mano (data/species.json) e somiglianza tra creature.
## Ogni voce: era, fam (gruppo: pesci, crostacei…), k (indoli), diet, size (s/m/l), herd (branchi più o meno numerosi), in (ambienti;
## assente = ovunque), body [mezza larghezza, distanza, scarto laterale], colors, pattern, material, parts [id, t, s, simmetria, {extra}].

const SIZES: PackedFloat32Array = [30.0, 140.0]      ## massa sotto cui si è piccoli, e oltre cui si è grandi
const LOOKALIKE := 0.8                                ## da qui in su un corpo passa per un animale di quella specie

const FIERCE := [[true, true, true], [false, true, true], [false, true, false], [false, false, false]]      ## [dieta, indole, ambiente]
const CALM := [[true, true, true], [true, false, true], [false, true, true], [false, false, true], [false, false, false]]

static var _made := {}              ## id -> blueprint pronto
static var _pools := {}             ## "era|taglia" -> elenco di id


static func has(id: String) -> bool:
	return Catalog.species.has(id)


static func title(id: String) -> String:
	return TranslationServer.translate("SPECIES_" + id.to_upper()) if has(id) else ""


## L'esemplare tipico, uguale per tutti.
static func blueprint(id: String) -> Dictionary:
	if not _made.has(id):
		_made[id] = Blueprint.sanitize(_raw(id))
	return (_made[id] as Dictionary).duplicate(true)


static func _raw(id: String) -> Dictionary:
	var sp: Dictionary = Catalog.species[id]
	var nodes := []
	for r: Array in sp.body:
		nodes.append({"g": r[1], "w": r[0], "y": r[2] if r.size() > 2 else 0.0, "a": 0.0})
	var parts := []
	for p: Array in sp.parts:
		parts.append(Blueprint.new_part(p[0], p[1], p[2], int(p[3]), p[4] if p.size() > 4 else {}))
	var colors := {}
	for i in Blueprint.COLOR_KEYS.size():
		colors[Blueprint.COLOR_KEYS[i]] = sp.colors[i]
	var material := {"grad": 0, "amt": 0.75, "glow": 0.0, "gloss": 0.5}
	material.merge(sp.material, true)
	return {"v": Blueprint.SCHEMA, "id": "c_" + id, "name": title(id), "era": int(sp.era), "diet": sp.diet, "spec": "none",
		"body": {"nodes": nodes}, "parts": parts, "colors": colors, "pattern": (sp.pattern as Dictionary).duplicate(), "material": material}


## Gli animali da cui si può partire nell'editor: tutte le parti devono esistere in quell'era. Prima quelli che ci vivono.
static func models(era: int) -> Array:
	var out := []
	for id: String in Catalog.species:
		var d := blueprint(id)
		d.era = era
		if int(Catalog.species[id].era) <= era and Blueprint.misfits(d).is_empty() and Blueprint.lacks(d).is_empty():
			out.append(id)
	out.sort_custom(func(a: String, b: String) -> bool: return int(Catalog.species[a].era) > int(Catalog.species[b].era))
	return out


## Il corpo di un animale per chi è di una certa razza: se la sua bocca non saprebbe nutrirla, ne riceve una adatta.
static func model(id: String, era: int, race: String) -> Dictionary:
	var d := blueprint(id)
	d.era = era
	d.diet = race
	for p: Dictionary in d.parts:
		var def := Catalog.part(p.id)
		if def.category != "mouth":
			continue
		var plant := float(def.diet.get("plant", 0.0))
		var meat := float(def.diet.get("meat", 0.0))
		if {"herb": plant, "carn": meat}.get(race, (plant + meat) * 0.5) < Catalog.num("species/mouth_min"):
			p.id = str(Catalog.balance.diets[race].start)
	return d


## Un individuo: della sua specie, ma non identico agli altri. Qualcuno ha la livrea di una specie vicina.
static func individual(id: String, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var d := blueprint(id)
	if rng.randf() < Catalog.num("species/cousins"):
		var sp: Dictionary = Catalog.species[id]
		var near := Catalog.species.keys().filter(func(o: String) -> bool: return o != id and Catalog.species[o].fam == sp.fam and Catalog.species[o].era == sp.era)
		if not near.is_empty():
			var other := blueprint(near[rng.randi() % near.size()])
			d.colors = other.colors
			d.pattern = other.pattern
	vary(d, rng, 1.0)
	d.id = _id(rng)
	d.line = d.id
	return d


## Un simile di un essere qualunque: stessa stirpe, tinte e proporzioni un po' diverse.
static func relative(of: Dictionary, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var d := of.duplicate(true)
	vary(d, rng, 1.8)
	d.id = _id(rng)
	d.owner = ""
	return Blueprint.sanitize(d)


static func _id(rng: RandomNumberGenerator) -> String:
	return "c_%08x%08x%02x" % [rng.randi(), rng.randi(), rng.randi() % 256]


static func vary(d: Dictionary, rng: RandomNumberGenerator, much: float) -> void:
	var fat := 1.0 + rng.randf_range(-0.07, 0.07) * much
	var long := 1.0 + rng.randf_range(-0.05, 0.05) * much
	for n: Dictionary in d.body.nodes:
		n.w *= fat
		n.g *= long
	d.body.nodes = Blueprint.sanitize_nodes(d.body.nodes)
	var hue := rng.randf_range(-0.022, 0.022) * much
	var tone := rng.randf_range(-0.07, 0.07) * much
	for key: String in ["p", "s", "t", "app", "mem"]:
		var c := Color(d.colors[key])
		d.colors[key] = "#" + Color.from_hsv(fposmod(c.h + hue, 1.0), clampf(c.s * (1.0 + tone), 0.0, 1.0), clampf(c.v * (1.0 - tone * 0.8), 0.0, 1.0)).to_html(false)
	d.pattern.seed = float(rng.randi_range(0, 999))
	d.pattern.scale = clampf(float(d.pattern.scale) * (1.0 + rng.randf_range(-0.08, 0.08) * much), 0.3, 3.0)
	for p: Dictionary in d.parts:
		p.sc = clampf(float(p.sc) * (1.0 + rng.randf_range(-0.06, 0.06) * much), 0.5, 2.0)


static func size_of(mass: float) -> String:
	return "s" if mass < SIZES[0] else ("m" if mass < SIZES[1] else "l")


## Una specie adatta a quel posto, a quella taglia e a quell'indole; "" se non ce n'è. Gli animali di un'era passata, in un mondo più
## grande, sono piccoli in ogni caso: di loro non si guarda la taglia né l'ambiente.
static func pick(rng: RandomNumberGenerator, stage: int, era: int, kind: String, mass: float, biome: String, diet: String = "") -> String:
	var home := stage == era
	var size := size_of(mass) if home else ""
	var key := "%d|%s" % [era, size]
	if not _pools.has(key):
		_pools[key] = Catalog.species.keys().filter(func(id: String) -> bool: return int(Catalog.species[id].era) == era and (size == "" or str(Catalog.species[id].size).contains(size)))
	# Prima chi va bene in tutto, poi si chiude un occhio: sull'indole (mai per chi deve cacciare), su ciò che mangia, sull'ambiente.
	for need: Array in FIERCE if kind == "hunter" else CALM:
		var pool: Array = _pools[key].filter(func(id: String) -> bool:
			var sp: Dictionary = Catalog.species[id]
			return (not need[0] or diet == "" or sp.diet == diet) and (not need[1] or kind == "" or (sp.k as Array).has(kind)) and (not need[2] or not home or not sp.has("in") or (sp["in"] as Array).has(biome)))
		if not pool.is_empty():
			return pool[rng.randi() % pool.size()]
	return ""


# --- somiglianza ------------------------------------------------------------------------

## La specie a cui un corpo somiglia, o "": contano le parti (soprattutto quelle che cambiano il piano corporeo), poi sagoma e livrea.
static func like(d: Dictionary) -> String:
	var best := ""
	var most := LOOKALIKE
	for id: String in Catalog.species:
		var v := likeness(d, id)
		if v >= most:
			most = v
			best = id
	return best


static func likeness(d: Dictionary, id: String) -> float:
	if not _made.has(id):
		blueprint(id)
	var o: Dictionary = _made[id]
	var mine := _weights(d)
	var theirs := _weights(o)
	var same := 0.0
	var all := 0.0
	var plan := false
	for part: String in mine.keys() + theirs.keys().filter(func(k: String) -> bool: return not mine.has(k)):
		var a := float(mine.get(part, 0.0))
		var b := float(theirs.get(part, 0.0))
		same += minf(a, b)
		all += maxf(a, b)
		plan = plan or (minf(a, b) > 0.0 and Catalog.part(part).plan)
	var parts := same / maxf(all, 0.01)
	if parts < 0.5:
		return 0.0
	var shape := 1.0 - minf(absf(Blueprint.slenderness(d.body.nodes) / Blueprint.slenderness(o.body.nodes) - 1.0) * 2.0, 1.0)
	var tint := Color(d.colors.p)
	var other := Color(o.colors.p)
	var livery := (0.5 if d.pattern.id == o.pattern.id else 0.0) + 0.5 * maxf(1.0 - Vector3(tint.r - other.r, tint.g - other.g, tint.b - other.b).length() * 1.4, 0.0)
	return parts * 0.8 + shape * 0.14 + livery * 0.06 if plan else parts * 0.5 + shape * 0.2 + livery * 0.3


static func _weights(d: Dictionary) -> Dictionary:
	var out := {}
	for p: Dictionary in d.parts:
		var def := Catalog.part(p.id)
		out[p.id] = 3.0 if def.plan else (1.5 if Anatomy.draws(def.shape) else (0.4 if def.category in ["eye", "support", "sensory", "mouth"] else 1.0))
	return out
