class_name Upgrades
extends RefCounted
## Potenziamenti comprati con il DNA: ogni famiglia di parti ha un grado, senza un tetto fisso ma mai oltre il livello
## dell'account. Il costo di ogni grado cresce, l'effetto vale per tutte le forme e in tutti i mondi.
## Stesse formule in backend/src/rules.js.

const TRACKS: PackedStringArray = ["attack", "health", "armor", "speed", "sight", "feeding", "energy"]
const ICONS := {"attack": "ab_bite", "health": "heart", "armor": "defense", "speed": "propulsion", "sight": "eye", "feeding": "mouth", "energy": "energy"}


static func track_of(category: String) -> String:
	for t in TRACKS:
		if (Catalog.balance.upgrades.tracks[t].cats as Array).has(category):
			return t
	return ""


## Costo del grado n (per passare da n - 1 a n).
static func cost(n: int) -> int:
	var u: Dictionary = Catalog.balance.upgrades
	return roundi(float(u.cost_base) * n * pow(float(u.cost_growth), n - 1))


## C'è almeno un grado alla portata, per DNA e per livello?
static func ready(have: Dictionary, level: int, dna: int) -> bool:
	for t in TRACKS:
		if affordable(int(have.get(t, 0)), mini(level, int(have.get(t, 0)) + 1), dna) > 0:
			return true
	return false


## Quanti gradi si possono comprare con questo DNA partendo da from, senza superare il livello.
static func affordable(from: int, level: int, dna: int) -> int:
	var n := 0
	while from + n < level and dna >= cost(from + n + 1):
		n += 1
		dna -= cost(from + n)
	return n


## Moltiplicatore dato da un grado. Attacco e vita salgono sempre dello stesso passo: +100% al grado 50.
static func gain(track: String, n: int) -> float:
	var t: Dictionary = Catalog.balance.upgrades.tracks[track]
	return 1.0 + float(t.k) * (float(n) if t.curve == "line" else log(1.0 + n / float(Catalog.balance.upgrades.soft)))


## Gradi ripuliti: solo numeri interi possibili per quel livello.
static func clean(raw: Variant, level: int) -> Dictionary:
	var out := {}
	if raw is Dictionary:
		for t in TRACKS:
			var v: Variant = raw.get(t, 0)
			if (v is float or v is int) and is_finite(v) and int(v) > 0:
				out[t] = clampi(int(v), 1, maxi(level, 1))
	return out


## Applica i gradi alle statistiche appena calcolate, una volta sola. kind: chi non è un giocatore colpisce meno forte.
static func apply(st: CreatureStats, ups: Dictionary, kind: SimCreature.Kind = SimCreature.Kind.PLAYER) -> void:
	if st.raised:
		return
	st.raised = true
	match kind:
		SimCreature.Kind.BOT: st.damage *= Catalog.num("combat/bot_damage")
		SimCreature.Kind.FAUNA: st.damage *= Catalog.num("combat/fauna_damage")
		SimCreature.Kind.BOSS: st.damage *= Catalog.num("combat/boss_damage")
	if ups.is_empty():
		return
	var k := func(t: String) -> float: return gain(t, int(ups.get(t, 0)))
	st.damage *= k.call("attack")
	st.health *= k.call("health")
	st.armor *= k.call("armor")
	var quick: float = k.call("speed")
	st.speed *= quick
	st.accel *= quick
	st.agility *= sqrt(quick)
	st.sight += k.call("sight") - 1.0
	st.sense *= k.call("sight")
	st.meal *= k.call("feeding")
	st.energy *= k.call("energy")
	st.regen *= k.call("energy")


## Gradi degli abitanti di un mondo: chi arriva senza essersi potenziato li trova più forti di lui.
static func wild(stage: int) -> Dictionary:
	var list: Array = Catalog.balance.upgrades.wild
	var n := int(list[clampi(stage, 0, list.size() - 1)])
	return {} if n <= 0 else {"attack": n, "health": n, "armor": n / 2}
