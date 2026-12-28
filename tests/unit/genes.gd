extends Node
## Prove della 0.8: caratteri genetici, ambiente, carcasse, nutrienti, filtrazione, massa tra giocatori, bot e rete.
## Stesse regole di unit.gd: ogni funzione g_* è un gruppo. Argomenti: nomi dei gruppi, oppure part=1/3.

var passed := 0
var failed := 0
var group := ""


func ok(text: String, cond: bool, info: Variant = "") -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL %s: %s  %s" % [group, text, info])


func _ready() -> void:
	LocalAccount.testing_path = "user://test_genes_profile_%d.json" % OS.get_process_id()
	var wanted := OS.get_cmdline_user_args()
	var names := get_method_list().map(func(m: Dictionary) -> String: return m.name).filter(func(n: String) -> bool: return n.begins_with("g_"))
	if wanted.size() == 1 and wanted[0].begins_with("part="):
		var cut := wanted[0].substr(5).split("/")
		wanted = PackedStringArray(range(names.size()).filter(func(i: int) -> bool: return i % int(cut[1]) == int(cut[0]) - 1).map(func(i: int) -> String: return names[i]))
	for n: String in names:
		if not wanted.is_empty() and not wanted.has(n):
			continue
		group = n.substr(2)
		var before := failed
		var t := Time.get_ticks_msec()
		var finished: Variant = await call(n)
		ok("gruppo completato", finished == true)
		print("%s %s (%d ms)" % ["PASS" if failed == before else "FAIL", group, Time.get_ticks_msec() - t])
	for p: String in [LocalAccount.testing_path, LocalAccount.testing_path + ".bak"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	print("GENES: %d verifiche, %d fallite" % [passed + failed, failed])
	get_tree().quit(1 if failed else 0)


# --- attrezzi -----------------------------------------------------------------

func _sim(stage: int, extra: Dictionary = {}) -> SimWorld:
	var cfg := {"seed": 7, "stage": stage, "bots": 0, "fauna": 0, "food": 0, "events": false}
	cfg.merge(extra, true)
	return SimWorld.new(cfg)


func _run(sim: SimWorld, seconds: float, each: Callable = Callable()) -> Array:
	var events := []
	for i in roundi(seconds * 20.0):
		if each.is_valid():
			each.call()
		sim.tick(0.05)
		events.append_array(sim.out)
		sim.out.clear()
		sim.foods.flush()
	return events


func _body(diet: String, stage: int) -> Dictionary:
	var bp := Blueprint.recast(Blueprint.default_creature("Prova", diet), stage)
	bp.diet = diet
	return Blueprint.sanitize(bp)


## Un giocatore senza protezione iniziale.
func _one(sim: SimWorld, diet: String, genes: Array = [], mass: float = -1.0, spec: String = "none") -> SimCreature:
	var bp := _body(diet, sim.world.stage)
	bp.spec = spec
	var c := sim.add_player("p%d" % sim.creatures.size(), "P", bp, 30, "", mass, {}, PackedStringArray(genes))
	c.protect_until = 0.0
	c.motion.vel = Vector2.ZERO
	return c


func _dummy(sim: SimWorld, diet: String, mass: float, p: Vector2, kind := SimCreature.Kind.BOT, genes: Array = []) -> SimCreature:
	var o := sim.spawn_custom(_body(diet, sim.world.stage), mass, p, kind, AiBrain.Mode.DUMMY)
	o.genes = PackedStringArray(genes)
	o.set_blueprint(o.blueprint)
	o.health = o.stats.max_health(mass)
	o.protect_until = 0.0
	return o


## Il punto aperto del mondo dove una funzione vale di più (o di meno).
func _where(sim: SimWorld, value: Callable, tries: int = 1500) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var best := -INF
	var out := Vector2.ZERO
	for i in tries:
		var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * sim.world.radius * 0.9
		if not sim.world.is_open(p, 120.0):
			continue
		var v: float = value.call(p)
		if v > best:
			best = v
			out = p
	return out


func _eco(sim: SimWorld, i: int) -> Callable:
	return func(p: Vector2) -> float: return sim.world.eco_at(p)[i]


## Mette una creatura in un punto e lascia che senta l'ambiente.
func _place(sim: SimWorld, c: SimCreature, p: Vector2) -> void:
	c.motion.pos = p
	c.motion.vel = Vector2.ZERO
	sim.grid.move(c) if sim.grid.has_method("move") else null
	_run(sim, 0.6, func() -> void:
		c.motion.pos = p
		c.motion.vel = Vector2.ZERO)


func _front(c: SimCreature, o: SimCreature, gap: float = 0.6) -> void:
	o.motion.pos = c.pos() + Vector2.from_angle(c.motion.angle) * (c.radius() * (1.0 + gap) + o.radius())
	o.motion.vel = Vector2.ZERO


# --- catalogo e regole --------------------------------------------------------

func g_catalog() -> bool:
	ok("quarantotto caratteri", Genetics.ids().size() == 48, Genetics.ids().size())
	var fx: Dictionary = Catalog.genetics.effects
	var cond: Dictionary = Catalog.genetics.conditions
	for diet: String in ["herb", "omni", "carn"]:
		for step in range(1, 5):
			ok("quattro alternative per razza e passaggio", Genetics.options(diet, step).size() == 4, [diet, step])
	for id in Genetics.ids():
		var t := Genetics.def(id)
		ok("effetti conosciuti: " + id, (t.fx as Array).all(func(f: Array) -> bool: return fx.has(f[0]) and (f.size() < 3 or cond.has(f[2]))))
		ok("almeno un vantaggio e uno svantaggio: " + id, id == "omni_benthic" or (t.fx as Array).any(func(f: Array) -> bool: return Genetics.helps(f)) and (t.fx as Array).any(func(f: Array) -> bool: return not Genetics.helps(f)))
		for lang: String in ["it", "en"]:
			TranslationServer.set_locale(lang)
			for text: String in [Genetics.title(id), Genetics.about(id), Genetics.play(id)]:
				ok("testo in %s: %s" % [lang, id], text != "" and not text.begins_with("GENE_"), text)
			for f: Array in t.fx:
				ok("effetto in parole in %s: %s" % [lang, id], not Genetics.words(f).contains("GFX_") and not Genetics.words(f).contains("GIF_"), Genetics.words(f))
		ok("icona: " + id, ResourceLoader.exists("res://assets/icons/ui/%s.svg" % Genetics.icon(id)))
		ok("ruolo: " + id, str(t.get("role", "")) != "")
	return true


func g_rules() -> bool:
	for diet: String in ["herb", "omni", "carn"]:
		for id in Genetics.ids():
			var step := int(Genetics.def(id).step)
			var have := {}
			for s in range(1, step):
				have[str(s)] = Genetics.options(diet, s)[0]
			var err := Genetics.refuse(have, diet, step, id, 4)
			ok("solo la propria razza", (err == "") == (Genetics.def(id).diet == diet), [diet, id, err])
	ok("non prima di averci messo piede", Genetics.refuse({}, "herb", 1, "herb_colonial", 0) == "ERR_GENE_EARLY")
	ok("niente salti", Genetics.refuse({}, "herb", 2, "herb_grazer", 4) == "ERR_GENE_ORDER")
	ok("non si cambia idea", Genetics.refuse({"1": "herb_colonial"}, "herb", 1, "herb_mucilage", 4) == "ERR_GENE_CHOSEN")
	ok("passaggio sbagliato", Genetics.refuse({"1": "herb_colonial"}, "herb", 2, "herb_mucilage", 4) == "ERR_GENE")
	ok("carattere inventato", Genetics.refuse({}, "herb", 1, "herb_drago", 4) == "ERR_GENE")
	ok("ripulito", Genetics.clean({"1": "herb_colonial", "2": "carn_pursuer", "3": 5, "9": "x"}, "herb") == {"1": "herb_colonial"})
	ok("mai oltre il mondo raggiunto", Genetics.clean({"1": "herb_colonial", "2": "herb_grazer"}, "herb", 1) == {"1": "herb_colonial"})
	ok("roba qualunque", Genetics.clean("ciao", "herb").is_empty() and Genetics.clean({"traits": [1]}, "herb").is_empty() and Genetics.unpack({"a": 1}, "herb").is_empty())
	ok("mancanti in ordine", Array(Genetics.missing({"1": "herb_colonial"}, 3)) == [2, 3] and Genetics.missing({}, 0).is_empty())
	var genes := PackedStringArray(["carn_cannibal", "carn_pursuer", "carn_constrictor", "carn_apex"])
	ok("andata e ritorno in rete", Genetics.unpack(Genetics.pack(genes), "carn") == genes)
	ok("in rete non passa la razza sbagliata né due dello stesso passaggio", Genetics.unpack(Genetics.pack(genes), "herb").is_empty() and Genetics.unpack([0, 1, 2, 3], "carn").size() == 1)
	ok("nei mondi già passati i caratteri del futuro dormono", Genetics.active(genes, 2).size() == 2 and Genetics.active(genes, 0).is_empty())
	return true


## Tutte le combinazioni: 256 per razza, 768 in tutto, mai fuori dai limiti comuni.
func g_combos() -> bool:
	var lim: Dictionary = Catalog.genetics.limits
	var n := 0
	var bad := 0
	var edge := {}
	for diet: String in ["herb", "omni", "carn"]:
		var bp := _body(diet, 4)
		var base := StatsCalculator.compute(bp)
		for i in 256:
			var genes := PackedStringArray()
			for s in 4:
				genes.append(Genetics.options(diet, s + 1)[(i >> (s * 2)) & 3])
			var st := StatsCalculator.compute(bp)
			Genetics.apply(st, genes, 4)
			n += 1
			for key: String in Genetics.STATS:
				var k := float(st.get(Genetics.FIELD[key])) / float(base.get(Genetics.FIELD[key]))
				edge[key] = [minf(k, edge.get(key, [9.0, 0.0])[0]), maxf(k, edge.get(key, [9.0, 0.0])[1])]
				if not is_finite(k) or k < float(lim[key].perm[0]) - 0.001 or k > float(lim[key].perm[1]) + 0.001:
					bad += 1
			# Con ogni condizione accesa insieme, buona o cattiva, si resta comunque nei limiti complessivi.
			for on: float in [0.0, 0.5, 1.0]:
				var cond := {}
				for c: String in Catalog.genetics.conditions:
					cond[c] = on
				for key: String in Genetics.STATS:
					var all := float(st.fixed.get(key, 1.0)) * Genetics.now(st, key, cond, 1.4)
					if all < float(lim[key].all[0]) - 0.001 or all > float(lim[key].all[1]) + 0.001:
						bad += 1
				var shell := 1.0 - (1.0 - float(st.fixed.get("guard", 0.0))) * (1.0 - 0.0)
				if Genetics.shell(st, cond) > float(lim.guard.all[1]) + 0.001 or shell > float(lim.guard.perm[1]) + 0.001:
					bad += 1
			if st.swallow < 0.75 or st.swallow_guard > 1.0 + float(lim.swallow_guard) + 0.001 or st.filter_radius > float(lim.filter) + 0.001 or st.light_energy > 5.0 or st.resist > 0.851:
				bad += 1
			for v in st.taste:
				if v < float(lim.taste[0]) - 0.001 or v > float(lim.taste[1]) + 0.001:
					bad += 1
			ok("nessun carattere perso", st.genes.size() == 4)
	ok("768 combinazioni, tutte nei limiti", n == 768 and bad == 0, [n, bad, edge])
	print("INFO  estremi: ", edge)
	return true


## Ogni carattere cambia davvero qualcosa rispetto allo stesso corpo senza: statistiche, gusti o effetti particolari.
func g_each() -> bool:
	for id in Genetics.ids():
		var t := Genetics.def(id)
		var bp := _body(t.diet, 4)
		var a := StatsCalculator.compute(bp)
		var b := StatsCalculator.compute(bp)
		Genetics.apply(b, PackedStringArray([id]), 4)
		for f: Array in t.fx:
			var key: String = f[0]
			var v := float(f[1])
			if f.size() > 2:
				var with := {f[2]: 1.0}
				if key == "guard":
					ok("%s: %s con la condizione" % [id, key], signf(Genetics.shell(b, with) - Genetics.shell(b, {})) == signf(v), [Genetics.shell(b, with), Genetics.shell(b, {})])
				elif Genetics.STATS.has(key):
					ok("%s: %s con la condizione" % [id, key], absf(Genetics.now(b, key, with) - (1.0 + v)) < 0.001, Genetics.now(b, key, with))
					ok("%s: %s senza condizione non cambia" % [id, key], is_equal_approx(Genetics.now(b, key, {}), 1.0))
				else:
					ok("%s: %s con la condizione" % [id, key], is_equal_approx(Genetics.extra(b, key, with), v) and Genetics.extra(b, key, {}) == 0.0)
			elif Genetics.STATS.has(key):
				var k := float(b.get(Genetics.FIELD[key])) / float(a.get(Genetics.FIELD[key]))
				ok("%s: %s del valore dichiarato" % [id, key], absf(k - (1.0 + v)) < 0.001, [k, v])
			elif key == "guard":
				ok("%s: riduzione del danno" % id, absf(Genetics.shell(b, {}) - v) < 0.001)
			elif Catalog.genetics.effects[key].has("taste"):
				var hit := false
				for i in Catalog.food_ids.size():
					if Genetics.likes(Catalog.foods[Catalog.food_ids[i]], Catalog.genetics.effects[key].taste) and signf(b.taste[i] - 1.0) == signf(v):
						hit = true
				ok("%s: gusto per %s" % [id, key], hit)
			else:
				ok("%s: effetto %s registrato" % [id, key], b.gene.has(key) or key == "filter", b.gene)
	return true


## Adattamento comprato e carattere ereditato sulla stessa cosa: conta il migliore, dell'altro resta una parte.
func g_with_spec() -> bool:
	var pairs := [["herb", "photosynthetic", "herb_photosymbiont", "light_energy"], ["omni", "photosynthetic", "omni_mixotroph", "light_energy"], ["omni", "filter", "omni_filter_feeder", "filter_radius"], ["herb", "filter", "herb_phytoplanktivore", "filter_radius"], ["omni", "symbiotic", "omni_symbiont", "aura_heal"]]
	for p: Array in pairs:
		if not Catalog.balance.specializations.has(p[1]):
			ok("adattamento esistente " + p[1], false)
			continue
		var bp := _body(p[0], 4)
		var alone := {}
		for spec: String in ["none", p[1]]:
			for genes: Array in [[], [p[2]]]:
				bp.spec = spec
				var st := StatsCalculator.compute(bp)
				Genetics.apply(st, PackedStringArray(genes), 4)
				alone[[spec, genes.size()]] = float(st.get(p[3])) - (1.0 if p[3] == "filter_radius" else 0.0)
		var s := float(alone[[p[1], 0]])
		var g := float(alone[["none", 1]])
		var both := float(alone[[p[1], 1]])
		ok("%s + %s: meglio di uno solo, meno della somma" % [p[1], p[2]], both > maxf(s, g) and both < (s + g) * 0.85, [s, g, both])
	return true


# --- ambiente -----------------------------------------------------------------

func g_ecology() -> bool:
	var vents := {}
	for stage in Catalog.stages.size():
		var sim := _sim(stage)
		vents[stage] = sim.world.vents.size()
		var seen := {}
		var again := WorldDef.generate(7, str(sim.rules.main), float(sim.rules.radius), stage)
		var rng := RandomNumberGenerator.new()
		rng.seed = 100 + stage
		for i in 3000:
			var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * sim.world.radius * 0.95
			var e := sim.world.eco_at(p)
			for v in e:
				if v < 0.0 or v > 1.0 or not is_finite(v):
					ok("profilo tra 0 e 1", false, [stage, p, e])
			if e != again.eco_at(p):
				ok("uguale su chi ospita e chi gioca", false, [stage, p])
			seen[sim.world.biome_at(p)] = true
			# Nessun gradino: due punti vicini hanno quasi la stessa luce, se non c'è una macchia di piante di mezzo.
			if sim.world.cover_at(p) == 0.0 and sim.world.cover_at(p + Vector2(20, 0)) == 0.0:
				var step := absf(sim.world.light_at(p) - sim.world.light_at(p + Vector2(20, 0)))
				if step > 0.06:
					ok("la luce sfuma", false, [stage, step])
		ok("mondo %d: ambienti con luce propria" % stage, seen.size() >= 2 or stage == 0, seen.keys())
		var shade := _where(sim, func(p: Vector2) -> float: return sim.world.cover_at(p), 4000)
		if sim.world.cover_at(shade) > 0.5:
			ok("la vegetazione fa ombra", sim.world.eco_at(shade)[WorldDef.Eco.LIGHT] < sim.world.eco_at(shade, 0.0)[WorldDef.Eco.LIGHT] * 0.8)
		sim.dispose()
	ok("sorgenti calde in ogni mondo", vents.values().all(func(n: int) -> bool: return n > 0), vents)
	return true


func g_photosynthesis() -> bool:
	var sim := _sim(1)
	var bright := _where(sim, _eco(sim, WorldDef.Eco.LIGHT))
	var dark := _where(sim, func(p: Vector2) -> float: return -sim.world.light_at(p))
	var c := _one(sim, "herb", ["herb_photosymbiont"])
	var gain := {}
	for where: Array in [["luce", bright], ["ombra", dark]]:
		_place(sim, c, where[1])
		c.energy = 20.0
		c.mass = 100.0
		c.bio.leaf = 0.0
		var p: Vector2 = where[1]
		_run(sim, 8.0, func() -> void: c.motion.pos = p)
		gain[where[0]] = c.energy - 20.0
		ok("ferma e a digiuno non cresce mai (%s)" % where[0], c.mass <= 100.0, c.mass)
	ok("alla luce si ricarica, al buio molto meno", gain.luce > 4.0 and gain.luce > gain.ombra + 3.0, [gain, sim.world.light_at(bright), sim.world.light_at(dark)])
	_place(sim, c, bright)
	Biology.fed(c, 10.0)
	var room := c.bio.leaf
	var before := c.mass
	_run(sim, 40.0, func() -> void:
		c.motion.pos = bright
		c.energy = 60.0)
	ok("dopo aver mangiato la luce aggiunge massa, ma solo una quota", c.mass > before + 0.5 and c.mass <= before + room + 0.01 and room <= 4.0, [before, c.mass, room])
	var plain := _one(sim, "herb")
	_place(sim, plain, bright)
	plain.energy = 60.0
	_run(sim, 6.0, func() -> void: plain.motion.pos = bright)
	ok("senza il carattere la luce non nutre", plain.energy < 60.0, plain.energy)
	# Combattere e scattare rendono meno.
	var calm := func(sprint: bool, fight: bool) -> float:
		c.energy = 40.0
		c.last_combat = sim.time if fight else -100.0
		c.sprinting = sprint
		c.motion.vel = Vector2(400, 0) if sprint else Vector2.ZERO
		Biology.sense(sim, c, 0.25)
		return c.bio.glow
	c.motion.pos = bright
	var still: float = calm.call(false, false)
	ok("in scatto e in combattimento rende meno", calm.call(true, false) < still * 0.6 and calm.call(false, true) < still * 0.6)
	sim.dispose()
	return true


func g_nutrients() -> bool:
	var sim := _sim(1, {"food": 7.0})
	var p := _where(sim, _eco(sim, WorldDef.Eco.NUTRIENTS))
	var c := _one(sim, "omni", ["omni_osmotroph"])
	c.motion.pos = p
	_run(sim, 1.0, func() -> void: c.motion.pos = p)
	var natural := sim.pastures.nutrients(p)
	ok("nutrienti naturali del luogo", natural > 0.4, natural)
	c.energy = 40.0
	var start := sim.pastures.nutrients(p)
	_run(sim, 30.0, func() -> void:
		c.motion.pos = p
		c.motion.vel = Vector2.ZERO
		c.energy = minf(c.energy, 60.0))
	var after := sim.pastures.nutrients(p)
	ok("chi li assorbe li consuma davvero", after < start - 0.1, [start, after])
	c.motion.pos = p + Vector2(sim.pastures.side * 1.05, 0)
	sim.pastures.drink(p, 10.0)
	ok("esaurito", sim.pastures.nutrients(p) < 0.02)
	_run(sim, 45.0, func() -> void: c.motion.pos = p + Vector2(sim.pastures.side * 1.05, 0))
	var back := sim.pastures.nutrients(p)
	ok("si riforma col tempo, piano", back > natural * 0.15 and back < natural * 0.6, [natural, back])
	sim.pastures.enrich(p, 0.5)
	ok("una decomposizione lo arricchisce", sim.pastures.nutrients(p) > back + 0.4)
	sim.pastures.enrich(p, 50.0)
	ok("ma non senza fine", sim.pastures.nutrients(p) <= float(Catalog.genetics.nutrients.cap) + 0.001)
	# Energia: assorbire ne dà, dove non c'è niente no.
	c.motion.pos = p
	c.energy = 30.0
	Biology.sense(sim, c, 1.0)
	var got := c.energy - 30.0
	sim.pastures.drink(p, 100.0)
	c.energy = 30.0
	Biology.sense(sim, c, 1.0)
	ok("energia solo dai nutrienti presenti", got > 0.8 and c.energy - 30.0 < 0.05, [got, c.energy])
	sim.dispose()
	return true


func g_filtering() -> bool:
	var got := {}
	for id: String in ["", "omni_filter_feeder"]:
		var sim := _sim(2)
		var c := _one(sim, "omni", ["omni_generalist", id] if id != "" else ["omni_generalist"])
		c.motion.pos = _where(sim, func(p: Vector2) -> float: return -sim.world.clutter_at(p, 200.0) - sim.world.cover_at(p), 300)
		var r := c.radius()
		var ids := []
		for i in 24:      # un anello di krill appena oltre la bocca
			ids.append(sim.add_food(sim.mouth_of(c) + Vector2.from_angle(TAU * i / 24.0) * (r * 0.5 * 1.35 + 22.0), "krill"))
		var solid := sim.add_food(sim.mouth_of(c) + Vector2(0, r * 0.5 * 1.35 + 24.0), "seafruit")
		var mass := c.mass
		var here := c.motion.pos
		_run(sim, 3.0, func() -> void:
			c.motion.pos = here
			c.motion.vel = Vector2.ZERO)
		var left := ids.filter(func(f: int) -> bool: return sim.foods.alive[f] == 1).size()
		got[id] = {"presi": 24 - left, "massa": c.mass - mass, "solido": sim.foods.alive[solid] == 0, "conto": sim.foods.count}
		ok("ciò che si mangia sparisce dal mondo", sim.foods.count == left + (0 if got[id].solido else 1), got[id])
		sim.dispose()
	ok("solo il filtro raggiunge le particelle oltre la bocca", got.omni_filter_feeder.presi >= got[""].presi + 3, got)
	ok("con una capacità limitata al secondo", got.omni_filter_feeder.presi <= got[""].presi + 8, got)
	ok("il filtro non attira il cibo solido", got.omni_filter_feeder.solido == got[""].solido, got)
	# L'erbivoro filtra fitoplancton ma non cresce con il krill.
	var sim := _sim(2)
	var h := _one(sim, "herb", ["herb_colonial", "herb_phytoplanktivore"])
	var at := h.motion.pos
	var k := sim.add_food(sim.mouth_of(h) + Vector2(10, 0), "krill")
	var f := sim.add_food(sim.mouth_of(h) + Vector2(-10, 0), "phyto")
	_run(sim, 0.5, func() -> void: h.motion.pos = at)
	ok("erbivoro: fitoplancton sì, krill no", sim.foods.alive[k] == 1 and sim.foods.alive[f] == 0)
	sim.dispose()
	return true


func g_carcasses() -> bool:
	var sim := _sim(1, {"food": 7.0})
	var c := _one(sim, "carn", ["carn_scavenger"])
	var prey := _dummy(sim, "herb", 60.0, c.pos() + Vector2(900, 0))
	prey.health = -1.0
	prey.last_combat = sim.time
	sim._die(prey, "combat")
	ok("resti riconoscibili", sim.carcasses.bodies.size() == 1)
	var b: Carcasses.Body = sim.carcasses.bodies.values()[0]
	ok("origine, quantità e posizione", b.diet == "herb" and b.kind == SimCreature.Kind.BOT and is_equal_approx(b.budget, 60.0) and b.pos.distance_to(prey.pos()) < 1.0 and b.id > 0)
	var worth := func() -> float:
		var n := 0.0
		for f: int in b.bits:
			n += sim.foods.value[f] * float(Catalog.foods[Catalog.food_ids[sim.foods.type[f]]].mass)
		return n
	var first: float = worth.call()
	ok("i pezzi valgono meno di chi era", first <= b.budget, [first, b.budget])
	ok("il fiuto lo trova", sim.carcasses.nearest(c.pos(), 1200.0) != Vector2.INF and sim.carcasses.nearest(c.pos(), 200.0) == Vector2.INF)
	var t: Dictionary = Catalog.balance.carcass
	var stay := c.pos() - Vector2(300, 0)
	var hold := func() -> void: c.motion.pos = stay
	_run(sim, float(t.fresh_s) + 3.0, hold)
	var kinds := func() -> Dictionary:
		var out := {}
		for f: int in b.bits:
			out[Catalog.food_ids[sim.foods.type[f]]] = true
		return out
	ok("si decompone", b.phase == Carcasses.Phase.ROTTEN and kinds.call().keys() == ["carrion"], [b.phase, kinds.call()])
	var second: float = worth.call()
	ok("perdendo sostanza", second < first and second > 0.0, [first, second])
	_run(sim, float(t.rotten_s) + 2.0, hold)
	ok("diventa detrito", b.phase == Carcasses.Phase.DETRITUS and kinds.call().keys() == ["detritus"], kinds.call())
	var broth := sim.pastures.nutrients(b.pos)
	_run(sim, float(t.detritus_s) + 2.0, hold)
	ok("poi si scioglie in nutrienti", sim.carcasses.bodies.is_empty() and sim.pastures.nutrients(b.pos) > broth, [broth, sim.pastures.nutrients(b.pos)])
	# Lo spazzino ricava di più dai resti, e niente di più dalla carne viva.
	var plain := _one(sim, "carn")
	var i_rem := Catalog.food_ids.find("remains")
	ok("carne morta e carne viva sono cose diverse", Biology.savour(c, i_rem, Catalog.foods.remains) > 1.35 and Biology.savour(plain, i_rem, Catalog.foods.remains) == 1.0 and Biology.prey_yield(c, plain) < 1.0)
	var many := Carcasses.new(sim)
	for i in 400:
		many._new(Vector2(i, 0), 10.0)
	ok("numero limitato", many.bodies.size() <= int(t.most), many.bodies.size())
	sim.dispose()
	return true


# --- combattimento ------------------------------------------------------------

## Danno medio di un colpo semplice, senza fortuna né critici.
func _hit(sim: SimWorld, a: SimCreature, b: SimCreature, raw: float = 10.0) -> float:
	b.health = b.stats.max_health(b.mass)
	b.fortify_until = 0.0
	return sim.damage(a, b, raw, a.pos())


func g_attackers() -> bool:
	var sim := _sim(4)
	var o := _dummy(sim, "omni", 200.0, Vector2(2000, 0))
	var kin := _dummy(sim, "carn", 200.0, Vector2(-2000, 0))
	var plain := _one(sim, "carn")
	var base := _hit(sim, plain, o)
	var on_kin := _hit(sim, plain, kin)
	var can := _one(sim, "carn", ["carn_cannibal"])
	ok("cannibale: più forte solo contro chi è come lui", absf(_hit(sim, can, kin) / on_kin - 1.1) < 0.01 and absf(_hit(sim, can, o) / base - 1.0) < 0.01, [_hit(sim, can, kin) / on_kin, _hit(sim, can, o) / base])
	ok("cannibale: carne dei simili +25%, altre prede −15%", absf(Biology.prey_yield(can, kin) - 1.25) < 0.01 and absf(Biology.prey_yield(can, o) - 0.85) < 0.01)
	# Agguato: serve un rifugio vero, due secondi quasi fermi, e vale un colpo solo.
	var amb := _one(sim, "carn", ["carn_cannibal", "carn_ambusher"])
	var nest: Vector2 = sim.world.thickets[0].pos
	amb.motion.pos = nest
	_run(sim, 3.0, func() -> void:
		amb.motion.pos = nest
		amb.motion.vel = Vector2.ZERO)
	ok("agguato pronto tra le piante", Biology.ambushing(sim, amb), [amb.cover, amb.bio.still])
	var first := _hit(sim, amb, o)
	Biology.landed(sim, amb, o, first)
	ok("primo colpo +25%", absf(first / base - 1.25) < 0.01, first / base)
	ok("consumato", absf(_hit(sim, amb, o) / base - 1.0) < 0.01)
	_run(sim, 4.0, func() -> void:
		amb.motion.pos = nest
		amb.motion.vel = Vector2.ZERO)
	ok("non si ripete subito", not Biology.ambushing(sim, amb))
	_run(sim, 5.0, func() -> void:
		amb.motion.pos = nest
		amb.motion.vel = Vector2.ZERO)
	ok("dopo otto secondi sì", Biology.ambushing(sim, amb))
	var clear := _where(sim, func(p: Vector2) -> float: return -sim.world.cover_at(p) - sim.world.clutter_at(p, amb.radius()), 200)
	amb.bio.ambush_until = -1.0
	amb.bio.ambush_next = 0.0
	amb.cover = 0.0
	_run(sim, 3.0, func() -> void:
		amb.motion.pos = clear
		amb.motion.vel = Vector2.ZERO)
	ok("in acqua libera niente agguato", not Biology.ambushing(sim, amb))
	# Perforatore: ignora parte delle difese, mai gli scudi.
	var arm := _dummy(sim, "omni", 200.0, Vector2(0, 2500), SimCreature.Kind.BOT, ["omni_armor_giant"])
	for i in 8:
		arm.stats.sector_defense[i] = 0.5
	var pier := _one(sim, "carn", ["carn_cannibal", "carn_piercer"])
	ok("perforatore: oltre le difese", _hit(sim, pier, arm) > _hit(sim, plain, arm) * 1.15, [_hit(sim, pier, arm), _hit(sim, plain, arm)])
	arm.boosts["shield"] = sim.time + 100.0
	ok("lo scudo regge anche il perforatore", _hit(sim, pier, arm) == 0.0)
	# Limite comune: agguato, mimetismo, branco e parentela insieme non superano il +50%.
	var full := _one(sim, "carn", ["carn_cannibal", "carn_ambusher", "carn_pack_hunter", "carn_apex"])
	full.bio.cond["pack"] = 1.0
	full.bio.ambush_until = sim.time + 1.0
	full.bio.attack = Genetics.now(full.stats, "attack", full.bio.cond)
	var k := float(full.stats.fixed.attack) * Biology.strike(sim, full, kin)
	ok("tutti i vantaggi insieme si fermano al limite", k <= float(Catalog.genetics.limits.attack.all[1]) + 0.001 and k > 1.35, k)
	sim.dispose()
	return true


func g_toxins() -> bool:
	var sim := _sim(4)
	var tox := _one(sim, "carn", ["carn_toxigenic"])
	var o := _dummy(sim, "omni", 200.0, Vector2(2000, 0))
	Biology.landed(sim, tox, o, 10.0)
	var w: Array = o.wounds.poison
	ok("tossina: 18% del danno in quattro secondi", absf(float(w[0]) * 4.0 - 1.8 * (1.0 - o.stats.resist)) < 0.01 and absf(float(w[1]) - sim.time - 4.0) < 0.01, w)
	for i in 20:
		Biology.landed(sim, tox, o, 10.0)
	ok("ripeterla non la accumula", is_equal_approx(float(o.wounds.poison[0]), float(w[0])))
	Biology.landed(sim, tox, o, 20.0)
	ok("ne prende il posto solo una più forte", float(o.wounds.poison[0]) > float(w[0]) * 1.9)
	var muc := _dummy(sim, "herb", 200.0, Vector2(-2000, 0), SimCreature.Kind.BOT, ["herb_mucilage"])
	Biology.poison(sim, muc, 1.0, 4.0, tox.id)
	ok("il mucillaginoso resiste al veleno", absf(float(muc.wounds.poison[0]) - (1.0 - minf(muc.stats.resist + 0.3, 0.85))) < 0.01, muc.wounds)
	# Tossina difensiva: una volta per aggressore, e solo a chi tocca.
	var def := _dummy(sim, "herb", 200.0, Vector2(0, 2000), SimCreature.Kind.BOT, ["herb_colonial", "herb_defensive_toxin"])
	var foe := _one(sim, "carn")
	Biology.landed(sim, foe, def, 10.0)
	ok("chi attacca si avvelena", foe.wounds.has("poison"))
	foe.wounds.clear()
	Biology.landed(sim, foe, def, 10.0)
	ok("una reazione alla volta per aggressore", not foe.wounds.has("poison"))
	var second := _one(sim, "carn")
	Biology.landed(sim, second, def, 10.0)
	ok("un altro aggressore la subisce", second.wounds.has("poison"))
	ok("nessuna catena: il veleno non provoca altro veleno", not def.wounds.has("poison"))
	foe.wounds.clear()
	Biology.swallowed(sim, foe, def)
	ok("inghiottirlo fa male", float(foe.wounds.poison[0]) * 4.0 > foe.stats.max_health(foe.mass) * 0.05)
	# Costrittore: rallenta, con una pausa.
	var con := _one(sim, "carn", ["carn_cannibal", "carn_pursuer", "carn_constrictor"])
	Biology.landed(sim, con, o, 5.0)
	ok("costrittore: rallenta per due secondi", absf(o.slow_until - sim.time - 2.0) < 0.05 and absf(o.slow_amount - 0.2 * (1.0 - o.stats.resist)) < 0.01, [o.slow_amount, o.slow_until - sim.time])
	o.slow_until = 0.0
	Biology.landed(sim, con, o, 5.0)
	ok("non di continuo", o.slow_until <= sim.time)
	sim.dispose()
	return true


func g_thorns() -> bool:
	var sim := _sim(4)
	var a := _one(sim, "carn", [], 200.0)
	var spiny := _dummy(sim, "herb", 200.0, a.pos(), SimCreature.Kind.FAUNA, ["herb_colonial", "herb_grazer", "herb_spined"])
	var plain := _dummy(sim, "herb", 200.0, a.pos(), SimCreature.Kind.FAUNA, ["herb_colonial", "herb_grazer"])
	var def: Dictionary = Catalog.attacks.bite.duplicate()
	var hurt := {}
	for row: Array in [["spine", spiny], ["liscio", plain]]:
		var b: SimCreature = row[1]
		_front(a, b)
		a.health = a.stats.max_health(a.mass)
		a.swing_power = 1.0
		sim.rng.seed = 5
		var before := b.health
		Strikes._land(sim, a, b, def, sim.mouth_of(a))
		hurt[row[0]] = [a.stats.max_health(a.mass) - a.health, before - b.health]
	ok("la spina restituisce fino al 15% del danno", absf(hurt.spine[0] - hurt.liscio[0] - 0.15 * hurt.spine[1]) < 0.1 and hurt.spine[1] > 0.0, hurt)
	ok("e non rimbalza all'infinito", spiny.wounds.is_empty() and a.alive)
	sim.dispose()
	return true


func g_parasite() -> bool:
	var sim := _sim(2)
	var p := _one(sim, "carn", ["carn_cannibal", "carn_parasite"], 150.0)
	var host := _dummy(sim, "omni", 700.0, p.pos())
	var stay := func() -> void:
		_front(p, host, -0.3)
		p.motion.vel = Vector2.ZERO
	stay.call()
	p.energy = 40.0
	var total := p.mass + host.mass
	var life := host.health / host.stats.max_health(host.mass)
	var mass := p.mass
	Biology.landed(sim, p, host, 1.0)
	ok("si attacca a chi è molto più grande", p.bio.host == host.id)
	_run(sim, 2.0, stay)
	ok("toglie vita ed energia poco alla volta", host.health / host.stats.max_health(host.mass) < life and host.health > host.stats.max_health(host.mass) * 0.8 and p.energy > 42.0, [host.health, p.energy])
	ok("la massa si sposta, non si crea", p.mass > mass and p.mass + host.mass <= total + 0.01, [total, p.mass + host.mass])
	_run(sim, 1.6, stay)
	ok("al massimo tre secondi", p.bio.host == 0)
	Biology.landed(sim, p, host, 1.0)
	ok("poi deve aspettare", p.bio.host == 0 and p.bio.host_next > sim.time + 7.0)
	for why: Array in [["scudo", func() -> void: host.boosts["shield"] = sim.time + 9.0, func() -> void: host.boosts.clear()], ["corazza chiusa", func() -> void: host.fortify_until = sim.time + 9.0, func() -> void: host.fortify_until = 0.0],
			["troppo piccolo", func() -> void: host.mass = 200.0, func() -> void: host.mass = 700.0], ["protetto", func() -> void: host.protect_until = sim.time + 9.0, func() -> void: host.protect_until = 0.0]]:
		p.bio.host_next = 0.0
		p.bio.host = 0
		why[1].call()
		Biology.landed(sim, p, host, 1.0)
		ok("niente ospite: " + why[0], p.bio.host == 0)
		why[2].call()
	p.bio.host_next = 0.0
	Biology.landed(sim, p, host, 1.0)
	host.motion.pos = p.pos() + Vector2(3000, 0)
	_run(sim, 0.6)
	ok("perso il contatto si stacca", p.bio.host == 0)
	p.party = "x"
	host.party = "x"
	p.bio.host_next = 0.0
	Biology.landed(sim, p, host, 1.0)
	ok("mai su un compagno", p.bio.host == 0)
	host.party = ""
	host.motion.pos = p.pos()
	p.bio.host = host.id
	p.bio.host_until = sim.time + 100.0
	host.health = host.stats.max_health(host.mass) * 0.16
	_run(sim, 3.0, stay)
	ok("non uccide da solo", host.alive, host.health)
	sim.dispose()
	return true


# --- luoghi e compagni --------------------------------------------------------

func g_places() -> bool:
	var sim := _sim(4)
	var dark := _where(sim, func(p: Vector2) -> float: return -sim.world.light_at(p))
	var bright := _where(sim, func(p: Vector2) -> float: return sim.world.light_at(p) - sim.world.cover_at(p))
	var aby := _one(sim, "carn", ["carn_cannibal", "carn_pursuer", "carn_constrictor", "carn_abyssal"])
	_place(sim, aby, dark)
	var b := aby.bio
	ok("abissale: nel buio attacca di più e consuma meno", b.attack > 1.1 and b.upkeep < 0.8, [b.attack, b.upkeep, b.light])
	_place(sim, aby, bright)
	ok("abissale: alla luce è lento e ci vede meno", b.speed < 0.88 and b.sight < 0.92 and is_equal_approx(b.attack, 1.0), [b.speed, b.sight, b.light])
	var pel := _one(sim, "carn", ["carn_cannibal", "carn_pursuer", "carn_constrictor", "carn_pelagic"])
	var wide := _where(sim, func(p: Vector2) -> float: return sim.world.eco_at(p)[WorldDef.Eco.PELAGIC] - sim.world.clutter_at(p, 60.0))
	var floor_at := _where(sim, func(p: Vector2) -> float: return sim.world.eco_at(p)[WorldDef.Eco.BOTTOM] - sim.world.eco_at(p)[WorldDef.Eco.PELAGIC])
	_place(sim, pel, wide)
	var out := pel.bio.speed
	_place(sim, pel, floor_at)
	ok("pelagico: veloce solo in mare aperto", out > 1.05 and pel.bio.speed < out - 0.03, [out, pel.bio.speed])
	var ben := _one(sim, "omni", ["omni_generalist", "omni_opportunist", "omni_benthic"])
	_place(sim, ben, floor_at)
	var near := [ben.bio.speed, ben.bio.resist]
	_place(sim, ben, wide)
	ok("bentonico: resistente sul fondo, lento al largo", near[1] > 0.05 and ben.bio.speed < near[0] - 0.05, [near, ben.bio.speed, ben.bio.resist])
	# Territorio: un luogo segnato sulla mappa, non si sposta a piacere.
	var ter := _one(sim, "omni", ["omni_generalist", "omni_opportunist", "omni_territorial"])
	var a: Vector2 = sim.world.hotspots[0].pos
	var c: Vector2 = sim.world.hotspots[1].pos
	var hold := func(at: Vector2) -> Callable: return func() -> void: ter.motion.pos = at
	_run(sim, 5.0, hold.call(a))
	ok("cinque secondi non bastano", ter.bio.home == Vector2.INF and float(ter.bio.cond.home) == 0.0)
	_run(sim, 14.0, hold.call(a))
	ok("dopo un po' è casa sua", ter.bio.home == a and ter.bio.attack > 1.15 and ter.bio.regen > 1.05, [ter.bio.home, a, ter.bio.attack])
	_run(sim, 25.0, hold.call(c))
	ok("non si trasferisce subito", ter.bio.home == a and ter.bio.growth < 0.95 and is_equal_approx(ter.bio.attack, 1.0), ter.bio.growth)
	ter.bio.home_next = 0.0
	_run(sim, 17.0, hold.call(c))
	ok("più tardi può cambiarla, una sola alla volta", ter.bio.home == c)
	sim.dispose()
	return true


func g_journey() -> bool:
	var sim := _sim(4)
	var m := _one(sim, "herb", ["herb_mucilage", "herb_armored", "herb_macroalgivore", "herb_ocean_migrant"])
	var top := m.stats.max_speed(m.mass) * m.base_mult()
	var at := [Vector2(-20000, 3000)]
	var t := [0.0]
	_run(sim, 25.0, func() -> void:
		t[0] += 0.05
		m.motion.pos = at[0] + Vector2.from_angle(t[0] * 0.5) * top * 2.0      # in cerchio, alla massima velocità
		m.motion.vel = Vector2.from_angle(t[0] * 0.5 + PI * 0.5) * top)
	ok("girare in tondo non è migrare", float(m.bio.cond.migrating) < 0.05, m.bio.cond.migrating)
	_run(sim, 25.0, func() -> void:
		at[0] += Vector2(top * 0.75 * 0.05, 0)
		m.motion.pos = at[0]
		m.motion.vel = Vector2(top * 0.75, 0))
	ok("andare lontano sì", float(m.bio.cond.migrating) > 0.9 and m.bio.speed > 1.1 and m.bio.toil < 0.85, [m.bio.cond.migrating, m.bio.speed, m.bio.toil])
	ok("acque nuove: le piante rendono di più", Genetics.extra(m.stats, "plant", m.bio.cond) > 0.1, m.bio.cond.fresh)
	_run(sim, 70.0, func() -> void:
		m.motion.pos = at[0]
		m.motion.vel = Vector2.ZERO)
	ok("fermandosi finisce tutto", float(m.bio.cond.migrating) < 0.05 and float(m.bio.cond.fresh) < 0.05, m.bio.cond)
	sim.dispose()
	return true


func g_company() -> bool:
	var sim := _sim(4)
	var herd: Array[SimCreature] = []
	var genes := ["herb_colonial", "herb_grazer", "herb_gregarious"]
	for i in 7:
		var c := _one(sim, "herb", genes)
		herd.append(c)
	var spot := Vector2(3000, 3000)
	var gather := func(n: int) -> Callable: return func() -> void:
		for i in herd.size():
			herd[i].motion.pos = spot + Vector2(i * 90.0, 0) if i < n else spot + Vector2(9000 + i * 4000, 0)
	var shell := {}
	for n in [1, 2, 4, 7]:
		_run(sim, 0.8, gather.call(n))
		shell[n] = herd[0].bio.shell
	ok("gregario: solo è più fragile, in gruppo più protetto", shell[1] < -0.05 and shell[2] > 0.0 and shell[4] > shell[2], shell)
	ok("oltre il branco pieno non cresce più", is_equal_approx(shell[4], shell[7]), shell)
	_run(sim, 0.5, gather.call(2))
	herd[0].damagers[herd[1].id] = [5.0, sim.time]
	_run(sim, 0.8, gather.call(2))
	ok("chi ti ha morso non è un compagno", herd[0].bio.shell < 0.0, herd[0].bio.shell)
	# Branco: conta solo se i vicini cacciano davvero.
	var pack: Array[SimCreature] = []
	for i in 4:
		pack.append(_one(sim, "carn", ["carn_cannibal", "carn_pursuer", "carn_pack_hunter"]))
	var den := func() -> void:
		for i in pack.size():
			pack[i].motion.pos = Vector2(-9000, 0) + Vector2(i * 120.0, 0)
	_run(sim, 0.8, den)
	ok("vicini ma fermi: nessun vantaggio", is_equal_approx(pack[0].bio.attack, 1.0), pack[0].bio.attack)
	for c in pack:
		c.bio.hunted = sim.time
	_run(sim, 0.8, den)
	ok("cacciando insieme +20%", absf(pack[0].bio.attack - 1.2) < 0.01, pack[0].bio.attack)
	for i in range(1, 4):
		pack[i].motion.pos = Vector2(20000, 20000 + i * 5000.0)
	_run(sim, 0.6)
	ok("da soli −10%", absf(pack[0].bio.attack - 0.9) < 0.01, pack[0].bio.attack)
	# Simbionte: cura i compagni di gruppo, ma due guaritori non si sommano.
	var heal := {}
	for n in [1, 3]:
		var w := _sim(2)
		var hurt := w.add_player("h", "H", _body("omni", 2), 5, "team")
		hurt.health = hurt.stats.max_health(hurt.mass) * 0.4
		hurt.last_combat = w.time + 100.0
		for i in n:
			w.add_player("s%d" % i, "S", _body("omni", 2), 5, "team", -1.0, {}, PackedStringArray(["omni_generalist", "omni_symbiont"]))
		var from := hurt.health
		_run(w, 5.0, func() -> void:
			for c: SimCreature in w._people:
				c.motion.pos = Vector2(500, 500) + Vector2(c.id * 40.0, 0)
			hurt.last_combat = w.time)
		heal[n] = (hurt.health - from) / hurt.stats.max_health(hurt.mass)
		w.dispose()
	ok("simbionte: cura davvero, senza sommarsi", heal[1] > 0.015 and heal[3] < heal[1] * 1.25, heal)
	sim.dispose()
	return true


## Mimetismo: inganna i bot da lontano, mai i giocatori e mai da vicino.
func g_camouflage() -> bool:
	var sim := _sim(4)
	var c := _one(sim, "carn", ["carn_cannibal", "carn_pursuer", "carn_camouflaged"])
	var nest: Vector2 = sim.world.thickets[0].pos
	c.mass = c.stride_from * 20.0      # troppo grande per il riparo comune: conta solo il carattere
	_place(sim, c, nest)
	ok("tra le piante si nota meno", c.shelter() > 0.15 and c.shelter() <= 0.9, [c.shelter(), c.bio.veiled, c.cover])
	ok("sullo schermo degli altri resta sempre presente", Protocol.quantize(c, sim.time)[8] >> 8 & Biology.Sign.HIDDEN != 0)
	var clear := _where(sim, func(p: Vector2) -> float: return -sim.world.cover_at(p) - sim.world.eco_at(p)[WorldDef.Eco.VEG] - sim.world.clutter_at(p, c.radius()), 300)
	c.cover = 0.0
	_place(sim, c, clear)
	ok("in acqua libera niente", c.shelter() < 0.05, c.shelter())
	sim.dispose()
	return true


func g_variety() -> bool:
	var sim := _sim(4)
	var c := _one(sim, "omni", ["omni_generalist", "omni_opportunist"])
	ok("prima di mangiare non conta", Biology.variety(c) == 1.0)
	for i in 5:
		Biology.remember_meal(c, "plant", 1.0)
	ok("sempre la stessa cosa: −10%", is_equal_approx(Biology.variety(c), 0.9))
	Biology.remember_meal(c, "meat", 0.05)
	ok("un assaggio non basta", is_equal_approx(Biology.variety(c), 0.9))
	Biology.remember_meal(c, "meat", 1.0)
	ok("dieta varia: +20%", is_equal_approx(Biology.variety(c), 1.2))
	ok("generalista: solo cibo comune", Biology.savour(c, Catalog.food_ids.find("helix"), Catalog.foods.helix) == 1.0)
	sim.dispose()
	return true


# --- inghiottire e massa ------------------------------------------------------

func g_swallowing() -> bool:
	for stage in Catalog.stages.size():
		var sim := _sim(stage)
		var r := float(sim.rules.swallow_ratio)
		var prey := _dummy(sim, "omni", float(sim.rules.start), Vector2(3000, 0))
		for row: Array in [["carn", 0.95], ["omni", 1.0]]:
			var c := _one(sim, row[0], [], float(sim.rules.start))
			c.mass = prey.mass * r * row[1] * 1.02
			var yes := sim._can_swallow(c, prey)
			c.mass = prey.mass * r * row[1] * 0.98
			ok("mondo %d %s: soglia %.2f" % [stage, row[0], r * row[1]], yes and not sim._can_swallow(c, prey))
		var h := _one(sim, "herb", [], float(sim.rules.start))
		h.mass = prey.mass * r * 1.35 * 1.02
		ok("mondo %d: l'erbivoro solo con un colpo caricato" % stage, not sim._can_swallow(h, prey) and sim._can_swallow(h, prey, true))
		h.mass = prey.mass * r * 1.35 * 0.98
		ok("mondo %d: e solo se è molto più piccolo" % stage, not sim._can_swallow(h, prey, true))
		sim.dispose()
	var sim := _sim(4)
	var r := float(sim.rules.swallow_ratio)
	var big := _one(sim, "carn", ["carn_engulfing", "carn_pursuer", "carn_constrictor", "carn_macrophage"])
	var prey := _dummy(sim, "omni", 200.0, Vector2(3000, 0))
	ok("riduzione della soglia al massimo del 20%", sim.swallow_need(big, prey) >= r * 0.95 * 0.8 - 0.001 and sim.swallow_need(big, prey) < r * 0.8, sim.swallow_need(big, prey) / r)
	var tough := _dummy(sim, "herb", 200.0, Vector2(-3000, 0), SimCreature.Kind.BOT, ["herb_colonial", "herb_armored", "herb_spined", "herb_armored_giant"])
	ok("chi si difende alza la soglia, entro il 40%", sim.swallow_need(big, tough) > sim.swallow_need(big, prey) * 1.3 and tough.stats.swallow_guard <= 1.4)
	big.mass = 5000.0
	prey.fortify_until = sim.time + 5.0
	ok("corazza chiusa: niente", not sim._can_swallow(big, prey, true))
	prey.fortify_until = 0.0
	prey.boosts["shield"] = sim.time + 5.0
	ok("scudo: niente", not sim._can_swallow(big, prey, true))
	prey.boosts.clear()
	var boss := _dummy(sim, "carn", 200.0, Vector2(0, 3000), SimCreature.Kind.BOSS)
	ok("guardiano: niente", not sim._can_swallow(big, boss, true))
	prey.protect_until = sim.time + 5.0
	ok("appena tornato in vita: niente", not sim.hostile(big, prey))
	# Erbivoro: nutre poco, e per lui non conta come carne mangiata.
	var a := _one(sim, "herb", [], 2000.0)
	var o := _one(sim, "omni", [], 2000.0)
	var gains := []
	for c: SimCreature in [o, a]:
		var p := _dummy(sim, "omni", 200.0, Vector2(6000, 0), SimCreature.Kind.FAUNA)
		var m := c.mass
		sim._swallow(c, p)
		gains.append(c.mass - m)
	ok("all'erbivoro una preda rende molto meno", gains[1] > 0.0 and gains[1] < gains[0] * 0.65 and a.counters.get("meat_eaten", 0.0) == 0.0, gains)
	sim.dispose()
	return true


## Tra giocatori la massa non si crea: ciò che si recupera è al massimo ciò che la vittima perde davvero.
func g_pvp_mass() -> bool:
	for stage in Catalog.stages.size():
		for case: String in ["ingoiato", "un colpo", "resti", "resti doppi", "cannibale"]:
			var sim := _sim(stage)
			var start := float(sim.rules.start)
			var genes := ["carn_cannibal", "carn_pursuer", "carn_constrictor", "carn_macrophage"] if case == "cannibale" else []
			var a := _one(sim, "carn", genes, start * 40.0)
			var b := _one(sim, "omni", [], start * 6.0)
			b.life.max_mass = sim.shown(b)
			if case in ["resti doppi", "cannibale", "ingoiato", "un colpo"]:
				a.boosts["double"] = sim.time + 600.0
			var kept := SimWorld.reborn(sim.rules, b.mass)
			var had := b.mass
			var before := a.mass
			var taken := 0.0
			if case in ["ingoiato", "cannibale"]:
				sim._swallow(a, b)
			else:
				b.damagers[a.id] = [100.0, sim.time]
				b.one_blow = a.id if case == "un colpo" else 0
				b.last_combat = sim.time
				sim._die(b, "combat")
			taken = a.mass - before
			var bodies := sim.carcasses.bodies.size()
			ok("%s, mondo %d: o in bocca o in acqua, mai tutti e due" % [case, stage], (taken > 0.0) != (bodies > 0), [taken, bodies])
			for body: Carcasses.Body in sim.carcasses.bodies.values():
				for f: int in body.bits.keys():      # divora tutto con il miglior moltiplicatore possibile
					var m := a.mass
					sim._consume(a, f, Catalog.foods.remains, 40.0)
					taken += a.mass - m
				ok("%s, mondo %d: la carcassa si esaurisce" % [case, stage], body.left <= body.budget and body.left >= -0.001)
			ok("%s, mondo %d: massa recuperata ≤ massa persa" % [case, stage], taken <= had - kept + 0.01 and taken > 0.0, [had, kept, taken])
			sim.dispose()
	return true


# --- salvataggi ---------------------------------------------------------------

func g_saves() -> bool:
	var acc := LocalAccount.new()
	acc.create("Genoma")
	acc.save_creature(Blueprint.default_creature("Uno", "carn"), true)
	var line := str(acc.d.creatures[0].blueprint.line)
	ok("prima della metamorfosi non si sceglie", acc.choose_trait(line, 1, "carn_cannibal").get("error", "") == "ERR_GENE_EARLY")
	acc.d.stats["world"] = 1.0
	ok("razza sbagliata rifiutata", acc.choose_trait(line, 1, "herb_colonial").get("error", "") == "ERR_GENE")
	ok("essere inesistente", acc.choose_trait("c_x", 1, "carn_cannibal").get("error", "") == "ERR_CREATURE")
	ok("scelta registrata", acc.choose_trait(line, 1, "carn_cannibal").get("error", "") == "" and Genetics.clean(acc.profile().genetics[line], "carn") == {"1": "carn_cannibal"}, acc.profile().genetics)
	ok("definitiva", acc.choose_trait(line, 1, "carn_scavenger").get("error", "") == "ERR_GENE_CHOSEN")
	ok("gratuita", int(acc.d.ledger[-1].amount) >= 0 or acc.d.ledger[-1].reason != "trait")
	# Cambiare corpo non tocca il genoma.
	var bp: Dictionary = acc.d.creatures[0].blueprint.duplicate(true)
	bp.name = "Uno bis"
	acc.save_creature(bp, true)
	ok("cambiare corpo non lo cancella", Genetics.clean(acc.profile().genetics[line], "carn") == {"1": "carn_cannibal"})
	# Un secondo essere parte da zero.
	acc.save_creature(Blueprint.default_creature("Due", "herb"), false)
	var other := ""
	for l: String in acc.profile().races:
		if l != line:
			other = l
	ok("ogni stirpe ha il suo", Genetics.clean(acc.profile().genetics.get(other, {}), "herb").is_empty())
	acc.save_to_disk()
	var back := LocalAccount.new()
	ok("riletto dal disco", back.load_from_disk())
	ok("resta dopo aver chiuso il gioco", Genetics.clean(back.profile().genetics.get(line, {}), "carn") == {"1": "carn_cannibal"}, back.profile().get("genetics"))
	# Un veterano della 0.7: niente genoma, mondi già aperti. Sceglie i caratteri mancanti in fila, senza perdere niente.
	var old: Dictionary = back.d.duplicate(true)
	old.erase("genetics")
	old.stats["world"] = 4.0
	old.dna = 1234
	var vet := LocalAccount.new()
	vet.d = old
	vet._sort_lives()
	ok("nessun carattere assegnato a caso", vet.profile().genetics.get(line, {}).is_empty() or Genetics.clean(vet.profile().genetics[line], "carn").is_empty())
	ok("quattro da scegliere", Genetics.missing(Genetics.clean(vet.profile().genetics.get(line, {}), "carn"), vet.reached()).size() == 4)
	for s in range(1, 5):
		ok("scelta %d di fila" % s, vet.choose_trait(line, s, Genetics.options("carn", s)[s - 1]).get("error", "") == "")
	ok("niente perso", vet.d.dna == 1234 and vet.d.creatures.size() == back.d.creatures.size())
	# Genoma rovinato o inventato: si tiene solo ciò che è valido.
	vet.d.genetics[line] = {"version": 9, "traits": {"1": "herb_colonial", "2": "carn_pursuer", "7": "x"}, "extra": 1}
	vet._sort_lives()
	ok("salvataggio corrotto ripulito", Genetics.clean(vet.profile().genetics[line], "carn") == {"2": "carn_pursuer"}, vet.profile().genetics)
	# Due dispositivi: vale ciò che è confermato, senza mescolare.
	var mixed := {"genetics": {line: {"version": 1, "traits": {"1": "carn_scavenger", "2": "carn_pursuer"}}}, "races": {line: "carn"}}
	CloudAccount.confirm_traits(mixed, {"genetics": {line: {"version": 1, "traits": {"1": "carn_cannibal"}}}, "races": {line: "carn"}})
	ok("tra dispositivi vale la scelta confermata", str(mixed.genetics[line].traits["1"]) == "carn_cannibal", mixed)
	return true


# --- mondo vivo ---------------------------------------------------------------

func g_wild() -> bool:
	for stage in Catalog.stages.size():
		var seen := {}
		var biomes := WorldDef.generate(7, str(Catalog.stage(stage).main), float(Catalog.stage(stage).radius), stage).regions()
		for diet: String in ["herb", "omni", "carn"]:
			for i in 60:
				var g := Genetics.wild(i, diet, stage, biomes[i % biomes.size()])
				ok("tanti caratteri quanti i passaggi", g.size() == stage and Genetics.unpack(Genetics.pack(g), diet) == g)
				ok("sempre gli stessi", g == Genetics.wild(i, diet, stage, biomes[i % biomes.size()]))
				for id in g:
					seen[id] = true
		ok("mondo %d: tutti i caratteri possibili si incontrano" % stage, seen.size() == stage * 12, seen.size())
	var n := {"openblue": 0, "dropoff": 0}
	for b: String in n:
		for i in 400:
			n[b] += 1 if Genetics.wild(i, "carn", 4, b).has("carn_abyssal") else 0
	ok("nel buio vivono più abissali", n.dropoff > n.openblue * 1.4, n)
	var sim := _sim(3, {"bots": 10, "fauna": 60, "food": 7.0})
	sim.add_player("a", "A", _body("omni", 3), 5, "", -1.0, {}, PackedStringArray(["omni_generalist", "omni_opportunist", "omni_benthic"]))
	_run(sim, 4.0)
	var bots := sim.creatures.values().filter(func(c: SimCreature) -> bool: return c.kind == SimCreature.Kind.BOT)
	var fauna := sim.creatures.values().filter(func(c: SimCreature) -> bool: return c.kind == SimCreature.Kind.FAUNA)
	ok("bot con tre caratteri nel mare", bots.size() > 0 and bots.all(func(c: SimCreature) -> bool: return c.stats.genes.size() == 3 or c.genes.is_empty() and c.stats.genes.is_empty()), bots.map(func(c: SimCreature) -> int: return c.stats.genes.size()))
	ok("animali con un genoma semplice", fauna.size() > 0 and fauna.all(func(c: SimCreature) -> bool: return c.stats.genes.size() <= 1), fauna.size())
	sim.dispose()
	return true


## I caratteri cambiano il comportamento: partendo da un luogo sbagliato, ognuno va dove gli conviene.
func g_instincts() -> bool:
	_wander([["herb", ["herb_photosymbiont"], WorldDef.Eco.LIGHT, 1.0, 1], ["omni", ["omni_osmotroph"], WorldDef.Eco.NUTRIENTS, 1.0, 1]])
	return true


func g_instincts_far() -> bool:
	_wander([["carn", ["carn_cannibal", "carn_pursuer", "carn_constrictor", "carn_abyssal"], WorldDef.Eco.LIGHT, -1.0, 4], ["carn", ["carn_cannibal", "carn_pursuer", "carn_constrictor", "carn_pelagic"], WorldDef.Eco.PELAGIC, 1.0, 4],
		["omni", ["omni_generalist", "omni_opportunist", "omni_benthic"], WorldDef.Eco.BOTTOM, 1.0, 3]])
	return true


func _wander(rows: Array) -> void:
	for r: Array in rows:
		var better := 0
		var sum := [0.0, 0.0]
		for i in 4:
			var sim := _sim(r[4], {"seed": 20 + i, "food": 0})
			var from := _where(sim, func(p: Vector2) -> float: return -sim.world.eco_at(p)[r[2]] * r[3], 250)
			sim._focus = from
			var c := sim.spawn_custom(_body(r[0], r[4]), float(sim.rules.start), from, SimCreature.Kind.BOT, AiBrain.Mode.BOT)
			c.genes = PackedStringArray(r[1])
			c.set_blueprint(c.blueprint)
			var a := sim.world.eco_at(from)[r[2]] * float(r[3])
			var most := [a]      # i mondi sono immensi: conta dove sta andando, non solo dove è già arrivato
			_run(sim, 45.0, func() -> void:
				sim._focus = c.pos()
				c.energy = c.stats.max_energy() * 0.7
				if c.brain.goal == AiBrain.Goal.MIGRATE:
					most[0] = maxf(most[0], sim.world.eco_at(c.brain.target_pos)[r[2]] * float(r[3])))
			sum[0] += a
			sum[1] += most[0]
			better += 1 if most[0] > a + 0.05 else 0
			sim.dispose()
		ok("%s va dove gli conviene" % r[1][-1], better >= 3, [better, sum])


## Lo spazzino va verso una carcassa lontana, chi non lo è no.
func g_smell() -> bool:
	var near := {}
	for g: Array in [["carn_scavenger"], []]:
		var sim := _sim(1)
		var c := sim.spawn_custom(_body("carn", 1), 100.0, Vector2(4000, 4000), SimCreature.Kind.BOT, AiBrain.Mode.BOT)
		c.genes = PackedStringArray(g)
		c.set_blueprint(c.blueprint)
		var at := c.pos() + Vector2(1100, 0)
		sim.carcasses.fall(at, 60.0, 10)
		var most := [INF]
		_run(sim, 14.0, func() -> void:
			sim._focus = c.pos()
			most[0] = minf(most[0], c.pos().distance_to(at)))
		near[g.size()] = most[0]
		sim.dispose()
	ok("lo spazzino fiuta la carcassa", near[1] < 200.0 and near[0] > near[1], near)
	return true


# --- rete ---------------------------------------------------------------------

func g_network() -> bool:
	var q := PackedInt32Array([1000, -2000, 10, 20, 300, 200, 5, 3, 0x81 | (0xA5 << 8)])
	var data := SnapshotCodec.encode(1, Protocol.NO_BASE, 1.0, 0, [], {7: q}, {})
	var first := SnapshotCodec.decode(data, {})
	ok("i segni viaggiano con lo stato", first.state[7] == q, first.state)
	var q2 := q.duplicate()
	q2[8] = 0x81
	var delta := SnapshotCodec.encode(2, 1, 1.05, 0, [], {7: q2}, {7: q})
	ok("solo se cambiano", SnapshotCodec.decode(delta, {1: first.state}).state[7] == q2 and SnapshotCodec.encode(3, 1, 1.1, 0, [], {7: q}, {7: q}).size() < delta.size())
	ok("versione del formato aggiornata", Protocol.VERSION == 11 and int(Catalog.num("net/protocol")) == Protocol.VERSION, [Protocol.VERSION, Catalog.num("net/protocol")])
	# Il server è l'unico a decidere: genoma di un'altra razza o mancante, niente ingresso nei mondi avanzati.
	var hub := {"n": 0}
	for row: Array in [[{}, 2, false], [{"1": "carn_cannibal", "2": "carn_pursuer"}, 2, false], [{"1": "herb_colonial"}, 2, false], [{"1": "herb_colonial", "2": "herb_grazer"}, 2, true], [{}, 0, true]]:
		hub.n += 1
		var bp := _body("herb", int(row[1]))
		var br := AccountBridgeFriends.new(false)
		var got: Dictionary = br.authenticate({"account": "prova-%d" % hub.n, "name": "Prova", "blueprint": bp, "owned": Array(Blueprint.missing_items(bp, {})), "level": 40, "genes": row[0]})
		var clean := Genetics.clean(got.get("genes", {}), "herb")
		ok("ingresso con %s nel mondo %d" % [row[0], row[1]], Genetics.missing(clean, row[1]).is_empty() == row[2], [got.get("error", ""), clean])
	return true


## Chi gioca e il server calcolano le stesse statistiche, dagli stessi dati che viaggiano in rete.
func g_same_on_client() -> bool:
	for i in 40:
		var stage := i % 5
		var diet: String = ["herb", "omni", "carn"][i % 3]
		var sim := _sim(stage, {"radius": 6000.0})
		var genes := Genetics.wild(i, diet, stage, "openblue")
		var c := _one(sim, diet, genes)
		var far := StatsCalculator.compute(Blueprint.sanitize(c.blueprint))
		far.grade = sim.world.scale
		Upgrades.apply(far, {}, SimCreature.Kind.PLAYER)
		Genetics.apply(far, Genetics.unpack(Genetics.pack(c.stats.genes), diet), stage)
		var same := true
		for key: String in ["speed", "accel", "agility", "health", "damage", "growth", "upkeep", "regen", "swallow", "strike_rest", "strike_cost", "filter_radius", "stability", "dark_vision"]:
			same = same and is_equal_approx(far.get(key), c.stats.get(key))
		ok("stesse statistiche", same and far.genes == c.stats.genes, [diet, stage, genes])
		sim.dispose()
	return true


## Un colpo d'occhio al costo: gli stessi abitanti con e senza caratteri.
## Mole: crescendo in un mondo si nuota più forte in linea retta, ma si vira e si riparte peggio e lo scatto rende meno e costa di più.
func g_bulk() -> bool:
	for stage in Catalog.stages.size():
		var sim := _sim(stage)
		var c := _one(sim, "omni")
		var start := float(sim.rules.start)
		var top := func(m: float, sprint: bool) -> float:
			c.mass = m
			c.energy = c.stats.max_energy()
			_place(sim, c, Vector2.ZERO)
			for i in 60:
				c.energy = maxf(c.energy, 50.0)
				Motion.step(c.motion, Vector2.RIGHT, sprint, c.stats, c.mass, c.speed_mult(sim.time), sim.world, sim.time, 0.05)
			return c.motion.vel.length()
		var turned := func(m: float) -> float:
			c.motion.angle = 0.0
			Motion.step(c.motion, Vector2.LEFT.rotated(0.1), false, c.stats, m, 1.0, sim.world, 0.0, 0.05)
			return absf(c.motion.angle)
		var paid := func(m: float) -> float:
			c.mass = m
			c.sprinting = false
			c.energy = c.stats.max_energy()
			var was := c.energy
			sim.step_motion(c, Vector2.RIGHT, true, 0.05)
			return was - c.energy
		var small: float = top.call(start, true) / top.call(start, false)
		var big: float = top.call(start * 20.0, true) / top.call(start * 20.0, false)
		ok("mondo %d: lo scatto è dei piccoli" % stage, big < small * 0.97, [small, big])
		ok("mondo %d: ma resta utile anche ai grandi" % stage, big > 1.2, big)
		ok("mondo %d: un gigante vira più piano" % stage, turned.call(start * 20.0) < turned.call(start) * 0.75, [turned.call(start), turned.call(start * 20.0)])
		var cost: float = paid.call(start * 20.0) / paid.call(start)
		ok("mondo %d: scattare costa di più, senza esagerare" % stage, cost > 1.1 and cost < 2.2, cost)
		var fast: float = top.call(start * 100.0, false) / top.call(start, false)
		var wider := sim.world.view_half(start * 100.0) / sim.world.view_half(start)
		ok("mondo %d: più si cresce, più tempo serve per attraversare ciò che si vede" % stage, fast < wider, [fast, wider])
		sim.dispose()
	return true


func g_cost() -> bool:
	var ms := {}
	for on: bool in [false, true]:
		var sim := _sim(4, {"bots": 10, "fauna": 60, "food": 4.5})
		sim.add_player("a", "A", _body("omni", 4), 5)
		_run(sim, 2.0)
		if not on:
			for c: SimCreature in sim.creatures.values():
				c.genes = PackedStringArray()
				c.set_blueprint(c.blueprint)
		var t := Time.get_ticks_usec()
		_run(sim, 10.0)
		ms[on] = (Time.get_ticks_usec() - t) / 200.0 / 1000.0
		sim.dispose()
	print("INFO  costo di un passo nell'oceano: senza caratteri %.2f ms, con %.2f ms" % [ms[false], ms[true]])
	ok("entro il tempo di un passo", ms[true] < 25.0, ms)
	return true


# --- animali veri e simili ----------------------------------------------------

func g_species() -> bool:
	ok("almeno cinquanta animali veri", Catalog.species.size() >= 50, Catalog.species.size())
	var stamps := {}
	for id: String in Catalog.species:
		var sp: Dictionary = Catalog.species[id]
		var d := Species.blueprint(id)
		ok("ha un nome", Species.title(id) != "SPECIES_" + id.to_upper(), id)
		ok("adatto alla sua era", Blueprint.misfits(d).is_empty() and Blueprint.lacks(d).is_empty(), [id, Blueprint.misfits(d), Blueprint.lacks(d)])
		ok("nessuna parte persa", d.parts.size() == sp.parts.size() and d.pattern.id == sp.pattern.id and d.material.id == sp.material.id, id)
		ok("ha bocca e propulsione", not Blueprint.validate(d, {}, 200) in ["ERR_BP_MOUTH", "ERR_BP_DRIVE", "ERR_BP_SIZE", "ERR_BP_PART"], [id, Blueprint.validate(d, {}, 200)])
		ok("riconosciuto per quello che è", Species.like(d) == id, [id, Species.like(d)])
		stamps[JSON.stringify([d.body, d.parts, d.colors, d.pattern.id])] = true
		var a := Species.individual(id, 5)
		var b := Species.individual(id, 6)
		ok("due esemplari non identici, ma della stessa forma", JSON.stringify(a.colors) + JSON.stringify(a.body) != JSON.stringify(b.colors) + JSON.stringify(b.body) and a.parts.size() == b.parts.size() and Species.individual(id, 5).colors == a.colors, id)
		ok("identificativo valido in rete", Blueprint.sanitize(a).line == a.line, a.line)
		for biome: String in sp.get("in", []):
			ok("ambiente esistente", Catalog.biomes.has(biome), [id, biome])
	ok("tutti diversi tra loro", stamps.size() == Catalog.species.size())
	for era in Catalog.stages.size():
		ok("modelli in ogni mondo", Species.models(era).size() >= 14, [era, Species.models(era).size()])
		for race: String in ["herb", "omni", "carn"]:
			for id: String in Species.models(era):
				var st := StatsCalculator.compute(Species.model(id, era, race))
				ok("il modello sa nutrire la sua razza", maxf(float(st.diet.plant), float(st.diet.meat)) >= 0.6, [id, race, st.diet])
	var ed := EditorModel.new()
	var mine := _body("omni", 2)
	ed.load_blueprint(mine)
	var before := JSON.stringify(ed.bp)
	ed.apply_model("octopus")
	ok("un modello cambia corpo e parti, non l'identità", ed.bp.line == mine.line and ed.bp.id == mine.id and ed.bp.name == mine.name and ed.bp.diet == ed.race and ed.bp.parts.any(func(p: Dictionary) -> bool: return p.id == "arms_octopus"))
	ok("il prezzo è quello di ciò che manca", ed.model_price("octopus").cost == ed.cost(), [ed.model_price("octopus"), ed.cost()])
	ed.undo()
	ok("e si annulla in un passo", JSON.stringify(ed.bp) == before)
	var plain := 0
	for i in 60:
		if Species.like(CreatureGenerator.random(i * 13 + 1, 8, "hunter", {}, i % 5)) != "":
			plain += 1
	ok("le creature inventate non passano per animali veri", plain <= 3, plain)
	return true


## I simili non si mangiano, a meno di essere cannibali; tra giocatori la regola non vale.
func g_kin() -> bool:
	var sim := _sim(2)
	var p := _one(sim, "carn", [], 400.0)
	p.motion.angle = 0.0
	var same := sim.spawn_custom(Species.relative(p.blueprint, 3), 40.0, p.pos() + Vector2(300, 0), SimCreature.Kind.FAUNA, AiBrain.Mode.DUMMY)
	var other := _dummy(sim, "omni", 40.0, p.pos() + Vector2(300, 300), SimCreature.Kind.FAUNA)
	same.protect_until = 0.0
	ok("stessa stirpe", same.clan == p.clan and sim.akin(p, same) and not sim.akin(p, other))
	ok("un simile non si attacca, gli altri sì", not sim.hostile(p, same) and not sim.hostile(same, p) and sim.hostile(p, other))
	var bite := func(o: SimCreature) -> Array:
		var start := o.health
		var ev := _run(sim, 2.5, func() -> void:
			if o.alive:
				_front(p, o, 0.1)
			Strikes.hold(sim, p, true)
			p.motion.vel = Vector2.ZERO)
		return [o.alive and o.health >= start - 0.01, ev.filter(func(e: Dictionary) -> bool: return e.t == "kin").size()]
	var tried: Array = bite.call(same)
	ok("morderlo non gli fa niente", tried[0], same.health)
	ok("chi gioca viene avvisato, senza insistere", tried[1] == 1, tried[1])
	ok("un estraneo invece si mangia", not bite.call(other)[0])
	p.genes = PackedStringArray(["carn_cannibal"])
	p.set_blueprint(p.blueprint)
	ok("con Cannibale si può", sim.hostile(p, same))
	ok("e lo si mangia davvero", not bite.call(same)[0])
	# Lo stesso animale, anche se di stirpe diversa.
	var sq := sim.add_player("squid", "S", Species.model("octopus", 2, "carn"), 60, "", 400.0, {}, PackedStringArray())
	sq.protect_until = 0.0
	var wild := sim.spawn_custom(Species.individual("octopus", 9), 60.0, sq.pos() + Vector2(300, 0), SimCreature.Kind.BOT, AiBrain.Mode.DUMMY)
	wild.folk = "octopus"
	wild.protect_until = 0.0
	ok("chi si fa polpo è un polpo", sq.folk == "octopus" and sim.akin(sq, wild) and not sim.hostile(sq, wild), sq.folk)
	var twin := sim.add_player("squid2", "T", Species.model("octopus", 2, "carn"), 60, "", 400.0, {}, PackedStringArray())
	twin.protect_until = 0.0
	ok("tra giocatori resta la sfida", sim.hostile(sq, twin))
	sim.dispose()
	return true


## Chi abita i mondi: animali veri, simili di chi gioca, creature inventate.
func g_dwellers() -> bool:
	for stage in Catalog.stages.size():
		var sim := SimWorld.new({"seed": 7, "stage": stage, "food": 0, "events": false})
		while sim.souls.busy():
			sim.souls.populate(200)
		var p := _one(sim, "omni")
		var all := sim.souls.bots + sim.souls.herds
		var real := all.filter(func(s: Population.Soul) -> bool: return s.folk != "" and s.model.is_empty())
		var kinds := {}
		for s: Population.Soul in real:
			kinds[s.folk] = true
		var mine := all.filter(func(s: Population.Soul) -> bool: return s.model.get("line", "") == p.clan)
		var here: int = Catalog.species.values().filter(func(sp: Dictionary) -> bool: return int(sp.era) == stage).size()
		ok("circa metà sono animali veri", real.size() > all.size() * 0.3 and real.size() < all.size() * 0.8, [stage, real.size(), all.size()])
		ok("si vedono quasi tutte le specie del mondo", kinds.size() >= here * 0.8, [stage, kinds.size(), here])
		ok("qualche branco è della stirpe di chi gioca", mine.size() >= 3 and mine.size() < all.size() * 0.12, [stage, mine.size()])
		_run(sim, 3.0)
		var kin := sim.creatures.values().filter(func(c: SimCreature) -> bool: return c != p and sim.akin(p, c))
		ok("e qualcuno è già nei dintorni", not kin.is_empty() and kin.all(func(c: SimCreature) -> bool: return not c.genes.has("carn_cannibal") or c.clan != p.clan), [stage, kin.size()])
		sim.dispose()
	return true
