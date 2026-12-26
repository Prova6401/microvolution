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


static func has_room(creatures: Array, bp: Dictionary, level: int) -> bool:
	var kin := creatures.filter(func(c: Dictionary) -> bool: return line_of(c) == str(bp.line))
	if kin.is_empty():
		return lines(creatures) < creature_slots(level)
	return not kin.any(func(c: Dictionary) -> bool: return int(c.blueprint.get("era", 0)) == int(bp.era))


static func level_up_dna(level: int) -> int:
	var e: Dictionary = Catalog.balance.economy
	return int(e.level_up_dna_base + e.level_up_dna_per_level * level)


## Stadio di crescita per massa mostrata (quella della simulazione moltiplicata per la scala dello stadio).
static func tier_of(mass: float) -> int:
	var tiers: Array = Catalog.balance.mass.tiers
	var out := 0
	for i in tiers.size():
		if mass >= float(tiers[i].min):
			out = i
	return out


static func tier_id(index: int) -> String:
	return Catalog.balance.mass.tiers[index].id
