class_name SimCreature
extends RefCounted
## Stato autorevole di un organismo nella simulazione.

enum Kind { PLAYER, BOT, FAUNA, BOSS }
const BOOSTS: PackedStringArray = ["magnet", "double", "turbo", "shield"]      ## potenziamenti a tempo, nell'ordine dei bit di rete
const MARK_GOLD := 16                      ## pesce d'oro
const MARK_RIVAL := 32                     ## rivale che cresce insieme a un giocatore
const SIGN_CHARGE := 64                    ## sta caricando un colpo potente
const SIGN_WOUND := 128                    ## perde vita per una ferita o un veleno
enum Flag { SPRINT = 1, ATTACK = 2, SURGE = 4, FORTIFY = 8, STUN = 16, PROTECTED = 32, DOCKED = 64, SLOWED = 128 }

var id := 0
var kind := Kind.BOT
var name := ""
var account := ""           ## id account per i giocatori, "" altrimenti
var party := ""
var level := 1
var blueprint: Dictionary = {}
var bp_version := 0
var upgrades := {}          ## gradi comprati con il DNA (vedi Upgrades); per gli abitanti del mondo, quelli dello stadio
var genes := PackedStringArray()      ## caratteri genetici permanenti della stirpe, uno per metamorfosi (vedi Genetics)
var clan := ""              ## stirpe: chi ha la stessa è un simile (vedi SimWorld.akin)
var folk := ""              ## animale vero a cui appartiene o somiglia (vedi Species)
var habitat := 0            ## mondo in cui vive: decide quali caratteri valgono
var grade := 1.0            ## scala del mondo
var stats: CreatureStats
var motion := Motion.State.new()
var mass := 10.0
var health := 100.0
var energy := 100.0
var alive := true

# Input corrente.
var dir := Vector2.ZERO
var want_sprint := false
var sprinting := false
var input_seq := 0

# Combattimento ed effetti (tempi in secondi di simulazione).
var cooldowns := {}
var contact_ready := 0.0
var attack_until := 0.0           ## finché dura il gesto del colpo
var trigger := Strikes.Trigger.new()
var charge_from := -1.0           ## da quando si sta caricando il colpo potente
var combo := 0
var combo_time := -100.0
var swing := ""                   ## tipo del colpo in corso
var swing_until := 0.0
var swing_power := 1.0
var swing_hits: Array[int] = []
var wounds := {}                  ## "bleed" / "poison" -> [danno al secondo, fino a, chi]
var wound_sum := 0.0
var fortify_until := 0.0
var surge_until := 0.0
var one_blow := 0                 ## chi l'ha abbattuto con un colpo solo (0 = nessuno)
var stun_until := 0.0
var slow_until := 0.0
var slow_amount := 0.0
var protect_until := 0.0
var boosts := {}                  ## potenziamento -> istante in cui finisce
var mark := 0                     ## segni visibili a tutti (MARK_*)
var limit := 0.0                  ## massa oltre la quale un concorrente quasi non cresce più
var rival_of := 0                 ## giocatore di cui è rivale: ne segue la crescita
var rival_ratio := 1.0
var last_combat := -100.0
var kin_told := -100.0            ## quando si è ricordato che un simile non si mangia
var last_activity := -100.0
var damagers := {}          ## id creatura -> [danno, tempo]
var cover := 0.0
var docked := false
var dock_progress := -1.0
var chamber := -1

# Ricompense e statistiche di vita (solo giocatori).
var born := 0.0
var counters := {}
var pending_dna := 0.0
var pending_xp := 0.0
var life := {}
var match_dna := 0.0
var recent_kills := {}      ## chiave vittima -> ultimo tempo
var visited := {}
var seen_biomes := {}
var path := Passage.empty()  ## cammino verso il mondo successivo (vedi Passage): appartiene alla sessione, non a questa vita
var last_tier := 0
var pace := 1.0             ## andatura dello stadio o del branco
var stride := 0.0           ## quanto si allunga la nuotata crescendo dentro lo stadio
var stride_from := 10.0
var ascend_at := -1.0       ## istante della metamorfosi; >= 0 mentre è in corso

var bio := Biology.State.new()       ## effetti del momento: luce, rifugi, compagni, territorio (vedi Biology)
var brain: AiBrain
var soul: Population.Soul     ## il suo posto nel mondo, se ne ha uno: ci torna quando nessuno lo guarda
var strand_at := -1.0        ## quando gli spetta il prossimo filamento di DNA (solo giocatori)
var strand_from := Vector2.INF
var landed := -100.0        ## quando è entrato nel mondo (solo giocatori)
var far := false            ## lontano da ogni giocatore: simulazione ridotta
var girth := 0.0            ## raggio che racchiude tutto il corpo, aggiornato a ogni tick
var hits := PackedVector2Array()      ## cerchi del corpo già ruotati e in scala, relativi alla posizione
var hits_tick := -1


func pos() -> Vector2:
	return motion.pos


## Stadio evolutivo del corpo: 0 microrganismo, 1 protopesce, 2 pesce.
func era() -> int:
	return int(blueprint.get("era", 0))


func radius() -> float:
	return stats.radius(mass)


## ready: statistiche già calcolate per lo stesso progetto (i membri di un branco le condividono).
func set_blueprint(d: Dictionary, ready: CreatureStats = null) -> void:
	blueprint = d
	clan = str(d.get("line", ""))
	if kind == Kind.PLAYER:
		folk = Species.like(d)
	stats = ready if ready else StatsCalculator.compute(d)
	stats.grade = grade
	Upgrades.apply(stats, upgrades, kind)
	Genetics.apply(stats, genes, habitat)
	bp_version = (bp_version + 1) % 256


## Massa che va o viene senza mangiare: la vita resta la stessa in proporzione.
func swell_by(gain: float) -> void:
	var cap := stats.max_health(mass)
	mass = maxf(mass + gain, 0.5)
	health *= stats.max_health(mass) / cap


func reset_life(time: float) -> void:
	born = time
	life = {"kills": 0, "food": 0, "dna": 0.0, "xp": 0.0, "max_mass": mass, "biomes": 0, "events": 0, "party_xp": 0.0, "party_food": 0}
	seen_biomes.clear()


func count(stat: String, amount: float = 1.0) -> void:
	if kind == Kind.PLAYER:
		counters[stat] = float(counters.get(stat, 0.0)) + amount


func count_max(stat: String, value: float) -> void:
	if kind == Kind.PLAYER:
		counters[stat] = maxf(float(counters.get(stat, 0.0)), value)


func base_mult() -> float:
	return pace * clampf(pow(mass / stride_from, stride), 0.35, 4.0)


func speed_mult(time: float) -> float:
	if docked or time < stun_until:
		return 0.0
	var m := base_mult()
	if time < float(boosts.get("turbo", 0.0)):
		m *= float(Catalog.boosts.turbo.speed)
	if time < slow_until:
		m *= 1.0 - slow_amount
	if time < fortify_until:
		m *= float(Catalog.abilities.fortify.speed)
	if time < surge_until:
		m *= float(Catalog.abilities.surge.speed)
	if cover > 0.3 and mass > stride_from * 12.0:
		m *= 0.72
	return m * bio.speed


func flags(time: float) -> int:
	var f := 0
	if sprinting: f |= Flag.SPRINT
	if time < attack_until: f |= Flag.ATTACK
	if time < surge_until: f |= Flag.SURGE
	if time < fortify_until: f |= Flag.FORTIFY
	if time < stun_until: f |= Flag.STUN
	if time < protect_until: f |= Flag.PROTECTED
	if docked: f |= Flag.DOCKED
	if time < slow_until: f |= Flag.SLOWED
	return f


func boosted(id: String, time: float) -> bool:
	return time < float(boosts.get(id, 0.0))


func boost_bits(time: float) -> int:
	var f := mark
	if not boosts.is_empty():
		for i in BOOSTS.size():
			if time < float(boosts.get(BOOSTS[i], 0.0)):
				f |= 1 << i
	if charge_from >= 0.0 and time - charge_from > 0.18:
		f |= SIGN_CHARGE
	if not wounds.is_empty():
		f |= SIGN_WOUND
	return f


## Riparo tra le alghe: accorcia la distanza a cui i predatori del gioco si accorgono di un piccolo.
## Vale solo per le loro decisioni: sullo schermo dei giocatori nessuno è mai nascosto.
func shelter() -> float:
	var small := clampf(0.25 + 0.55 * cover, 0.0, 0.8) if cover > 0.2 and mass < stride_from * 11.0 else 0.0
	return minf(small + float(stats.gene.get("camo", 0.0)) * bio.veiled, float(Catalog.genetics.camo.most)) if bio.veiled > 0.0 else small
