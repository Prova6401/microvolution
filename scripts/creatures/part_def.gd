class_name PartDef
extends Resource
## Definizione immutabile di un componente biologico del catalogo.

@export var id: String
@export var category: String
@export var shape: String
@export var cost: int
@export var complexity: int
@export var rarity: int
@export var level: int
@export var zone: String        ## head | tail | edge | any
@export var layer: int          ## -1 dietro al corpo, 1 davanti
@export var cosmetic: bool
@export var ability: String
@export var stats: Dictionary
@export var diet: Dictionary
@export var params: Dictionary
@export var weapon: float
@export var drain: float
@export var hit: String           ## tipo di attacco che dà (data/attacks.json)
@export var stage: int            ## primo stadio evolutivo in cui si può avere (0 microrganismo, 1 protopesce, 2 pesce)
@export var last_stage: int       ## ultimo stadio in cui si può avere
@export var at: Array              ## dove la mette l'editor: [t, s, simmetria]; vuoto = secondo la zona
@export var plan: bool            ## dà un piano corporeo diverso dal pesce (guscio, campana, braccia…): vedi Blueprint.lacks


static func from_dict(p_id: String, d: Dictionary) -> PartDef:
	var def := PartDef.new()
	def.id = p_id
	def.category = d.cat
	def.shape = d.shape
	def.cost = int(d.cost)
	def.complexity = int(d.cx)
	def.rarity = int(d.rar)
	def.level = int(d.lvl)
	def.zone = d.zone
	def.layer = int(d.layer)
	def.cosmetic = d.get("cos", false)
	def.ability = d.get("ability", "")
	def.stats = d.get("stats", {})
	def.diet = d.get("diet", {})
	def.params = d.get("params", {})
	def.weapon = float(d.get("weapon", 0.0))
	def.drain = float(d.get("drain", 0.0))
	def.hit = d.get("hit", "")
	def.stage = int(d.get("st", 0))
	def.last_stage = int(d.get("end", 99))
	def.plan = d.get("plan", false)
	def.at = d.get("at", [])
	return def


func fits(era: int) -> bool:
	return era >= stage and era <= last_stage


func title_key() -> String:
	return "PART_" + id.to_upper()


func p(key: String, fallback: float = 0.0) -> float:
	return float(params.get(key, fallback))
