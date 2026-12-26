extends Node
## Test unitari headless: ogni funzione t_* è un gruppo indipendente. Argomenti: nomi dei gruppi, oppure part=1/4 per dividerli tra più processi.
## Scrive anche tests/output/parity.json, confrontato poi con le regole JavaScript del backend.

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
	LocalAccount.testing_path = "user://test_unit_profile_%d.json" % OS.get_process_id()
	var wanted := OS.get_cmdline_user_args()
	var names := get_method_list().map(func(m: Dictionary) -> String: return m.name).filter(func(n: String) -> bool: return n.begins_with("t_"))
	if wanted.size() == 1 and wanted[0].begins_with("part="):
		var cut := wanted[0].substr(5).split("/")
		wanted = PackedStringArray(range(names.size()).filter(func(i: int) -> bool: return i % int(cut[1]) == int(cut[0]) - 1).map(func(i: int) -> String: return names[i]))
	for m: Dictionary in get_method_list():
		if str(m.name).begins_with("t_") and (wanted.is_empty() or wanted.has(m.name)):
			group = m.name.substr(2)
			var before := failed
			var t := Time.get_ticks_msec()
			var finished: Variant = await call(m.name)
			ok("gruppo completato", finished == true)      # un errore di script interrompe la funzione
			print("%s %s (%d ms)" % ["PASS" if failed == before else "FAIL", group, Time.get_ticks_msec() - t])
	for p: String in [LocalAccount.testing_path, LocalAccount.testing_path + ".bak"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	print("UNIT: %d verifiche, %d fallite" % [passed + failed, failed])
	get_tree().quit(1 if failed else 0)


## Ogni script del progetto deve caricarsi: un errore in una schermata poco usata salta fuori qui.
func t_scripts_load() -> bool:
	var dirs := ["res://scripts", "res://tests", "res://tools"]
	while not dirs.is_empty():
		var d: String = dirs.pop_back()
		for sub in DirAccess.get_directories_at(d):
			dirs.append(d.path_join(sub))
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".gd"):
				var s: GDScript = load(d.path_join(f))
				ok("script valido", s != null and (s.can_instantiate() or s.is_abstract()), d.path_join(f))
	return true


func t_friends_room() -> bool:
	ok("codice ripulito", FriendsRoom.clean_code(" ab-c 1è2! ") == "ABC12", FriendsRoom.clean_code(" ab-c 1è2! "))
	ok("codice limitato", FriendsRoom.clean_code("abcdefghijklmnop").length() == 12)
	var codes := {}
	for i in 200:
		var c := FriendsRoom.random_code()
		codes[c] = true
		ok("codice casuale valido", c.length() == 6 and FriendsRoom.clean_code(c) == c, c)
	ok("codici casuali diversi", codes.size() > 195, codes.size())
	for bad: String in ["", "1.2.3.4", "1.2.3.4:0", "1.2.3.4:70000", "host.example:80", "1.2.3.4:x"]:
		ok("indirizzo rifiutato", not FriendsRoom._is_address(bad), bad)
	ok("indirizzo accettato", FriendsRoom._is_address("1.2.3.4:24560"))
	# Risposta STUN con indirizzo mascherato, 203.0.113.9:40000.
	var id := PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12])
	var reply := PackedByteArray([1, 1, 0, 12, 0x21, 0x12, 0xA4, 0x42]) + id + PackedByteArray([0, 0x20, 0, 8, 0, 1, (40000 >> 8) ^ 0x21, (40000 & 255) ^ 0x12, 203 ^ 0x21, 0 ^ 0x12, 113 ^ 0xA4, 9 ^ 0x42])
	ok("STUN letto", NatProbe.parse(reply, id) == "203.0.113.9:40000", NatProbe.parse(reply, id))
	ok("STUN di un'altra richiesta ignorato", NatProbe.parse(reply, PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])) == "")
	for n in reply.size():
		NatProbe.parse(reply.slice(0, n), id)      # troncata in ogni punto: nessun errore
	# L'host controlla le creature degli amici.
	var bridge := AccountBridgeFriends.new(true)
	var bp := Blueprint.default_creature("Amica")
	var owned := Array(Catalog.starter_items())
	var good: Dictionary = bridge.authenticate({"account": "local_abc123", "name": "Amica", "blueprint": bp, "owned": owned, "level": 1.0, "mass": 5000.0})
	ok("amico accettato", good.ok and good.party == AccountBridgeFriends.TEAM, good)
	ok("massa dichiarata limitata", good.get("mass", 0.0) <= 600.0, good.get("mass"))
	for bad: Dictionary in [{}, {"account": "local_abc123"}, {"account": "local_abc123", "blueprint": [], "owned": {}}, {"account": "x", "blueprint": bp, "owned": owned}, {"account": "local_abc123", "blueprint": bp, "owned": []}]:
		var res: Dictionary = bridge.authenticate(bad)
		ok("ingresso non valido respinto", not res.ok, bad.keys())
	ok("rivali senza squadra", AccountBridgeFriends.new(false).authenticate({"account": "local_abc123", "blueprint": bp, "owned": owned}).party == "")
	ok("le ricompense degli amici si inoltrano", bridge.relays("local_abc123") and not bridge.relays(str(AccountManager.profile.get("id", "local"))))
	return true


# --- blueprint ---------------------------------------------------------------------------

func t_blueprint_serialization() -> bool:
	for i in 60:
		var bp := Blueprint.sanitize(CreatureGenerator.random(i, 1 + i % 30))
		var back: Dictionary = JSON.parse_string(JSON.stringify(bp))
		ok("salva e ricarica senza differenze", JSON.stringify(Blueprint.sanitize(back)) == JSON.stringify(bp), i)
		ok("ripulire due volte non cambia nulla", JSON.stringify(Blueprint.sanitize(bp)) == JSON.stringify(bp), i)
		var copy := Blueprint.from_text(Blueprint.to_text(bp))
		ok("esporta e importa", not copy.is_empty() and copy.id != bp.id and copy.parts.size() == bp.parts.size(), i)
	return true


func t_blueprint_migration() -> bool:
	var old := {"v": 1, "name": "Antica", "widths": [8, 20, 26, 14], "gap": 24, "parts": [{"id": "mouth_filter", "t": 1.0, "s": 0.0, "mirror": false}, {"id": "flagellum", "t": 0.0, "s": 0.0, "mirror": true}], "colors": ["#112233", "#445566"], "diet": "herb"}
	var bp := Blueprint.sanitize(old)
	ok("schema aggiornato", bp.v == Blueprint.SCHEMA)
	ok("corpo convertito", bp.body.nodes.size() == 4 and is_equal_approx(bp.body.nodes[2].w, 26.0), bp.body)
	ok("colori convertiti", str(bp.colors.p) == "#112233", bp.colors)
	ok("l'originale non è stato modificato", old.has("widths"))
	ok("parti note conservate", bp.parts.size() == old.parts.filter(func(p: Dictionary) -> bool: return Catalog.part(p.id) != null).size())
	return true


func t_blueprint_hostile_input() -> bool:
	var junk: Array = [{}, {"parts": "x"}, {"parts": [1, null, {"id": 5}, {"id": "non_esiste"}]}, {"body": []}, {"body": {"nodes": [null, "a", {"w": INF}, {"w": NAN, "g": -1e30}]}},
		{"colors": {"p": "javascript:"}}, {"name": "<b>[url]\n\u202e" + "x".repeat(900)}, {"v": 999}, {"v": "x"}, {"pattern": 4, "material": [], "diet": {}, "spec": null}]
	for j: Dictionary in junk:
		var bp := Blueprint.sanitize(j)
		ok("nodi regolari", bp.body.nodes.size() >= int(Catalog.balance.blueprint.min_nodes) and bp.body.nodes.all(func(n: Dictionary) -> bool: return is_finite(n.w) and is_finite(n.g)), j)
		ok("nome pulito", str(bp.name).length() <= 20 and not str(bp.name).contains("<") and not str(bp.name).contains("["), bp.name)
		StatsCalculator.compute(bp)
	for text: String in ["", "{", "[]", "{\"format\":\"altro\"}", "x".repeat(200000)]:
		ok("testo non valido rifiutato", Blueprint.from_text(text).is_empty())
	return true


## Chi comincia deve trovarsi in acqua libera, in un ambiente non tra i peggiori, con qualcosa da mangiare.
func t_first_spawn() -> bool:
	var fed := 0
	var hard := 0
	for i in 12:
		var sim := _sim({"seed": 900 + i * 7})
		var c := sim.add_player("a", "A", Blueprint.default_creature("A"), 1)
		_run(sim, 0.5)
		var walls := 0
		for k in 12:
			if not sim.world.is_open(c.pos() + Vector2.from_angle(k * TAU / 12.0) * 260.0, 30.0):
				walls += 1
		ok("acqua libera attorno", walls <= 4, walls)
		fed += 1 if sim.foods.ids_near(c.pos(), 700.0).size() >= 6 else 0
		hard += 1 if int(Catalog.biomes[sim.world.biome_at(c.pos())].difficulty) > 3 else 0
	ok("cibo vicino", fed >= 11, fed)
	ok("mai in un ambiente da esperti", hard == 0, hard)
	return true


## Chi arriva dalla 0.4 con una massa enorme non trova aperti mondi in cui non è mai stato.
func t_worlds_open() -> bool:
	var before: Dictionary = AccountManager.profile
	AccountManager.profile = {"stats": {"max_mass": 41806.0, "ascensions": 1.0}}
	ok("dalla 0.4: aperte solo goccia e acque basse", [0, 1, 2, 3, 4].map(func(i: int) -> bool: return AccountManager.stage_open(i)) == [true, true, false, false, false])
	AccountManager.profile = {"stats": {"world": 3.0, "ascensions": 7.0}}
	ok("aperti i mondi raggiunti", [0, 1, 2, 3, 4].map(func(i: int) -> bool: return AccountManager.stage_open(i)) == [true, true, true, true, false])
	AccountManager.profile = before
	return true


func t_ownership() -> bool:
	var bp := Blueprint.default_creature("A")
	var starter := {}
	for i: String in Catalog.starter_items():
		starter[i] = true
	ok("creatura iniziale valida a livello 1", Blueprint.validate(bp, starter, 1) == "", Blueprint.validate(bp, starter, 1))
	var paid := bp.duplicate(true)
	paid.parts.append(Blueprint.new_part("spike_short", 0.5, 0.0))
	ok("parte non posseduta rifiutata", Blueprint.validate(Blueprint.sanitize(paid), starter, 1) == "ERR_BP_OWNED")
	var high := bp.duplicate(true)
	var late: String = Catalog.parts.keys().filter(func(k: String) -> bool: return Catalog.part(k).level >= 8)[0]
	high.parts.append(Blueprint.new_part(late, 0.5, 0.0))
	starter[late] = true
	ok("parte di livello superiore rifiutata", Blueprint.validate(Blueprint.sanitize(high), starter, 1) == "ERR_BP_LEVEL")
	var blind := bp.duplicate(true)
	blind.parts = blind.parts.filter(func(p: Dictionary) -> bool: return Catalog.part(p.id).category != "mouth")
	ok("serve una bocca", Blueprint.validate(Blueprint.sanitize(blind), starter, 1) == "ERR_BP_MOUTH")
	return true


# --- statistiche --------------------------------------------------------------------------

func t_stats() -> bool:
	var base := Blueprint.default_creature("A")
	var a := StatsCalculator.compute(base)
	ok("calcolo ripetibile", JSON.stringify(StatsCalculator.summary(a)) == JSON.stringify(StatsCalculator.summary(StatsCalculator.compute(base))))
	# Rendimenti decrescenti: la seconda coppia di pinne aiuta meno della prima.
	var fin: String = Catalog.parts.keys().filter(func(k: String) -> bool: return Catalog.part(k).category == "propulsion" and Catalog.part(k).level <= 3)[1]
	var speeds := []
	for n in 6:
		var d := base.duplicate(true)
		for i in n:
			d.parts.append(Blueprint.new_part(fin, 0.2 + 0.1 * i, 0.9, Blueprint.SYM_BILATERAL))
		var st := StatsCalculator.compute(Blueprint.sanitize(d))
		speeds.append(st.speed)
		ok("valori finiti", is_finite(st.speed) and is_finite(st.accel) and st.max_health(10.0) > 0.0)
	ok("nessuna crescita illimitata", speeds[5] - speeds[4] < maxf(speeds[1] - speeds[0], 0.02) + 0.001, speeds)
	# Compromesso: la corazza rallenta.
	var tank := base.duplicate(true)
	for i in 4:
		tank.parts.append(Blueprint.new_part("armor_plate", 0.25 + 0.15 * i, 0.5, Blueprint.SYM_BILATERAL))
	var t := StatsCalculator.compute(Blueprint.sanitize(tank))
	ok("la corazza protegge ma rallenta", t.speed < a.speed or t.accel < a.accel, "%.2f/%.2f" % [a.speed, t.speed])
	# Crescendo si diventa più resistenti e meno agili.
	ok("massa: più vita, meno agilità", a.max_health(200.0) > a.max_health(10.0) and a.turn_rate(200.0) < a.turn_rate(10.0))
	return true


# --- economia locale -----------------------------------------------------------------------

## Con «Gioca» chi ospita è uno sconosciuto: ricompense e mondi strani non devono fare danni.
func t_stranger_host() -> bool:
	var so_far := {"since": Time.get_ticks_msec(), "dna": 0, "xp": 0}
	var cap := int(Catalog.num("economy/max_commit_dna"))
	var got := AccountBridgeFriends.clean_reward({"dna": 1e12, "xp": INF, "counters": {"kills": 3.0, "falso": "x", "enorme": 1e30, "sotto": -5.0}, "discoveries": ["surface", "luna", 7, "surface"], "creature": "c_1"}, so_far)
	ok("DNA limitato", got.dna == cap, got.dna)
	ok("numeri impossibili scartati", got.xp == 0 and not got.counters.has("falso") and not got.counters.has("sotto") and got.counters.enorme <= 1e6, got)
	ok("scoperte solo di ambienti veri", got.discoveries == ["surface"], got.discoveries)
	ok("il limite vale per tutta la partita", AccountBridgeFriends.clean_reward({"dna": 4000}, so_far).dna == 0)
	so_far.since -= 600000
	ok("dopo dieci minuti c'è di nuovo spazio", AccountBridgeFriends.clean_reward({"dna": 1500}, so_far).dna == 1500)
	for junk: Variant in [null, [], "x", {}, {"counters": [], "discoveries": {}, "dna": {}}]:
		ok("ricompensa malformata", AccountBridgeFriends.clean_reward(junk, so_far).dna == 0, junk)
	var w := {"seed": 5.0, "radius": Catalog.stage(0).radius, "stage": 0.0, "biome": "surface"}
	ok("mondo normale accettato", GameClient._world_ok(w))
	ok("mare accettato", GameClient._world_ok({"seed": 5.0, "radius": Catalog.stage(2).radius, "stage": 2.0, "biome": "gorgonia"}))
	for bad: Dictionary in [{"radius": 1e9}, {"radius": NAN}, {"radius": "x"}, {"stage": 9.0}, {"stage": -1.0}, {"biome": "luna"}, {"biome": 3}, {"seed": null}]:
		var x := w.duplicate()
		x.merge(bad, true)
		ok("mondo impossibile rifiutato", not GameClient._world_ok(x), bad)
	return true


## Copia in rete: il registro deve sempre tornare con il saldo, anche dopo migliaia di partite.
func t_cloud_doc() -> bool:
	var sum := func(d: Dictionary) -> int: return d.ledger.reduce(func(n: int, e: Dictionary) -> int: return n + int(e.amount), 0)
	var acc := LocalAccount.fresh("Nilo")
	ok("profilo nuovo non scritto su disco", acc.d.name == "Nilo" and acc.d.dna == 2000)
	for i in 1700:
		acc.record(3, "match", "gameplay", "m%d" % i)
	acc.buy(["spike_short"])
	ok("registro contenuto", acc.d.ledger.size() <= 1501, acc.d.ledger.size())
	ok("la somma torna", sum.call(acc.d) == acc.d.dna and acc.d.ledger.filter(func(e: Dictionary) -> bool: return e.type == "grant").size() == 1, [sum.call(acc.d), acc.d.dna])
	acc.save_creature(Blueprint.default_creature("Una"), true)
	var doc := acc.cloud_doc()
	ok("niente versioni precedenti nella copia", not doc.has("history") and acc.d.has("history"))
	ok("copia sotto il limite del servizio", JSON.stringify(doc).length() < 900000, JSON.stringify(doc).length())
	var back := LocalAccount.new()
	ok("andata e ritorno", back.read(JSON.parse_string(JSON.stringify(doc))) and back.d.dna == acc.d.dna and back.d.creatures.size() == 1 and back.d.has("history"))
	ok("uguali: nessun conflitto", CloudAccount.contains(back.d, acc.d) and CloudAccount.contains(acc.d, back.d))
	acc.commit("altro:1", {"dna": 5, "xp": 9, "counters": {}, "discoveries": [], "creature": ""})
	ok("chi ha giocato di più contiene l'altro", CloudAccount.contains(acc.d, back.d) and not CloudAccount.contains(back.d, acc.d))
	back.commit("qui:1", {"dna": 5, "xp": 9, "counters": {}, "discoveries": [], "creature": ""})
	ok("giocato da entrambe le parti: si chiede", not CloudAccount.contains(acc.d, back.d) and not CloudAccount.contains(back.d, acc.d))
	# Profili della 0.3.0: le voci più vecchie erano state tolte e la somma non tornava.
	var old: Dictionary = acc.d.duplicate(true)
	old.ledger = old.ledger.filter(func(e: Dictionary) -> bool: return e.idem != "match:earlier")
	old.ledger.append({"id": "x", "amount": 0, "type": "match", "reason": "gameplay", "created_at": 1.0, "balance_before": 0, "balance_after": 0, "idem": "x"})
	var fixed := LocalAccount.new()
	ok("vecchio registro riparato", sum.call(old) != old.dna and fixed.read(old) and sum.call(fixed.d) == fixed.d.dna, [sum.call(old), old.dna])
	for junk: Variant in [null, [], {}, {"dna": 5, "xp": 1, "ledger": {}}, acc.d.merged({"creatures": [3]}, true), acc.d.merged({"dna": "tanti"}, true), acc.d.merged({"ledger": [{}]}, true)]:
		ok("profilo malformato rifiutato", not LocalAccount.new().read(junk))
	ok("password mai in chiaro", CloudAccount._seal("Nilo", "segreta123").length() == 64 and CloudAccount._seal(" NILO", "segreta123") == CloudAccount._seal("nilo", "segreta123") and CloudAccount._seal("altro", "segreta123") != CloudAccount._seal("nilo", "segreta123"))
	return true


func t_local_economy() -> bool:
	var acc := LocalAccount.new()
	acc.create("Nilo")
	ok("2000 DNA iniziali", acc.d.dna == 2000)
	ok("il bonus non si ripete", not acc.record(2000, "grant", "signup", "signup:" + acc.d.id) and acc.d.dna == 2000)
	ok("acquisto riuscito", acc.buy(["spike_short"]).ok)
	var after: int = acc.d.dna
	ok("prezzo scalato", after == 2000 - int(Catalog.item_info("spike_short").cost), after)
	acc.buy(["spike_short"])
	ok("una parte posseduta non si paga due volte", acc.d.dna == after)
	ok("oggetto inesistente", acc.buy(["bacchetta"]).error == "ERR_ITEM")
	var late: String = Catalog.parts.keys().filter(func(k: String) -> bool: return Catalog.part(k).level >= 8)[0]
	ok("livello insufficiente", acc.buy([late]).error == "ERR_LEVEL")
	acc.d.dna = 1
	var dear: String = Catalog.parts.keys().filter(func(k: String) -> bool: return Catalog.part(k).level <= 1 and int(Catalog.item_info(k).cost) > 1 and k != "spike_short")[0]
	ok("DNA insufficiente, nulla cambia", acc.buy([dear]).error == "ERR_DNA" and acc.d.dna == 1 and not acc.owned().has(dear))
	# Ricompense di partita consegnate due volte: contano una.
	var pay := {"dna": 30, "xp": 50, "counters": {"kills": 2.0, "max_mass": 44.0}, "discoveries": ["surface"], "creature": ""}
	acc.commit("m1:1", pay)
	var once := [acc.d.dna, acc.d.xp]
	acc.commit("m1:1", pay)
	ok("ricompensa idempotente", once == [acc.d.dna, acc.d.xp], once)
	acc.commit("m1:2", pay)
	ok("scoperta del bioma premiata una volta", acc.d.dna == once[0] + 30, acc.d.dna)
	# Il registro torna sempre con il saldo.
	var sum := 0
	for e: Dictionary in acc.d.ledger:
		sum += e.amount
	ok("registro coerente con i movimenti", sum == acc.d.dna + (after - 1), "%d / %d" % [sum, acc.d.dna])
	ok("ricaricamento dal disco", LocalAccount.new().load_from_disk())
	return true


func t_local_corruption() -> bool:
	var acc := LocalAccount.new()
	acc.create("Nilo")
	acc.save_to_disk()
	var f := FileAccess.open(acc.path, FileAccess.WRITE)
	f.store_string("{\"dna\": 20")
	f.close()
	var again := LocalAccount.new()
	ok("profilo rovinato: si usa la copia di riserva", again.load_from_disk() and again.d.dna == 2000)
	return true


func t_missions_and_levels() -> bool:
	var now := 1_800_000_000.0
	ok("4 missioni giornaliere diverse", MissionRules.daily(now).size() == 4)
	ok("rotazione giornaliera", MissionRules.daily(now) != MissionRules.daily(now + 86400.0))
	ok("periodo settimanale", MissionRules.period("weekly", now) != MissionRules.period("weekly", now + 7 * 86400.0))
	for lv in range(1, 100):
		ok("XP crescenti", Progression.xp_for_level(lv + 1) > Progression.xp_for_level(lv), lv)
	ok("livello massimo 100", Progression.level_from_xp(2_000_000_000) == 100, Progression.level_from_xp(2_000_000_000))
	var acc := LocalAccount.new()
	acc.create("Nilo")
	var id: String = MissionRules.active(Time.get_unix_time_from_system())[0]
	ok("missione non completata non riscattabile", acc.claim("mission", id).error == "ERR_MISSION_PROGRESS")
	acc.bump(Catalog.missions[id].stat, 1e9)
	ok("missione riscattata una sola volta", acc.claim("mission", id).ok and acc.claim("mission", id).error == "ERR_MISSION_CLAIMED")
	return true


# --- mondo e simulazione --------------------------------------------------------------------

func _sim(extra: Dictionary = {}) -> SimWorld:
	var cfg := {"seed": 7, "bots": 0, "fauna": 0}
	cfg.merge(extra, true)
	return SimWorld.new(cfg)


func _run(sim: SimWorld, seconds: float) -> Array:
	var events := []
	for i in int(seconds * 20.0):
		sim.tick(0.05)
		events.append_array(sim.out)
		sim.out.clear()
		sim.foods.flush()
	return events


## Raggio del mondo misurato con lo stesso metro in ogni stadio.
func _real_size(stage: int) -> float:
	return float(Catalog.stage(stage).radius) * pow(float(Catalog.stage(stage).scale), 0.4)


## Difetto della 0.4: il cibo che sarebbe nato oltre il confine finiva ammucchiato lungo il bordo.
func t_border() -> bool:
	for stage: int in [0, Catalog.stages.size() - 1]:
		var found := []
		for spot: float in [0.0, 1.0, 2.0, 0.5, 1.5, 2.5]:      # tre volte al bordo, tre al largo
			var sim := _sim({"seed": 12 + floori(spot), "stage": stage, "bots": 0, "fauna": 0, "events": false})
			var c := sim.add_player("a", "A", Blueprint.sanitize(Blueprint.recast(Blueprint.default_creature("A"), stage)), 1)
			var reach := 700.0 * sim.world.view
			var here := Vector2(sim.world.radius - 60.0, 0.0) if spot == floorf(spot) else sim.world.resolve(Vector2(sim.world.radius * 0.5, 0.0), 40.0)
			for k in 40:
				c.motion.pos = here
				c.energy = 50.0
				_run(sim, 1.0)
			var n := 0
			var glued := 0
			for id in sim.foods.ids_near(here, reach):
				if sim.foods.pos[id].distance_to(here) > reach:
					continue
				n += 1
				if sim.foods.pos[id].length() > sim.world.radius - 45.0:
					glued += 1
			var water := 0
			for k in 400:
				if sim.world.within(here + Vector2.from_angle(k * 2.39996323) * reach * sqrt((k + 0.5) / 400.0), 0.0):
					water += 1
			found.append(n / (water / 400.0))
			ok("niente cibo incollato al bordo (stadio %d)" % stage, glued == 0, [glued, n])
			sim.dispose()
		ok("al bordo c'è meno cibo che altrove (stadio %d)" % stage, found[0] + found[1] + found[2] < (found[3] + found[4] + found[5]) * 0.6 and found.min() >= 0.0 and found[3] + found[4] + found[5] > 20.0, found)
	return true


func t_world_generation() -> bool:
	for stage in Catalog.stages.size():
		var size := float(Catalog.stage(stage).radius)
		ok("ogni stadio è molto più grande del precedente", stage == 0 or _real_size(stage) > 2.0 * _real_size(stage - 1) and size > float(Catalog.stage(stage - 1).radius), size)
		for biome: String in Catalog.biomes_of(stage):
			var w := WorldDef.generate(99, biome, size, stage)
			var x := WorldDef.generate(99, biome, size, stage)
			ok("ogni stadio ha solo i propri ambienti", w.sites.all(func(s: Dictionary) -> bool: return Catalog.biome_in(s.biome, stage)) and w.sites.size() >= 5, biome)
			ok("stesso seme, stesso mondo", w.signature == x.signature and w.rocks.size() == x.rocks.size() and w.chambers == x.chambers and str(w.rocks[3]) == str(x.rocks[3]), biome)
			ok("semi diversi, mondi diversi", w.signature != WorldDef.generate(100, biome, size, stage).signature, biome)
			ok("bioma principale al centro", w.biome_at(Vector2.ZERO) == biome, w.biome_at(Vector2.ZERO))
			ok("camere evolutive presenti e libere da rocce", w.chambers.size() >= 3 and Array(w.chambers).all(func(c: Vector2) -> bool: return w.resolve(c, 40.0).distance_to(c) < 1.0), biome)
			ok("acqua calma nelle camere", Array(w.chambers).all(func(c: Vector2) -> bool: return w.current_at(c, 5.0).length() < 0.01), biome)
			ok("dentro i confini", w.resolve(Vector2(99999, 0), 20.0).length() <= w.radius)
	return true


## Un dispositivo che calcola il mondo in modo anche solo leggermente diverso riceve quello esatto da chi ospita.
func t_geometry() -> bool:
	for stage in Catalog.stages.size():
		var st := Catalog.stage(stage)
		var a := WorldDef.generate(77 + stage, str(st.main), float(st.radius), stage)
		var data := a.pack()
		var b := a.with_geometry(data)
		ok("stadio %d: geometria intera in %d KB" % [stage, data.size() / 1024], b != null and b.signature == a.signature and data.size() < 300000 and b.sites.size() == a.sites.size() and b.hotspots.size() == a.hotspots.size() and b.vents == a.vents)
		var same := true
		var rng := RandomNumberGenerator.new()
		for i in 300:
			var p := Vector2.from_angle(rng.randf() * TAU) * rng.randf() * a.radius
			same = same and a.biome_at(p) == b.biome_at(p) and a.resolve(p, 40.0).is_equal_approx(b.resolve(p, 40.0)) and a.current_at(p, 3.0).is_equal_approx(b.current_at(p, 3.0))
		ok("stadio %d: stessi ambienti, ostacoli e correnti" % stage, same)
	var w := WorldDef.generate(5, "surface", 6000.0, 0)
	var good := w.pack()
	ok("dati troncati o inventati: rifiutati", w.with_geometry(PackedByteArray()) == null and w.with_geometry(good.slice(0, good.size() / 2)) == null and w.with_geometry(Crypto.new().generate_random_bytes(400)) == null)
	# Chi ospita ha una roccia spostata: il client se ne accorge, la chiede e gioca nel mondo giusto.
	var pair := TransportLocal.pair()
	var server := GameServer.new()
	add_child(server)
	server.setup(pair[0], AccountBridgeLocal.new(), {"seed": 5, "biome": "surface", "radius": 6000.0, "bots": 3, "fauna": 3})
	server.sim.world.rocks[0].pos += Vector2(12.0, 0.0)
	server.sim.world._sign()
	var client := GameClient.new()
	add_child(client)
	var bp := Blueprint.default_creature("Prova")
	client.start_local(pair[1], {"name": "Prova", "blueprint": bp, "account": "prova"})
	var end := Time.get_ticks_msec() + 5000
	while client.phase != GameClient.Phase.PLAYING and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	ok("mondo diverso: si riceve quello di chi ospita", client.phase == GameClient.Phase.PLAYING and client.borrowed == 1 and client.world.signature == server.sim.world.signature and client.world.rocks[0].pos == server.sim.world.rocks[0].pos, client.phase)
	client.queue_free()
	server.queue_free()
	return true


func t_ipv6() -> bool:
	ok("indirizzi riconosciuti", ["1.2.3.4:5", "[2001:db8::1]:24560"].all(FriendsRoom._is_address) and not ["2001:db8::1:24560", "[1.2.3.4:5", "1.2.3.4:0", "ciao:5", "[2001:db8::1]:99999", ""].any(FriendsRoom._is_address))
	var port := NatProbe.free_port(28450)
	var host := TransportPeer.listen_enet(port, 4)
	var guest := TransportPeer.connect_url("enet://[::1]:%d" % port)
	ok("canali aperti", host != null and guest != null)
	if host == null or guest == null:
		return false
	host.punch("[::1]:%d" % port, PackedByteArray([0]))
	var end := Time.get_ticks_msec() + 4000
	while guest.status() != 1 and Time.get_ticks_msec() < end:
		host.poll()
		guest.poll()
		await get_tree().process_frame
	ok("ci si collega con IPv6", guest.status() == 1)
	guest.close()
	host.close()
	return true


func t_feeding_and_growth() -> bool:
	var sim := _sim()
	var c := sim.add_player("a", "A", Blueprint.default_creature("A"), 1)
	var kind: String = "algae" if Catalog.foods.has("algae") else Catalog.food_ids[0]
	for i in 12:
		sim.add_food(c.pos() + Vector2.from_angle(c.motion.angle) * (20.0 + i * 3.0), kind)
	c.dir = Vector2.from_angle(c.motion.angle)
	var events := _run(sim, 2.0)
	ok("mangiando si cresce", c.mass > 10.0 and c.life.food > 0, "massa %.1f, cibo %d" % [c.mass, c.life.food])
	ok("mangiando si guadagnano DNA e XP", c.life.xp > 0.0 and c.life.dna >= 0.0)
	c.mass = 24.9
	sim.add_mass(c, 60.0)
	events = _run(sim, 0.2)
	ok("passaggio di stadio annunciato", events.any(func(e: Dictionary) -> bool: return e.t == "tier"), Progression.tier_of(c.mass))
	sim.dispose()
	return true


## Dalla goccia alle acque basse al mare: annuncio, invulnerabilità, passaggio di mondo senza scatti e senza perdere nulla.
func t_metamorphosis() -> bool:
	for stage in Catalog.stages.size() - 1:
		var here := Catalog.stage(stage)
		var sim := _sim({"stage": stage})
		var body := Blueprint.sanitize(Blueprint.recast(Blueprint.default_creature("A"), stage))
		var c := sim.add_player("a", "A", body, 1)
		var goal := float(here.ascend)
		ok("alla soglia si entra in un nuovo livello di crescita", Progression.tier_of(goal) > Progression.tier_of(goal - 1.0), goal)
		c.mass = goal / float(here.scale) + 1.0
		var events := _run(sim, 0.2)
		ok("metamorfosi annunciata", events.any(func(e: Dictionary) -> bool: return e.t == "ascend_begin"))
		var foe := sim.add_player("b", "B", body, 1)
		foe.protect_until = 0.0
		c.protect_until = 0.0
		ok("intoccabile durante la metamorfosi", not sim.hostile(foe, c) and not sim.hostile(c, foe))
		c.dock_progress = -1.0
		ok("niente camera evolutiva durante la metamorfosi", sim.world.chamber_at(c.pos()) < 0 or sim.begin_dock(c) == "ERR_DOCK_ASCEND")
		events = _run(sim, Catalog.num("ascend/swell_s") + 0.2)
		ok("metamorfosi compiuta una volta sola", events.filter(func(e: Dictionary) -> bool: return e.t == "ascend").size() == 1)
		ok("al riparo mentre si cambia corpo", c.docked)
		c.counters["food_eaten"] = 7.0
		c.pending_dna = 40.0
		var before := sim.shown(c)
		var prey := sim.spawn_custom(CreatureGenerator.random(4, 4, "grazer", {}, stage), c.mass * 0.2, c.pos() + Vector2(c.radius() * 2.0, 0), SimCreature.Kind.FAUNA, AiBrain.Mode.DUMMY)
		_run(sim, 0.05)
		var near := sim.neighbours(c)
		ok("chi era vicino viene ricordato", near.size() >= 1 and not near.any(func(n: Dictionary) -> bool: return n.m > before * 0.75), near.size())
		var ratio := prey.radius() / c.radius()
		var next := SimWorld.new({"seed": 5, "stage": stage + 1, "bots": 6, "fauna": 40, "events": false})
		c.set_blueprint(Blueprint.sanitize(Blueprint.recast(body, stage + 1)))
		var count := next.creatures.size()
		var n := next.adopt(c, sim, near)
		ok("mappa molto più grande", next.world.radius > sim.world.radius * 1.2 and _real_size(stage + 1) > _real_size(stage) * 2.0, [sim.world.radius, next.world.radius])
		ok("la massa mostrata non fa salti", absf(next.shown(n) - before) < before * 0.02, [before, next.shown(n)])
		ok("non si perde nulla", n.pending_dna == 40.0 and n.counters.food_eaten == 7.0 and n.counters.ascensions == 1.0 and n.counters.world == stage + 1.0, n.counters)
		var found := next.creatures.values().filter(func(o: SimCreature) -> bool: return str(o.party).begins_with("near_"))
		ok("le creature di prima ci sono ancora", found.size() == near.size() and next.creatures.size() == count + near.size() + 1, found.size())
		ok("e hanno le stesse proporzioni", found.any(func(o: SimCreature) -> bool: return absf(o.radius() / n.radius() - ratio) < 0.12), ratio)
		var big := next.creatures.values().filter(func(o: SimCreature) -> bool: return o.kind == SimCreature.Kind.BOT and o.mass > n.mass * 2.0)
		_run(next, 3.0)
		ok("creature adatte al nuovo stadio", next.creatures.values().any(func(o: SimCreature) -> bool: return o.era() == stage + 1))
		ok("cibo del nuovo stadio", not Array(next.foods.type).any(func(t: int) -> bool: return Catalog.food_ids[t] in ["algae", "spore", "remains", "nectar"]))
		ok("si ricomincia da piccoli: c'è chi è molto più grande", next.rules.crowd.any(func(k: Dictionary) -> bool: return k.mass[0] > n.mass * 2.2), big.size())
		sim.dispose()
		next.dispose()
	return true


## Nell'oceano si cresce al massimo fino alla taglia dei pesci più grandi: 100.000.
func t_growth_cap() -> bool:
	var last := Catalog.stages.size() - 1
	var sea := SimWorld.new({"seed": 5, "stage": last, "bots": 60, "fauna": 0, "events": false})
	var c := sea.add_player("a", "A", Blueprint.sanitize(Blueprint.recast(Blueprint.default_creature("A"), last)), 1)
	for i in 9000:
		sea.add_mass(c, c.mass * 0.04)
	ok("la crescita si ferma alla taglia massima", c.mass <= float(sea.rules.cap) * 1.001 and c.mass > float(sea.rules.cap) * 0.97, c.mass)
	ok("il traguardo di 100.000 è raggiungibile", sea.shown(c) >= 100000.0 and Progression.tier_of(sea.shown(c)) == Catalog.balance.mass.tiers.size() - 1, sea.shown(c))
	var masses := sea.creatures.values().filter(func(o: SimCreature) -> bool: return o.kind == SimCreature.Kind.BOT).map(func(o: SimCreature) -> float: return o.mass)
	ok("nessun pesce supera quella taglia", masses.max() <= float(sea.rules.cap) and masses.max() > float(sea.rules.cap) * 0.7, masses.max())
	ok("taglie molto diverse tra loro", masses.max() > masses.min() * 6.0, masses.min())
	sea.dispose()
	return true


## Il corpo di ogni stadio: niente organi del precedente, tutto ciò che serve, una sola stirpe.
func t_eras() -> bool:
	for i in 40:
		var level := 1 + i % 30
		var bp := Blueprint.sanitize(CreatureGenerator.random(i, level))
		ok("nasce adatta alla goccia", Blueprint.misfits(bp).is_empty() and Blueprint.lacks(bp).is_empty(), i)
		for era in range(1, Catalog.stages.size()):
			var limit := Progression.complexity_limit(level)
			var raw := bp.duplicate(true)
			raw.era = era
			ok("senza cambiare corpo non si passa", not Blueprint.misfits(raw).is_empty() or not Blueprint.lacks(raw).is_empty(), i)
			var next := Blueprint.sanitize(Blueprint.recast(bp, era, limit))
			ok("evoluzione suggerita completa", Blueprint.misfits(next).is_empty() and Blueprint.lacks(next).is_empty() and next.era == era, [i, era, Blueprint.misfits(next), Blueprint.lacks(next)])
			ok("alla portata del livello", Blueprint.complexity(next) <= maxi(limit, 26), [i, era, Blueprint.complexity(next), limit])
			ok("stessa stirpe, stessi colori", next.line == bp.line and next.colors == bp.colors)
			ok("cambia davvero aspetto", JSON.stringify(next.parts) != JSON.stringify(bp.parts) and next.body.nodes != bp.body.nodes, i)
			var again := Blueprint.sanitize(Blueprint.recast(next, era, limit))
			ok("ripeterla non cambia nulla", JSON.stringify(again.parts) == JSON.stringify(next.parts), i)
	# Le voci dell'elenco nell'editor si risolvono una alla volta.
	var m := EditorModel.new()
	m.level = 5
	var start := Blueprint.default_creature("Uno")
	start.era = 1
	m.load_blueprint(start, {})
	var wrong := Blueprint.misfits(m.bp)
	ok("l'editor segnala ciò che non va più bene", not wrong.is_empty() and wrong.all(func(x: Variant) -> bool: return x is String or m.flagged(x)), wrong)
	for guard in 30:
		var left := Blueprint.misfits(m.bp)
		if left.is_empty():
			break
		m.swap_out(left[0] if left[0] is String else str(m.bp.parts[left[0]].id))
	ok("tutte le voci si possono cambiare", Blueprint.misfits(m.bp).is_empty(), Blueprint.misfits(m.bp))
	for need: String in Blueprint.lacks(m.bp):
		m.grow(need)
	ok("tutto ciò che manca può crescere", Blueprint.lacks(m.bp).is_empty(), Blueprint.lacks(m.bp))
	var free := {}
	for i: String in Catalog.starter_items():
		free[i] = true
	var done := Blueprint.sanitize(m.bp)
	ok("il corpo nuovo non costa nulla", Blueprint.validate(done, free, 5) == "", Blueprint.validate(done, free, 5))
	start = Blueprint.sanitize(start)
	ok("il corpo vecchio è rifiutato", Blueprint.validate(start, free, 5) == "ERR_BP_ERA", Blueprint.validate(start, free, 5))
	return true


## Le forme della stessa stirpe occupano un posto solo e non si resta mai senza microrganismo.
func t_lines() -> bool:
	var acc := LocalAccount.new()
	acc.create("Nilo")
	var one := Blueprint.default_creature("Una")
	acc.save_creature(one, true)
	var slots := Progression.creature_slots(1)
	while Progression.lines(acc.d.creatures) < slots:
		acc.save_creature(Blueprint.default_creature("Altra"), false)
	ok("posti finiti", acc.save_creature(Blueprint.default_creature("Troppa"), false).get("error", "") == "ERR_SLOTS")
	for era in range(1, Catalog.stages.size()):
		var form := Blueprint.sanitize(Blueprint.recast(one, era, Progression.complexity_limit(1)))
		form.id = Blueprint.new_id()
		var got: Dictionary = acc.save_creature(form, false)
		ok("la forma evoluta sta nello stesso posto", got.get("ok", false), got)
		form = form.duplicate(true)
		form.id = Blueprint.new_id()
		ok("una sola forma per stadio e stirpe", acc.save_creature(form, false).get("error", "") == "ERR_SLOTS")
	var micro: Array = acc.d.creatures.filter(func(c: Dictionary) -> bool: return int(c.blueprint.get("era", 0)) == 0)
	for c: Dictionary in micro:
		acc.delete_creature(c.id)
	ok("resta almeno un microrganismo", acc.d.creatures.any(func(c: Dictionary) -> bool: return int(c.blueprint.get("era", 0)) == 0))
	return true


## Le creature che nella goccia andavano combattute, dopo spariscono in un boccone; un giocatore mai.
func t_one_bite() -> bool:
	for stage in range(1, Catalog.stages.size()):
		var sea := SimWorld.new({"seed": 6, "stage": stage, "bots": 0, "fauna": 0, "food": 0, "events": false})
		var bp := Blueprint.recast(Blueprint.default_creature("Pesce"), stage)
		bp.diet = "carn"
		var c := sea.add_player("a", "A", Blueprint.sanitize(bp), 5)
		c.protect_until = 0.0
		var small := c.mass * 0.08
		var ahead := func(k: float) -> Vector2: return c.pos() + Vector2.from_angle(c.motion.angle) * c.radius() * k
		var prey := sea.spawn_custom(CreatureGenerator.random(3, 6, "hunter"), small, ahead.call(1.4), SimCreature.Kind.FAUNA, AiBrain.Mode.DUMMY)
		var before := c.mass
		c.dir = Vector2.from_angle(c.motion.angle)
		var events := _run(sea, 1.0)
		ok("ingoiata in un boccone, senza attaccare", not prey.alive and events.any(func(e: Dictionary) -> bool: return e.t == "death" and e.cause == "swallow"), prey.health)
		ok("un solo morso: tutti i punti della preda", absf(c.mass - before - small) < small * 0.03 + before * 0.004 and c.counters.get("swallowed", 0.0) == 1.0, [before, small, c.mass])
		ok("nessun colpo ricevuto o dato: è un boccone", not events.any(func(e: Dictionary) -> bool: return e.t == "fx" and e.k == "hit"))
		var other := sea.add_player("b", "B", Blueprint.sanitize(bp), 1)
		other.protect_until = 0.0
		other.mass = small
		other.motion.pos = ahead.call(1.4)
		other.health = other.stats.max_health(small)
		_run(sea, 0.1)
		ok("un altro giocatore si mangia in un colpo solo, con tutti i suoi punti", not other.alive and c.mass > before + small * 1.94, [before, small, c.mass])
		var hunter := sea.spawn_custom(bp, c.mass, Vector2(3000, 0), SimCreature.Kind.BOT, AiBrain.Mode.DUMMY)
		ok("un animale del gioco non mangia mai un giocatore in un colpo solo", not sea._can_swallow(hunter, sea.add_player("d", "D", Blueprint.sanitize(bp), 1, "", small)))
		sea.dispose()
	return true


func t_starvation_and_death() -> bool:
	var sim := _sim()
	var c := sim.add_player("a", "A", Blueprint.default_creature("A"), 1)
	c.protect_until = 0.0
	c.health = -1000.0
	var events := _run(sim, 0.1)
	ok("morte segnalata", not c.alive and events.any(func(e: Dictionary) -> bool: return e.t == "death"))
	sim.dispose()
	return true


func t_food_reachable() -> bool:
	for stage in Catalog.stages.size():
		var sim := _sim({"seed": 9, "stage": stage, "events": false})
		_run(sim, 1.0)
		var total := 0
		var buried := 0
		for id in sim.foods.ids_near(Vector2.ZERO, sim.world.radius):
			total += 1
			for i in sim.world.rocks_near(sim.foods.pos[id]):
				# Un corpo appena nato (raggio circa 14) arriva a sfiorarlo con la bocca.
				if sim.foods.pos[id].distance_to(sim.world.rocks[i].pos) < sim.world.rocks[i].r - 6.0:
					buried += 1
					break
		ok("cibo raggiungibile, non sepolto nei sassi (stadio %d)" % stage, total > 150 and buried <= total * 0.005, [buried, total])
		sim.dispose()
	return true


func t_party_bonus() -> bool:
	for n in range(1, 6):
		var sim := _sim()
		var list: Array[SimCreature] = []
		for i in n:
			list.append(sim.add_player("p%d" % i, "P", Blueprint.default_creature("P"), 1, "GRUPPO"))
		for c in list:
			c.motion.pos = Vector2(i_offset(c.id), 0)
			c.last_activity = 0.0
		sim.time = 1.0
		sim.gain_xp(list[0], 100.0)
		var want := 100.0 * (1.0 + float(Catalog.balance.party.xp_bonus[str(n)]))
		ok("bonus con %d membri" % n, is_equal_approx(list[0].life.xp, want), list[0].life.xp)
		if n > 1:
			sim.time = 500.0
			list[0].last_activity = 500.0
			list[0].life.xp = 0.0
			sim.gain_xp(list[0], 100.0)
			ok("compagni inattivi: nessun bonus", is_equal_approx(list[0].life.xp, 100.0), list[0].life.xp)
			ok("nessun fuoco amico", not sim.hostile(list[0], list[1]))
			list[0].protect_until = 0.0
			list[1].protect_until = 0.0
			ok("nessun danno tra compagni", sim.hostile(list[0], list[1]) == false)
		sim.dispose()
	return true


func i_offset(id: int) -> float:
	return float(id % 5) * 60.0


func t_evolution_chamber() -> bool:
	var sim := _sim()
	var c := sim.add_player("a", "A", Blueprint.default_creature("A"), 1)
	c.motion.pos = Vector2.ZERO if sim.world.chamber_at(Vector2.ZERO) < 0 else Vector2(2000, 0)
	ok("fuori dalla camera non si evolve", sim.begin_dock(c) == "ERR_DOCK_ZONE")
	c.motion.pos = sim.world.chambers[0]
	c.motion.vel = Vector2.ZERO
	sim.time = 100.0
	c.last_combat = 97.0
	ok("non è una fuga dal combattimento", sim.begin_dock(c) == "ERR_DOCK_COMBAT")
	c.last_combat = 0.0
	ok("attivazione accettata", sim.begin_dock(c) == "")
	_run(sim, 1.0)
	ok("non è istantanea", not c.docked)
	_run(sim, 2.0)
	ok("attracco completato", c.docked)
	var enemy := sim.add_player("b", "B", Blueprint.default_creature("B"), 1)
	enemy.protect_until = 0.0
	ok("intoccabile durante l'evoluzione", not sim.hostile(enemy, c))
	var mass := c.mass
	var bp := Blueprint.default_creature("Nuova")
	bp.parts.append(Blueprint.new_part("spike_short", 0.5, 0.0))
	sim.evolve(c, Blueprint.sanitize(bp))
	ok("nuova forma, stessa massa", c.blueprint.parts.size() == bp.parts.size() and is_equal_approx(c.mass, mass))
	sim.dispose()
	return true


func t_ecosystem_stability() -> bool:
	var sim := _sim({"bots": 20, "fauna": 30, "seed": 3})
	var p := sim.add_player("a", "A", Blueprint.default_creature("A"), 1)
	var start := sim.creatures.size()
	for step in 6:
		_run(sim, 5.0)
		for c: SimCreature in sim.creatures.values():
			ok("posizioni e valori finiti", c.motion.pos.is_finite() and is_finite(c.mass) and is_finite(c.health) and c.motion.pos.length() <= sim.world.radius + 1.0)
	ok("popolazione mantenuta", absf(sim.creatures.size() - start) <= start * 0.35, "%d → %d" % [start, sim.creatures.size()])
	ok("cibo presente", sim.foods.count > 100, sim.foods.count)
	sim.dispose()
	return true


# --- rete ----------------------------------------------------------------------------------

## Difetto della 0.5: un animale uscito dalla vista e poi tornato restava invisibile, ma continuava a mordere.
## Regola: tutto ciò che è entro la vista viene trasmesso, con il suo aspetto. Anche tra le alghe, anche con pacchetti persi.
func t_nobody_invisible() -> bool:
	for bad_line: bool in [false, true]:
		var pair := TransportLocal.pair()
		var server := GameServer.new()
		add_child(server)
		server.setup(TransportLag.new(pair[0], 60.0, 50.0, 0.15) if bad_line else pair[0], AccountBridgeLocal.new(), {"seed": 5, "biome": "surface", "radius": 6000.0, "bots": 0, "fauna": 0, "food": 0.0})
		var client := GameClient.new()
		add_child(client)
		client.start_local(pair[1], {"name": "Prova", "blueprint": Blueprint.default_creature("Prova"), "account": "prova"})
		var end := Time.get_ticks_msec() + 6000
		while client.phase != GameClient.Phase.PLAYING and Time.get_ticks_msec() < end:
			await get_tree().process_frame
		var tag := "con pacchetti persi: " if bad_line else ""
		ok(tag + "in gioco", client.phase == GameClient.Phase.PLAYING)
		var sim := server.sim
		var me: SimCreature = sim.creatures[client.my_id]
		me.protect_until = INF
		var others: Array[SimCreature] = []
		for i in 24:
			others.append(sim.spawn_custom(CreatureGenerator.random(100 + i, 8, "hunter", {}, 0), 14.0, me.motion.pos + Vector2(4000.0, 0.0), SimCreature.Kind.BOT, AiBrain.Mode.DUMMY))
		var unseen := 0
		var checked := 0
		for turn in 6:
			var near := turn % 2 == 0
			for i in others.size():
				var o := others[i]
				o.protect_until = INF
				o.cover = 1.0
				o.far = near and i % 3 == 0       # il conto dei lontani è in ritardo quando ci si muove in fretta
				o.motion.pos = me.motion.pos + Vector2.from_angle(TAU * i / others.size()) * (420.0 if near else 4000.0)
				o.motion.vel = Vector2.ZERO
			var stop := Time.get_ticks_msec() + 900
			while Time.get_ticks_msec() < stop:
				await get_tree().process_frame
			if near:
				for o in others:
					if not sim.creatures.has(o.id):
						continue      # tolto dal mondo mentre era lontano da tutti
					checked += 1
					var e: GameClient.Entity = client.entities.get(o.id)
					if e == null or e.version != o.bp_version or e.blueprint.is_empty():
						unseen += 1
			else:
				ok(tag + "fuori vista: dimenticati", others.all(func(o: SimCreature) -> bool: return not client.entities.has(o.id)))
		ok(tag + "tutti visibili a ogni ritorno", unseen == 0 and checked > 50, "%d volte invisibile su %d" % [unseen, checked])
		client.queue_free()
		server.queue_free()
	return true


func t_snapshot_codec() -> bool:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var history := {}
	var base := {}
	var base_seq := Protocol.NO_BASE
	for seq in range(1, 80):
		var now := {}
		for id in range(1, 30):
			if r.randf() < 0.85:
				var q := PackedInt32Array()
				q.resize(Protocol.Q_SIZE)
				for i in 8:
					q[i] = r.randi_range(0, 65535 if i in [0, 1, 4] else 255)
				if base.has(id) and r.randf() < 0.6:
					q = base[id]
				now[id] = q
		var me := [7, 1.5, -2.5, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 3, [0.1, 0.0, 2.0, 25.0]]
		var data := SnapshotCodec.encode(seq, base_seq, 12.5, 9, me, now, base)
		var got := SnapshotCodec.decode(data, history)
		ok("delta ricostruito esattamente", got.state.size() == now.size() and now.keys().all(func(id: int) -> bool: return got.state[id] == now[id]), seq)
		history[seq] = got.state
		if r.randf() < 0.7:
			base = now
			base_seq = seq
	ok("base mancante riconosciuta", SnapshotCodec.decode(SnapshotCodec.encode(90, 1234, 1.0, 0, [], {}, {}), {}).is_empty())
	return true


func t_motion_prediction() -> bool:
	# Lo stesso codice di moto con gli stessi comandi dà lo stesso risultato: è la base della predizione.
	var w := WorldDef.generate(11, "surface", 5200.0)
	var st := StatsCalculator.compute(Blueprint.default_creature("A"))
	var a := Motion.State.new()
	var b := Motion.State.new()
	for i in 600:
		var d := Vector2.from_angle(i * 0.03)
		Motion.step(a, d, i % 50 < 10, st, 14.0, 1.0, w, i * 0.05, 0.05)
		Motion.step(b, d, i % 50 < 10, st, 14.0, 1.0, w, i * 0.05, 0.05)
	ok("moto deterministico", a.pos == b.pos and a.angle == b.angle)
	ok("velocità entro il massimo", a.vel.length() <= st.max_speed(14.0) * Catalog.num("motion/sprint_mult") * 1.05)
	return true


# --- parità con il backend --------------------------------------------------------------------

func t_parity_export() -> bool:
	var out := {"creatures": [], "levels": [], "missions": [], "starter": Array(Catalog.starter_items())}
	var starter := {}
	for i: String in out.starter:
		starter[i] = true
	for i in 240:
		var level := 1 + i % 40
		var era := i % 3
		var bp := Blueprint.sanitize(CreatureGenerator.random(i * 13 + 1, level + (i % 5) * 4, "", {}, era))
		if i % 7 == 0:
			bp.era = (era + 1) % 3      # anche corpi non adatti allo stadio dichiarato
		var all := {}
		for item in Blueprint.required_items(bp):
			all[item] = true
		out.creatures.append({"bp": bp, "level": level, "complexity": Blueprint.complexity(bp), "misfits": Blueprint.misfits(bp), "lacks": Blueprint.lacks(bp), "items": Array(Blueprint.required_items(bp)), "owned": Blueprint.validate(bp, all, level), "starter": Blueprint.validate(bp, starter, level)})
	for xp in range(0, 400000, 1777):
		var l := Progression.level_from_xp(xp)
		out.levels.append([xp, l, Progression.complexity_limit(l), Progression.cosmetic_limit(l), Progression.creature_slots(l), Progression.level_up_dna(l)])
	for d in 40:
		var t := 1_790_000_000.0 + d * 86400.0 * 1.37
		out.missions.append([t, Array(MissionRules.daily(t)), MissionRules.period("daily", t), MissionRules.period("weekly", t)])
	FileAccess.open("res://tests/output/parity.json", FileAccess.WRITE).store_string(JSON.stringify(out))
	return true
