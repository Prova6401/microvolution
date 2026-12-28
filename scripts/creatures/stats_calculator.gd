class_name StatsCalculator
extends RefCounted
## Da blueprint a CreatureStats. Rendimenti decrescenti per ogni statistica e compromessi legati alla forma.


static func compute(d: Dictionary, shape: BodyShape = null) -> CreatureStats:
	if shape == null:
		shape = BodyShape.build(d.body.nodes)
	var st := CreatureStats.new()
	var raw := {}
	var sector_def := PackedFloat32Array()
	var sector_ref := PackedFloat32Array()
	sector_def.resize(8)
	sector_ref.resize(8)
	var mouth_diet := {"plant": 0.0, "meat": 0.0, "detritus": 0.0, "mineral": 0.0}
	var mouth_damage := 0.0
	var has_mouth := false
	var hits := {}                       # tipo di attacco -> danno che porta

	for inst in Blueprint.expand(d):
		var def := inst.def
		if def.cosmetic:
			continue
		for key: String in def.stats:
			if key != "defense" and key != "reflect" and key != "damage":
				raw[key] = float(raw.get(key, 0.0)) + float(def.stats[key]) * inst.power
		var pos := shape.point_at(inst.t, inst.s)
		var dir := shape.dir_at(inst.t, inst.s).rotated(inst.rot)
		var def_v := float(def.stats.get("defense", 0.0)) * inst.power
		var ref_v := float(def.stats.get("reflect", 0.0)) * inst.power
		if def_v != 0.0 or ref_v != 0.0:
			raw["defense"] = float(raw.get("defense", 0.0)) + def_v
			raw["reflect"] = float(raw.get("reflect", 0.0)) + ref_v
			var center := pos.length() < shape.max_width * 0.55
			var sector := sector_of(pos if def.layer > 0 else pos + dir * 10.0)
			for k in 8:
				var dist := mini(absi(k - sector), 8 - absi(k - sector))
				var share := 0.7 if center else maxf(1.5 - dist * 0.55, 0.0)
				sector_def[k] += def_v * share
				sector_ref[k] += ref_v * share
		var dmg := float(def.stats.get("damage", 0.0)) * inst.power
		if def.hit != "" or def.category == "mouth":
			var kind := def.hit if def.hit != "" else "bite"
			hits[kind] = float(hits.get(kind, 0.0)) + maxf(dmg, 0.01)
		mouth_damage += dmg
		if def.category == "mouth":
			has_mouth = true
			st.mouth_offset = pos
			st.drain = maxf(st.drain, def.drain)
			for food: String in def.diet:
				mouth_diet[food] = maxf(float(mouth_diet.get(food, 0.0)), float(def.diet[food]))
		if def.ability != "" and not st.abilities.has(def.ability) and st.abilities.size() < 3:
			st.abilities.append(def.ability)

	var weight := float(raw.get("weight", 0.0))
	var aspect := shape.length / maxf(shape.max_width * 2.0, 1.0)
	var slim := smoothstep(1.2, 4.6, aspect)
	var front := 0.0
	var back := 0.0
	for i in shape.row_t.size():
		if shape.row_t[i] < 0.5:
			front += shape.row_wl[i] + shape.row_wr[i]
		else:
			back += shape.row_wl[i] + shape.row_wr[i]
	var front_ratio := clampf(front / maxf(front + back, 1.0), 0.2, 0.8)

	var dt: Dictionary = Catalog.balance.diets[d.diet]
	var sp: Dictionary = Catalog.balance.specializations[d.spec]
	st.speed = (0.72 + _curve(raw, "speed")) * lerpf(0.9, 1.12, slim) * maxf(1.0 - weight * 0.55, 0.45) * float(sp.get("speed", 1.0)) * float(dt.speed)
	st.accel = (0.65 + _curve(raw, "accel")) * lerpf(1.08, 0.94, slim) * lerpf(1.08, 0.94, front_ratio) * maxf(1.0 - weight * 0.7, 0.4)
	st.agility = maxf(0.72 + _curve(raw, "agility"), 0.3) * lerpf(1.2, 0.78, slim) * maxf(1.0 - weight * 0.4, 0.5)
	st.stability = clampf(float(raw.get("stability", 0.0)), 0.0, 0.8)
	st.health = (1.0 + _curve(raw, "health")) * lerpf(1.14, 0.88, slim) * float(sp.get("health", 1.0)) * float(dt.health)
	st.energy = 1.0 + _curve(raw, "energy")
	st.regen = 1.0 + _curve(raw, "regen")
	st.damage = (Catalog.num("combat/damage_base") + _soft(mouth_damage, "damage")) * float(dt.damage) * float(sp.get("damage", 1.0))
	st.growth = float(dt.growth)
	st.swallow = float(dt.swallow)
	var kinds := hits.keys()
	kinds.sort_custom(func(a: String, b: String) -> bool: return hits[a] > hits[b])
	if not kinds.is_empty():
		st.styles = PackedStringArray(kinds.slice(0, 3))
	st.defense = _curve(raw, "defense")
	st.reflect = _curve(raw, "reflect")
	st.vision = 0.72 + _curve(raw, "vision")
	st.dark_vision = clampf(float(raw.get("dark", 0.0)), -0.3, 0.9)
	st.fov = clampf(float(raw.get("fov", 0.0)), 0.0, 1.0)
	st.sense = _curve(raw, "sense")
	st.resist = clampf(_curve(raw, "resist") + float(sp.get("resist", 0.0)), 0.0, 0.85)
	st.support = _curve(raw, "support") + float(sp.get("support", 0.0))
	st.reach = clampf(float(raw.get("reach", 0.0)), 0.0, 0.8)
	st.slow = clampf(float(raw.get("slow", 0.0)), 0.0, 0.5)
	st.drain = clampf(st.drain + float(sp.get("drain", 0.0)), 0.0, 0.8)
	var metabolism := _curve(raw, "metabolism")
	st.complexity = Blueprint.complexity(d)
	st.upkeep = (1.0 + float(raw.get("upkeep", 0.0)) + st.complexity * 0.004) * float(dt.upkeep) * (1.0 - metabolism)
	for food: String in st.diet:
		# Il percorso decide che cosa si mangia, la bocca quanto rende: un cibo del proprio percorso nutre sempre qualcosa.
		var path := float(dt.get(food, 0.0))
		if food == "detritus" and float(sp.get(food, 1.0)) > 1.0:
			path = maxf(path, 0.5)
		var eff := maxf(float(mouth_diet.get(food, 0.0)), 0.6 if path >= 1.0 else 0.0) * path * float(sp.get(food, 1.0))
		st.diet[food] = clampf(eff, 0.0, 2.6) if has_mouth else 0.0
	if float(mouth_diet.mineral) == 0.0:
		st.diet.mineral = 0.25 * float(dt.mineral)
	st.filter_radius = float(sp.get("filter_radius", 1.0))
	st.light_energy = float(sp.get("light_energy", 0.0))
	st.light_mass = float(sp.get("light_mass", 0.0))
	st.vent_energy = float(sp.get("vent_energy", 0.0))
	st.vent_mass = float(sp.get("vent_mass", 0.0))
	st.aura_heal = float(sp.get("aura_heal", 0.0))
	for k in 8:
		sector_def[k] = _soft(sector_def[k], "defense")
		sector_ref[k] = _soft(sector_ref[k], "reflect")
	st.sector_defense = sector_def
	st.sector_reflect = sector_ref
	st.area = shape.area
	st.hit_centers = shape.hit_centers
	st.hit_radii = shape.hit_radii
	st.bound = shape.bound
	return st


## Settore 0..7 (45° ciascuno) di una direzione in spazio corpo; 0 = davanti.
static func sector_of(local_dir: Vector2) -> int:
	return posmod(roundi(local_dir.angle() / (PI / 4.0)), 8)


static func _curve(raw: Dictionary, stat: String) -> float:
	return _soft(float(raw.get(stat, 0.0)), stat)


static func _soft(x: float, stat: String) -> float:
	var c: Dictionary = Catalog.balance.stat_curves[stat]
	if x <= 0.0:
		return maxf(x, -float(c.cap))
	return float(c.cap) * (1.0 - exp(-float(c.k) * x / float(c.cap)))


## Riepilogo leggibile (0..1 circa) per barre e confronti nell'editor.
static func summary(st: CreatureStats) -> Dictionary:
	var best := 0.0
	for v: float in st.diet.values():
		best = maxf(best, v)
	return {
		"HEALTH": st.max_health(10.0) / 19.0, "SPEED": (st.speed - 0.35) / 1.2, "ACCEL": (st.accel - 0.3) / 1.4,
		"AGILITY": (st.agility - 0.3) / 1.5, "DAMAGE": st.damage / 5.0, "DEFENSE": st.defense / 0.62,
		"ENERGY": (st.energy - 0.5) / 1.4, "EFFICIENCY": 1.0 - clampf((st.upkeep - 0.7) / 0.9, 0.0, 1.0),
		"FEEDING": best / 2.2, "PERCEPTION": st.perception() / 850.0, "RESIST": st.resist / 0.85,
	}
