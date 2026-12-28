class_name Biology
extends RefCounted
## Il corpo nel suo ambiente: luce, nutrienti, rifugi, compagni e luoghi accendono o spengono gli effetti dei caratteri
## genetici che hanno una condizione. Tutto è deciso dal server e ricalcolato da capo a ogni controllo (4 volte al secondo),
## senza mai accumularsi sulle statistiche. Fotosintesi, assorbimento e parassitismo stanno qui; i numeri in data/genetics.json.

enum Sign { GLOW = 1, HIDDEN = 2, HOOKED = 4, TOXIC = 8, RAGE = 16, SIEVE = 32, HOME = 64, RUSH = 128 }      ## ciò che di questi effetti si vede dagli altri


class State:
	var cond := {}                             ## condizione -> quanto vale adesso, da 0 a 1
	var eco := PackedFloat32Array()            ## profilo del punto in cui si trova (WorldDef.Eco)
	var attack := 1.0                          ## moltiplicatori del momento, già dentro i limiti comuni
	var speed := 1.0
	var upkeep := 1.0
	var growth := 1.0
	var regen := 1.0
	var agility := 1.0
	var sight := 1.0
	var gather := 1.0
	var shell := 0.0                           ## parte di danno evitata
	var toil := 1.0                            ## energia spesa per muoversi
	var resist := 0.0                          ## resistenza in più del momento
	var light := 1.0
	var glow := 0.0                            ## resa della fotosintesi adesso
	var nut := 0.0                             ## nutrienti disciolti qui, 0-1
	var leaf := 0.0                            ## massa che può ancora prendere senza mangiare: la dà solo il cibo vero
	var still := 0.0                           ## da quanto sta quasi fermo in un rifugio
	var ambush_until := -1.0
	var ambush_next := 0.0
	var veiled := 0.0                          ## quanto si confonde con ciò che ha attorno
	var host := 0                              ## a chi è attaccato il parassita
	var host_until := 0.0
	var host_next := 0.0
	var home := Vector2.INF                    ## centro del territorio
	var home_next := 0.0
	var settle := 0.0
	var trail := PackedVector2Array()          ## dov'è passato, un punto ogni pochi secondi
	var trail_next := 0.0
	var known := {}                            ## appezzamento -> [quando ci è entrato, quando l'ha lasciato]
	var here := Vector2i.MAX
	var meals := PackedStringArray()           ## tipi degli ultimi bocconi
	var temp := -1.0                           ## temperatura a cui è abituato
	var stress := 0.0
	var hunted := -100.0                       ## ultimo colpo andato a segno
	var spite := {}                            ## chi ha già avvelenato, e quando
	var spite_at := -100.0
	var grip_next := 0.0
	var venom_at := -100.0
	var sieve := 0.0                           ## particelle che può ancora trattenere
	var sieved := 0.0                          ## quante ne trattiene al secondo, in media
	var aura := 0.0
	var aura_at := -100.0
	var signs := 0
	var allies := 0
	var told := 0


# --- a ogni controllo ambientale ------------------------------------------------

static func sense(sim: SimWorld, c: SimCreature, dt: float) -> void:
	var b := c.bio
	var st := c.stats
	var person := c.kind == SimCreature.Kind.PLAYER
	if not person and st.genes.is_empty() and st.light_energy <= 0.0:
		return
	var g: Dictionary = Catalog.genetics
	var p := c.pos()
	var world := sim.world
	b.eco = world.eco_at(p, c.cover)
	b.light = b.eco[WorldDef.Eco.LIGHT] * sim.events.visibility_at(p)
	var top := maxf(st.max_speed(c.mass) * c.base_mult(), 1.0)
	var pace := c.motion.vel.length() / top
	var fighting := sim.time - c.last_combat < float(g.light.combat_s)
	var cond := b.cond
	var open := float(b.eco[WorldDef.Eco.PELAGIC])
	cond["light"] = photo_curve(b.light)
	cond["dark"] = 1.0 - smoothstep(float(g.light.dark), float(g.light.dark) + 0.2, b.light)
	cond["bright"] = smoothstep(float(g.light.bright) - 0.05, float(g.light.bright) + 0.15, b.light)
	cond["veg"] = smoothstep(0.3, 0.7, b.eco[WorldDef.Eco.VEG])
	cond["bare"] = 1.0 - float(cond.veg)
	cond["benthic"] = smoothstep(0.35, 0.75, b.eco[WorldDef.Eco.BOTTOM])
	cond["pelagic"] = smoothstep(0.35, 0.75, open)
	cond["silt"] = smoothstep(0.1, 0.6, b.eco[WorldDef.Eco.SILT])
	var hard := world.clutter_at(p, c.radius())
	cond["clutter"] = maxf(hard, smoothstep(0.55, 0.9, b.eco[WorldDef.Eco.VEG]))
	if person:
		_weather(sim, c, dt)
	if st.needs.has("near") or st.needs.has("pack") or st.needs.has("herd") or st.needs.has("alone"):
		_company(sim, c)
	if st.needs.has("home") or st.needs.has("away"):
		_territory(sim, c, dt)
	if st.needs.has("migrating") or st.needs.has("fresh"):
		_journey(sim, c, top)
	if st.gene.has("ambush") or st.gene.has("camo"):
		_hide(sim, c, dt, pace, hard)
	if not st.when.is_empty():
		b.attack = Genetics.now(st, "attack", cond)
		b.speed = Genetics.now(st, "speed", cond)
		b.upkeep = Genetics.now(st, "upkeep", cond)
		b.growth = Genetics.now(st, "growth", cond)
		b.regen = Genetics.now(st, "regen", cond)
		b.agility = Genetics.now(st, "agility", cond)
		b.sight = 1.0 + Genetics.extra(st, "sight", cond)
		b.gather = 1.0 + Genetics.extra(st, "gather", cond)
		b.toil = 1.0 + Genetics.extra(st, "move_cost", cond)
		b.resist = Genetics.extra(st, "resist", cond)
	b.shell = Genetics.shell(st, cond)
	var emax := st.max_energy()
	if st.light_energy > 0.0 or float(st.gene.get("osmosis", 0.0)) > 0.0:
		var calm := float(g.light.rest) if pace < 0.15 else (float(g.light.sprint) if c.sprinting else lerpf(1.1, 0.85, clampf(pace, 0.0, 1.0)))
		if fighting:
			calm *= float(g.light.combat)
		var bulk := pow(maxf(c.mass / float(sim.rules.start), 1.0), -float(g.light.size_exponent))      # più superficie per massa: i piccoli rendono di più
		var hungry := float(g.light.starving) if c.energy < emax * 0.15 else 1.0
		if st.light_energy > 0.0:
			b.glow = float(cond.light) * calm
			c.energy = minf(c.energy + st.light_energy * b.glow * bulk * dt, emax)
			passive(c, st.light_mass, b.glow * bulk * hungry * dt)
		if st.gene.has("osmosis"):
			b.nut = sim.pastures.nutrients(p)
			if b.nut > float(g.nutrients.low):
				var got := sim.pastures.drink(p, float(g.nutrients.drink) * dt) / maxf(float(g.nutrients.drink) * dt, 0.0001) * smoothstep(float(g.nutrients.low), 0.6, b.nut) * calm
				c.energy = minf(c.energy + float(st.gene.osmosis) * got * bulk * dt, emax)
				passive(c, float(st.gene.get("osmosis_mass", 0.0)), got * bulk * hungry * dt)
	b.sieve = minf(b.sieve + dt * 2.6 * st.filter_rate * clampf(pace * 1.6, 0.35, 1.0), 4.0)      # l'acqua passa nel filtro nuotando
	b.sieved = lerpf(b.sieved, 0.0, clampf(dt * 0.35, 0.0, 1.0))
	if b.host > 0:
		_suck(sim, c, dt)
	b.signs = _signs(sim, c)
	if person and (sim.tick_count + c.id) % 10 < 5:
		_tell(sim, c)


## Resa della luce: quasi niente nelle zone buie, piena in quelle luminose, senza gradini.
static func photo_curve(light: float) -> float:
	return pow(clampf((light - 0.2) / 0.55, 0.0, 1.0), 1.3)


## Massa presa senza mangiare. Non supera mai una quota di quella guadagnata mangiando davvero: fermi non si arriva da nessuna parte.
static func passive(c: SimCreature, strength: float, k: float) -> void:
	var gain := minf(strength * float(Catalog.genetics.passive.rate) * k * c.mass, c.bio.leaf)
	if gain <= 0.0:
		return
	c.bio.leaf -= gain
	c.swell_by(gain)


## Dopo un pasto vero: la parte di crescita che luce e nutrienti potranno aggiungere.
static func fed(c: SimCreature, gain: float) -> void:
	var strength := c.stats.light_mass + c.stats.vent_mass + float(c.stats.gene.get("osmosis_mass", 0.0))
	if strength > 0.0 and gain > 0.0:
		var ps: Dictionary = Catalog.genetics.passive
		c.bio.leaf = minf(c.bio.leaf + gain * minf(strength / 0.05 * float(ps.share), float(ps.share_most)), c.mass * float(ps.most))


## Chi arriva in acque molto più calde o più fredde consuma di più finché non si abitua.
static func _weather(sim: SimWorld, c: SimCreature, dt: float) -> void:
	var b := c.bio
	var s: Dictionary = Catalog.genetics.stress
	var now := maxf(b.eco[WorldDef.Eco.TEMP], sim.world.vent_heat(c.pos()))
	if b.temp < 0.0:
		b.temp = now
	b.temp = lerpf(b.temp, now, 1.0 - exp(-dt / float(s.settle_s)))
	b.stress = clampf((absf(now - b.temp) - float(s.least)) / 0.5, 0.0, 1.0) * (1.0 - float(c.stats.gene.get("env", 0.0)))
	b.cond["bad"] = clampf(maxf(absf(now - b.temp) / 0.45 - 0.2, float(Catalog.biomes[sim.world.biome_at(c.pos())].hazard) * 0.7), 0.0, 1.0)


## Compagni vicini: quelli del gruppo, oppure chi ha lo stesso carattere sociale e non ha appena litigato con lui.
static func _company(sim: SimWorld, c: SimCreature) -> void:
	var s: Dictionary = Catalog.genetics.social
	var reach := float(s.range) * sim.world.view
	var n := 0
	var hunting := 0
	for o: SimCreature in sim.grid.query(c.pos(), reach):
		if o == c or not o.alive or o.docked or o.pos().distance_squared_to(c.pos()) > reach * reach or not friendly(sim, c, o):
			continue
		n += 1
		if sim.time - o.bio.hunted < float(s.hunt_s):
			hunting += 1
	var b := c.bio
	var full := func(k: int) -> float: return minf(float(s.bonus) + (1.0 - float(s.bonus)) / (float(s.full) - 1.0) * (k - 1), 1.0) if k > 0 else 0.0
	b.allies = n
	b.cond["near"] = 1.0 if n > 0 else 0.0
	b.cond["herd"] = full.call(n)
	b.cond["pack"] = full.call(hunting) if sim.time - b.hunted < float(s.hunt_s) * 2.0 or hunting > 0 else 0.0
	b.cond["alone"] = 0.0 if n > 0 else 1.0


static func friendly(sim: SimWorld, a: SimCreature, b: SimCreature) -> bool:
	if a.party != "" and a.party == b.party:
		return true
	if not a.stats.genes.has(a.stats.social) or not b.stats.genes.has(a.stats.social):
		return false
	var grudge := float(Catalog.genetics.social.grudge_s)
	return not (a.damagers.has(b.id) and sim.time - float(a.damagers[b.id][1]) < grudge) and not (b.damagers.has(a.id) and sim.time - float(b.damagers[a.id][1]) < grudge)


## Territorio: un luogo naturale in cui si è rimasti per un po'. Uno solo, e non si sposta a piacere.
static func _territory(sim: SimWorld, c: SimCreature, dt: float) -> void:
	var b := c.bio
	var h: Dictionary = Catalog.genetics.home
	var r := float(h.radius) * sim.world.view
	var inside := b.home != Vector2.INF and c.pos().distance_squared_to(b.home) < r * r
	if not inside and sim.time >= b.home_next:
		var place := sim.pastures.landmark(c.pos())
		b.settle = b.settle + dt if place != Vector2.INF else 0.0
		if b.settle >= float(h.settle_s):
			b.home = place
			b.home_next = sim.time + float(h.move_s)
			b.settle = 0.0
			inside = true
	b.cond["home"] = 1.0 if inside else 0.0
	b.cond["away"] = 0.0 if inside else 1.0


## Migrare vuol dire andare lontano davvero: conta quanto ci si è spostati in linea retta negli ultimi venti secondi.
static func _journey(sim: SimWorld, c: SimCreature, top: float) -> void:
	var b := c.bio
	var m: Dictionary = Catalog.genetics.migration
	var plot := sim.pastures.plot_of(c.pos())
	if plot != b.here:
		if b.known.has(b.here):
			b.known[b.here][1] = sim.time
		b.here = plot
		var was: Array = b.known.get(plot, [])
		if was.is_empty() or sim.time - float(was[1]) > float(m.back_s):
			b.known[plot] = [sim.time, sim.time]
			if b.known.size() > 48:
				b.known.erase(b.known.keys()[0])
	if sim.time >= b.trail_next:
		b.trail_next = sim.time + float(m.every_s)
		b.trail.append(c.pos())
		if b.trail.size() > int(m.keep):
			b.trail.remove_at(0)
	var far := 0.0
	if b.trail.size() >= 3:
		far = c.pos().distance_to(b.trail[0]) / maxf(top * float(m.every_s) * b.trail.size() * float(m.span), 1.0)
	b.cond["migrating"] = smoothstep(0.75, 1.0, far) if b.trail.size() >= 5 else 0.0
	var since: Array = b.known.get(plot, [-1000.0, 0.0])
	b.cond["fresh"] = 1.0 - smoothstep(40.0, 60.0, sim.time - float(since[0]))


## Agguato e mimetismo: serve un rifugio vero, tra le piante o contro uno scoglio, e bisogna starci quasi fermi.
static func _hide(sim: SimWorld, c: SimCreature, dt: float, pace: float, hard: float) -> void:
	var b := c.bio
	var a: Dictionary = Catalog.genetics.ambush
	var hidden := c.cover >= float(a.cover) or hard > 0.6
	b.veiled = maxf(maxf(c.cover, 0.7 * hard), 0.45 * float(b.cond.veg)) if c.stats.gene.has("camo") else 0.0
	if hidden and pace <= float(a.slow):
		b.still += dt
	else:
		b.still = 0.0
	if b.still >= float(a.still_s) and sim.time >= b.ambush_next:
		b.ambush_until = sim.time + float(a.keep_s)      # resta pronto ancora un istante dopo essere scattato fuori


static func ambushing(sim: SimWorld, c: SimCreature) -> bool:
	return sim.time < c.bio.ambush_until


# --- colpi ----------------------------------------------------------------------

## Quanto pesa un colpo in questo momento, contro questo avversario. Tutto dentro il limite comune dell'attacco.
static func strike(sim: SimWorld, a: SimCreature, b: SimCreature) -> float:
	var st := a.stats
	if st.genes.is_empty():
		return 1.0
	var more := 1.0
	if st.gene.has("kin_attack") and kin(a, b):
		more *= 1.0 + float(st.gene.kin_attack)
	if ambushing(sim, a):
		more *= 1.0 + float(st.gene.get("ambush", 0.0)) + float(st.gene.get("cover_hit", 0.0))
	return a.bio.attack if more == 1.0 else Genetics.now(st, "attack", a.bio.cond, more)


## Difese ordinarie ignorate dai caratteri dell'attaccante. Scudi e invulnerabilità non c'entrano: quelli reggono sempre.
static func pierce(a: SimCreature) -> float:
	return float(a.stats.gene.get("pierce", 0.0))


## Stesso gruppo biologico: qui coincide con la razza (approssimazione dichiarata: vale allo stesso modo per giocatori e abitanti).
static func kin(a: SimCreature, b: SimCreature) -> bool:
	return str(a.blueprint.get("diet", "")) == str(b.blueprint.get("diet", "-"))


## Dopo un colpo andato a segno: done è il danno vero.
static func landed(sim: SimWorld, a: SimCreature, b: SimCreature, done: float) -> void:
	var g: Dictionary = Catalog.genetics
	a.bio.hunted = sim.time
	if ambushing(sim, a):
		a.bio.ambush_until = -1.0
		a.bio.ambush_next = sim.time + float(g.ambush.rest_s)
		a.bio.still = 0.0
		sim.out.append({"t": "fx", "k": "gene", "id": a.id, "p": b.pos(), "g": "ambush"})
	var ga := a.stats.gene
	if ga.has("venom"):
		poison(sim, b, done * float(ga.venom) / float(g.venom.last_s), float(g.venom.last_s), a.id)
		a.bio.venom_at = sim.time
	if ga.has("constrict") and sim.time >= a.bio.grip_next and b.mass > a.mass * 0.15 and b.kind != SimCreature.Kind.BOSS:
		a.bio.grip_next = sim.time + float(g.constrict.rest_s)
		sim._slow(b, float(ga.constrict), float(g.constrict.last_s))
	if ga.has("parasite") and sim.time >= a.bio.host_next and a.bio.host == 0 and hostable(sim, a, b):
		a.bio.host = b.id
		a.bio.host_until = sim.time + float(g.parasite.last_s)
		a.bio.host_next = sim.time + float(g.parasite.rest_s)
		sim.out.append({"t": "fx", "k": "gene", "id": a.id, "p": b.pos(), "g": "host"})
	var gb := b.stats.gene
	if gb.has("spite") and sim.time - float(b.bio.spite.get(a.id, -100.0)) > float(g.spite.rest_s):
		if b.bio.spite.size() > 24:
			b.bio.spite.clear()
		b.bio.spite[a.id] = sim.time
		b.bio.spite_at = sim.time
		var most := a.stats.max_health(a.mass) * 0.06
		poison(sim, a, minf(done * float(gb.spite), most) / float(g.spite.last_s), float(g.spite.last_s), b.id)


## Veleno: una ferita sola per volta, la più forte. Non si somma mai a sé stessa.
static func poison(sim: SimWorld, c: SimCreature, dps: float, last: float, by: int) -> void:
	var tough := clampf(c.stats.resist + c.bio.resist + float(c.stats.gene.get("tough", 0.0)), 0.0, 0.85)
	var old: Array = c.wounds.get("poison", [0.0, 0.0, 0])
	var now := dps * (1.0 - tough)
	if sim.time > float(old[1]) or now >= float(old[0]):
		c.wounds["poison"] = [now, sim.time + last, by]
	else:
		c.wounds["poison"] = [old[0], maxf(float(old[1]), sim.time + last * 0.5), old[2]]


## Parte di danno restituita da aculei e tegumento a chi lo tocca, oltre alle parti montate.
static func thorns(b: SimCreature) -> float:
	return float(b.stats.gene.get("thorns", 0.0))


## Chi inghiotte una preda velenosa se ne accorge.
static func swallowed(sim: SimWorld, a: SimCreature, b: SimCreature) -> void:
	if b.stats.gene.has("spite"):
		var s: Dictionary = Catalog.genetics.spite
		poison(sim, a, a.stats.max_health(a.mass) * float(s.swallowed) / float(s.last_s), float(s.last_s), b.id)


# --- parassita --------------------------------------------------------------------

static func hostable(sim: SimWorld, c: SimCreature, host: SimCreature) -> bool:
	return host.alive and not host.docked and sim.hostile(c, host) and host.mass >= c.mass * float(Catalog.genetics.parasite.ratio) \
		and not host.boosted("shield", sim.time) and sim.time >= host.fortify_until and host.kind != SimCreature.Kind.BOSS


## Finché resta a contatto con l'ospite gli prende poco alla volta vita, energia e massa: ciò che guadagna lo perde l'altro.
static func _suck(sim: SimWorld, c: SimCreature, dt: float) -> void:
	var b := c.bio
	var pz: Dictionary = Catalog.genetics.parasite
	var host: SimCreature = sim.creatures.get(b.host)
	var ok := host != null and sim.time < b.host_until and hostable(sim, c, host) and sim.time >= c.stun_until \
		and host.health > host.stats.max_health(host.mass) * float(pz.floor) \
		and sim.nearest(sim.mouth_of(c), host).z < c.radius() * float(pz.gap) + 14.0
	if not ok:
		b.host = 0
		return
	var part := float(c.stats.gene.parasite)
	host.health -= host.stats.max_health(host.mass) * float(pz.health) * part * dt
	host.energy = maxf(host.energy - float(pz.drain) * part * dt, 0.0)
	host.last_combat = sim.time
	c.last_combat = sim.time
	c.last_activity = sim.time
	var rec: Array = host.damagers.get(c.id, [0.0, sim.time])
	host.damagers[c.id] = [float(rec[0]) + 0.01, sim.time]
	c.energy = minf(c.energy + float(pz.energy) * part * dt, c.stats.max_energy())
	var taken := minf(minf(host.mass * float(pz.mass), c.mass * float(pz.meal)) * part * dt, maxf(host.mass - float(sim.rules.start), 0.0))
	if taken > 0.0:
		host.swell_by(-taken)
		c.swell_by(taken)


# --- pasti ------------------------------------------------------------------------

## Quanto rende un boccone a questo corpo, oltre alla bocca: gusti ereditati, varietà, parentela con la carcassa.
static func savour(c: SimCreature, type: int, food: Dictionary, origin: String = "") -> float:
	var st := c.stats
	if st.genes.is_empty() or food.kind in ["any", "boost"]:
		return 1.0
	var k := float(st.taste[type]) if type < st.taste.size() else 1.0
	if food.kind == "meat" and st.gene.has("kin_food"):
		k *= 1.0 + float(st.gene.kin_food if origin != "" and origin == str(c.blueprint.get("diet", "")) else st.gene.get("other_prey", 0.0))
	if food.kind == "plant" and st.when.has("plant"):
		k *= 1.0 + Genetics.extra(st, "plant", c.bio.cond)
	k *= variety(c)
	return _bounded(k)


static func _bounded(k: float) -> float:
	var lim: Array = Catalog.genetics.limits.taste
	return clampf(k, float(lim[0]), float(lim[1]))


## Quanto rende una preda intera, inghiottita viva.
static func prey_yield(c: SimCreature, prey: SimCreature) -> float:
	var st := c.stats
	if st.genes.is_empty():
		return 1.0
	var k := 1.0 + float(st.prey)
	if st.gene.has("kin_food"):
		k *= 1.0 + float(st.gene.kin_food if kin(c, prey) else st.gene.get("other_prey", 0.0))
	if prey.mass * 12.0 > c.mass:
		k *= 1.0 + float(st.gene.get("big_prey", 0.0))
	return _bounded(k * variety(c))


## Dieta varia: conta solo ciò che si è mangiato davvero negli ultimi bocconi.
static func variety(c: SimCreature) -> float:
	var way := varied(c)
	return 1.0 + float(c.stats.gene.get("vary", 0.0)) if way > 0 else (1.0 + float(c.stats.gene.get("repeat", 0.0)) if way < 0 else 1.0)


## 1 = varia, -1 = sempre la stessa cosa, 0 = troppo poco per dirlo.
static func varied(c: SimCreature) -> int:
	var m := c.bio.meals
	var same := int(Catalog.genetics.variety.same)
	if m.size() < same:
		return 0
	var last := m.slice(-same)
	if last.count(last[0]) == same:
		return -1
	return 1


static func remember_meal(c: SimCreature, kind: String, amount: float) -> void:
	if c.stats.gene.has("vary") and kind in ["plant", "meat", "detritus"] and amount >= float(Catalog.genetics.variety.least):
		c.bio.meals.append(kind)
		if c.bio.meals.size() > int(Catalog.genetics.variety.keep):
			c.bio.meals.remove_at(0)


# --- ciò che si vede e si racconta ----------------------------------------------------

static func _signs(sim: SimWorld, c: SimCreature) -> int:
	var b := c.bio
	var f := 0
	if b.glow > 0.35: f |= Sign.GLOW
	if b.veiled > 0.3: f |= Sign.HIDDEN
	if b.host > 0: f |= Sign.HOOKED
	if sim.time - maxf(b.spite_at, b.venom_at) < 1.5: f |= Sign.TOXIC
	if float(b.cond.get("pack", 0.0)) > 0.0: f |= Sign.RAGE
	if b.sieved > 0.4 or b.nut > 0.3: f |= Sign.SIEVE
	if float(b.cond.get("home", 0.0)) > 0.0: f |= Sign.HOME
	if float(b.cond.get("migrating", 0.0)) > 0.5: f |= Sign.RUSH
	return f


## Al giocatore arrivano le condizioni che riguardano il suo corpo, solo quando cambiano.
static func _tell(sim: SimWorld, c: SimCreature) -> void:
	var b := c.bio
	var st := c.stats
	var now := {}
	for id in st.genes:
		match str(Genetics.def(id).get("hud", "")):
			"photo": pass
			"osmosis": now["osmosis"] = b.nut
			"ambush": now["ambush"] = 1.0 if ambushing(sim, c) else (-clampf((b.ambush_next - sim.time) / float(Catalog.genetics.ambush.rest_s), 0.0, 1.0) if sim.time < b.ambush_next else clampf(b.still / float(Catalog.genetics.ambush.still_s), 0.0, 0.9))
			"camo": now["camo"] = b.veiled
			"host": now["host"] = 1.0 if b.host > 0 else (-clampf((b.host_next - sim.time) / float(Catalog.genetics.parasite.rest_s), 0.0, 1.0) if sim.time < b.host_next else 0.5)
			"filter": now["filter"] = clampf(b.sieved, 0.0, 1.0)
			"home": now["home"] = 1.0 if float(b.cond.get("home", 0.0)) > 0.0 else (-1.0 if b.home != Vector2.INF else clampf(b.settle / float(Catalog.genetics.home.settle_s), 0.0, 0.9))
			"variety": now["variety"] = float(varied(c))
			"spite": now["spite"] = 1.0 if sim.time - b.spite_at < 3.0 else 0.0
			"venom": now["venom"] = 1.0 if sim.time - b.venom_at < 3.0 else 0.0
			"": pass
			var cond: now[cond] = float(b.cond.get(cond, 0.0))
	if st.light_energy > 0.0:
		now["photo"] = float(b.cond.light)
	if b.stress > 0.05:
		now["stress"] = b.stress
	for k: String in now:
		now[k] = snappedf(now[k], 0.05)
	var when := {}                       # condizioni che riguardano i suoi caratteri: servono a dire quali effetti sono accesi
	for need: String in st.needs:
		when[need] = snappedf(float(b.cond.get(need, 0.0)), 0.1)
	var nose := _nose(sim, c)
	var data := {"t": "bio", "id": c.id, "c": now, "w": when, "l": snappedf(b.light, 0.05), "ag": snappedf(b.agility, 0.01), "si": snappedf(b.sight, 0.01), "n": b.allies}
	if nose != Vector3.INF:
		data["sm"] = [roundi(nose.x), roundi(nose.y), int(nose.z)]
	if b.home != Vector2.INF:
		data["hm"] = [roundi(b.home.x), roundi(b.home.y)]
	var print := hash(data)
	if print != b.told:
		b.told = print
		sim.out.append(data)


## Fiuto: la carcassa o la zona ricca di piante più vicina, oltre ciò che si vede. z: 0 carcassa, 1 piante.
static func _nose(sim: SimWorld, c: SimCreature) -> Vector3:
	var most := float(Catalog.genetics.limits.scent)
	var half := sim.world.view_half(c.mass)
	if c.stats.gene.has("scent_carcass"):
		var at := sim.carcasses.nearest(c.pos(), half * 2.0 * (1.0 + minf(float(c.stats.gene.scent_carcass), most)))
		if at != Vector2.INF and at.distance_to(c.pos()) > half * 0.5:
			return Vector3(at.x, at.y, 0.0)
	if c.stats.gene.has("scent_plant"):
		var at := sim.pastures.greenest(c.pos(), half * 2.0 * (1.0 + minf(float(c.stats.gene.scent_plant), most)))
		if at != Vector2.INF and at.distance_to(c.pos()) > half * 0.5:
			return Vector3(at.x, at.y, 1.0)
	return Vector3.INF
