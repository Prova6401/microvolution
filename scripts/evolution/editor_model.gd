class_name EditorModel
extends RefCounted
## Stato dell'editor: blueprint in lavorazione, selezione, cronologia e regole di validità.
## Non conosce l'interfaccia: tutte le modifiche passano da edit().

signal shape_changed                 ## geometria o parti: ricostruire la mesh
signal look_changed                  ## solo colori, pattern o materiale
signal selection_changed
signal history_changed

const LIMIT := 120

var race := ""                       ## razza dell'essere: nell'editor non cambia mai
var bp := {}
var baseline := {}                   ## ultima versione salvata, per i confronti
var owned := {}
var level := 1
var dna := 0
var selection: Array[int] = []
var node := -1                       ## punto di controllo del corpo selezionato
var snap := true
var shape: BodyShape

var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _key := ""


func load_blueprint(d: Dictionary, p_baseline: Dictionary = {}) -> void:
	bp = Blueprint.sanitize(d)
	race = AccountManager.race(bp.line)
	if race == "":
		race = str(bp.diet)
	_keep_race()
	baseline = p_baseline if not p_baseline.is_empty() else bp.duplicate(true)
	shape = BodyShape.build(bp.body.nodes)
	selection.clear()
	_undo.clear()
	_redo.clear()
	shape_changed.emit()
	selection_changed.emit()
	history_changed.emit()


## Applica fn al blueprint. Modifiche consecutive con la stessa key formano un solo passo di annullamento.
func edit(fn: Callable, key: String = "", look_only: bool = false) -> void:
	if key == "" or key != _key:
		_undo.append({"bp": bp.duplicate(true), "sel": selection.duplicate()})
		if _undo.size() > LIMIT:
			_undo.pop_front()
		_redo.clear()
		history_changed.emit()
	_key = key
	fn.call()
	bp = Blueprint.sanitize(bp)
	_keep_race()
	if look_only:
		look_changed.emit()
	else:
		shape = BodyShape.build(bp.body.nodes)
		shape_changed.emit()


## Qualunque modello si usi, la razza resta quella dell'essere.
func _keep_race() -> void:
	bp["diet"] = race


func end_group() -> void:
	_key = ""


func _swap(from: Array[Dictionary], to: Array[Dictionary]) -> void:
	if from.is_empty():
		return
	to.append({"bp": bp.duplicate(true), "sel": selection.duplicate()})
	var s: Dictionary = from.pop_back()
	bp = s.bp
	selection.assign(s.sel)
	_key = ""
	shape = BodyShape.build(bp.body.nodes)
	node = mini(node, bp.body.nodes.size() - 1)
	shape_changed.emit()
	selection_changed.emit()
	history_changed.emit()


func undo() -> void:
	_swap(_undo, _redo)


func era() -> int:
	return int(bp.get("era", 0))


## Parte che lo stadio non ammette: l'area di modifica la evidenzia.
func flagged(i: int) -> bool:
	return i < bp.parts.size() and not Catalog.part(bp.parts[i].id).fits(era())


func swap_out(id: String) -> void:
	edit(func() -> void: Blueprint.swap(bp, id))
	select(-1)


func grow(need: String) -> void:
	edit(func() -> void: Blueprint.sprout(bp, need))
	select(-1 if need == "body" else bp.parts.size() - 1)


func suggest() -> void:
	edit(func() -> void: bp = Blueprint.recast(bp, era(), Progression.complexity_limit(level)))
	select(-1)


## Sagome pronte adatte allo stadio.
func shapes() -> Array:
	return SHAPES.keys().filter(func(id: String) -> bool: return int(SHAPE_ERA.get(id, 0)) == era())


func redo() -> void:
	_swap(_redo, _undo)


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func is_dirty() -> bool:
	return JSON.stringify(bp) != JSON.stringify(baseline)


# --- selezione ---------------------------------------------------------------------

func select(i: int, additive: bool = false) -> void:
	if not additive:
		if selection.size() == 1 and selection[0] == i:
			return
		selection.clear()
	if i >= 0:
		if selection.has(i) and additive:
			selection.erase(i)
		elif not selection.has(i):
			selection.append(i)
	node = -1 if i >= 0 else node
	selection_changed.emit()


func select_node(i: int) -> void:
	node = i
	selection.clear()
	selection_changed.emit()


func primary() -> Dictionary:
	return bp.parts[selection[-1]] if not selection.is_empty() and selection[-1] < bp.parts.size() else {}


# --- parti -------------------------------------------------------------------------

## Punto naturale per una parte aggiunta con un solo tocco.
func default_spot(def: PartDef) -> Dictionary:
	return spot_for(def, bp.parts.filter(func(p: Dictionary) -> bool: return p.id == def.id).size())


## used: quante ce ne sono già; le copie in più si spostano verso la coda.
static func spot_for(def: PartDef, used: int = 0) -> Dictionary:
	var shift := fmod(used * 0.17, 0.5)
	if not def.at.is_empty():
		var t := float(def.at[0])
		return {"t": clampf(t + shift, 0.0, 0.95) if def.zone in ["edge", "any"] and t > 0.0 and t < 1.0 else t, "s": float(def.at[1]), "sym": int(def.at[2])}
	match def.zone:
		"head": return {"t": 0.04, "s": 0.0, "sym": Blueprint.SYM_NONE}
		"tail": return {"t": 1.0, "s": 0.0, "sym": Blueprint.SYM_NONE}
		"edge": return {"t": clampf(0.42 + shift, 0.1, 0.9), "s": 1.0, "sym": Blueprint.SYM_BILATERAL}
	if def.category == "eye":
		return {"t": 0.2 + shift * 0.6, "s": 0.52, "sym": Blueprint.SYM_BILATERAL}
	if def.layer < 0:
		return {"t": 0.5, "s": 0.0, "sym": Blueprint.SYM_NONE}
	return {"t": clampf(0.45 + shift, 0.1, 0.9), "s": 0.35, "sym": Blueprint.SYM_BILATERAL}


func add_part(id: String, t: float = -1.0, s: float = 0.0) -> void:
	var def := Catalog.part(id)
	if bp.parts.size() >= int(Catalog.balance.blueprint.max_parts):
		return
	var spot := default_spot(def)
	if t >= 0.0:
		spot.t = t
		spot.s = s
		spot.sym = Blueprint.SYM_NONE if absf(s) < 0.08 or t < 0.02 or t > 0.98 else Blueprint.SYM_BILATERAL
	edit(func() -> void:
		# Una sola bocca funziona davvero: la nuova sostituisce la precedente.
		if def.category == "mouth":
			bp.parts = bp.parts.filter(func(p: Dictionary) -> bool: return Catalog.part(p.id).category != "mouth")
		bp.parts.append(Blueprint.new_part(id, spot.t, spot.s, spot.sym)))
	select(bp.parts.size() - 1)


func remove_selected() -> void:
	if selection.is_empty():
		return
	var gone := selection.duplicate()
	selection.clear()
	edit(func() -> void:
		var keep := []
		for i in bp.parts.size():
			if not gone.has(i):
				keep.append(bp.parts[i])
		bp.parts = keep)
	selection_changed.emit()


func duplicate_selected() -> void:
	if selection.is_empty():
		return
	var src := selection.duplicate()
	var first: int = bp.parts.size()
	edit(func() -> void:
		for i: int in src:
			var p: Dictionary = bp.parts[i].duplicate()
			p.t = clampf(p.t + (0.09 if p.t < 0.8 else -0.09), 0.0, 1.0)
			bp.parts.append(p))
	selection.clear()
	for i in range(first, bp.parts.size()):
		selection.append(i)
	selection_changed.emit()


## Sposta la parte sul lato opposto (o inverte la rotazione se è centrale).
func mirror_selected() -> void:
	edit(func() -> void:
		for i in selection:
			var p: Dictionary = bp.parts[i]
			p.s = -p.s
			p.rot = -p.rot
			p.cur = -p.cur)


func set_prop(key: String, value: Variant) -> void:
	if selection.is_empty():
		return
	edit(func() -> void:
		for i in selection:
			bp.parts[i][key] = value, "prop:" + key, key in ["col_preview"])


func move_part(i: int, t: float, s: float) -> void:
	if snap:
		if absf(s) < 0.09:
			s = 0.0
		t = snappedf(t, 0.02) if t > 0.03 and t < 0.97 else roundf(t)
		s = snappedf(s, 0.1)
	edit(func() -> void:
		var p: Dictionary = bp.parts[i]
		var dt: float = t - p.t
		var ds: float = s - p.s
		for k in selection:
			bp.parts[k].t = clampf(bp.parts[k].t + dt, 0.0, 1.0)
			bp.parts[k].s = clampf(bp.parts[k].s + ds, -1.0, 1.0), "move")


# --- corpo --------------------------------------------------------------------------

func set_node(i: int, key: String, value: float) -> void:
	edit(func() -> void: bp.body.nodes[i][key] = value, "node:%d%s" % [i, key])


func add_node(after: int) -> void:
	var nodes: Array = bp.body.nodes
	if nodes.size() >= int(Catalog.balance.blueprint.max_nodes):
		return
	after = clampi(after, 0, nodes.size() - 1)
	edit(func() -> void:
		var a: Dictionary = nodes[after]
		var b: Dictionary = nodes[after + 1] if after + 1 < nodes.size() else a
		nodes.insert(after + 1, {"g": 22.0, "w": (float(a.w) + float(b.w)) * 0.5, "y": (float(a.y) + float(b.y)) * 0.5, "a": (float(a.a) + float(b.a)) * 0.5}))
	select_node(after + 1)


func remove_node(i: int) -> void:
	if bp.body.nodes.size() <= int(Catalog.balance.blueprint.min_nodes) or i < 0:
		return
	edit(func() -> void: bp.body.nodes.remove_at(i))
	select_node(mini(i, bp.body.nodes.size() - 1))


func scale_body(axis: String, factor: float) -> void:
	edit(func() -> void:
		for n: Dictionary in bp.body.nodes:
			n[axis] = float(n[axis]) * factor, "scale" + axis)


const SHAPES := {
	"spindle": [[14, 0], [24, 24], [28, 26], [20, 26], [10, 24]], "drop": [[26, 0], [30, 22], [22, 24], [13, 24], [8, 22]], "orb": [[27, 0], [36, 20], [27, 20]],
	"worm": [[13, 0], [15, 26], [15, 26], [15, 26], [14, 26], [12, 26], [9, 24]], "manta": [[16, 0], [44, 26], [40, 24], [12, 28]], "hourglass": [[24, 0], [28, 20], [13, 24], [24, 24], [16, 20]],
	"bean": [[20, 0], [26, 24], [25, 24], [20, 24]], "club": [[34, 0], [32, 20], [14, 28], [11, 26], [9, 24]],
	"tadpole": [[17, 0], [24, 24], [22, 24], [14, 26], [10, 26], [8, 24]], "larva": [[13, 0], [19, 24], [21, 24], [19, 24], [15, 24], [11, 24], [8, 22]], "lancelet": [[9, 0], [14, 24], [17, 24], [17, 24], [15, 24], [12, 24], [8, 24]],
	"bulky": [[24, 0], [31, 26], [29, 26], [18, 28], [12, 28], [9, 26]], "eelet": [[11, 0], [14, 26], [14, 26], [13, 26], [12, 26], [11, 26], [10, 26], [8, 26]],
	"herring": [[9, 0], [16, 18], [19, 18], [18, 18], [14, 18], [9, 18]], "bream": [[12, 0], [24, 19], [30, 19], [28, 19], [18, 19], [10, 19]], "puffer": [[16, 0], [28, 21], [32, 21], [27, 21], [13, 22]],
	"pike": [[9, 0], [14, 22], [17, 22], [18, 22], [17, 22], [14, 22], [9, 20]], "tuna": [[10, 0], [20, 21], [26, 21], [26, 21], [20, 21], [12, 21], [8, 20]], "eel": [[10, 0], [13, 26], [14, 26], [14, 26], [13, 26], [12, 26], [11, 26], [10, 26], [8, 24]],
	"shield": [[20, 0], [25, 21], [24, 21], [17, 22], [11, 22], [7, 20]], "placoderm": [[24, 0], [30, 22], [26, 22], [16, 23], [9, 23], [6, 20]], "lamprey": [[12, 0], [16, 21], [18, 21], [18, 21], [17, 21], [14, 21], [10, 21], [7, 20]],
	"lobefin": [[14, 0], [20, 22], [23, 22], [23, 22], [19, 22], [13, 22], [8, 20]], "boxfish": [[17, 0], [27, 20], [29, 20], [26, 20], [17, 20], [10, 18]],
	"tunny": [[10, 0], [20, 21], [27, 21], [28, 21], [23, 21], [14, 21], [8, 20]], "shark": [[9, 0], [18, 22], [24, 22], [25, 22], [22, 22], [16, 22], [11, 22], [7, 20]], "blueshark": [[8, 0], [14, 22], [19, 22], [21, 22], [20, 22], [17, 22], [13, 22], [9, 22], [7, 20]],
	"sunfish": [[18, 0], [31, 22], [36, 22], [31, 22], [16, 22]], "grouper": [[14, 0], [26, 21], [31, 21], [30, 21], [22, 21], [12, 20]],
}
const SHAPE_ERA := {"tadpole": 1, "larva": 1, "lancelet": 1, "bulky": 1, "eelet": 1, "shield": 2, "placoderm": 2, "lamprey": 2, "lobefin": 2, "boxfish": 2,
	"herring": 3, "bream": 3, "puffer": 3, "pike": 3, "tuna": 3, "eel": 3, "tunny": 4, "shark": 4, "blueshark": 4, "sunfish": 4, "grouper": 4}


func apply_shape(id: String) -> void:
	edit(func() -> void:
		var nodes := []
		for i in SHAPES[id].size():
			var row: Array = SHAPES[id][i]
			nodes.append({"g": float(row[1]), "w": float(row[0]), "y": 9.0 * sin(i * 1.1) if id == "bean" else 0.0, "a": 0.0})
		bp.body.nodes = nodes)
	select_node(-1)


## Parte da un animale vero: corpo, parti e livrea suoi; nome, razza e specializzazione restano quelli dell'essere.
func apply_model(id: String) -> void:
	edit(func() -> void:
		var d := Species.model(id, era(), race)
		for key: String in ["body", "parts", "colors", "pattern", "material"]:
			bp[key] = d[key])
	select(-1)
	select_node(-1)


## Quanto DNA e quale livello servono per avere quell'animale.
func model_price(id: String) -> Dictionary:
	var d := Species.model(id, era(), race)
	var lvl := 1
	for item in Blueprint.required_items(d):
		lvl = maxi(lvl, int(Catalog.item_info(item).level))
	while lvl < 100 and (Blueprint.complexity(d) > Progression.complexity_limit(lvl) or Blueprint.cosmetic_slots(d) > Progression.cosmetic_limit(lvl)):
		lvl += 1
	return {"cost": Blueprint.missing_cost(d, owned), "level": lvl}


# --- aspetto e biologia ---------------------------------------------------------------

func set_look(section: String, key: String, value: Variant) -> void:
	edit(func() -> void: bp[section][key] = value, section + key, true)


## Una skin porta con sé i colori di pinne e occhi: poi si possono cambiare come sempre.
func wear(id: String) -> void:
	edit(func() -> void: Blueprint.dress(bp, id), "patternid", true)


func set_palette(colors: Dictionary) -> void:
	edit(func() -> void: bp.colors = colors.duplicate())


func set_bio(key: String, value: String) -> void:
	edit(func() -> void: bp[key] = value)


func randomize_all(archetype: String = "") -> void:
	var available := owned.duplicate()
	var budget := dna
	# Il generatore può proporre parti non possedute solo se il DNA disponibile basta per tutte.
	for attempt in 12:
		var d := CreatureGenerator.random(randi(), level, archetype, {} if attempt < 8 else available, era())
		if Blueprint.missing_cost(d, owned) <= budget and Blueprint.complexity(d) <= Progression.complexity_limit(level):
			edit(func() -> void:
				d.id = bp.id
				d.line = bp.line
				d.owner = bp.owner
				d.name = bp.name
				bp = d)
			select(-1)
			return


func reset() -> void:
	edit(func() -> void: bp = baseline.duplicate(true))
	select(-1)


# --- verifiche --------------------------------------------------------------------------

func missing() -> PackedStringArray:
	return Blueprint.missing_items(bp, owned)


func cost() -> int:
	return Blueprint.missing_cost(bp, owned)


func problem() -> String:
	var all := owned.duplicate()
	for item in Blueprint.required_items(bp):
		all[item] = true
	var error := Blueprint.validate(bp, all, level)
	if error == "":
		for item in missing():
			if int(Catalog.item_info(item).level) > level:
				return "ERR_BP_LEVEL"
	return "ERR_DNA" if error == "" and cost() > dna else error
