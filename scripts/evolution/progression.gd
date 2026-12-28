class_name Progression
extends RefCounted
## Curve di livello e limiti derivati. Funzioni pure, identiche a backend/src/rules.js.


## XP necessari per passare da level a level + 1.
static func xp_for_level(level: int) -> int:
	var p: Dictionary = Catalog.balance.progression
	return roundi(float(p.xp_base) * pow(level, float(p.xp_exponent)))


static func level_from_xp(total_xp: int) -> int:
	var level := 1
	var left := total_xp
	var top := int(Catalog.balance.progression.max_level)
	while level < top and left >= xp_for_level(level):
		left -= xp_for_level(level)
		level += 1
	return level


## [xp nel livello corrente, xp richiesti].
static func level_progress(total_xp: int) -> Array:
	var level := 1
	var left := total_xp
	var top := int(Catalog.balance.progression.max_level)
	while level < top and left >= xp_for_level(level):
		left -= xp_for_level(level)
		level += 1
	return [left, xp_for_level(level)]


static func creature_level(creature_xp: int) -> int:
	return mini(level_from_xp(creature_xp), int(Catalog.balance.progression.creature_max_level))


static func complexity_limit(level: int) -> int:
	var p: Dictionary = Catalog.balance.progression
	return mini(int(p.complexity_base + p.complexity_per_level * (level - 1)), int(p.complexity_max))


static func cosmetic_limit(level: int) -> int:
	var p: Dictionary = Catalog.balance.progression
	return mini(int(p.cosmetic_slots_base + p.cosmetic_slots_per_level * (level - 1)), int(p.cosmetic_slots_max))


static func creature_slots(level: int) -> int:
	var p: Dictionary = Catalog.balance.progression
	return mini(int(p.creature_slots_base) + int(p.creature_slots_per_10_levels) * (level / 10), int(p.creature_slots_max))


## Le forme della stessa stirpe nei vari stadi occupano un posto solo; di ogni stadio la stirpe ha una forma.
static func lines(creatures: Array) -> int:
	var seen := {}
	for c: Dictionary in creatures:
		seen[line_of(c)] = true
	return seen.size()


static func line_of(c: Dictionary) -> String:
	return str(c.blueprint.get("line", c.id))


## Gli esseri dell'account in ordine di nascita: per ognuno le sue forme, dal primo mondo all'ultimo.
static func beings(creatures: Array) -> Array[Array]:
	var by := {}
	for c: Dictionary in creatures:
		(by.get_or_add(line_of(c), []) as Array).append(c)
	var out: Array[Array] = []
	for forms: Array in by.values():
		forms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.blueprint.get("era", 0)) < int(b.blueprint.get("era", 0)))
		out.append(forms)
	return out


static func has_room(creatures: Array, bp: Dictionary, level: int) -> bool:
	var kin := creatures.filter(func(c: Dictionary) -> bool: return line_of(c) == str(bp.line))
	if kin.is_empty():
		return lines(creatures) < creature_slots(level)
	return not kin.any(func(c: Dictionary) -> bool: return int(c.blueprint.get("era", 0)) == int(bp.era))


static func level_up_dna(level: int) -> int:
	var e: Dictionary = Catalog.balance.economy
	return int(e.level_up_dna_base + e.level_up_dna_per_level * level)


static var _mins := PackedFloat64Array()      ## soglie di tutti i gradi, fino all'ultima specie

## Grado di crescita per massa mostrata. Ogni specie (data/balance.json, mass.tiers) ha gli stessi gradi, a passi uguali
## in proporzione; dopo l'ultima si continua: ogni raddoppio vale altri cinque gradi, senza fine.
static func tier_of(mass: float) -> int:
	if _mins.is_empty():
		for i in (species_count() - 1) * _grades() + 1:
			_mins.append(tier_min(i))
	if mass < _mins[-1]:
		return maxi(_mins.bsearch(mass, false) - 1, 0)
	return _mins.size() - 1 + int(floorf(log(mass / _mins[-1]) / log(2.0) * _grades() + 1e-9))


static func _grades() -> int:
	return int(Catalog.balance.mass.grades)


static func species_count() -> int:
	return (Catalog.balance.mass.tiers as Array).size()


## Specie a cui appartiene un grado.
static func tier_id(index: int) -> String:
	return Catalog.balance.mass.tiers[mini(index / _grades(), species_count() - 1)].id


## Punti da cui parte un grado.
static func tier_min(index: int) -> float:
	var tiers: Array = Catalog.balance.mass.tiers
	var n := _grades()
	if index <= 0:
		return 0.0
	if index >= (tiers.size() - 1) * n:
		return float(tiers[-1].min) * pow(2.0, float(index - (tiers.size() - 1) * n) / n)
	var from := maxf(float(tiers[index / n].min), 8.0)
	return from * pow(float(tiers[index / n + 1].min) / from, float(index % n) / n)


## Nome del grado nella lingua scelta: Girino III.
static func tier_name(index: int) -> String:
	var step := index % _grades() if index < species_count() * _grades() else index - (species_count() - 1) * _grades()
	return "%s %s" % [species_name(index), roman(step + 1)]


static func species_name(index: int) -> String:
	return str(TranslationServer.translate("TIER_" + tier_id(index).to_upper()))


## Lunghezza vera in metri per massa mostrata: dal decimo di micron ai trenta metri dell'essere più grande mai vissuto in acqua.
static func size_of(mass: float) -> float:
	var list: Array = Catalog.balance.mass.sizes
	for i in range(1, list.size()):
		if mass <= float(list[i][0]) or i == list.size() - 1:
			var u := inverse_lerp(log(float(list[i - 1][0])), log(float(list[i][0])), log(maxf(mass, 1.0)))
			return exp(lerpf(log(float(list[i - 1][1])), log(float(list[i][1])), minf(u, 1.0)))
	return 0.0


## La stessa lunghezza come la si legge: 0,1 µm, 35 µm, 1,2 mm, 4 cm, 12 m.
static func size_text(mass: float) -> String:
	var m := size_of(mass)
	for unit: Array in [[1.0, "m"], [0.01, "cm"], [0.001, "mm"], [1e-6, "µm"]]:
		if m >= float(unit[0]) * 0.9995 or unit[1] == "µm":
			return "%s %s" % [short(m / float(unit[0])), unit[1]]
	return ""


## Numero breve: 0,4 · 7,5 · 48 · 1.240 · 12,3k · 4,1M.
static func short(v: float) -> String:
	var comma := "," if TranslationServer.get_locale().begins_with("it") else "."
	if v < 9.95:
		return ("%.1f" % v).trim_suffix(".0").replace(".", comma)
	if v < 10000.0:
		return str(roundi(v))
	for unit: Array in [[1.0e9, "G"], [1.0e6, "M"], [1.0e3, "k"]]:
		if v >= float(unit[0]):
			var n := v / float(unit[0])
			return ("%.1f" % n).trim_suffix(".0").replace(".", comma) + str(unit[1]) if n < 99.95 else str(roundi(n)) + str(unit[1])
	return str(roundi(v))


static func roman(n: int) -> String:
	var out := ""
	for r: Array in [[100, "C"], [90, "XC"], [50, "L"], [40, "XL"], [10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]:
		while n >= int(r[0]):
			out += str(r[1])
			n -= int(r[0])
	return out
