class_name Catalog
extends RefCounted
## Accesso statico ai dati di gioco (res://data/*.json).
## Gli stessi file sono letti dal backend Node: sono l'unica fonte di verità per i numeri.

static var balance: Dictionary = {}
static var parts: Dictionary = {}       ## id -> PartDef
static var foods: Dictionary = {}
static var food_ids: PackedStringArray = []
static var biomes: Dictionary = {}
static var biome_ids: PackedStringArray = []
static var patterns: Dictionary = {}
static var materials: Dictionary = {}
static var palettes: Dictionary = {}
static var missions: Dictionary = {}
static var abilities: Dictionary = {}
static var attacks: Dictionary = {}       ## tipi di attacco
static var events: Dictionary = {}
static var boosts: Dictionary = {}        ## potenziamenti raccoglibili (data/events.json, boosts)
static var achievements: Dictionary = {}
static var tree: Dictionary = {}
static var shop: Dictionary = {}
static var stages: Array = []             ## stadi del mondo, dalla goccia al mare
static var species: Dictionary = {}       ## animali veri disegnati a mano (vedi Species)
static var genetics: Dictionary = {}      ## caratteri genetici permanenti (vedi Genetics)
static var food_radius := PackedFloat32Array()   ## per indice di tipo
static var food_reach := 0.0
static var food_plant := PackedByteArray()       ## per indice di tipo: 1 = vegetale
static var food_drift := PackedByteArray()       ## per indice di tipo: 1 = particella sospesa, si può filtrare

const CATEGORIES: PackedStringArray = ["mouth", "eye", "propulsion", "defense", "attack", "sensory", "support", "deco"]


static func _static_init() -> void:
	load_all()


static func load_all() -> void:
	_nums.clear()
	balance = _read("balance")
	parts.clear()
	var raw := _read("parts")
	for id: String in raw:
		parts[id] = PartDef.from_dict(id, raw[id])
	foods = _read("foods")
	food_ids = PackedStringArray(foods.keys())
	food_radius.clear()
	food_drift.clear()
	food_plant.clear()
	food_reach = 0.0
	for id in food_ids:
		food_radius.append(float(foods[id].radius))
		food_plant.append(1 if foods[id].kind == "plant" else 0)
		food_drift.append(1 if (foods[id].get("tags", []) as Array).has("particle") else 0)
		food_reach = maxf(food_reach, food_radius[-1])
	biomes = _read("biomes")
	biome_ids = PackedStringArray(biomes.keys())
	var looks := _read("looks")
	patterns = looks.get("patterns", {})
	materials = looks.get("materials", {})
	palettes = looks.get("palettes", {})
	missions = _read("missions")
	abilities = _read("abilities")
	attacks = _read("attacks")
	events = _read("events")
	boosts = events.get("boosts", {})
	achievements = _read("achievements")
	tree = _read("tree")
	shop = _read("shop")
	stages = _read("stages").get("list", [])
	genetics = _read("genetics")
	species = _read("species")


static func _read(file: String) -> Dictionary:
	var path := "res://data/%s.json" % file
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("Dati mancanti: %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if parsed is not Dictionary:
		push_error("JSON non valido: %s" % path)
		return {}
	return parsed


static var _nums := {}                 ## percorsi già risolti: num() è chiamata migliaia di volte al secondo


## Lettura di un valore di bilanciamento con percorso "sezione/chiave".
static func num(path: String, fallback: float = 0.0) -> float:
	var known: Variant = _nums.get(path)
	if known != null:
		return known
	var node: Variant = balance
	for key in path.split("/"):
		if node is Dictionary and (node as Dictionary).has(key):
			node = node[key]
		else:
			push_warning("Bilanciamento mancante: %s" % path)
			return fallback
	_nums[path] = float(node)
	return float(node)


## Stadio del mondo (0 = goccia, 1 = acque basse, 2 = mare). Un indice fuori elenco vale il più vicino valido.
static func stage(index: int) -> Dictionary:
	return stages[clampi(index, 0, stages.size() - 1)]


## Un ambiente può comparire in più stadi (la foresta di kelp sta sia nelle acque basse sia in mare).
static func biome_in(id: String, index: int) -> bool:
	return (biomes[id].stages as Array).has(float(index))


static func biomes_of(index: int) -> PackedStringArray:
	return PackedStringArray(Array(biome_ids).filter(func(b: String) -> bool: return biome_in(b, index)))


static func part(id: String) -> PartDef:
	return parts.get(id)


static func parts_in(category: String) -> Array[PartDef]:
	var out: Array[PartDef] = []
	for def: PartDef in parts.values():
		if def.category == category:
			out.append(def)
	out.sort_custom(func(a: PartDef, b: PartDef) -> bool: return a.level * 10000 + a.cost < b.level * 10000 + b.cost)
	return out


## Elementi posseduti da ogni account nuovo (costo zero e livello 1).
static func starter_items() -> PackedStringArray:
	var out := PackedStringArray()
	for def: PartDef in parts.values():
		if def.cost == 0:
			out.append(def.id)
	for id: String in patterns:
		if int(patterns[id].cost) == 0:
			out.append("pattern:" + id)
	for id: String in materials:
		if int(materials[id].cost) == 0:
			out.append("material:" + id)
	out.append("spec:none")
	return out


## Prezzo e livello di qualsiasi elemento dell'inventario. Vuoto se sconosciuto.
static func item_info(item_id: String) -> Dictionary:
	if item_id.begins_with("pattern:"):
		var p: Dictionary = patterns.get(item_id.substr(8), {})
		return {} if p.is_empty() else {"cost": int(p.cost), "level": int(p.lvl)}
	if item_id.begins_with("material:"):
		var m: Dictionary = materials.get(item_id.substr(9), {})
		return {} if m.is_empty() else {"cost": int(m.cost), "level": int(m.lvl)}
	if item_id.begins_with("spec:"):
		var s: Dictionary = balance.specializations.get(item_id.substr(5), {})
		return {} if s.is_empty() else {"cost": int(s.dna), "level": int(s.level)}
	var def := part(item_id)
	return {} if def == null else {"cost": def.cost, "level": def.level}
