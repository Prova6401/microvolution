class_name TestKit
extends RefCounted
## Aiuti comuni alle prove con finestra.

## Rende il profilo di prova un veterano e gli dà un corpo adatto allo stadio. Restituisce "" oppure l'errore.
static func veteran(stage: int, build: String = "hunter", seed_value: int = 77) -> String:
	var d := AccountManager.local.d
	d.xp = 400000
	d.stats["max_mass"] = 200000.0
	d.stats["world"] = 4.0
	d.owned = Catalog.parts.keys()
	AccountManager.refresh()
	var bp := CreatureGenerator.random(seed_value + stage, 40, build, {}, stage)
	bp.name = "Primordia"
	if AccountManager.line() != "":      # una forma in più dell'essere in uso, non un altro essere
		bp.line = AccountManager.line()
		bp.id = AccountManager.form_for(stage).get("id", bp.id)
	var res: Dictionary = await AccountManager.save_creature(bp, true)
	if res.has("error"):
		return str(res.error)
	return await inherit(stage)


## Genoma come si salva: {"1": carattere, …}.
static func genome(genes: PackedStringArray) -> Dictionary:
	var out := {}
	for id in genes:
		out[str(int(Genetics.def(id).step))] = id
	return out


## Sceglie, uno dopo l'altro, i caratteri che mancano all'essere in uso per vivere in un mondo. prefer: quelli voluti.
static func inherit(stage: int, prefer: PackedStringArray = []) -> String:
	var line := AccountManager.line()
	for step in AccountManager.missing_traits(stage, line):
		var pool := Genetics.options(str(AccountManager.profile.races.get(line, "herb")), step)
		var id := pool[0]
		for want in prefer:
			if pool.has(want):
				id = want
		var res: Dictionary = await AccountManager.choose_trait(line, step, id)
		if res.has("error"):
			return res.error
	return ""


## Tutto ciò che serve per passare al mondo successivo, tranne la taglia. leave: quante sfide lasciare da superare.
static func travelled(c: SimCreature, world: WorldDef, leave: int = 0) -> void:
	for id: String in world.regions():
		c.path.b[id] = true
	var path: Dictionary = Catalog.stage(world.stage).path
	c.path.z = maxi(int(c.path.z), int(path.zones))
	c.path.g = int(path.games) - leave


## La direzione voluta, girando attorno agli scogli come farebbe chiunque li veda.
static func around_rocks(sim: SimWorld, c: SimCreature, dir: Vector2) -> Vector2:
	var best := dir
	for i in 7:
		var way := dir.rotated((1 if i % 2 == 0 else -1) * (i + 1) / 2 * 0.45)
		var free := true
		for r in sim.world.rocks_near(c.pos()):
			var rel: Vector2 = sim.world.rocks[r].pos - c.pos()
			var reach: float = float(sim.world.rocks[r].r) + c.radius() + 14.0
			var ahead := rel.dot(way)
			if ahead > 0.0 and rel.length() < reach + c.radius() * 2.0 + 160.0 and absf(rel.cross(way)) < reach:
				free = false
				break
		if free:
			return way
		best = way
	return best
