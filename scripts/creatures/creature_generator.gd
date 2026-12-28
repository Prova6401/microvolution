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


## Pesci: tavolozze [corpo, dorso, macchie, pinne].
const FISH_COLORS := [
	["#a9c6dc", "#2f5f8c", "#f2fbff", "#cfe4f2"], ["#ff8a2a", "#b8430e", "#ffffff", "#ffb35c"], ["#ffd23d", "#1f4fb0", "#fff3b0", "#ffe27a"], ["#3f7fe8", "#10245e", "#ffd23d", "#ffd84d"],
	["#4fc58a", "#1d6a6a", "#ff8fb0", "#8ff0c0"], ["#e8564a", "#8a1f2a", "#ffd9c2", "#ff9a7a"], ["#f3f0d8", "#2a2a33", "#ffe45c", "#f5f0c0"], ["#9a6be0", "#3c2278", "#ffc44d", "#d0a8ff"]]
## Sagome dal muso alla coda: aringa, castagnola, pesce palla, barracuda, tonno.
const FISH_BODIES := [[9, 16, 19, 18, 14, 9], [10, 21, 27, 25, 16, 9], [15, 27, 31, 26, 12], [9, 14, 17, 18, 17, 14, 9], [10, 20, 26, 26, 20, 12, 8]]
## Protopesci: tinte da fango, sabbia e alga. Sagome: girino, larva, anfiosso, corazzato.
const PROTO_COLORS := [
	["#a89a6a", "#4a4430", "#d8c88a", "#c9b98a"], ["#8f7a63", "#3a2c26", "#d6b48c", "#b99a7c"], ["#7f9a6a", "#33452f", "#cfe0a0", "#a9c08a"], ["#c79a86", "#6a3a3a", "#ffd9c4", "#e6b8a4"],
	["#6f93a0", "#24404c", "#cfe6e6", "#9fc0c8"], ["#b59ac0", "#4c3a5c", "#ecd8f0", "#d0b8d8"], ["#c8b878", "#5c4a24", "#fff0b8", "#e2d49a"], ["#8a8f96", "#30343c", "#d8dce0", "#b4b9c0"]]
const PROTO_BODIES := [[0.72, 1.0, 0.95, 0.6, 0.36, 0.22], [0.52, 0.86, 1.0, 0.92, 0.72, 0.5, 0.3], [0.4, 0.62, 0.74, 0.78, 0.72, 0.56, 0.34], [0.85, 1.15, 1.1, 0.7, 0.42, 0.26]]

## Protopesci corazzati: bronzo, ardesia, oliva, ruggine. Sagome: testa a scudo, tozzo, lampreda, celacanto.
const ARMORED_COLORS := [
	["#8a7a52", "#33301f", "#d8c890", "#a8976a"], ["#66727a", "#1f282e", "#c8d4d8", "#8a989f"], ["#6f7f4a", "#262f18", "#d8e0a0", "#93a368"], ["#9a5f42", "#3a1a12", "#f0c8a0", "#c08a68"],
	["#4f7f86", "#152f36", "#b8e8e0", "#78a8ac"], ["#a08a72", "#43342a", "#f0e0c8", "#c8b098"], ["#5a5478", "#1c1830", "#c8c0f0", "#8a82a8"], ["#7a6048", "#241a12", "#ffd890", "#a88a60"]]
const ARMORED_BODIES := [[0.86, 1.06, 1.0, 0.72, 0.46, 0.26], [1.0, 1.24, 1.06, 0.66, 0.38, 0.24], [0.5, 0.7, 0.78, 0.8, 0.76, 0.62, 0.44, 0.28], [0.6, 0.86, 1.0, 1.0, 0.82, 0.56, 0.36]]
## Grandi pesci d'altura: azzurri d'acciaio, grigi, oro. Sagome: tonno, squalo, verdesca, pesce luna, cernia.
const OCEAN_COLORS := [
	["#6f8fa8", "#1d3448", "#e4eef4", "#8fa8ba"], ["#4f6a8a", "#0f1d38", "#e8f2ff", "#ffd24d"], ["#8a9296", "#343c42", "#f2f6f6", "#9aa4a8"], ["#3b7fa8", "#0c2a4a", "#9ff0ff", "#4fd0e0"],
	["#58806a", "#1f3a30", "#f0e08a", "#d8b83d"], ["#7a6a9a", "#2a1f4a", "#ffd0e8", "#b89ae0"], ["#b0703a", "#4a2412", "#ffe0a0", "#e0a060"], ["#2c4a6a", "#081424", "#cfe8ff", "#6f9ac0"], ["#c8a03a", "#2f6a5a", "#fff0a0", "#5fd0b0"]]
const OCEAN_BODIES := [[10, 20, 27, 28, 23, 14, 8], [9, 18, 24, 25, 22, 16, 11, 7], [8, 14, 19, 21, 20, 17, 13, 9, 7], [18, 31, 36, 31, 16], [14, 26, 31, 30, 22, 12]]

static var _stage := 0                  ## stadio per cui si genera


static func random(seed_value: int, level: int, archetype: String = "", owned: Dictionary = {}, stage: int = 0) -> Dictionary:
	_stage = stage
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var kinds: Array = ARCHETYPES.keys()
	if not ARCHETYPES.has(archetype) and archetype != "shoal":
		archetype = kinds[rng.randi() % kinds.size()]
	var d: Dictionary
	match stage:
		0: d = _micro(rng, level, ARCHETYPES.get(archetype, ARCHETYPES.grazer), owned)
		1: d = _proto(rng, level, archetype, owned)
		2: d = _armored(rng, level, archetype, owned)
		_: d = _fish(rng, level, archetype, owned)
	d.merge({"v": Blueprint.SCHEMA, "id": Blueprint.new_id(), "name": random_name(rng), "spec": "none", "era": stage})
	return Blueprint.sanitize(d)


## Microrganismo: bolla traslucida con flagelli, ciglia e organuli.
static func _micro(rng: RandomNumberGenerator, level: int, a: Dictionary, owned: Dictionary) -> Dictionary:
	var parts := []
	parts.append(Blueprint.new_part(_pick_allowed(rng, a.mouth, level, owned, "mouth_filter"), 0.04, 0.0))
	parts.append(Blueprint.new_part(_pick(rng, "eye", level, owned, "eye_simple"), rng.randf_range(0.13, 0.26), rng.randf_range(0.4, 0.7), Blueprint.SYM_BILATERAL, {"sc": rng.randf_range(0.8, 1.35)}))
	var tail := _pick(rng, "propulsion", level, owned, "flag_simple", ["tail", "edge"])
	if not tail.begins_with("flag") and tail != "jet_siphon":
		tail = "flag_simple"
	parts.append(Blueprint.new_part(tail, 1.0, 0.0, 0, {"len": rng.randf_range(0.8, 1.35), "var": rng.randi() % 3}))
	_garnish(rng, parts, a.want, level, owned)
	return {"diet": a.diet, "body": {"nodes": _body(rng, a.slim)}, "parts": parts, "colors": _colors(rng), "pattern": _pattern(rng, level, owned), "material": _material(rng, level, owned)}


## Organi casuali finché la complessità lo consente, più qualche ornamento.
static func _garnish(rng: RandomNumberGenerator, parts: Array, want: Array, level: int, owned: Dictionary, tries: int = 14) -> void:
	var budget := Progression.complexity_limit(level)
	for i in tries:
		var cat: String = want[rng.randi() % want.size()]
		var id := _pick(rng, cat, level, owned, "")
		if id == "" or Catalog.part(id).zone in ["tail", "head"] or (Catalog.part(id).category != "propulsion" and parts.any(func(p: Dictionary) -> bool: return p.id == id)):
			continue
		var part := _place_random(rng, Catalog.part(id))
		parts.append(part)
		var total := 0.0
		for p: Dictionary in parts:
			total += Blueprint.part_complexity(p)
		if total > budget - 0.5:
			parts.pop_back()
			break
	for i in rng.randi_range(0, 3 if _stage == 0 else 1):
		var id := _pick(rng, "deco", level, owned, "")
		if id != "":
			parts.append(_place_random(rng, Catalog.part(id)))


## Protopesce: testa, coda sottile, abbozzi di pinne e fessure branchiali. Larva, girino o anfiosso.
static func _proto(rng: RandomNumberGenerator, level: int, archetype: String, owned: Dictionary) -> Dictionary:
	var a: Dictionary = ARCHETYPES.get(archetype, ARCHETYPES.grazer)
	var shape: Array = PROTO_BODIES[rng.randi() % PROTO_BODIES.size()]
	var base := rng.randf_range(19.0, 25.0) * (1.12 if archetype == "tank" else 1.0)
	var gap := base * rng.randf_range(0.82, 1.0)
	var nodes := []
	for w: float in shape:
		nodes.append({"g": gap, "w": base * w * rng.randf_range(0.94, 1.06), "y": 0.0, "a": 0.0})
	var both := Blueprint.SYM_BILATERAL
	var mouths: Array = {"hunter": ["mouth_sucker", "mouth_carn", "mouth_mandible"], "drifter": ["mouth_slit", "mouth_omni"], "tank": ["mouth_scraper", "mouth_slit"]}.get(archetype, ["mouth_slit", "mouth_herb", "mouth_suction"])
	var parts := [
		Blueprint.new_part(_pick_allowed(rng, mouths, level, owned, "mouth_slit"), 0.03, 0.0, 0, {"sc": rng.randf_range(0.8, 1.05)}),
		Blueprint.new_part(_pick_allowed(rng, ["eye_simple", "eye_simple", "eye_bulging", "eye_sunken"], level, owned, "eye_simple"), rng.randf_range(0.12, 0.2), rng.randf_range(0.5, 0.72), both, {"sc": rng.randf_range(0.75, 1.15)}),
		Blueprint.new_part("tail_larval" if rng.randf() < 0.72 or not _allowed("fin_caudal", level, owned) else "fin_caudal", 1.0, 0.0, 0, {"sc": rng.randf_range(0.7, 1.05), "wid": rng.randf_range(0.8, 1.3)}),
		Blueprint.new_part("gill_slits", rng.randf_range(0.26, 0.32), rng.randf_range(0.55, 0.7), both),
		Blueprint.new_part("fin_bud", rng.randf_range(0.36, 0.44), 1.0, both, {"sc": rng.randf_range(0.8, 1.35), "rot": 12.0})]
	if rng.randf() < 0.4:
		parts.append(Blueprint.new_part("fin_bud", 0.66, 1.0, both, {"sc": rng.randf_range(0.6, 0.9), "rot": 12.0}))
	if rng.randf() < 0.45 and _allowed("notochord", level, owned):
		parts.append(Blueprint.new_part("notochord", 0.5, 0.0))
	if rng.randf() < 0.4 and _allowed("fin_fold", level, owned):
		parts.append(Blueprint.new_part("fin_fold", 0.7, 1.0, both, {"wid": rng.randf_range(0.6, 0.9), "sc": rng.randf_range(0.7, 1.0)}))
	if rng.randf() < 0.35 and _allowed("antenna", level, owned):
		parts.append(Blueprint.new_part("antenna", 0.05, 0.6, both, {"sc": 0.6}))
	_garnish(rng, parts, a.want.filter(func(x: String) -> bool: return x not in ["propulsion", "eye"]), level, owned, 5)
	var c: Array = PROTO_COLORS[rng.randi() % PROTO_COLORS.size()]
	var pattern: String = ["spotted", "marbled", "striped", "segmented", "none", "camo"][rng.randi() % 6]
	return {"diet": a.diet, "body": {"nodes": nodes}, "parts": parts,
		"colors": {"p": c[0], "s": c[1], "t": c[2], "app": c[3], "eye": "#22303a", "mem": c[3], "glow": c[2]},
		"pattern": {"id": pattern, "scale": rng.randf_range(0.8, 1.6), "density": rng.randf_range(0.3, 0.55), "rot": 90.0 if pattern == "striped" else 0.0, "contrast": 0.6, "dist": 0.9, "intensity": rng.randf_range(0.35, 0.7), "seed": rng.randi_range(0, 999), "warp": 0.25},
		"material": {"id": "skin", "grad": 0, "amt": 0.75, "alpha": 1.0, "iri": 0.05, "gloss": 0.5, "glow": 0.0}}


## Protopesce corazzato: testa larga sotto uno scudo osseo, vertebre, pinne carnose e tasche branchiali.
static func _armored(rng: RandomNumberGenerator, level: int, archetype: String, owned: Dictionary) -> Dictionary:
	var a: Dictionary = ARCHETYPES.get(archetype, ARCHETYPES.grazer)
	var kind: int = 1 if archetype == "tank" else (2 if archetype == "cleaner" else [0, 0, 2, 3, 3][rng.randi() % 5])
	var base := rng.randf_range(20.0, 25.0)
	var gap := base * rng.randf_range(0.84, 1.0)
	var nodes := []
	for w: float in ARMORED_BODIES[kind]:
		nodes.append({"g": gap, "w": base * w * rng.randf_range(0.95, 1.05), "y": 0.0, "a": 0.0})
	var both := Blueprint.SYM_BILATERAL
	var mouths: Array = {"hunter": ["mouth_shear", "mouth_shear", "mouth_carn", "mouth_beak"], "tank": ["mouth_scraper", "mouth_crusher", "mouth_gape"], "drifter": ["mouth_gape", "mouth_omni", "mouth_shear"]}.get(archetype, ["mouth_gape", "mouth_detritus", "mouth_herb"])
	var parts := [
		Blueprint.new_part(_pick_allowed(rng, mouths, level, owned, "mouth_gape"), 0.03, 0.0, 0, {"sc": rng.randf_range(0.8, 1.0)}),
		Blueprint.new_part(_pick_allowed(rng, ["eye_simple", "eye_simple", "eye_bulging", "eye_dark"], level, owned, "eye_simple"), rng.randf_range(0.13, 0.2), rng.randf_range(0.42, 0.62), both, {"sc": rng.randf_range(0.6, 0.85)}),
		Blueprint.new_part("tail_lobe" if rng.randf() < 0.7 or not _allowed("fin_caudal", level, owned) else "fin_caudal", 1.0, 0.0, 0, {"sc": rng.randf_range(0.75, 1.0), "wid": rng.randf_range(0.8, 1.25)}),
		Blueprint.new_part("gill_pouches", rng.randf_range(0.28, 0.33), rng.randf_range(0.55, 0.7), both),
		Blueprint.new_part("vertebrae", 0.5, 0.0)]
	if kind != 2:
		parts.append(Blueprint.new_part("fin_lobe", rng.randf_range(0.36, 0.44), 1.0, both, {"sc": rng.randf_range(0.8, 1.2), "rot": 14.0}))
		if kind == 3 or rng.randf() < 0.35:
			parts.append(Blueprint.new_part("fin_lobe", 0.68, 1.0, both, {"sc": rng.randf_range(0.6, 0.85), "rot": 14.0}))
	else:
		parts.append(Blueprint.new_part("fin_fringe" if _allowed("fin_fringe", level, owned) else "fin_lobe", 0.64, 1.0, both, {"sc": 0.75}))
	if kind < 2 and _allowed("head_shield", level, owned):
		parts.append(Blueprint.new_part("head_shield", 0.17, 0.0, 0, {"sc": rng.randf_range(0.85, 1.1)}))
	if rng.randf() < 0.4 and _allowed("scutes", level, owned):
		parts.append(Blueprint.new_part("scutes", 0.55, 0.0))
	if rng.randf() < 0.4 and _allowed("fin_dorsal", level, owned):
		parts.append(Blueprint.new_part("fin_dorsal", 0.6, 0.0, 0, {"sc": 0.8, "len": 0.7}))
	if rng.randf() < 0.35 and _allowed("barbels", level, owned):
		parts.append(Blueprint.new_part("barbels", 0.05, 0.6, both, {"sc": 0.7}))
	_garnish(rng, parts, a.want.filter(func(x: String) -> bool: return x not in ["propulsion", "eye"]), level, owned, 3)
	var c: Array = ARMORED_COLORS[rng.randi() % ARMORED_COLORS.size()]
	var pattern: String = ["marbled", "spotted", "segmented", "camo", "cellular", "none"][rng.randi() % 6]
	return {"diet": a.diet, "body": {"nodes": nodes}, "parts": parts,
		"colors": {"p": c[0], "s": c[1], "t": c[2], "app": c[3], "eye": "#1c2026", "mem": c[3], "glow": c[2]},
		"pattern": {"id": pattern, "scale": rng.randf_range(0.9, 1.7), "density": rng.randf_range(0.3, 0.5), "rot": 0.0, "contrast": 0.7, "dist": 0.9, "intensity": rng.randf_range(0.35, 0.65), "seed": rng.randi_range(0, 999), "warp": 0.2},
		"material": {"id": "hide", "grad": 1, "amt": 0.6, "alpha": 1.0, "iri": 0.02, "gloss": 0.3, "glow": 0.0}}


## Pesce: corpo affusolato, coda a ventaglio o a mezzaluna, pinne con raggi, opercolo.
static func _fish(rng: RandomNumberGenerator, level: int, archetype: String, owned: Dictionary) -> Dictionary:
	var hunter := archetype == "hunter"
	var big := _stage >= 4
	var a: Dictionary = ARCHETYPES.get(archetype, ARCHETYPES.drifter)
	var widths: Array
	if big:
		widths = OCEAN_BODIES[3 + rng.randi() % 2 if archetype == "tank" else rng.randi() % 3]
	else:
		widths = FISH_BODIES[2 if archetype == "tank" else (rng.randi() % 2 if not hunter else 3 + rng.randi() % 2)]
	var nodes := []
	var gap := rng.randf_range(16.0, 19.0) * (1.2 if hunter or big else 1.0)
	for w: float in widths:
		nodes.append({"g": gap, "w": w * rng.randf_range(0.94, 1.06), "y": 0.0, "a": 0.0})
	var both := Blueprint.SYM_BILATERAL
	var plain := "mouth_fry" if not big else ("mouth_maw" if a.diet != "herb" else "mouth_basker")
	var mouths: Array = {"hunter": ["mouth_jaws", "mouth_carn", "mouth_jaws", plain], "grazer": [plain, "mouth_herb", "mouth_crusher"], "tank": ["mouth_crusher", "mouth_beak"], "cleaner": ["mouth_detritus", plain]}.get(archetype, [plain, "mouth_omni"])
	var tails: Array = ["tail_falcate", "tail_falcate", "fin_lunate"] if big else (["fin_lunate"] if hunter else ["tail_fan", "fin_caudal"])
	var arms: Array = ["fin_sickle", "fin_sickle", "fin_pectoral"] if big else (["fin_ray", "fin_pectoral"] if hunter else ["fin_ray", "fin_side", "fin_ray", "fin_wing"])
	var arm := "fin_sickle" if big else "fin_ray"
	var parts := [
		Blueprint.new_part(_pick_allowed(rng, mouths, level, owned, plain), 0.02, 0.0, 0, {"sc": 0.72 if hunter or big else 0.62}),
		Blueprint.new_part(_pick_allowed(rng, ["eye_simple", "eye_fish"], level, owned, "eye_simple"), 0.17, 0.66, both, {"sc": rng.randf_range(0.6, 0.8) * (0.8 if big else 1.0)}),
		Blueprint.new_part(_pick_allowed(rng, tails, level, owned, tails[0] if tails[0] != "fin_lunate" else "tail_fan"), 1.0, 0.0, 0, {"sc": rng.randf_range(0.66, 0.85), "wid": rng.randf_range(0.7, 1.0), "var": rng.randi() % 2}),
		Blueprint.new_part("gill_cover", 0.27, 0.58, both),
		Blueprint.new_part(_pick_allowed(rng, arms, level, owned, arm), 0.36, 1.0, both, {"sc": rng.randf_range(0.66, 0.9), "rot": 14.0}),
		Blueprint.new_part(arm, 0.72, 1.0, both, {"sc": 0.45, "rot": 14.0}),
		Blueprint.new_part("fin_high" if big else _pick_allowed(rng, ["fin_spiny", "fin_dorsal"], level, owned, "fin_spiny"), rng.randf_range(0.4, 0.5), 0.0, 0, {"sc": rng.randf_range(0.7, 0.95), "len": 0.6})]
	if archetype != "shoal":
		if hunter and rng.randf() < (0.35 if big else 0.25) and _allowed("sword_bill", level, owned):
			parts.append(Blueprint.new_part("sword_bill", 0.0, 0.0, 0, {"sc": 0.7}))
			if big and _allowed("sail_crest", level, owned):
				parts.append(Blueprint.new_part("sail_crest", 0.45, 0.0, 0, {"sc": 0.9}))
		if archetype == "tank" and not big and _allowed("spike_quill", level, owned):
			parts.append(Blueprint.new_part("spike_quill", 0.5, 1.0, both, {"sc": 0.7}))
		_garnish(rng, parts, ["defense", "sensory", "support"], level, owned, 3)
	var pool: Array = OCEAN_COLORS if big else FISH_COLORS
	var c: Array = pool[rng.randi() % pool.size()]
	var pattern: String = (["none", "dotted", "striped", "camo", "none"] if big else ["scales", "scales", "striped", "none", "chevrons"])[rng.randi() % 5]
	return {"diet": a.diet if archetype != "shoal" else "omni", "body": {"nodes": nodes}, "parts": parts,
		"colors": {"p": c[0], "s": c[1], "t": c[2], "app": c[3], "eye": "#14202c", "mem": c[3], "glow": c[2]},
		"pattern": {"id": pattern, "scale": rng.randf_range(1.9, 2.5) if pattern == "scales" else rng.randf_range(0.7, 1.1), "density": 0.34 if big else 0.55, "rot": 90.0 if pattern == "striped" else 0.0, "contrast": 0.8, "dist": 0.5 if big else 0.9, "intensity": 0.5 if big else 0.75, "seed": rng.randi_range(0, 999), "warp": 0.05},
		"material": {"id": "pelagic" if big else "sleek", "grad": 0, "amt": 0.7, "alpha": 1.0, "iri": 0.03 if big else 0.12, "gloss": 0.6 if big else 0.8, "glow": 0.0}}


## Mutazione incrementale di un blueprint esistente: aggiunge organi del suo stadio finché la complessità lo consente.
static func evolve(d: Dictionary, rng: RandomNumberGenerator, level: int) -> Dictionary:
	_stage = int(d.get("era", 0))
	var out := d.duplicate(true)
	var budget := Progression.complexity_limit(level)
	for i in 5:
		var cat: String = (["propulsion", "defense", "attack", "sensory", "support"] if _stage == 0 else ["defense", "attack", "sensory", "support"])[rng.randi() % (5 if _stage == 0 else 4)]
		var id := _pick(rng, cat, level, {}, "")
		if id == "" or (_stage > 0 and out.parts.any(func(p: Dictionary) -> bool: return p.id == id)):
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
			sym = Blueprint.SYM_NONE
	if def.category == "sensory" and def.zone == "edge":
		t = rng.randf_range(0.04, 0.16)
	if def.shape in ["shell", "plates", "stripe"] or def.id in ["fin_dorsal", "crest", "notochord", "vertebrae", "head_shield", "fin_spiny", "fin_high", "sail_crest"]:
		s = 0.0
		sym = Blueprint.SYM_NONE
	if def.shape == "gel":
		s = 0.0
		sym = Blueprint.SYM_NONE
	if def.id == "spike_short" and rng.randf() < 0.5:
		sym = Blueprint.SYM_MULTI
	return Blueprint.new_part(def.id, t, s, sym, {"n": n, "sc": rng.randf_range(0.8, 1.2), "rot": rng.randf_range(-18, 18), "cur": rng.randf_range(-0.3, 0.5), "var": rng.randi() % 4})


static func _allowed(item: String, level: int, owned: Dictionary) -> bool:
	if Catalog.parts.has(item) and not Catalog.part(item).fits(_stage):
		return false
	if item.begins_with("material:") and not Blueprint.material_fits(item.substr(9), _stage):
		return false
	return int(Catalog.item_info(item).get("level", 999)) <= level and (owned.is_empty() or owned.has(item))


## Le parti che danno un piano corporeo (gusci, campane, braccia) restano agli animali disegnati a mano e a chi gioca.
static func _pick(rng: RandomNumberGenerator, category: String, level: int, owned: Dictionary, fallback: String, zones: Array = []) -> String:
	var pool := []
	for def: PartDef in Catalog.parts.values():
		if def.category == category and not def.plan and _allowed(def.id, level, owned) and (zones.is_empty() or def.zone in zones):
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
	var pool := Catalog.patterns.keys().filter(func(id: String) -> bool: return not Catalog.patterns[id].has("skin") and _allowed("pattern:" + id, level, owned))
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
