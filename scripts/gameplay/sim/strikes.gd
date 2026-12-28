class_name Strikes
extends RefCounted
## Attacchi. Ogni colpo è voluto: premere dà un colpo subito, tenere premuto carica quello potente, che parte al rilascio.
## Il tipo di colpo dipende dalle parti montate (data/attacks.json); chi ne ha più di uno li alterna.

const KINDS: PackedStringArray = ["bite", "peck", "crush", "drain", "impale", "slash", "whip", "volt", "venom"]
enum How { CRIT = 1, HEAVY = 2 }


## Tasto di attacco: lo segue il server, e chi gioca fa gli stessi conti per sentire subito il proprio colpo.
class Trigger:
	var held := false
	var from := -1.0            ## da quando si tiene premuto (-1 = no)
	var until := 0.0            ## premuto un attimo troppo presto: il colpo parte appena si può
	var power := 1.0

	## Forza del colpo da dare adesso, 0 se nessuno. Dopo averlo dato chiamare fired().
	func update(t: float, now: bool, stunned: bool) -> float:
		if now and not held:
			from = t
			_want(t, 1.0)
		elif now and stunned:
			from = t            # stordito: la carica va persa
		elif held and not now:
			var p := Strikes.charge(t - from)
			from = -1.0
			if p > 1.0:
				_want(t, p)
		held = now
		return power if t <= until else 0.0

	func _want(t: float, p: float) -> void:
		until = t + Catalog.num("combat/buffer_s")
		power = p

	func fired() -> void:
		until = -1.0

	## Quanto è carico il colpo potente, da 0 a 1.
	func level(t: float) -> float:
		return clampf((t - from) / Catalog.num("combat/charge_full_s"), 0.0, 1.0) if from >= 0.0 else 0.0


## Tasto di attacco di un giocatore, a ogni comando ricevuto.
static func hold(sim: SimWorld, c: SimCreature, held: bool) -> void:
	var power := c.trigger.update(sim.time, held, sim.time < c.stun_until)
	c.charge_from = c.trigger.from
	if power > 0.0 and (launch(sim, c, power) or (power > 1.0 and c.energy < cost(c.stats, true) and launch(sim, c))):
		c.trigger.fired()


## Forza del colpo caricato per s secondi: 1 = colpo semplice.
static func charge(s: float) -> float:
	var cb: Dictionary = Catalog.balance.combat
	if s < float(cb.charge_min_s):
		return 1.0
	return lerpf(1.5, float(cb.charge_damage), clampf(inverse_lerp(float(cb.charge_min_s), float(cb.charge_full_s), s), 0.0, 1.0))


## Prossimo tipo di colpo: quello potente usa l'arma migliore.
static func style_of(stats: CreatureStats, combo: int, heavy: bool) -> String:
	return stats.styles[0 if heavy else combo % stats.styles.size()]


## Slancio in avanti di un colpo: lo calcola anche chi gioca, per sentirlo subito.
static func impulse(stats: CreatureStats, mass: float, world: WorldDef, style: String, heavy: bool) -> float:
	var cb: Dictionary = Catalog.balance.combat
	return float(cb.lunge) * float(Catalog.attacks[style].lunge) * (float(cb.charge_lunge) if heavy else 1.0) * minf(stats.speed, 1.2) * minf(world.sight_scale(mass), 1.7)


static func rest(stats: CreatureStats, style: String, heavy: bool) -> float:
	return float(Catalog.attacks[style].cooldown) * (1.3 if heavy else 1.0) * stats.strike_rest


static func cost(stats: CreatureStats, heavy: bool) -> float:
	return Catalog.num("combat/charge_energy" if heavy else "combat/bite_energy") * stats.strike_cost


static func launch(sim: SimWorld, c: SimCreature, power: float = 1.0) -> bool:
	var t := sim.time
	var heavy := power > 1.0
	if not c.alive or c.docked or t < c.stun_until or t < float(c.cooldowns.get("bite", 0.0)) or c.energy < cost(c.stats, heavy):
		return false
	c.combo = c.combo + 1 if t - c.combo_time < 2.2 else 0
	c.combo_time = t
	var id := style_of(c.stats, c.combo, heavy)
	var def: Dictionary = Catalog.attacks[id]
	c.energy -= cost(c.stats, heavy)
	c.cooldowns["bite"] = t + rest(c.stats, id, heavy) * (1.0 if c.kind == SimCreature.Kind.PLAYER else 1.5)
	c.swing = id
	c.swing_power = power
	c.swing_until = t + float(def.window) + (0.1 if heavy else 0.0)
	c.swing_hits.clear()
	c.attack_until = maxf(c.swing_until, t + 0.28)
	c.protect_until = minf(c.protect_until, t)
	c.motion.vel += Vector2.from_angle(c.motion.angle) * impulse(c.stats, c.mass, sim.world, id, heavy)
	sim.out.append({"t": "fx", "k": "bite", "id": c.id, "p": c.pos(), "s": KINDS.find(id), "c": How.HEAVY if heavy else 0, "n": c.combo})
	return true


## Finché dura il colpo, cerca chi si trova alla sua portata: ognuno è colpito una volta sola.
static func resolve(sim: SimWorld, c: SimCreature) -> void:
	if sim.time > c.swing_until or sim.time < c.stun_until or not c.alive:
		c.swing = ""
		return
	var def: Dictionary = Catalog.attacks[c.swing]
	var room := int(def.get("all", 1)) - c.swing_hits.size()
	if room <= 0:
		return
	var heavy := c.swing_power > 1.0
	var r := c.radius()
	var p := c.pos()
	var from := p if def.from == "body" else sim.mouth_of(c)
	var reach := r * float(def.reach) * (1.0 + 0.4 * c.stats.reach) * (Catalog.num("combat/charge_reach") if heavy else 1.0) + 8.0
	var found := []
	for o: SimCreature in sim.grid.query(from, reach + sim.widest):
		var gap := reach + o.girth
		if o.pos().distance_squared_to(from) > gap * gap or c.swing_hits.has(o.id):
			continue
		if not sim.hostile(c, o):
			if c.kind == SimCreature.Kind.PLAYER and sim.time > c.kin_told and o.alive and sim.akin(c, o) and sim.nearest(from, o).z < reach:
				c.kin_told = sim.time + 5.0
				sim.out.append({"t": "kin", "id": c.id, "o": o.id})
			continue
		var near := sim.nearest(from, o)
		if near.z > reach:
			continue
		var side := absf(angle_difference((Vector2(near.x, near.y) - p).angle(), c.motion.angle))
		if side < float(def.arc) or (near.z < r * 0.2 and side < 1.6):
			found.append([near.z, o])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for f: Array in found.slice(0, room):
		c.swing_hits.append(f[1].id)
		_land(sim, c, f[1], def, from)
		if not c.alive:
			return


static func _land(sim: SimWorld, a: SimCreature, b: SimCreature, def: Dictionary, from: Vector2) -> void:
	if sim._can_swallow(a, b, a.swing_power > 1.0):
		sim._swallow(a, b)
		return
	var cb: Dictionary = Catalog.balance.combat
	var raw := a.stats.attack_power(a.mass) * float(def.dmg) * a.swing_power
	if def.has("rush"):
		raw *= 1.0 + float(def.rush) * clampf((a.motion.vel - b.motion.vel).dot(Vector2.from_angle(a.motion.angle)) / 320.0, 0.0, 1.0)
	raw *= 1.0 + sim.rng.randf_range(-1.0, 1.0) * float(cb.spread)
	var how := How.HEAVY if a.swing_power > 1.0 else 0
	if sim.rng.randf() < float(cb.crit_chance):
		raw *= float(cb.crit)
		how |= How.CRIT
	var done := sim.damage(a, b, raw, from, float(def.get("pierce", 0.0)), how)
	if done <= 0.0:
		return
	if def.has("drain"):
		a.health = minf(a.health + done * float(def.drain), a.stats.max_health(a.mass))
	if def.has("knock"):
		b.motion.vel += (b.pos() - a.pos()).normalized() * float(def.knock) * minf(sim.world.sight_scale(a.mass), 1.7) * clampf(a.mass / b.mass, 0.25, 1.4)
	if def.has("slow"):
		sim._slow(b, float(def.slow), float(def.slow_s))
	if def.has("stun") and b.kind != SimCreature.Kind.BOSS:
		b.stun_until = maxf(b.stun_until, sim.time + float(def.stun) * (1.0 - b.stats.resist))
	for kind: String in ["bleed", "poison"]:
		if def.has(kind):
			var last := float(def[kind + "_s"])
			var dps := done * float(def[kind]) * (1.0 - b.stats.resist) / last
			if kind == "poison":
				Biology.poison(sim, b, done * float(def[kind]) / last, last, a.id)
				continue
			var old: Array = b.wounds.get(kind, [0.0, 0.0, 0])
			b.wounds[kind] = [maxf(dps, float(old[0])), sim.time + last, a.id]
	Biology.landed(sim, a, b, done)
	# Difese attive: aculei e spine restituiscono parte del danno a chi le tocca. Il danno restituito non ne genera altro.
	var back := b.stats.sector_reflect[StatsCalculator.sector_of((from - b.pos()).rotated(-b.motion.angle))]
	var spines := Biology.thorns(b)
	if (back > 0.02 or spines > 0.0) and b.alive:
		var hurt := minf(back * (float(cb.spike_reflect) * done + float(cb.spike_power) * b.stats.attack_power(b.mass)) + spines * done, a.stats.max_health(a.mass) * float(Catalog.genetics.thorns.cap))
		a.health -= hurt
		a.damagers[b.id] = [float((a.damagers.get(b.id, [0.0, sim.time]) as Array)[0]) + hurt, sim.time]
		sim.out.append({"t": "fx", "k": "hit", "id": a.id, "p": from, "v": snappedf(hurt, 0.1), "a": b.id})


## Ferite aperte e veleno: tolgono vita per qualche secondo dopo il colpo.
static func bleed(sim: SimWorld, c: SimCreature, dt: float) -> void:
	for kind: String in c.wounds.keys():
		var w: Array = c.wounds[kind]
		if sim.time > float(w[1]) or c.docked or c.ascend_at >= 0.0:
			c.wounds.erase(kind)
			continue
		var loss := float(w[0]) * dt
		c.health -= loss
		c.last_combat = sim.time
		c.wound_sum += loss
		var rec: Array = c.damagers.get(w[2], [0.0, sim.time])
		c.damagers[w[2]] = [float(rec[0]) + loss, sim.time]
		if (sim.tick_count + c.id) % 12 == 0 and c.wound_sum > 0.0:
			sim.out.append({"t": "fx", "k": "hit", "id": c.id, "p": c.pos(), "v": snappedf(c.wound_sum, 0.1), "a": w[2], "d": kind})
			c.wound_sum = 0.0
