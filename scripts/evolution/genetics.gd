class_name Genetics
extends RefCounted
## Caratteri genetici permanenti: a ogni metamorfosi l'essere ne sceglie uno su quattro, e lo tiene per sempre.
## I dati stanno in data/genetics.json; qui si convalidano, si applicano alle statistiche e si raccontano.
## Un effetto è [voce, valore] oppure [voce, valore, condizione]: quelli con una condizione li accende Biology.
## Ordine dei calcoli: corpo, razza, potenziamenti, caratteri; poi ambiente ed effetti momentanei, sempre da capo.
## Stesse regole di convalida in backend/src/rules.js.

const VERSION := 1                       ## formato con cui il genoma si salva
const STEPS := 4
const STATS: PackedStringArray = ["attack", "health", "speed", "accel", "agility", "growth", "upkeep", "regen"]
const FIELD := {"attack": "damage", "health": "health", "speed": "speed", "accel": "accel", "agility": "agility", "growth": "growth", "upkeep": "upkeep", "regen": "regen"}

static var _ids := PackedStringArray()


## Tutti i caratteri, sempre nello stesso ordine: in rete ne viaggia il numero.
static func ids() -> PackedStringArray:
	if _ids.is_empty():
		_ids = PackedStringArray(Catalog.genetics.traits.keys())
	return _ids


static func def(id: String) -> Dictionary:
	return Catalog.genetics.traits.get(id, {})


## Le quattro alternative di una razza in un passaggio (1 acque basse … 4 oceano).
static func options(diet: String, step: int) -> PackedStringArray:
	var out := PackedStringArray()
	for id in ids():
		var t := def(id)
		if t.diet == diet and int(t.step) == step:
			out.append(id)
	return out


# --- convalida ----------------------------------------------------------------

## Genoma ripulito {"1": carattere, …}: solo caratteri veri, della razza giusta, uno per passaggio e non oltre il mondo raggiunto.
static func clean(raw: Variant, diet: String, reached: int = STEPS) -> Dictionary:
	var out := {}
	var src: Variant = raw.get("traits", raw) if raw is Dictionary else null
	if src is not Dictionary:
		return out
	for step in range(1, mini(STEPS, reached) + 1):
		var id: Variant = src.get(str(step))
		if id is String:
			var t := def(id)
			if not t.is_empty() and t.diet == diet and int(t.step) == step:
				out[str(step)] = id
	return out


## Perché una scelta non si può fare, "" se va bene. reached: mondo più avanzato aperto a quell'essere.
static func refuse(have: Dictionary, diet: String, step: int, id: String, reached: int) -> String:
	var t := def(id)
	if t.is_empty() or step < 1 or step > STEPS or int(t.step) != step or t.diet != diet:
		return "ERR_GENE"
	if step > reached:
		return "ERR_GENE_EARLY"
	if have.has(str(step)):
		return "ERR_GENE_CHOSEN"
	if step > 1 and not have.has(str(step - 1)):
		return "ERR_GENE_ORDER"
	return ""


## Passaggi ancora da scegliere fino a quel mondo, in ordine.
static func missing(have: Dictionary, reached: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for step in range(1, mini(STEPS, reached) + 1):
		if not have.has(str(step)):
			out.append(step)
	return out


static func listed(have: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for step in range(1, STEPS + 1):
		if have.has(str(step)):
			out.append(have[str(step)])
	return out


## In un mondo valgono solo i caratteri che l'essere aveva già arrivandoci: tornare indietro non porta con sé il futuro.
static func active(genes: PackedStringArray, stage: int) -> PackedStringArray:
	var out := PackedStringArray()
	for id in genes:
		if int(def(id).get("step", 99)) <= stage:
			out.append(id)
	return out


static func pack(genes: PackedStringArray) -> Array:
	return Array(genes).map(func(id: String) -> int: return ids().find(id))


## Al massimo uno per passaggio e tutti della stessa razza, chiunque li mandi.
static func unpack(raw: Variant, diet: String) -> PackedStringArray:
	var have := {}
	if raw is Array:
		for v: Variant in (raw as Array).slice(0, STEPS):
			if (v is float or v is int) and int(v) >= 0 and int(v) < ids().size():
				var id := ids()[int(v)]
				if def(id).diet == diet:
					have[str(int(def(id).step))] = id
	return listed(have)


# --- effetti ------------------------------------------------------------------

## Due fonti della stessa cosa (adattamento fisiologico e carattere): vale la migliore, dell'altra resta solo una parte.
static func same(a: float, b: float) -> float:
	return maxf(a, b) + minf(a, b) * float(Catalog.genetics.limits.same)


## Applica i caratteri alle statistiche appena calcolate, una volta sola. Vale anche per chi non ne ha: prepara i gusti.
static func apply(st: CreatureStats, genes: PackedStringArray, stage: int) -> void:
	if st.bred:
		return
	st.bred = true
	st.genes = active(genes, stage)
	if st.genes.is_empty():
		return
	var lim: Dictionary = Catalog.genetics.limits
	var k := {}
	var tastes: Array = []
	var open := 1.0                          # quanto danno passa ancora
	var filter := 0.0
	for id in st.genes:
		for fx: Array in def(id).fx:
			var key: String = fx[0]
			var v := float(fx[1])
			if fx.size() > 2:
				if not st.when.has(key):
					st.when[key] = []
				st.when[key].append([str(fx[2]), v])
				st.needs[str(fx[2])] = true
				if str(fx[2]) in ["near", "pack", "herd"]:
					st.social = id
			elif STATS.has(key):
				k[key] = float(k.get(key, 1.0)) * (1.0 + v)
			elif key == "guard":
				open *= 1.0 - v
			elif key == "filter":
				filter = 1.0 - (1.0 - filter) * (1.0 - v)
			elif Catalog.genetics.effects[key].has("taste"):
				tastes.append([str(Catalog.genetics.effects[key].taste), v])
				if key in ["food", "prey"]:
					st.prey = (1.0 + st.prey) * (1.0 + v) - 1.0
			elif key == "env":
				st.gene[key] = 1.0 - (1.0 - float(st.gene.get(key, 0.0))) * (1.0 + v)
			else:
				st.gene[key] = float(st.gene.get(key, 0.0)) + v
	for key: String in k:
		var m := clampf(k[key], float(lim[key].perm[0]), float(lim[key].perm[1]))
		st.fixed[key] = m
		st.set(FIELD[key], float(st.get(FIELD[key])) * m)
	st.fixed["guard"] = clampf(1.0 - open, float(lim.guard.perm[0]), float(lim.guard.perm[1]))
	st.resist = minf(st.resist + float(st.gene.get("resist", 0.0)), 0.85)
	st.stability = clampf(st.stability + float(st.gene.get("stability", 0.0)), 0.0, 0.85)
	st.dark_vision = minf(st.dark_vision + float(st.gene.get("darksight", 0.0)), 1.0)
	st.swallow *= 1.0 - minf(float(st.gene.get("gulp", 0.0)), float(lim.gulp))
	st.swallow_guard = 1.0 + minf(float(st.gene.get("swallow_guard", 0.0)), float(lim.swallow_guard))
	st.strike_rest /= 1.0 + maxf(float(st.gene.get("strike_rate", 0.0)), -0.35)
	st.strike_cost *= 1.0 + float(st.gene.get("strike_cost", 0.0))
	st.sprint_cost *= 1.0 + float(st.gene.get("sprint_cost", 0.0))
	st.light_energy = same(st.light_energy, float(st.gene.get("light", 0.0)))
	st.light_mass = same(st.light_mass, float(st.gene.get("light_mass", 0.0)))
	st.aura_heal = same(st.aura_heal, float(st.gene.get("aura", 0.0)))
	if filter > 0.0:
		var sieve := 1.35 * (1.0 + filter)      # apparato filtrante dato dal carattere, senza comprare l'adattamento
		st.filter_radius = minf(1.0 + same(st.filter_radius - 1.0, sieve - 1.0), float(lim.filter))
	st.filter_rate = minf(1.0 + filter + float(st.gene.get("filter_rate", 0.0)), float(lim.filter_rate))
	if not tastes.is_empty():
		st.taste = taste(tastes)


## Resa di ogni alimento secondo i gusti ereditati, tra un minimo e un massimo comuni a tutti.
static func taste(rules: Array) -> PackedFloat32Array:
	var lim: Array = Catalog.genetics.limits.taste
	var out := PackedFloat32Array()
	for id in Catalog.food_ids:
		var m := 1.0
		for r: Array in rules:
			if likes(Catalog.foods[id], r[0]):
				m *= 1.0 + float(r[1])
		out.append(clampf(m, float(lim[0]), float(lim[1])))
	return out


## Un alimento rientra in una voce? "any" = ogni cibo comune; "alga" = categoria; "plant-alga" = piante che non siano alghe.
static func likes(food: Dictionary, what: String) -> bool:
	if food.kind in ["any", "boost"]:
		return false
	var want := what.get_slice("-", 0)
	var tags: Array = food.get("tags", [])
	if what.contains("-") and tags.has(what.get_slice("-", 1)):
		return false
	return want == "any" or food.kind == want or tags.has(want)


## Quanto cambia adesso una statistica per gli effetti con condizione, rispetto a quella già calcolata.
## extra: altri effetti dello stesso tipo che contano nello stesso limite.
static func now(st: CreatureStats, key: String, cond: Dictionary, extra: float = 1.0) -> float:
	var list: Variant = st.when.get(key)
	if list == null and extra == 1.0:
		return 1.0
	var k := extra
	for w: Array in (list if list != null else []):
		k *= 1.0 + float(w[1]) * float(cond.get(w[0], 0.0))
	var fixed := float(st.fixed.get(key, 1.0))
	var lim: Array = Catalog.genetics.limits[key].all
	return clampf(fixed * k, minf(float(lim[0]), fixed), maxf(float(lim[1]), fixed)) / fixed


## Parte di danno evitata in questo momento, difese del corpo escluse.
static func shell(st: CreatureStats, cond: Dictionary) -> float:
	var open := 1.0 - float(st.fixed.get("guard", 0.0))
	for w: Array in st.when.get("guard", []):
		open *= 1.0 - float(w[1]) * float(cond.get(w[0], 0.0))
	var lim: Array = Catalog.genetics.limits.guard.all
	return clampf(1.0 - open, float(lim[0]), float(lim[1]))


static func extra(st: CreatureStats, key: String, cond: Dictionary) -> float:
	var v := 0.0
	for w: Array in st.when.get(key, []):
		v += float(w[1]) * float(cond.get(w[0], 0.0))
	return v


# --- abitanti del mondo -------------------------------------------------------

## Genoma di un abitante: un carattere per ogni passaggio già compiuto, scelto tra quelli che convengono in quel luogo.
## Dipende solo dal suo seme: ricomparendo è sempre lo stesso.
static func wild(seed_value: int, diet: String, stage: int, biome: String) -> PackedStringArray:
	var out := PackedStringArray()
	for step in range(1, mini(stage, STEPS) + 1):
		var pool := options(diet, step)
		var total := 0.0
		var w := PackedFloat32Array()
		for id in pool:
			var fit := 0.0
			for what: String in def(id).likes:
				fit = maxf(fit, suits(biome, what))
			w.append(0.2 + fit * fit)
			total += w[-1]
		var roll := float(hash(Vector2i(seed_value, step * 7919)) & 0xffff) / 65536.0 * total
		for i in pool.size():
			roll -= w[i]
			if roll <= 0.0 or i == pool.size() - 1:
				out.append(pool[i])
				break
	return out


static var _suits := {}


## Quanto un ambiente offre ciò che serve a un carattere, da 0 a 1.
static func suits(biome: String, what: String) -> float:
	var key := biome + what
	if not _suits.has(key):
		var b: Dictionary = Catalog.biomes[biome]
		var v := 0.45
		match what:
			"light": v = float(b.light_level)
			"dark": v = 1.0 - float(b.light_level)
			"open": v = float(b.eco.pelagic)
			"particles": v = minf(share(biome, "particle") * 2.2, 1.0)
			"shelled": v = minf(share(biome, "shelled") * 2.2, 1.0)
			"life": v = 0.45
			_: v = float(b.eco.get(what, 0.0))
		_suits[key] = v
	return _suits[key]


## Parte del cibo di un ambiente che appartiene a una categoria.
static func share(biome: String, tag: String) -> float:
	var n := 0.0
	var food: Dictionary = Catalog.biomes[biome].food
	for id: String in food:
		if likes(Catalog.foods[id], tag):
			n += float(food[id])
	return n


# --- racconto -----------------------------------------------------------------

static func title(id: String) -> String:
	return TranslationServer.translate("GENE_" + id.to_upper())


static func about(id: String) -> String:
	return TranslationServer.translate("GENE_" + id.to_upper() + "_D")


## Chi sa fare che cosa: il ruolo nel mondo, in poche parole.
static func play(id: String) -> String:
	return TranslationServer.translate("GENE_" + id.to_upper() + "_P")


static func helps(fx: Array) -> bool:
	return float(fx[1]) * float(Catalog.genetics.effects[fx[0]].good) > 0.0


## Un effetto in parole: "Attacco +15% · al buio".
static func words(fx: Array) -> String:
	var v := float(fx[1])
	var name := TranslationServer.translate("GFX_" + str(fx[0]).to_upper())
	var text := ""
	match str(Catalog.genetics.effects[fx[0]].get("unit", "")):
		"energy": text = "%s: %s" % [name, TranslationServer.translate("GFX_U_ENERGY") % _short(v)]
		"mass": text = name
		"aura": text = "%s: %s" % [name, TranslationServer.translate("GFX_U_AURA") % _short(v * 100.0)]
		"parasite":
			var p: Dictionary = Catalog.genetics.parasite
			text = "%s: %s" % [name, TranslationServer.translate("GFX_U_PARASITE") % [int(p.last_s), int(p.rest_s)]]
		_: text = "%s %s%d%%" % [name, "+" if v > 0.0 else "−", roundi(absf(v) * 100.0)]
	if fx.size() > 2:
		text += " · " + TranslationServer.translate("GIF_" + str(fx[2]).to_upper())
	return text


static func _short(v: float) -> String:
	return ("%.1f" % v).trim_suffix(".0")


static func icon(id: String) -> String:
	return "gene_" + id


static func effect_icon(fx: Array) -> String:
	return str(Catalog.genetics.conditions[fx[2]]) if fx.size() > 2 else ""


## Somma dei quattro caratteri: solo le voci sempre attive, già dentro i limiti. {voce: quanto}
static func totals(genes: PackedStringArray) -> Dictionary:
	var st := CreatureStats.new()
	apply(st, genes, STEPS)
	var out := {}
	for key: String in st.fixed:
		out[key] = float(st.fixed[key]) - (0.0 if key == "guard" else 1.0)
	for id in st.genes:
		for fx: Array in def(id).fx:
			if fx.size() == 2 and not st.fixed.has(fx[0]):
				if Catalog.genetics.effects[fx[0]].has("taste"):
					out[fx[0]] = (1.0 + float(out.get(fx[0], 0.0))) * (1.0 + float(fx[1])) - 1.0
				elif fx[0] == "filter":      # due filtri si completano, non si sommano
					out.filter = 1.0 - (1.0 - float(out.get("filter", 0.0))) * (1.0 - float(fx[1]))
				else:
					out[fx[0]] = float(st.gene[fx[0]])
	for key: String in out.keys():
		if absf(out[key]) < 0.005:
			out.erase(key)
	return out


## Effetti che valgono solo in certe condizioni, di tutti i caratteri: [[effetto, valore, condizione], …].
static func sometimes(genes: PackedStringArray) -> Array:
	var out := []
	for id in genes:
		for fx: Array in def(id).fx:
			if fx.size() > 2:
				out.append(fx)
	return out


## Coppie di caratteri (o carattere e adattamento) che si aiutano: servono alla schermata del genoma e alla scelta.
static func synergies(genes: PackedStringArray, spec: String = "none") -> Array:
	var out := []
	for s: Dictionary in Catalog.genetics.get("synergies", []):
		var need: Array = s.need
		if need.all(func(n: String) -> bool: return genes.has(n) or (n.begins_with("spec:") and n == "spec:" + spec)):
			out.append(s)
	return out


## Identità strategica: il ruolo che esce più volte tra i caratteri scelti.
static func identity(genes: PackedStringArray) -> String:
	var n := {}
	var best := ""
	for id in genes:
		var role := str(def(id).get("role", ""))
		n[role] = int(n.get(role, 0)) + int(def(id).step) + 1
		if best == "" or int(n[role]) > int(n[best]):
			best = role
	return best
