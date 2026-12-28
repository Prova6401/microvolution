class_name Blueprint
extends RefCounted
## Blueprint versionato di una creatura. I dati restano un Dictionary JSON-compatibile:
## questa classe contiene creazione, migrazione, sanificazione, validazione ed espansione.
## Le statistiche non vengono mai serializzate: sono sempre ricalcolate (vedi StatsCalculator).

const SCHEMA := 3
const SYM_NONE := 0
const SYM_BILATERAL := 1
const SYM_RADIAL := 2
const SYM_MULTI := 3
const COLOR_KEYS: PackedStringArray = ["p", "s", "t", "app", "eye", "mem", "glow"]
const PATTERN_KEYS := {"scale": [0.3, 3.0, 1.0], "density": [0.0, 1.0, 0.5], "rot": [-180.0, 180.0, 0.0], "contrast": [0.0, 1.0, 0.6], "dist": [0.0, 1.0, 1.0], "intensity": [0.0, 1.0, 0.7], "seed": [0.0, 999.0, 7.0], "warp": [0.0, 1.0, 0.2]}
const DIETS: PackedStringArray = ["herb", "omni", "carn"]


const PATH_PALETTES := {"herb": "moss", "omni": "lagoon", "carn": "coral"}


## Il corpo con cui nasce un essere. path: la sua razza, che decide bocca e colori di partenza.
static func default_creature(creature_name: String = "Primordia", path: String = "") -> Dictionary:
	var d := _first(creature_name)
	if DIETS.has(path):
		d = on_path(d, path)
		d["colors"] = palette_colors(PATH_PALETTES[path])
	return d


static func _first(creature_name: String) -> Dictionary:
	return sanitize({
		"v": SCHEMA, "id": new_id(), "owner": "", "name": creature_name,
		"body": {"nodes": [
			{"g": 0, "w": 20, "y": 0, "a": 0}, {"g": 24, "w": 29, "y": 0, "a": 0},
			{"g": 26, "w": 25, "y": 0, "a": 0}, {"g": 24, "w": 14, "y": 0, "a": 0}]},
		"parts": [
			new_part("mouth_filter", 0.04, 0.0),
			new_part("eye_simple", 0.2, 0.52, SYM_BILATERAL),
			new_part("flag_simple", 1.0, 0.0),
		],
		"colors": palette_colors("lagoon"),
		"pattern": {"id": "none"}, "material": {"id": "membrane"},
		"diet": "herb", "spec": "none", "era": 0,
	})


## La stessa creatura sul percorso evolutivo scelto: cambia ciò che mangia e, se ha ancora quella di partenza, la bocca.
static func on_path(d: Dictionary, path: String) -> Dictionary:
	var out := d.duplicate(true)
	if not DIETS.has(path):
		return out
	out["diet"] = path
	for p: Dictionary in out.parts:
		if p.id == "mouth_filter":
			p.id = str(Catalog.balance.diets[path].start)
	return out


static func new_id() -> String:
	return "c_" + Crypto.new().generate_random_bytes(9).hex_encode()


static func new_part(id: String, t: float, s: float, sym: int = SYM_NONE, extra: Dictionary = {}) -> Dictionary:
	var d := {"id": id, "t": t, "s": s, "sym": sym, "n": 2, "rot": 0.0, "sc": 1.0, "len": 1.0, "wid": 1.0, "cur": 0.0, "var": 0, "col": "", "al": 1.0, "gl": 0.0, "z": 0}
	d.merge(extra, true)
	return d


static func palette_colors(id: String) -> Dictionary:
	var list: Array = Catalog.palettes.get(id, Catalog.palettes.values()[0])
	var out := {}
	for i in COLOR_KEYS.size():
		out[COLOR_KEYS[i]] = list[i]
	return out


## Mette un motivo; se è una skin mette anche i suoi colori.
static func dress(d: Dictionary, id: String) -> void:
	d.pattern["id"] = id
	var skin: Array = Catalog.patterns[id].get("skin", [])
	for i in skin.size():
		d.colors[COLOR_KEYS[i]] = skin[i]


## Porta blueprint di versioni precedenti allo schema corrente.
static func migrate(d: Dictionary) -> Dictionary:
	var out := d.duplicate(true)
	var version := int(out.get("v", 1))
	if version < 2:
		# v1: corpo come liste parallele "widths"/"gap", specchiatura booleana "mirror", colori in array.
		if not out.has("body") and out.has("widths"):
			var nodes := []
			for w: Variant in out.widths:
				nodes.append({"g": out.get("gap", 24), "w": w, "y": 0, "a": 0})
			out["body"] = {"nodes": nodes}
			out.erase("widths")
			out.erase("gap")
		for p: Variant in out.get("parts", []):
			if p is Dictionary and p.has("mirror"):
				p["sym"] = SYM_BILATERAL if p.mirror else SYM_NONE
				p.erase("mirror")
		if out.get("colors") is Array:
			var arr: Array = out.colors
			var cols := palette_colors("lagoon")
			for i in mini(arr.size(), COLOR_KEYS.size()):
				cols[COLOR_KEYS[i]] = arr[i]
			out["colors"] = cols
		out["v"] = 2
	if version < 3:
		# v2: nessuno stadio evolutivo. Tutte le creature di allora sono microrganismi:
		# le parti da pesce, che oggi arrivano più avanti, lasciano il posto alle loro equivalenti.
		out["era"] = 0
		out["v"] = 3
		if out.get("parts") is Array:
			out = recast(out, 0)
	return out


## Restituisce una copia ripulita: tipi corretti, valori nei limiti, geometria regolare.
## Non controlla proprietà e costi (vedi validate).
static func sanitize(source: Dictionary) -> Dictionary:
	var d := migrate(source)
	var out := {"v": SCHEMA}
	out["id"] = _clean_id(d.get("id", ""))
	out["owner"] = str(d.get("owner", "")).left(64)
	out["name"] = clean_name(str(d.get("name", "")))
	out["era"] = int(_num(d.get("era"), 0, 0, Catalog.stages.size() - 1))
	var line := str(d.get("line", ""))
	out["line"] = line if _is_id(line) else out.id      # stirpe: le forme della stessa creatura nei vari stadi
	var body: Dictionary = d.get("body") if d.get("body") is Dictionary else {}
	out["body"] = {"nodes": sanitize_nodes(body.get("nodes") if body.get("nodes") is Array else [])}
	var parts := []
	var lim: Dictionary = Catalog.balance.blueprint
	var raw_parts: Array = d.get("parts") if d.get("parts") is Array else []
	for p: Variant in raw_parts:
		if parts.size() >= int(lim.max_parts):
			break
		if p is Dictionary:
			var def := Catalog.part(str(p.get("id", "")))
			if def:
				parts.append(_sanitize_part(p, def, lim))
	out["parts"] = parts
	var cols: Dictionary = d.get("colors") if d.get("colors") is Dictionary else {}
	var fallback := palette_colors("lagoon")
	var out_cols := {}
	for key in COLOR_KEYS:
		out_cols[key] = _clean_color(cols.get(key, ""), fallback[key])
	out["colors"] = out_cols
	var pat: Dictionary = d.get("pattern") if d.get("pattern") is Dictionary else {}
	var out_pat := {"id": str(pat.get("id", "none"))}
	if not Catalog.patterns.has(out_pat.id):
		out_pat.id = "none"
	for key: String in PATTERN_KEYS:
		var range_: Array = PATTERN_KEYS[key]
		out_pat[key] = _num(pat.get(key), range_[2], range_[0], range_[1])
	out["pattern"] = out_pat
	var mat: Dictionary = d.get("material") if d.get("material") is Dictionary else {}
	var mat_id := str(mat.get("id", "membrane"))
	if not Catalog.materials.has(mat_id):
		mat_id = "membrane"
	out["material"] = {
		"id": mat_id, "grad": int(_num(mat.get("grad"), 1, 0, 2)), "amt": _num(mat.get("amt"), 0.7, 0, 1),
		"alpha": _num(mat.get("alpha"), 1.0, 0.55, 1.0), "iri": _num(mat.get("iri"), 0.0, 0, 1),
		"gloss": _num(mat.get("gloss"), 0.5, 0, 1), "glow": _num(mat.get("glow"), 0.25, 0, 1)}
	out["diet"] = str(d.get("diet", "omni"))
	if not DIETS.has(out.diet):
		out.diet = "omni"
	out["spec"] = str(d.get("spec", "none"))
	if not Catalog.balance.specializations.has(out.spec):
		out.spec = "none"
	return out


static func sanitize_nodes(raw: Array) -> Array:
	var lim: Dictionary = Catalog.balance.blueprint
	var nodes := []
	for n: Variant in raw:
		if nodes.size() >= int(lim.max_nodes):
			break
		if n is Dictionary:
			nodes.append({"g": _num(n.get("g"), 24, lim.min_gap, lim.max_gap), "w": _num(n.get("w"), 20, lim.min_width, lim.max_width),
				"y": _num(n.get("y"), 0, -lim.max_offset, lim.max_offset), "a": _num(n.get("a"), 0, -lim.max_asym, lim.max_asym)})
	while nodes.size() < int(lim.min_nodes):
		nodes.append({"g": 24.0, "w": 18.0, "y": 0.0, "a": 0.0})
	nodes[0].g = 0.0
	# Lunghezza totale entro i limiti: riscalando gli intervalli.
	var total := 0.0
	for i in range(1, nodes.size()):
		total += nodes[i].g
	var ends: float = nodes[0].w + nodes[-1].w
	var target := clampf(total + ends, lim.min_length, lim.max_length) - ends
	if target > 0.0 and total > 0.0 and absf(target - total) > 0.01:
		for i in range(1, nodes.size()):
			nodes[i].g = snappedf(clampf(nodes[i].g * target / total, lim.min_gap, lim.max_gap), 0.01)
	# Pendenza e variazione di larghezza limitate tra nodi vicini: evita autointersezioni e pieghe.
	for i in range(1, nodes.size()):
		var g: float = nodes[i].g
		var py: float = nodes[i - 1].y
		var pw: float = nodes[i - 1].w
		nodes[i].y = snappedf(clampf(nodes[i].y, py - g * lim.max_slope, py + g * lim.max_slope), 0.01)
		nodes[i].w = snappedf(clampf(nodes[i].w, maxf(pw - g * lim.max_width_step, lim.min_width), minf(pw + g * lim.max_width_step, lim.max_width)), 0.01)
	return nodes


static func _sanitize_part(p: Dictionary, def: PartDef, lim: Dictionary) -> Dictionary:
	var sc: Array = lim.part_scale
	var st: Array = lim.part_stretch
	var placed := place(def, _num(p.get("t"), 0.5, 0, 1), _num(p.get("s"), 0.0, -1, 1))
	return {
		"id": def.id, "t": placed.x, "s": placed.y,
		"sym": int(_num(p.get("sym"), 0, 0, 3)), "n": int(_num(p.get("n"), 2, 2, 8)),
		"rot": _num(p.get("rot"), 0, -180, 180), "sc": _num(p.get("sc"), 1, sc[0], sc[1]),
		"len": _num(p.get("len"), 1, st[0], st[1]), "wid": _num(p.get("wid"), 1, st[0], st[1]),
		"cur": _num(p.get("cur"), 0, -1, 1), "var": int(_num(p.get("var"), 0, 0, 3)),
		"col": _clean_color(p.get("col", ""), ""), "al": _num(p.get("al"), 1, 0.4, 1),
		"gl": _num(p.get("gl"), 0, 0, 1), "z": int(_num(p.get("z"), 0, -1, 1)),
	}


## Applica le regole di posizionamento della parte alle coordinate (t, s) richieste.
static func place(def: PartDef, t: float, s: float) -> Vector2:
	match def.zone:
		"head":
			t = clampf(t, 0.0, 0.22)
			s = clampf(s, -0.85, 0.85)
		"tail":
			t = clampf(t, 0.78, 1.0)
		"edge":
			if t > 0.015 and t < 0.985:
				s = -1.0 if s < 0.0 else 1.0
		_:
			s = clampf(s, -0.92, 0.92)
	return Vector2(snappedf(t, 0.0001), snappedf(s, 0.0001))


## Espande la simmetria in istanze concrete.
static func expand(d: Dictionary) -> Array[PartInstance]:
	var out: Array[PartInstance] = []
	var parts: Array = d.parts
	var cap := int(Catalog.balance.blueprint.max_instances)
	for i in parts.size():
		var p: Dictionary = parts[i]
		var def := Catalog.part(p.id)
		if def == null:
			continue
		var spots := symmetry_spots(p)
		var weight := instance_weight(p, spots.size())
		var size_factor := sqrt(float(p.sc) * sqrt(float(p.len) * float(p.wid)))
		for k in spots.size():
			if out.size() >= cap:
				return out
			var inst := PartInstance.new()
			inst.def = def
			inst.index = i
			inst.t = spots[k].x
			inst.s = spots[k].y
			inst.flip = -1.0 if (inst.s < 0.0 and p.sym != SYM_NONE) else 1.0
			inst.rot = deg_to_rad(p.rot) * inst.flip
			inst.scale = p.sc
			inst.len = p.len
			inst.wid = p.wid
			inst.curve = float(p.cur) * inst.flip
			inst.variant = int(p["var"])
			if p.col != "":
				inst.color = Color(p.col)
			inst.alpha = p.al
			inst.glow = p.gl
			inst.depth = int(p.z)
			inst.phase = fmod(i * 2.399 + k * 1.1, TAU)
			inst.power = weight * size_factor / spots.size()
			out.append(inst)
	return out


static func symmetry_spots(p: Dictionary) -> PackedVector2Array:
	var t := float(p.t)
	var s := float(p.s)
	var centered := absf(s) < 0.04 or t < 0.015 or t > 0.985
	match int(p.sym):
		SYM_BILATERAL:
			return PackedVector2Array([Vector2(t, s)]) if centered else PackedVector2Array([Vector2(t, s), Vector2(t, -s)])
		SYM_RADIAL:
			var out := PackedVector2Array()
			var n := int(p.n)
			var q := t * 0.5 if s >= 0.0 else 1.0 - t * 0.5
			var mag := maxf(absf(s), 0.3)
			for k in n:
				var qq := fposmod(q + float(k) / n, 1.0)
				out.append(Vector2(qq * 2.0, mag) if qq <= 0.5 else Vector2((1.0 - qq) * 2.0, -mag))
			return out
		SYM_MULTI:
			var out := PackedVector2Array()
			var n := int(p.n)
			var step := 0.62 / n
			for k in n:
				var tt := clampf(t + (k - (n - 1) * 0.5) * step, 0.02, 0.98)
				out.append(Vector2(tt, s))
				if absf(s) >= 0.04:
					out.append(Vector2(tt, -s))
			return out
	return PackedVector2Array([Vector2(t, s)])


## Una coppia simmetrica vale 1; una parte singola decentrata vale 0,6.
static func instance_weight(p: Dictionary, count: int) -> float:
	if count > 1:
		return 0.5 * count
	var centered := absf(float(p.s)) < 0.15 or float(p.t) < 0.015 or float(p.t) > 0.985
	return 1.0 if centered else 0.6


static func part_complexity(p: Dictionary) -> float:
	var def := Catalog.part(p.id)
	if def == null or def.cosmetic:
		return 0.0
	return def.complexity * instance_weight(p, symmetry_spots(p).size()) * sqrt(float(p.sc) * sqrt(float(p.len) * float(p.wid)))


static func complexity(d: Dictionary) -> int:
	var total := 0.0
	for p: Dictionary in d.parts:
		total += part_complexity(p)
	return ceili(total - 0.0001)


static func cosmetic_slots(d: Dictionary) -> int:
	var total := 0
	for p: Dictionary in d.parts:
		var def := Catalog.part(p.id)
		if def and def.cosmetic:
			total += 1
	return total


## Elementi d'inventario necessari al blueprint (parti, pattern, materiale, specializzazione).
static func required_items(d: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for p: Dictionary in d.parts:
		if not out.has(p.id):
			out.append(p.id)
	out.append("pattern:" + d.pattern.id)
	out.append("material:" + d.material.id)
	out.append("spec:" + d.spec)
	return out


static func missing_items(d: Dictionary, owned: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for item in required_items(d):
		if not owned.has(item):
			out.append(item)
	return out


static func missing_cost(d: Dictionary, owned: Dictionary) -> int:
	var total := 0
	for item in missing_items(d, owned):
		total += int(Catalog.item_info(item).get("cost", 0))
	return total


## Controllo completo lato autorità. Restituisce "" se valido, altrimenti una chiave d'errore.
static func validate(d: Dictionary, owned: Dictionary, level: int) -> String:
	if int(d.get("v", 0)) != SCHEMA:
		return "ERR_BP_VERSION"
	if JSON.stringify(d).length() > int(Catalog.balance.blueprint.max_bytes):
		return "ERR_BP_SIZE"
	var has_mouth := false
	var has_drive := false
	for p: Dictionary in d.parts:
		var def := Catalog.part(p.id)
		if def == null:
			return "ERR_BP_PART"
		if def.level > level:
			return "ERR_BP_LEVEL"
		has_mouth = has_mouth or def.category == "mouth"
		has_drive = has_drive or def.category == "propulsion"
	if not has_mouth:
		return "ERR_BP_MOUTH"
	if not has_drive:
		return "ERR_BP_DRIVE"
	if not misfits(d).is_empty():
		return "ERR_BP_ERA"
	if not lacks(d).is_empty():
		return "ERR_BP_NEEDS"
	if not missing_items(d, owned).is_empty():
		return "ERR_BP_OWNED"
	if complexity(d) > Progression.complexity_limit(level):
		return "ERR_BP_COMPLEXITY"
	if cosmetic_slots(d) > Progression.cosmetic_limit(level):
		return "ERR_BP_COSMETIC"
	return ""


static func to_text(d: Dictionary) -> String:
	return JSON.stringify({"format": "microvolution-blueprint", "v": SCHEMA, "creature": d}, "\t")


## Importa testo esterno. Restituisce {} se non è un blueprint; l'identità viene rigenerata.
static func from_text(text: String) -> Dictionary:
	if text.length() > int(Catalog.balance.blueprint.max_bytes) * 2:
		return {}
	var json := JSON.new()
	if json.parse(text) != OK or json.data is not Dictionary:
		return {}
	var data: Dictionary = json.data
	if data.get("format") != "microvolution-blueprint" or data.get("creature") is not Dictionary:
		return {}
	var d := sanitize(data.creature)
	d.id = new_id()
	d.line = d.id
	d.owner = ""
	return d


# --- stadi evolutivi ----------------------------------------------------------

## Elementi che un corpo di questo stadio non può più (o non può ancora) avere: indici delle parti, e "material".
static func misfits(d: Dictionary) -> Array:
	var era := int(d.get("era", 0))
	var out := []
	for i in d.parts.size():
		var def := Catalog.part(d.parts[i].id)
		if def and not def.fits(era):
			out.append(i)
	if not material_fits(d.material.id, era):
		out.append("material")
	return out


static func material_fits(id: String, era: int) -> bool:
	var m: Dictionary = Catalog.materials.get(id, {})
	return era >= int(m.get("st", 0)) and era <= int(m.get("end", 99))


## Ciò che lo stadio pretende e ancora manca: coda, abbozzi di pinne, branchie, corpo affusolato…
static func lacks(d: Dictionary) -> Array:
	var out := []
	if has_plan(d):
		return out
	for need: Dictionary in Catalog.stage(int(d.get("era", 0))).needs:
		if not meets(d, need):
			out.append(need.id)
	return out


## Crostacei, molluschi, meduse, ricci e razze non sono pesci: chi ha un piano corporeo suo non deve averne coda, pinne e branchie.
static func has_plan(d: Dictionary) -> bool:
	return (d.parts as Array).any(func(p: Dictionary) -> bool:
		var def := Catalog.part(p.id)
		return def != null and def.plan)


static func meets(d: Dictionary, need: Dictionary) -> bool:
	if need.has("slender"):
		return slenderness(d.body.nodes) >= float(need.slender) - 0.001
	return (d.parts as Array).any(func(p: Dictionary) -> bool: return (need.any as Array).has(p.id))


## Lunghezza del corpo rispetto alla larghezza massima.
static func slenderness(nodes: Array) -> float:
	var length: float = nodes[0].w + nodes[-1].w
	var widest := 1.0
	for i in nodes.size():
		length += float(nodes[i].g) if i > 0 else 0.0
		widest = maxf(widest, nodes[i].w)
	return length / (widest * 2.0)


## Con che cosa si rimpiazza una parte fuori dal suo stadio, per categoria. Tutte gratuite e di livello 1.
const HEIRS: Array[Dictionary] = [
	{"mouth": "mouth_filter", "eye": "eye_simple", "propulsion": "flag_simple"},
	{"mouth": "mouth_slit", "eye": "eye_simple", "propulsion": "fin_bud", "support": "gill_slits"},
	{"mouth": "mouth_gape", "eye": "eye_simple", "propulsion": "fin_lobe", "support": "gill_pouches"},
	{"mouth": "mouth_fry", "eye": "eye_simple", "propulsion": "fin_ray", "support": "gill_cover"},
	{"mouth": "mouth_basker", "eye": "eye_simple", "propulsion": "fin_sickle", "support": "gill_cover"},
]
const HUNTER_MOUTHS := {1: "mouth_sucker", 2: "mouth_shear", 4: "mouth_maw"}
const TAILS: PackedStringArray = ["flag_simple", "tail_larval", "tail_lobe", "tail_fan", "tail_falcate"]
const MATERIALS: PackedStringArray = ["membrane", "skin", "hide", "sleek", "pelagic"]
## Dove nasce ciò che manca: parte, t, s, simmetria, altri valori.
const SPROUTS: Array[Dictionary] = [
	{},
	{"tail": ["tail_larval", 1.0, 0.0, SYM_NONE, {}], "limbs": ["fin_bud", 0.36, 1.0, SYM_BILATERAL, {"rot": 12.0}], "breath": ["gill_slits", 0.27, 0.62, SYM_BILATERAL, {}]},
	{"tail": ["tail_lobe", 1.0, 0.0, SYM_NONE, {}], "limbs": ["fin_lobe", 0.38, 1.0, SYM_BILATERAL, {"rot": 14.0}], "spine": ["vertebrae", 0.5, 0.0, SYM_NONE, {}], "breath": ["gill_pouches", 0.29, 0.6, SYM_BILATERAL, {}]},
	{"tail": ["tail_fan", 1.0, 0.0, SYM_NONE, {}], "limbs": ["fin_ray", 0.36, 1.0, SYM_BILATERAL, {"rot": 14.0}], "back": ["fin_spiny", 0.46, 0.0, SYM_NONE, {}], "breath": ["gill_cover", 0.25, 0.6, SYM_BILATERAL, {}]},
	{"tail": ["tail_falcate", 1.0, 0.0, SYM_NONE, {}], "limbs": ["fin_sickle", 0.36, 1.0, SYM_BILATERAL, {"rot": 16.0}], "back": ["fin_high", 0.42, 0.0, SYM_NONE, {}], "breath": ["gill_cover", 0.25, 0.6, SYM_BILATERAL, {}]},
]
## Sagome tipiche, dal muso alla coda: girino, protopesce dalla testa corazzata, pesce, grande nuotatore. E la loro snellezza.
const PROFILES := {1: [0.72, 1.0, 0.92, 0.6, 0.36, 0.22], 2: [0.8, 1.0, 0.98, 0.78, 0.52, 0.3], 3: [0.5, 0.86, 1.0, 0.92, 0.62, 0.34], 4: [0.4, 0.76, 1.0, 1.0, 0.8, 0.48, 0.24]}
const SLENDER := {1: 2.35, 2: 2.3, 3: 2.35, 4: 2.45}


## Evoluzione suggerita: la stessa creatura ripensata per un altro stadio. Tiene colori, posizioni e tutto ciò che è ammesso,
## sostituisce il resto con parti gratuite e aggiunge ciò che manca. limit: complessità massima, 0 = nessuna.
static func recast(d: Dictionary, era: int, limit: int = 0) -> Dictionary:
	var out := d.duplicate(true)
	out["era"] = era
	swap(out)
	if era > 0 and not has_plan(out) and out.get("body") is Dictionary and out.body.get("nodes") is Array and out.body.nodes.size() >= 3:
		sprout(out, "body")
		for need in lacks(out):
			sprout(out, need)
	while limit > 0 and complexity(out) > limit:
		# Troppi organi per l'esperienza raggiunta: via il più ingombrante tra quelli non indispensabili.
		var worst := -1
		var weight := 0.0
		for i in out.parts.size():
			var w := part_complexity(out.parts[i])
			if w > weight and Catalog.part(out.parts[i].id).category not in ["mouth", "propulsion"]:
				var rest := out.duplicate()
				rest["parts"] = (out.parts as Array).duplicate()
				(rest.parts as Array).remove_at(i)
				if lacks(rest).size() == lacks(out).size():
					worst = i
					weight = w
		if worst < 0:
			break
		(out.parts as Array).remove_at(worst)
	return out


## Sostituisce sul posto le parti fuori stadio. only: una sola parte per id, oppure "material"; vuoto = tutto.
static func swap(out: Dictionary, only: String = "") -> void:
	var era := int(out.era)
	var parts := []
	var has_tail := false
	for raw: Variant in out.parts:
		var p: Dictionary = raw if raw is Dictionary else {}
		var def := Catalog.part(str(p.get("id", "")))
		if def and def.zone == "tail" and def.fits(era):
			has_tail = true
	for raw: Variant in out.parts:
		var p: Dictionary = raw if raw is Dictionary else {}
		var def := Catalog.part(str(p.get("id", "")))
		if def == null:
			continue
		if def.fits(era) or (only != "" and only != def.id):
			parts.append(p)
			continue
		var at := _num(p.get("t"), 0.5, 0, 1)
		var heir: String = HEIRS[era].get(def.category, "")
		if def.category == "propulsion" and at > 0.9:
			heir = "" if has_tail else TAILS[era]
			has_tail = true
		if def.category == "mouth" and str(out.get("diet", "")) == "carn":
			heir = HUNTER_MOUTHS.get(era, heir)
		if heir == "" or (def.category != "propulsion" and parts.any(func(q: Dictionary) -> bool: return q.id == heir)):
			continue
		var q := p.duplicate()
		q["id"] = heir
		if heir == TAILS[era]:
			q.merge({"t": 1.0, "s": 0.0, "sym": SYM_NONE, "sc": 0.85 if era > 0 else 1.0, "len": 1.0, "wid": 1.0, "rot": 0.0, "cur": 0.0, "var": 0}, true)
		elif def.category == "propulsion":
			if parts.filter(func(x: Dictionary) -> bool: return x.id == heir).size() >= 2:
				continue
			q.merge({"t": clampf(at, 0.3, 0.74), "s": 1.0, "sym": SYM_BILATERAL, "rot": 12.0, "cur": 0.0}, true)
		parts.append(q)
	out["parts"] = parts
	if only in ["", "material"] and out.get("material") is Dictionary and not material_fits(str(out.material.get("id", "")), era):
		out.material["id"] = MATERIALS[era]


## Fa crescere ciò che lo stadio pretende: un organo, oppure la sagoma ("body").
static func sprout(out: Dictionary, need: String) -> void:
	var era := int(out.era)
	if need == "body":
		out.body["nodes"] = _reshape(out.body.nodes, PROFILES[era], SLENDER[era])
		return
	var s: Variant = SPROUTS[era].get(need)
	if s != null:
		out.parts.append(new_part(s[0], s[1], s[2], s[3], s[4]))


## Corpo ridisegnato sulla sagoma dello stadio, conservando in parte quella di partenza.
static func _reshape(nodes: Array, profile: Array, slender: float) -> Array:
	var length := 0.0
	var widest := 1.0
	for i in nodes.size():
		length += float(nodes[i].g) if i > 0 else 0.0
		widest = maxf(widest, nodes[i].w)
	var n := profile.size()
	var gap := clampf(length / (n - 1), 16.0, 34.0)
	var out := []
	for i in n:
		var u := float(i) / (n - 1) * (nodes.size() - 1)
		var a := mini(int(u), nodes.size() - 2)
		var old := lerpf(nodes[a].w, nodes[a + 1].w, u - a) / widest
		out.append({"g": gap if i > 0 else 0.0, "w": lerpf(old, profile[i], 0.72), "y": lerpf(nodes[a].y, nodes[a + 1].y, u - a) * 0.4, "a": 0.0})
	# Larghezza che dà esattamente la snellezza voluta: L = (n-1)·gap + (primo+ultimo)·W, W cercata.
	var ends: float = out[0].w + out[-1].w
	var top := 0.0
	for x: Dictionary in out:
		top = maxf(top, x.w)
	var width := gap * (n - 1) / maxf(slender * 2.0 * top - ends, 0.5)
	for x: Dictionary in out:
		x.w = maxf(x.w * width, 8.0)
	return sanitize_nodes(out)


static func clean_name(raw: String) -> String:
	var out := ""
	for c in raw.strip_edges().left(20):
		if c.unicode_at(0) >= 32 and not "<>[]{}\\\"".contains(c):
			out += c
	return out if out.length() > 0 else "Primordia"


static func _clean_id(raw: Variant) -> String:
	var text := str(raw)
	return text if _is_id(text) else new_id()


static func _is_id(text: String) -> bool:
	return text.length() == 20 and text.begins_with("c_") and text.substr(2).is_valid_hex_number() and text == text.to_lower()


static func _clean_color(raw: Variant, fallback: String) -> String:
	var text := str(raw)
	return "#" + Color(text).to_html(false) if Color.html_is_valid(text) and text != "" else fallback


static func _num(v: Variant, fallback: float, lo: float, hi: float) -> float:
	if v is not float and v is not int:
		return fallback
	var f := float(v)
	if is_nan(f) or is_inf(f):
		return fallback
	return snappedf(clampf(f, lo, hi), 0.0001)
