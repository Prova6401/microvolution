class_name Blueprint
extends RefCounted
## Blueprint versionato di una creatura. I dati restano un Dictionary JSON-compatibile:
## questa classe contiene creazione, migrazione, sanificazione, validazione ed espansione.
## Le statistiche non vengono mai serializzate: sono sempre ricalcolate (vedi StatsCalculator).

const SCHEMA := 2
const SYM_NONE := 0
const SYM_BILATERAL := 1
const SYM_RADIAL := 2
const SYM_MULTI := 3
const COLOR_KEYS: PackedStringArray = ["p", "s", "t", "app", "eye", "mem", "glow"]
const PATTERN_KEYS := {"scale": [0.3, 3.0, 1.0], "density": [0.0, 1.0, 0.5], "rot": [-180.0, 180.0, 0.0], "contrast": [0.0, 1.0, 0.6], "dist": [0.0, 1.0, 1.0], "intensity": [0.0, 1.0, 0.7], "seed": [0.0, 999.0, 7.0], "warp": [0.0, 1.0, 0.2]}
const DIETS: PackedStringArray = ["herb", "omni", "carn"]


static func default_creature(creature_name: String = "Primordia") -> Dictionary:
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
		"diet": "herb", "spec": "none",
	})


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
	return out


## Restituisce una copia ripulita: tipi corretti, valori nei limiti, geometria regolare.
## Non controlla proprietà e costi (vedi validate).
static func sanitize(source: Dictionary) -> Dictionary:
	var d := migrate(source)
	var out := {"v": SCHEMA}
	out["id"] = _clean_id(d.get("id", ""))
	out["owner"] = str(d.get("owner", "")).left(64)
	out["name"] = clean_name(str(d.get("name", "")))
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
	d.owner = ""
	return d


static func clean_name(raw: String) -> String:
	var out := ""
	for c in raw.strip_edges().left(20):
		if c.unicode_at(0) >= 32 and not "<>[]{}\\\"".contains(c):
			out += c
	return out if out.length() > 0 else "Primordia"


static func _clean_id(raw: Variant) -> String:
	var text := str(raw)
	var rx := RegEx.create_from_string("^c_[0-9a-f]{18}$")
	return text if rx.search(text) else new_id()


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
