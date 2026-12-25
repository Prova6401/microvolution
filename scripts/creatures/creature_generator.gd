class_name CreatureGenerator
extends RefCounted
## Genera creature casuali ma credibili, nei limiti di complessità del livello dato.
## Usato da bot, fauna ed editor (generazione casuale).

const ARCHETYPES := {
	"grazer":  {"diet": "herb", "mouth": ["mouth_filter", "mouth_herb", "mouth_scraper", "mouth_suction"], "want": ["propulsion", "sensory", "defense", "eye"], "slim": 0.35},
	"hunter":  {"diet": "carn", "mouth": ["mouth_carn", "mouth_mandible", "mouth_segment", "mouth_beak"], "want": ["propulsion", "attack", "eye", "attack"], "slim": 0.75},
	"drifter": {"diet": "omni", "mouth": ["mouth_omni", "mouth_beak", "mouth_proboscis"], "want": ["propulsion", "sensory", "attack", "defense"], "slim": 0.5},
	"tank":    {"diet": "herb", "mouth": ["mouth_scraper", "mouth_detritus", "mouth_herb"], "want": ["defense", "defense", "propulsion", "support"], "slim": 0.15},
	"cleaner": {"diet": "omni", "mouth": ["mouth_detritus", "mouth_suction"], "want": ["propulsion", "sensory", "support", "defense"], "slim": 0.45},
}


static func random(seed_value: int, level: int, archetype: String = "", owned: Dictionary = {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var kinds: Array = ARCHETYPES.keys()
	if not ARCHETYPES.has(archetype):
		archetype = kinds[rng.randi() % kinds.size()]
	var a: Dictionary = ARCHETYPES[archetype]
	var d := {"v": Blueprint.SCHEMA, "id": Blueprint.new_id(), "name": random_name(rng), "diet": a.diet, "spec": "none"}
	d["body"] = {"nodes": _body(rng, a.slim)}
	var budget := Progression.complexity_limit(level)
	var parts := []
	parts.append(Blueprint.new_part(_pick_allowed(rng, a.mouth, level, owned, "mouth_filter"), 0.04, 0.0))
	parts.append(Blueprint.new_part(_pick(rng, "eye", level, owned, "eye_simple"), rng.randf_range(0.13, 0.26), rng.randf_range(0.4, 0.7), Blueprint.SYM_BILATERAL, {"sc": rng.randf_range(0.8, 1.35)}))
	var tail := _pick(rng, "propulsion", level, owned, "flag_simple", ["tail", "edge"])
	if tail == "cilia_row" or tail == "membrane_wave" or tail == "fin_side" or tail == "leg_paddle":
		tail = "flag_simple"
	parts.append(Blueprint.new_part(tail, 1.0, 0.0, 0, {"len": rng.randf_range(0.8, 1.35), "var": rng.randi() % 3}))
	for i in 14:
		var cat: String = a.want[rng.randi() % (a.want as Array).size()]
		var id := _pick(rng, cat, level, owned, "")
		if id == "":
			continue
		var def := Catalog.part(id)
		var part := _place_random(rng, def)
		parts.append(part)
		var total := 0.0
		for p: Dictionary in parts:
			total += Blueprint.part_complexity(p)
		if total > budget - 0.5:
			parts.pop_back()
			break
	for i in rng.randi_range(0, 3):
		var id := _pick(rng, "deco", level, owned, "")
		if id != "":
			parts.append(_place_random(rng, Catalog.part(id)))
	d["parts"] = parts
	d["colors"] = _colors(rng)
	d["pattern"] = _pattern(rng, level, owned)
	d["material"] = _material(rng, level, owned)
	return Blueprint.sanitize(d)


## Mutazione incrementale di un blueprint esistente: aggiunge organi finché la complessità lo consente.
static func evolve(d: Dictionary, rng: RandomNumberGenerator, level: int) -> Dictionary:
	var out := d.duplicate(true)
	var budget := Progression.complexity_limit(level)
	for i in 5:
		var cat: String = ["propulsion", "defense", "attack", "sensory", "support"][rng.randi() % 5]
		var id := _pick(rng, cat, level, {}, "")
		if id == "":
			continue
		var part := _place_random(rng, Catalog.part(id))
		if Blueprint.complexity(out) + ceili(Blueprint.part_complexity(part)) <= budget:
			out.parts.append(part)
	return Blueprint.sanitize(out)


static func _body(rng: RandomNumberGenerator, slim: float) -> Array:
	var n := rng.randi_range(3, 6) + (1 if slim > 0.6 else 0)
	var nodes := []
	var base := lerpf(34.0, 18.0, slim) * rng.randf_range(0.85, 1.2)
	var peak := rng.randf_range(0.15, 0.6)
	var wave := rng.randf_range(-6.0, 6.0) if rng.randf() < 0.25 else 0.0
	for i in n:
		var u := float(i) / (n - 1)
		var bulge := exp(-pow((u - peak) / 0.42, 2.0))
		nodes.append({"g": rng.randf_range(18, 30) * lerpf(0.85, 1.2, slim), "w": base * (0.42 + 0.75 * bulge) * rng.randf_range(0.9, 1.12), "y": wave * sin(u * PI * 2.0), "a": 0.0})
	return nodes


static func _place_random(rng: RandomNumberGenerator, def: PartDef) -> Dictionary:
	var t := rng.randf_range(0.2, 0.85)
	var s := rng.randf_range(0.35, 1.0)
	var sym := Blueprint.SYM_BILATERAL
	var n := 2
	match def.zone:
		"tail":
			t = 1.0
			s = 0.0
		"head":
			t = 0.05
			s = 0.0
	if def.category == "sensory" and def.zone == "edge":
		t = rng.randf_range(0.04, 0.16)
	if def.shape in ["shell", "plates", "stripe"] or def.id in ["fin_dorsal", "crest"]:
		s = 0.0
		sym = Blueprint.SYM_NONE
	if def.shape == "gel":
		s = 0.0
		sym = Blueprint.SYM_NONE
	if def.id == "spike_short" and rng.randf() < 0.5:
		sym = Blueprint.SYM_MULTI
	return Blueprint.new_part(def.id, t, s, sym, {"n": n, "sc": rng.randf_range(0.8, 1.2), "rot": rng.randf_range(-18, 18), "cur": rng.randf_range(-0.3, 0.5), "var": rng.randi() % 4})


static func _allowed(item: String, level: int, owned: Dictionary) -> bool:
	return int(Catalog.item_info(item).get("level", 999)) <= level and (owned.is_empty() or owned.has(item))


static func _pick(rng: RandomNumberGenerator, category: String, level: int, owned: Dictionary, fallback: String, zones: Array = []) -> String:
	var pool := []
	for def: PartDef in Catalog.parts.values():
		if def.category == category and _allowed(def.id, level, owned) and (zones.is_empty() or def.zone in zones):
			pool.append(def.id)
	return fallback if pool.is_empty() else pool[rng.randi() % pool.size()]


static func _pick_allowed(rng: RandomNumberGenerator, ids: Array, level: int, owned: Dictionary, fallback: String) -> String:
	var pool := ids.filter(func(id: String) -> bool: return _allowed(id, level, owned))
	return fallback if pool.is_empty() else pool[rng.randi() % pool.size()]


static func _colors(rng: RandomNumberGenerator) -> Dictionary:
	if rng.randf() < 0.3:
		return Blueprint.palette_colors(Catalog.palettes.keys()[rng.randi() % Catalog.palettes.size()])
	var h := rng.randf()
	var h2 := fposmod(h + [0.08, -0.1, 0.33, 0.5, 0.14][rng.randi() % 5], 1.0)
	var out := {}
	var cols := [
		Color.from_hsv(h, rng.randf_range(0.45, 0.85), rng.randf_range(0.7, 0.98)), Color.from_hsv(fposmod(h + 0.06, 1.0), 0.75, rng.randf_range(0.3, 0.55)),
		Color.from_hsv(h2, rng.randf_range(0.2, 0.7), 1.0), Color.from_hsv(h, 0.4, 0.95), Color.from_hsv(h2, 0.75, 0.6),
		Color.from_hsv(h, 0.25, 1.0), Color.from_hsv(h2, 0.55, 1.0)]
	for i in Blueprint.COLOR_KEYS.size():
		out[Blueprint.COLOR_KEYS[i]] = "#" + (cols[i] as Color).to_html(false)
	return out


static func _pattern(rng: RandomNumberGenerator, level: int, owned: Dictionary) -> Dictionary:
	var pool := Catalog.patterns.keys().filter(func(id: String) -> bool: return _allowed("pattern:" + id, level, owned))
	return {"id": pool[rng.randi() % pool.size()], "scale": rng.randf_range(0.6, 1.8), "density": rng.randf_range(0.25, 0.7), "rot": rng.randf_range(-90, 90),
		"contrast": rng.randf_range(0.4, 1.0), "dist": rng.randf_range(0.4, 1.0), "intensity": rng.randf_range(0.45, 0.95), "seed": rng.randi_range(0, 999), "warp": rng.randf_range(0.0, 0.6)}


static func _material(rng: RandomNumberGenerator, level: int, owned: Dictionary) -> Dictionary:
	var pool := Catalog.materials.keys().filter(func(id: String) -> bool: return _allowed("material:" + id, level, owned))
	return {"id": pool[rng.randi() % pool.size()], "grad": rng.randi() % 3, "amt": rng.randf_range(0.4, 1.0), "alpha": 1.0, "iri": rng.randf_range(0.0, 0.3), "gloss": rng.randf_range(0.2, 0.9), "glow": rng.randf_range(0.05, 0.6)}


const _SYL_A: PackedStringArray = ["Ne", "Flu", "Ori", "Zo", "Mar", "Cel", "Vi", "Tha", "Lu", "Aqu", "Pro", "Eu", "Cy", "Phy", "Ma", "Xe", "Du", "Bra", "Hy", "Sy"]
const _SYL_B: PackedStringArray = ["ra", "lo", "mi", "to", "na", "ri", "ve", "do", "la", "ne", "xi", "pha", "go", "tis", "mo"]
const _SYL_C: PackedStringArray = ["zoa", "lis", "dea", "rus", "nix", "phis", "ria", "morpha", "tia", "gon", "lum", "sia", "cor", "dia"]


static func random_name(rng: RandomNumberGenerator) -> String:
	var out := _SYL_A[rng.randi() % _SYL_A.size()]
	if rng.randf() < 0.6:
		out += _SYL_B[rng.randi() % _SYL_B.size()]
	return out + _SYL_C[rng.randi() % _SYL_C.size()]
