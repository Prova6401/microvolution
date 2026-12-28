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

## Quale strada provare secondo le due reti, e come si cerca un passaggio verso una rete mobile.
func t_ways() -> bool:
	var home := {"pub": "203.0.113.5:24560", "sym": false, "fan": 1, "lan": ["192.168.1.4:24560"], "v6": ""}
	var mobile := {"pub": "198.51.100.9:40110", "sym": true, "fan": 1, "lan": ["10.0.0.7:24560"], "v6": "", "seen": [40110, 40111]}
	var other := mobile.merged({"pub": "198.51.100.77:9000"}, true)
	ok("casa e casa: collegamento normale", HostFinder.way_to(home, home.merged({"pub": "203.0.113.9:24560"}, true)) == HostFinder.Way.PLAIN)
	ok("dai dati mobili verso casa: tanti passaggi", HostFinder.way_to(mobile, home) == HostFinder.Way.FAN)
	ok("da casa verso i dati mobili: si bussa", HostFinder.way_to(home, mobile) == HostFinder.Way.KNOCK)
	ok("due reti mobili: nessuna strada diretta", HostFinder.way_to(mobile, other) == HostFinder.Way.NONE)
	ok("due reti mobili con IPv6: strada diretta", HostFinder.way_to(mobile.merged({"v6": "[2001:db8::1]:24560"}, true), other.merged({"v6": "[2001:db8::2]:24560"}, true)) == HostFinder.Way.PLAIN)
	ok("stessa rete: sempre quella di casa", HostFinder.way_to(mobile, mobile) == HostFinder.Way.PLAIN and str(HostFinder.candidates(home, home, 4.0)[0][0]) == "192.168.1.4:24560")
	ok("chi ha una versione vecchia non sa cercare", HostFinder.way_to(mobile, {"pub": "203.0.113.5:24560", "sym": false}) == HostFinder.Way.PLAIN)
	for bad: Variant in [{}, {"pub": 7, "sym": "x", "lan": "no", "v6": null, "seen": {"a": 1}}, {"pub": "::", "lan": [null, 5, "ciao"]}]:
		ok("indirizzi senza senso: nessun errore", HostFinder.way_to(home, bad) == HostFinder.Way.PLAIN and HostFinder.candidates(home, bad, 4.0) is Array)
	var knock := PortFan.Knock.new(str(mobile.pub), mobile.seen)
	var ports := range(400).map(func(_i: int) -> int: return knock.port())
	ok("si bussa solo a porte possibili", ports.all(func(p: int) -> bool: return p > 1023 and p < 65536))
	ok("metà dei colpi va vicino alle porte già viste", ports.filter(func(p: int) -> bool: return absi(p - 40110) < 260).size() >= 195, ports.filter(func(p: int) -> bool: return absi(p - 40110) < 260).size())
	var strange := PortFan.Knock.new("198.51.100.9:65530", [NAN, "x", -5, 70000, INF])
	ok("porte dichiarate a caso: nessun problema", range(300).all(func(_i: int) -> bool:
		var p := strange.port()
		return p > 1023 and p < 65536))
	return true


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
	# Chi arriva in una partita già cominciata, con qualunque dieta, trova subito qualcosa per la sua bocca.
	var worst := 99
	for stage: int in [0, 2]:
		var sim := _sim({"seed": 77 + stage, "stage": stage})
		for i in 14:
			var c := sim.add_player("g%d" % i, "G", CreatureGenerator.random(500 + i, 8 + stage * 6, ["hunter", "grazer", "omni"][i % 3], {}, stage), 5)
			var good := Array(sim.foods.ids_near(c.pos(), 520.0 * sim.world.view)).filter(func(id: int) -> bool: return SimWorld.food_efficiency(c, Catalog.foods[Catalog.food_ids[sim.foods.type[id]]].kind) >= 0.6).size()
			worst = mini(worst, good)
			sim.remove_creature(c.id)
		sim.dispose()
	ok("nessuno comincia a digiuno", worst >= 3, worst)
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

## Dynamic Island, tacca e foro della fotocamera: i comandi ne stanno fuori anche se il telefono non li dichiara.
func t_screen_edges() -> bool:
	var f := func(said: Vector4, aspect: float, system: String) -> Vector4: return SettingsManager.safe_edges(said, aspect, system)
	ok("iPhone che non dichiara la Dynamic Island", f.call(Vector4.ZERO, 852.0 / 393.0, "ios").x >= 59.0 and f.call(Vector4.ZERO, 852.0 / 393.0, "ios").z >= 59.0)
	ok("iPhone che la dichiara", f.call(Vector4(59, 0, 59, 21), 852.0 / 393.0, "ios") == Vector4(59, 0, 59, 21))
	ok("iPhone senza tacca", f.call(Vector4.ZERO, 16.0 / 9.0, "ios") == Vector4.ZERO)
	ok("foro dichiarato a sinistra, angoli tondi a destra", f.call(Vector4(32, 0, 0, 0), 2.22, "android") == Vector4(38, 0, 18, 0))
	ok("telefono girato: foro a destra", f.call(Vector4(0, 0, 32, 0), 2.22, "android") == Vector4(18, 0, 38, 0))
	ok("foro non dichiarato", f.call(Vector4.ZERO, 2.22, "android").x >= 40.0 and f.call(Vector4.ZERO, 2.22, "android").z >= 40.0)
	ok("tablet Android intero", f.call(Vector4.ZERO, 1.6, "android") == Vector4.ZERO)
	return true


## Come PortOpener, ma senza cercare davvero il router.
class SlowPort extends PortOpener:
	static var closed := 0
	static var _lock := Mutex.new()      # le porte si chiudono su più thread: senza, due somme insieme ne contano una
	func _run() -> void:
		OS.delay_msec(_port % 4)
		external = "prova:%d" % _port
	func close() -> void:
		super()
		_lock.lock()
		closed += 1
		_lock.unlock()


## Difetto della 0.6.0: chi ospitava e abbandonava la partita poteva vedere il gioco chiudersi di colpo, perché la porta del
## router veniva richiusa da un oggetto già cancellato. Con il codice di allora questa prova manda in errore il motore.
func t_leave_host() -> bool:
	var ghosts := []
	for i in 600:
		var p := SlowPort.new()
		p.open(i)
		if i % 3 == 0:
			OS.delay_usec(400)
		if i % 5 != 4:
			p.close_later()      # le altre vengono abbandonate, come se la partita sparisse senza salutare
		ghosts.append(weakref(p))
		p = null
	ok("nessuna sparisce mentre un thread la usa", ghosts[599].get_ref() != null)
	PortOpener.finish()
	ok("tutte richiuse, una volta sola", SlowPort.closed == 600, SlowPort.closed)
	ok("e poi liberate dalla memoria", ghosts.all(func(w: WeakRef) -> bool: return w.get_ref() == null))
	return true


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
	ok("livello massimo dai dati", Progression.level_from_xp(2_000_000_000_000) == int(Catalog.balance.progression.max_level), Progression.level_from_xp(2_000_000_000))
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
		var sim := _sim({"seed": 12, "stage": stage, "events": false})
		var land := sim.pastures
		var found := []
		for reach: float in [sim.world.radius - 60.0, sim.world.radius * 0.6]:      # al bordo e al largo
			var n := 0
			var water := 0.0
			var glued := 0
			for k in 60:
				var key := land.plot_of(Vector2.from_angle(TAU * k / 60.0) * reach)
				if land.plots.has(key):
					continue
				land._due = [key] as Array[Vector2i]
				land.open_next()
				n += land.count(key)
				for x in 6:
					for y in 6:
						water += 1.0 / 36.0 if sim.world.within((Vector2(key) + Vector2(x + 0.5, y + 0.5) / 6.0) * land.side, 0.0) else 0.0
				for x in 3:
					for id in sim.foods.ids_near((Vector2(key) + Vector2(0.5, 0.5)) * land.side, land.side * 0.7):
						glued += 1 if sim.foods.pos[id].length() > sim.world.radius - 45.0 else 0
			found.append(n / water)
			ok("niente cibo incollato al bordo (stadio %d)" % stage, glued == 0, [glued, n])
		ok("al bordo c'è meno cibo che altrove (stadio %d)" % stage, found[0] < found[1] * 0.8 and found[1] > 1.5, found)
		sim.dispose()
	return true


## Nessuno vive attorno al giocatore: creature, giganti, cibo ed eventi hanno un posto loro nella mappa.
func t_scattered() -> bool:
	for stage: int in [0, 2]:
		var sim := SimWorld.new({"seed": 31, "stage": stage})
		var c := sim.add_player("a", "A", Blueprint.sanitize(Blueprint.recast(Blueprint.default_creature("A"), stage)), 5)
		c.protect_until = INF
		_run(sim, 0.2)
		var radius := sim.world.radius
		var souls := sim.souls
		ok("la mappa è abitata ovunque", souls.bots.size() > 300 and [0, 1, 2, 3].all(func(q: int) -> bool: return souls.bots.filter(func(s: Population.Soul) -> bool: return int((s.pos.angle() + PI) / (TAU / 4.0)) % 4 == q).size() > souls.bots.size() * 0.15), souls.bots.size())
		ok("quasi tutti sono lontani", sim.creatures.size() < souls.bots.size() * 0.4, sim.creatures.size())
		var top: Array = sim.leaderboard(8)
		ok("in classifica c'è chi è dall'altra parte del mondo", top.filter(func(r: Dictionary) -> bool: return int(r.i) < 0).size() >= 4 and sim.above(0.1, c) >= souls.bots.size() * 0.9, top.map(func(r: Dictionary) -> int: return int(r.i)))
		var far := sim.events.active.map(func(e: Dictionary) -> float: return e.pos.distance_to(c.pos()) / radius)
		ok("gli eventi nascono sparsi e aspettano", far.size() >= 5 and far.max() > 0.8 and sim.events.active.all(func(e: Dictionary) -> bool: return e.asleep or e.pos.distance_to(c.pos()) < sim.world.view_half(c.mass) * 4.0), far)
		# Chi incontro resta dov'è quando me ne vado: non mi viene riportato accanto.
		var known := sim.creatures.values().filter(func(o: SimCreature) -> bool: return o.kind == SimCreature.Kind.BOT and o.soul != null)
		ok("attorno c'è qualcuno", not known.is_empty())
		if known.is_empty():
			continue
		var met: Population.Soul = known[0].soul
		var label := met.name
		var left_at := c.pos()
		c.motion.pos = sim.world.resolve(-left_at.normalized() * radius * 0.7 if left_at.length() > radius * 0.2 else Vector2(radius * 0.7, 0.0), 40.0)
		_run(sim, 6.0)
		ok("allontanandosi torna lontano", met.live == 0 and (met.name != label or met.pos.distance_to(left_at) < radius * 0.35) and met.pos.distance_to(c.pos()) > sim.bubble(c.mass), [met.name, label, met.pos.distance_to(left_at)])
		ok("nel posto nuovo c'è altra vita", sim.creatures.values().all(func(o: SimCreature) -> bool: return o == c or o.soul == null or o.pos().distance_to(c.pos()) < sim.bubble(c.mass) * 1.6))
		# Il cibo mangiato non torna subito.
		var key := sim.pastures.plot_of(c.pos())
		for k: Vector2i in sim.pastures.plots:
			if int(sim.pastures.plots[k].cap) > int(sim.pastures.plots[key].cap):
				key = k
		var cap := int(sim.pastures.plots[key].cap)
		for id in sim.foods.ids_near((Vector2(key) + Vector2(0.5, 0.5)) * sim.pastures.side, sim.pastures.side * 0.49):
			if sim.pastures.plot_of(sim.foods.pos[id]) == key:
				sim.foods.remove(id)
		_run(sim, 10.0)
		ok("una zona svuotata resta povera", sim.pastures.count(key) <= maxi(roundi(cap * 0.35), 4), [sim.pastures.count(key), cap])
		sim.dispose()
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
	c.mass = 79.9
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
		ok("la taglia da sola non basta", not events.any(func(e: Dictionary) -> bool: return e.t == "ascend_begin"))
		TestKit.travelled(c, sim.world, 1)
		events = _run(sim, 0.2)
		ok("manca una sfida: ancora no", not events.any(func(e: Dictionary) -> bool: return e.t == "ascend_begin"))
		sim.trial(c)
		events = _run(sim, 0.2)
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


## Il cammino verso il mondo successivo: si può sempre completare, resta salvato e non si può inventare.
func t_passage() -> bool:
	for stage in Catalog.stages.size():
		var st := Catalog.stage(stage)
		for seed_value in [3, 71, 9042]:
			var w := WorldDef.generate(seed_value, st.biomes[0] if st.has("biomes") else "surface", float(st.radius), stage)
			var seen := {}
			for i in 3000:
				seen[w.biome_at(Vector2.from_angle(i * 2.39996) * w.radius * 0.96 * sqrt(i / 3000.0))] = seen.get(w.biome_at(Vector2.from_angle(i * 2.39996) * w.radius * 0.96 * sqrt(i / 3000.0)), 0) + 1
			ok("ogni regione richiesta si trova nuotando", w.regions().size() >= 3 and w.regions().all(func(id: String) -> bool: return seen.get(id, 0) >= 15), [stage, seed_value, seen])
			var steps := Passage.progress(w, Passage.empty(), 1.0)
			ok("abbastanza luoghi per il passaggio" if stage < 4 else "l'ultimo mondo non ha un passaggio", steps.is_empty() if stage == 4 else steps.z[1] == int(st.path.zones) and w.hotspots.size() >= steps.z[1] * 1.5, [w.hotspots.size(), steps])
	var world := WorldDef.generate(3, "meadow", 40000.0, 1)
	var stats := {"world": 1.0, "w1_zones": 12.0, "w1_games": 2.0, "w1_b_lagoon": 1.0, "w0_zones": 3.0}
	var p := Passage.from_stats(stats, 1)
	ok("il profilo ricorda il cammino", p.z == 12 and p.g == 2 and p.b.has("lagoon") and not p.free and Passage.from_stats(stats, 0).free, p)
	ok("un mondo già superato chiede solo la taglia", Passage.progress(world, Passage.from_stats(stats, 0), 5.0).size() == 1 and Passage.open(world, {"b": {}, "z": 0, "g": 0, "free": true}, 2500.0))
	var bad := Passage.clean_all([{"b": {"lagoon": true, "../x": true, 7: 1}, "z": INF, "g": -4, "free": 1}, "no", null])
	ok("un cammino falsificato viene ripulito", bad.size() == Catalog.stages.size() and bad[0].b.keys() == ["lagoon"] and bad[0].z >= 0 and bad[0].z <= 9999 and bad[0].g == 0 and not bad[0].free, bad[0])
	var st1 := Catalog.stage(1)
	ok("morire costa, ma non riporta all'inizio", SimWorld.reborn(st1, 800.0) > float(st1.start) * 1.5 and SimWorld.reborn(st1, 800.0) < 800.0 * 0.95 and SimWorld.reborn(st1, 0.0) == float(st1.start), SimWorld.reborn(st1, 800.0))
	var acc := LocalAccount.fresh("Prova")
	acc.save_creature(Blueprint.default_creature("Una", "herb"), true)
	acc.save_creature(Blueprint.default_creature("Due", "carn"), true)
	var one := str(acc.d.creatures[0].blueprint.line)
	var two := str(acc.d.creatures[1].blueprint.line)
	acc.keep_size(1, 1234.4)
	acc.keep_size(2, 5000.0)
	acc.keep_size(2, 0.0)
	acc.set_active(acc.d.creatures[1].id)
	acc.keep_size(1, 77.0)
	var again := LocalAccount.new()
	ok("ogni essere ricorda la sua taglia", again.read(JSON.parse_string(JSON.stringify(acc.d))) and again.d.sizes == {one + ":1": 1234.0, two + ":1": 77.0} and again.profile().sizes == again.d.sizes, again.d.get("sizes"))
	var old: Dictionary = acc.d.duplicate(true)
	old.sizes = {"1": 640.0, "x": 5.0}
	old.races = {}
	old.path = "omni"      # la prima 0.7 aveva una razza sola per tutto l'account
	ok("taglia e razza dell'account passano all'essere in uso", again.read(old) and again.d.sizes == {two + ":1": 640.0} and again.d.races == {two: "omni"} and not again.d.has("path"), [again.d.sizes, again.d.races])
	return true


## Nell'ultimo oceano non c'è un traguardo: i punti salgono sempre, la taglia si ferma solo quando il corpo riempirebbe lo schermo.
func t_growth_endless() -> bool:
	var last := Catalog.stages.size() - 1
	var sea := SimWorld.new({"seed": 5, "stage": last, "bots": 10, "fauna": 0, "events": false})
	var c := sea.add_player("a", "A", Blueprint.sanitize(Blueprint.recast(Blueprint.default_creature("A"), last)), 1)
	var limit := Catalog.num("mass/size_limit")
	var was := 0.0
	var wide := 0.0
	var share := 0.0
	for points: float in [1e5, 2e5, 1e6, 5e6, 9e6, 2e7, 1e8, 1e9, 1e12]:
		c.mass = points / sea.world.scale
		var before := sea.shown(c)
		sea.add_mass(c, 100.0)
		ok("si cresce anche a %d punti" % points, sea.shown(c) > before, sea.shown(c) - before)
		var tier := Progression.tier_of(points)
		ok("gradi in ordine e senza fine", points >= Progression.tier_min(tier) and points < Progression.tier_min(tier + 1) and Progression.tier_name(tier) != "", [points, tier])
		if c.mass < limit:
			ok("più punti, più grandi", c.radius() > wide, c.radius())
		share = c.radius() / sea.world.view_half(c.mass)
		ok("il corpo non riempie mai lo schermo", share < 0.3, share)
		ok("si resta manovrabili", c.stats.max_speed(c.mass) * c.speed_mult(0.0) / sea.world.view_half(c.mass) > 0.1 and c.stats.turn_rate(c.mass) > 0.5, [c.stats.max_speed(c.mass) * c.speed_mult(0.0), c.stats.turn_rate(c.mass)])
		ok("la rete porta la massa senza saltare", absf(Protocol.dequantize_mass(Protocol.quantize_mass(c.mass)) / c.mass - 1.0) < 0.001, c.mass)
		ok("prede sempre più grandi", sea.swell(c.mass) >= was, sea.swell(c.mass))
		was = sea.swell(c.mass)
		wide = c.radius()
	c.mass = limit
	var stop := c.radius()
	c.mass = limit * 1000.0
	ok("oltre il limite la taglia resta quella", is_equal_approx(c.radius(), stop), [stop, c.radius()])
	# Chi domina ha comunque pari grado attorno: rivali che crescono con lui e non si ingoiano.
	c.mass = 4000.0
	c.protect_until = INF
	for i in 900:
		sea.tick(0.05)
	var rivals := sea.souls.bots.filter(func(o: Population.Soul) -> bool: return o.rival_of == c.id)
	ok("arrivano i rivali", rivals.size() == int(Catalog.num("mass/rivals")), rivals.size())
	c.mass *= 1.5
	for i in 600:
		sea.tick(0.05)
	rivals = sea.souls.bots.filter(func(o: Population.Soul) -> bool: return o.rival_of == c.id)
	ok("e tengono il passo", not rivals.is_empty() and rivals.all(func(o: Population.Soul) -> bool: return o.mass > c.mass * 0.42), rivals.map(func(o: Population.Soul) -> float: return o.mass / c.mass))
	ok("ma non stanno tutti attorno a lui", rivals.any(func(o: Population.Soul) -> bool: return o.pos.distance_to(c.pos()) > sea.bubble(c.mass)))
	var masses := sea.souls.bots.filter(func(o: Population.Soul) -> bool: return o.rival_of == 0).map(func(o: Population.Soul) -> float: return o.mass)
	ok("taglie molto diverse tra loro", masses.max() > masses.min() * 6.0, [masses.min(), masses.max()])
	sea.dispose()
	return true


## Calamita, punti doppi, turbo, scudo, banchetto e onda: ognuno fa davvero quello che promette.
func t_boosts() -> bool:
	var sim := _sim({"seed": 3, "bots": 0, "fauna": 0, "food": 0, "events": false})
	var c := sim.add_player("a", "A", Blueprint.default_creature("A"), 1)
	c.protect_until = 0.0
	var here := c.pos()
	var front := func() -> Vector2: return c.pos() + Vector2.from_angle(c.motion.angle) * c.radius() * 0.6
	for kind: String in ["magnet", "double", "turbo", "shield", "feast", "wave"]:
		ok("c'è tra i cibi: " + kind, Catalog.foods.has(kind) and Catalog.foods[kind].kind == "boost" and Catalog.boosts.has(kind))
	# Calamita.
	for i in 30:
		sim.add_food(sim.world.resolve(here + Vector2.from_angle(i * 0.7) * 190.0, 5.0), "algae")
	_run(sim, 0.3)
	var before := sim.foods.count
	sim.add_boost(front.call(), "magnet")
	var events := _run(sim, 0.1)
	ok("presa e annunciata", c.boosted("magnet", sim.time) and events.any(func(e: Dictionary) -> bool: return e.t == "boost" and e.k == "magnet" and e.s > 5.0), c.boosts)
	ok("si vede sulla creatura", c.boost_bits(sim.time) & 1 == 1)
	_run(sim, 1.5)
	ok("il cibo attorno arriva da solo", sim.foods.count < before - 20, [before, sim.foods.count])
	ok("conta per le missioni", c.counters.get("boosts_taken", 0.0) == 1.0)
	c.boosts.clear()
	# Punti doppi.
	var gains := []
	for on: bool in [false, true]:
		if on:
			c.boosts["double"] = sim.time + 60.0
		c.mass = 20.0
		var id := sim.add_food(front.call(), "algae")
		sim._consume(c, id, Catalog.foods.algae, 1.0)
		gains.append(c.mass - 20.0)
	ok("valgono il doppio", absf(gains[1] / gains[0] - 2.0) < 0.02, gains)
	c.boosts.clear()
	# Turbo: più veloci e lo scatto non stanca.
	var slow := c.speed_mult(sim.time)
	c.boosts["turbo"] = sim.time + 60.0
	ok("si va più forte", c.speed_mult(sim.time) > slow * 1.3)
	c.energy = 40.0
	for i in 20:
		sim.step_motion(c, Vector2.RIGHT, true, 0.05)
	ok("senza consumare energia", c.energy >= 40.0, c.energy)
	c.boosts.clear()
	# Scudo.
	var foe := sim.spawn_custom(CreatureGenerator.random(2, 10, "hunter"), 400.0, c.pos() + Vector2(300, 0), SimCreature.Kind.BOT, AiBrain.Mode.DUMMY)
	c.boosts["shield"] = sim.time + 60.0
	c.health = c.stats.max_health(c.mass)
	ok("con lo scudo non ci si fa male", sim.damage(foe, c, 500.0) == 0.0 and c.health == c.stats.max_health(c.mass) and not sim._can_swallow(foe, c))
	c.boosts.clear()
	ok("senza sì", sim.damage(foe, c, 500.0) > 0.0)
	# Banchetto e onda.
	before = sim.foods.count
	sim._take_boost(c, sim.add_food(c.pos(), "feast"))
	ok("piove cibo", sim.foods.count >= before + 25, sim.foods.count - before)
	foe.motion.pos = c.pos() + Vector2(140, 0)
	foe.motion.vel = Vector2.ZERO
	_run(sim, 0.05)
	sim._take_boost(c, sim.add_food(c.pos(), "wave"))
	ok("l'onda respinge e rallenta", foe.motion.vel.x > 100.0 and sim.time < foe.slow_until, foe.motion.vel)
	# Ne compaiono da soli, fuori dalla vista, e solo chi gioca li prende.
	var world := _sim({"seed": 4, "bots": 0, "fauna": 0, "events": false})
	var p := world.add_player("a", "A", Blueprint.default_creature("A"), 1)
	var found := 0
	var plots := 0
	for x in range(-6, 6):
		for y in range(-6, 6):
			var key := Vector2i(x, y)
			if not world.pastures.plots.has(key):
				world.pastures._due = [key] as Array[Vector2i]
				world.pastures.open_next()
			plots += 1
			for f in world.foods.ids_near((Vector2(key) + Vector2(0.5, 0.5)) * world.pastures.side, world.pastures.side * 0.5):
				found += 1 if Catalog.foods[Catalog.food_ids[world.foods.type[f]]].kind == "boost" else 0
	ok("ce ne sono sparsi per la mappa, ma pochi", found >= 3 and found <= plots * 0.2, [found, plots])
	var bot := world.spawn_custom(CreatureGenerator.random(2, 10, "grazer"), 12.0, p.pos(), SimCreature.Kind.BOT, AiBrain.Mode.DUMMY)
	var id := world.add_food(bot.pos(), "magnet")
	world._feed(bot)
	ok("gli animali li ignorano", world.foods.alive[id] == 1)
	sim.dispose()
	world.dispose()
	return true


## Ogni evento nasce, vive e finisce senza lasciare tracce; i minigiochi danno punteggio, classifica e premi.
func t_events_drop() -> bool:
	return _events_at(0)


func t_events_coast() -> bool:
	return _events_at(2)


func t_events_ocean() -> bool:
	return _events_at(Catalog.stages.size() - 1)


func _events_at(stage: int) -> bool:
	for type: String in Catalog.events.types:
		var sim := _sim({"seed": 8, "stage": stage, "bots": 12, "fauna": 10, "events": false})
		var c := sim.add_player("a", "A", Blueprint.sanitize(Blueprint.recast(Blueprint.default_creature("A"), stage)), 5)
		if stage > 2:
			c.mass = 3000.0
		_run(sim, 0.1)
		var e := sim.events.start(type, sim._around(c.pos(), 500.0 * sim.world.view, 900.0 * sim.world.view, 60.0))
		c.boosts["shield"] = INF
		c.last_activity = sim.time
		ok("%s è grande abbastanza per chi ci entra" % type, e.r > c.radius() * 1.4, [e.r, c.radius()])
		c.motion.pos = e.pos
		var events := _run(sim, 2.0)
		ok("%s annunciato" % type, events.any(func(x: Dictionary) -> bool: return x.t == "event" and x.on))
		ok("%s: chi entra partecipa" % type, e.joined.has(c.id) or type == "golden", type)
		ok("%s si può spedire in rete" % type, JSON.parse_string(JSON.stringify(sim.events.public_info(e))) is Dictionary)
		if type in ["rings", "golden"]:
			sim.dispose()
			continue
		var was := c.mass
		if not e.game:
			e.until = sim.time + 4.0      # la durata piena si guarda solo dove conta il punteggio
		var left := float(e.until) - sim.time
		for i in 60:
			c.last_activity = sim.time
			if type in ["king", "siege", "frenzy"]:
				c.motion.pos = sim.events.active[0].pos if not sim.events.active.is_empty() else c.motion.pos
				if type == "frenzy":
					for k in 3:
						sim.add_food(c.pos() + (c.stats.mouth_offset * c.stats.body_scale(c.mass)).rotated(c.motion.angle), "gold")      # davanti alla bocca
			events.append_array(_run(sim, left / 60.0 + 0.05))
		ok("%s finisce" % type, sim.events.active.is_empty() and events.any(func(x: Dictionary) -> bool: return x.t == "event" and not x.on), sim.events.active.size())
		ok("%s non lascia correnti" % type, sim.world.event_flow_radius == 0.0 and sim.world.event_spin == 0.0)
		if e.game:
			ok("%s dà un punteggio" % type, float(e.score.get(c.id, 0.0)) >= float(Catalog.events.types[type].need), e.score.get(c.id, 0.0))
			var won := events.filter(func(x: Dictionary) -> bool: return x.t == "prize" and x.id == c.id)
			ok("%s dà un premio" % type, won.size() == 1 and won[0].m > 0 and c.mass > was, won)
			ok("%s: punteggi comunicati" % type, events.any(func(x: Dictionary) -> bool: return x.t == "game" and x.id == c.id and x.s > 0))
		sim.dispose()
	return true


## Corsa degli anelli e pesce d'oro, giocati fino in fondo.
func t_minigames() -> bool:
	for stage: int in [0, 1, Catalog.stages.size() - 1]:
		var sim := _sim({"seed": 21, "stage": stage, "bots": 8, "fauna": 6, "events": false})
		var c := sim.add_player("a", "A", Blueprint.sanitize(Blueprint.recast(Blueprint.default_creature("A"), stage)), 5)
		if stage > 2:
			c.mass = 2000.0
		c.boosts["shield"] = INF
		_run(sim, 0.1)
		var e := sim.events.start("rings", sim._around(c.pos(), 500.0 * sim.world.view, 700.0 * sim.world.view, 60.0))
		var half := sim.world.view_half(c.mass)
		var speed := c.stats.max_speed(c.mass) * c.speed_mult(sim.time)
		var way := c.pos().distance_to(e.pts[0])
		for i in e.pts.size():
			ok("anelli in acqua libera", sim.world.is_open(e.pts[i], 40.0) and sim.world.within(e.pts[i], 0.0), e.pts[i])
			if i > 0:
				way += (e.pts[i] as Vector2).distance_to(e.pts[i - 1])
		ok("il giro si può finire in tempo", way / speed < float(Catalog.events.types.rings.duration) * 0.85, [stage, way / speed, half])
		var got := []
		var before := c.mass
		var spent := 0.0
		while spent < 70.0 and not got.any(func(x: Dictionary) -> bool: return x.t == "prize"):
			var at := int(e.score.get(c.id, 0))
			if at >= e.pts.size():
				break
			var to: Vector2 = e.pts[at] - c.pos()
			var dir := to.normalized()
			dir = TestKit.around_rocks(sim, c, dir)
			for k in 2:
				sim.step_motion(c, dir, true, 0.05)
				c.energy = 60.0
				got.append_array(_run(sim, 0.05))
			spent += 0.1
		ok("giro completato", got.any(func(x: Dictionary) -> bool: return x.t == "prize" and x.k == "rings" and x.place == 1), [stage, spent, e.score])
		ok("con un anello alla volta", got.filter(func(x: Dictionary) -> bool: return x.t == "ring").size() == e.pts.size())
		ok("e si cresce", c.mass > before * 1.02 and c.counters.get("games_won", 0.0) == 1.0, [before, c.mass])
		sim.events.active.clear()
		# Il pesce d'oro scappa, ma rifiatando si lascia raggiungere.
		e = sim.events.start("golden", sim._around(c.pos(), half * 0.9, half * 1.1, 60.0))
		var fish: SimCreature = sim.creatures[e.boss]
		ok("è segnato", fish.boost_bits(sim.time) & SimCreature.MARK_GOLD != 0)
		got = []
		spent = 0.0
		while spent < 75.0 and sim.creatures.has(e.boss):
			var dir := (fish.pos() + fish.motion.vel * 0.3 - c.pos()).normalized()
			for r in sim.world.rocks_near(c.pos()):
				var rel: Vector2 = c.pos() - sim.world.rocks[r].pos
				if rel.length() < sim.world.rocks[r].r + c.radius() + 60.0 and rel.dot(dir) < 0.0:
					dir = (dir + rel.normalized() + rel.normalized().orthogonal() * 1.2).normalized()
			for k in 2:
				sim.step_motion(c, dir, true, 0.05)
				c.energy = 60.0
				got.append_array(_run(sim, 0.05))
			spent += 0.1
		ok("il pesce d'oro si prende, ma non subito", got.any(func(x: Dictionary) -> bool: return x.t == "prize" and x.k == "golden") and spent > 1.5, [stage, spent])
		ok("e l'evento finisce lì", sim.events.active.is_empty())
		sim.dispose()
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
	ok("tre posti, a ogni livello", slots == 3 and Progression.creature_slots(200) == 3 and Progression.beings(acc.d.creatures).size() == 3)
	acc.keep_size(0, 50.0)
	ok("eliminando un essere vanno via tutte le sue forme", acc.delete_creature(one.id).get("ok", false) and acc.d.creatures.size() == 2 and not acc.d.races.has(one.line) and acc.d.sizes.is_empty() and acc.d.active == acc.d.creatures[0].id, acc.d.creatures.size())
	ok("il posto torna libero", acc.save_creature(Blueprint.default_creature("Nuova", "carn"), false).get("ok", false))
	for c: Dictionary in acc.d.creatures.duplicate():
		acc.delete_creature(c.id)
	ok("resta almeno un essere", acc.d.creatures.size() == 1 and acc.delete_creature(acc.d.creatures[0].id).error == "ERR_LAST_CREATURE")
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
		var got := small * float(sea.rules.feed) * sea.appetite(before)
		ok("un solo morso: di un animale si prende la parte che nutre", absf(c.mass - before - got) < small * 0.03 + before * 0.004 and c.counters.get("swallowed", 0.0) == 1.0, [before, small, c.mass])
		ok("nessun colpo ricevuto o dato: è un boccone", not events.any(func(e: Dictionary) -> bool: return e.t == "fx" and e.k == "hit"))
		var other := sea.add_player("b", "B", Blueprint.sanitize(bp), 1)
		other.protect_until = 0.0
		c.swell_by(float(sea.rules.start) * 19.0)
		small = c.mass * 0.08
		other.mass = small
		other.life.max_mass = sea.shown(other)
		other.motion.pos = ahead.call(1.4)
		other.health = other.stats.max_health(small)
		before = c.mass
		var lost := small - SimWorld.reborn(sea.rules, small)
		_run(sea, 0.1)
		ok("un altro giocatore si mangia in un colpo solo, con tutto ciò che perde", not other.alive and lost > 0.0 and absf(c.mass - before - lost) < 1.0, [before, small, lost, c.mass])
		var hunter := sea.spawn_custom(bp, c.mass, Vector2(3000, 0), SimCreature.Kind.BOT, AiBrain.Mode.DUMMY)
		ok("un animale del gioco non mangia mai un giocatore in un colpo solo", not sea._can_swallow(hunter, sea.add_player("d", "D", Blueprint.sanitize(bp), 1, "", small)))
		sea.dispose()
	return true


## Razza scelta una volta sola per ogni essere e potenziamenti comprati con il DNA, mai oltre il livello.
func t_path_and_upgrades() -> bool:
	var acc := LocalAccount.new()
	acc.create("Nilo")
	acc.save_creature(Blueprint.default_creature("Prima"), true)
	var line := str(acc.d.creatures[0].blueprint.line)
	ok("la razza è quella con cui l'essere nasce", acc.profile().races == {line: "herb"})
	acc.d.races = {}      # come un essere della 0.6
	ok("razza o essere inesistenti rifiutati", acc.choose_race(line, "drago").get("error", "") == "ERR_ITEM" and acc.choose_race("c_x", "carn").get("error", "") == "ERR_CREATURE" and acc.profile().races.is_empty())
	ok("razza scelta", acc.choose_race(line, "carn").get("error", "") == "" and acc.profile().races == {line: "carn"})
	ok("la razza non si cambia più", acc.choose_race(line, "herb").error == "ERR_PATH_CHOSEN" and acc.profile().races == {line: "carn"})
	ok("il corpo segue la razza", acc.d.creatures[0].blueprint.diet == "carn" and acc.d.creatures[0].blueprint.parts.any(func(p: Dictionary) -> bool: return p.id == "mouth_carn"))
	var before := int(acc.d.dna)
	var second := Blueprint.default_creature("Seconda", "omni")
	ok("un altro essere può avere un'altra razza, con la bocca compresa", acc.save_creature(second, false).get("error", "") == "" and acc.d.races[second.line] == "omni" and acc.d.dna == before and acc.d.owned.has("mouth_omni"))
	var sly: Dictionary = second.duplicate(true)
	sly.diet = "herb"
	acc.save_creature(sly, true)
	ok("salvando di nuovo la razza non cambia", acc.find_creature(second.id).blueprint.diet == "omni")
	sly.line = Blueprint.new_id()
	acc.save_creature(sly, true)
	ok("nemmeno fingendosi un altro essere", acc.find_creature(second.id).blueprint.diet == "omni" and acc.d.races.size() == 2 and Progression.line_of(acc.find_creature(second.id)) == second.line, acc.d.races)
	# Al primo livello, anche con cento milioni di DNA, si arriva solo al grado 1.
	acc.record(100_000_000, "test", "x", "x")
	ok("si parte dal livello 1", acc.level() == 1)
	before = int(acc.d.dna)
	ok("grado 1 comprato", acc.upgrade("attack").get("error", "") == "" and acc.d.upgrades.attack == 1 and acc.d.dna == before - Upgrades.cost(1))
	ok("grado 2 negato al livello 1", acc.upgrade("attack").error == "ERR_UPGRADE_LEVEL" and acc.d.upgrades.attack == 1)
	acc.d.dna = 3
	ok("senza DNA niente", acc.upgrade("health").error == "ERR_DNA" and not acc.d.upgrades.has("health"))
	acc.d.dna = before
	ok("famiglia inventata o quantità assurde rifiutate", acc.upgrade("soldi").error == "ERR_ITEM" and acc.upgrade("health", -5).error == "ERR_ITEM" and acc.upgrade("health", 99999).error == "ERR_UPGRADE_LEVEL")
	acc.d.xp = 60000
	var lv := acc.level()
	ok("più livello, più gradi", lv > 5 and acc.upgrade("sight", lv).get("error", "") == "" and acc.d.upgrades.sight == lv, lv)
	for n in range(1, 60):
		if Upgrades.cost(n + 1) <= Upgrades.cost(n) or Upgrades.gain("attack", n + 1) <= Upgrades.gain("attack", n):
			ok("ogni grado costa di più e dà di più", false, n)
	ok("gradi oltre il livello ripuliti", Upgrades.clean({"attack": 900, "health": -4, "x": 3, "armor": "7", "speed": NAN}, 12) == {"attack": 12})
	acc.save_to_disk()
	var again := LocalAccount.new()
	ok("tutto resta dopo il riavvio", again.load_from_disk() and again.d.races[line] == "carn" and again.d.upgrades.sight == lv)
	return true


## Le tre razze: crescita e attacco nei rapporti promessi, anche dopo i potenziamenti.
func t_races() -> bool:
	var st := {}
	var grown := {}
	for id: String in ["herb", "omni", "carn"]:
		var sim := _sim()
		var bp := Blueprint.default_creature("R", "omni")
		bp.diet = id
		var c := sim.add_player("a", "A", bp, 30, "", -1.0, {"attack": 20})
		st[id] = c.stats
		var raw := StatsCalculator.compute(bp)
		ok("attacco %s prima dei potenziamenti" % id, is_equal_approx(c.stats.damage / raw.damage, Upgrades.gain("attack", 20)), [c.stats.damage, raw.damage])
		var from := c.mass
		sim.add_mass(c, 1.0)
		grown[id] = c.mass - from
		sim.dispose()
	var by: Dictionary = Catalog.balance.diets
	ok("il carnivoro ha il doppio dell'attacco dell'onnivoro, sempre", is_equal_approx(st.carn.damage, st.omni.damage * 2.0) and is_equal_approx(st.herb.damage, st.omni.damage * 0.85), [st.herb.damage, st.omni.damage, st.carn.damage])
	for id: String in by:
		ok("velocità e vita secondo la razza: " + id, absf(st[id].speed / st.omni.speed - float(by[id].speed)) < 0.01 and absf(st[id].health / st.omni.health - float(by[id].health)) < 0.01, [id, st[id].speed, st[id].health])
	ok("l'erbivoro cresce il doppio, il carnivoro la metà", absf(grown.herb / grown.omni - 2.0) < 0.02 and absf(grown.carn / grown.omni - 0.5) < 0.02, grown)
	ok("ognuno mangia il suo", st.herb.diet.meat <= 0.0 and st.carn.diet.plant <= 0.0 and st.omni.diet.plant >= 0.6 and st.omni.diet.meat >= 0.6, [st.herb.diet, st.omni.diet, st.carn.diet])
	return true


## Si colpisce solo quando si preme; tenere premuto carica; anche un piccolo ferisce un gigante.
func t_strikes() -> bool:
	var sim := SimWorld.new({"seed": 6, "stage": 1, "bots": 0, "fauna": 0, "food": 0, "events": false})
	var bp := Blueprint.sanitize(Blueprint.recast(Blueprint.default_creature("A", "omni"), 1))
	var c := sim.add_player("a", "A", bp, 5)
	c.protect_until = 0.0
	var foe := sim.spawn_custom(Blueprint.sanitize(Blueprint.recast(Blueprint.default_creature("B", "omni"), 1)), c.mass * 6.0, c.pos() + Vector2.from_angle(c.motion.angle) * c.radius() * 3.2, SimCreature.Kind.FAUNA, AiBrain.Mode.DUMMY)
	var full := foe.health
	_run(sim, 1.5)
	ok("senza premere non si colpisce", foe.health >= full - 0.01, [foe.health, full])
	var swings := func(events: Array) -> Array: return events.filter(func(e: Dictionary) -> bool: return e.t == "fx" and e.k == "bite" and e.id == c.id)
	var press := func(seconds: float) -> Array:
		var got := []
		for i in roundi(seconds / 0.05):
			Strikes.hold(sim, c, true)
			got += _run(sim, 0.05)
		Strikes.hold(sim, c, false)
		got += _run(sim, 0.4)
		return got
	c.motion.pos = foe.pos() - Vector2.from_angle(c.motion.angle) * (foe.radius() + c.radius() * 1.1)
	var quick: Array = press.call(0.1)
	ok("un tocco, un colpo", swings.call(quick).size() == 1 and swings.call(quick)[0].c == 0, swings.call(quick).size())
	var light := full - foe.health
	ok("un piccolo toglie vita a uno sei volte più grande", light > 0.0, light)
	_run(sim, 1.5)
	c.motion.pos = foe.pos() - Vector2.from_angle(c.motion.angle) * (foe.radius() + c.radius() * 1.1)
	c.energy = c.stats.max_energy()
	foe.health = full
	var strong: Array = press.call(1.2)
	var mine: Array = swings.call(strong)
	ok("tenendo premuto: colpo subito e colpo potente al rilascio", mine.size() == 2 and mine[1].c == Strikes.How.HEAVY, mine.map(func(e: Dictionary) -> int: return e.c))
	ok("il colpo potente toglie molto di più", full - foe.health > light * 2.2, [light, full - foe.health])
	for id: String in Catalog.parts:
		var hit := Catalog.part(id).hit
		if hit != "":
			ok("tipo di attacco esistente", Catalog.attacks.has(hit) and Strikes.KINDS.has(hit), [id, hit])
	sim.dispose()
	return true


## Pressioni veloci: ogni nuova pressione arriva al server come tale, anche se il dito si è alzato e riabbassato tra due comandi.
func t_fast_taps() -> bool:
	var t := Strikes.Trigger.new()
	var client := GameClient.new()
	var strikes := 0
	var held := []
	for i in 40:      # venti comandi al secondo, una pressione e un rilascio prima di ognuno
		client.input_attack = true
		client.input_attack = false
		held.append(client.next_press(false))
		if t.update(i * 0.05, held[-1], false) > 0.0:
			strikes += 1
			t.fired()
	ok("un colpo ogni due comandi, mai fusi in una pressione lunga", strikes == 20, strikes)
	client.input_attack = true
	client.next_press(false)
	ok("tenere premuto resta una pressione sola", range(20).all(func(_i: int) -> bool: return client.next_press(false)))
	client.input_attack = false
	ok("al rilascio si smette", not client.next_press(false) and not client.next_press(false))
	client.free()
	return true


## Campo visivo: stretto all'inizio, più largo con occhi e potenziamenti; il server non manda ciò che non si vede.
func t_sight() -> bool:
	var sim := _sim()
	var c := sim.add_player("a", "A", Blueprint.default_creature("A", "herb"), 40)
	var narrow := c.stats.field()
	ok("da piccoli si vede poco", narrow < 0.6, narrow)
	var near := GameServer._reach(sim, c)
	ok("ciò che è nel buio non viene trasmesso", near < sim.world.view_half(c.mass) + Catalog.num("net/view_margin"), near)
	var last := narrow
	for n in [3, 10, 25, 40]:
		c.upgrades = {"sight": n}
		c.set_blueprint(c.blueprint)
		ok("ogni grado di vista allarga il campo", c.stats.field() > last, [n, c.stats.field()])
		last = c.stats.field()
	ok("si arriva a vedere più che all'inizio", last > narrow * 1.6 and GameServer._reach(sim, c) > near, last)
	sim.dispose()
	return true


## Grandezze vere e centinaia di gradi.
func t_sizes() -> bool:
	ok("si parte da un decimo di micron", Progression.size_text(10.0).contains("0,1 µm") or Progression.size_text(10.0).contains("0.1 µm"), Progression.size_text(10.0))
	ok("il più grande misura trenta metri", absf(Progression.size_of(120_000_000.0) - 30.0) < 0.1 and Progression.size_of(9e12) <= 30.01, Progression.size_of(9e12))
	var last := 0.0
	var m := 10.0
	while m < 1.2e8:
		if Progression.size_of(m) < last:
			ok("la grandezza cresce sempre", false, m)
		last = Progression.size_of(m)
		m *= 1.1
	ok("centinaia di gradi", Progression.tier_of(120_000_000.0) >= 200, Progression.tier_of(120_000_000.0))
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
		ok("cibo raggiungibile, non sepolto nei sassi (stadio %d)" % stage, total > 40 and buried <= total * 0.005, [buried, total])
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


## Tre persone collegate allo stesso mondo, senza rete: si scrive nella posta del server e si legge cosa risponde.
class Post:
	extends Transport
	var sent: Array[Array] = []

	func send(peer: int, data: PackedByteArray, _reliable: bool) -> void:
		if data[0] in [Protocol.EVENT, Protocol.BOARD, Protocol.REJECT]:
			var got: Variant = Protocol.unpack_json(data)
			for one: Dictionary in (got if got is Array else [got]):
				sent.append([peer, data[0], one])

	func write(peer: int, type: int, msg: Dictionary) -> void:
		inbox.append([peer, Protocol.pack_json(type, msg)])

	## Avvisi di un tipo arrivati a una persona, poi dimenticati.
	func take(peer: int, kind: String) -> Array:
		var got := sent.filter(func(x: Array) -> bool: return x[0] == peer and x[1] == Protocol.EVENT and x[2].get("t") == kind).map(func(x: Array) -> Dictionary: return x[2])
		sent = sent.filter(func(x: Array) -> bool: return not (x[0] == peer and x[1] == Protocol.EVENT and x[2].get("t") == kind))
		return got


func t_people() -> bool:
	var post := Post.new()
	var server := GameServer.new()
	add_child(server)
	server.setup(post, AccountBridgeFriends.new(false), {"seed": 5, "biome": "surface", "radius": 6000.0, "bots": 6, "fauna": 4, "mode": "friends"})
	var wait := func(seconds: float) -> void:
		var end := Time.get_ticks_msec() + int(seconds * 1000.0)
		while Time.get_ticks_msec() < end:
			await get_tree().process_frame
	var names := ["", "Alba", "Bruno", "Cleo"]
	for p in [1, 2, 3]:
		post.joined.append(p)
	await wait.call(0.1)
	for p: int in [1, 2, 3]:
		var bp := Blueprint.default_creature(names[p])
		if p == 3:      # Cleo vive già nell'ultimo oceano
			bp = CreatureGenerator.random(9, 30, "hunter", {}, 4)
			bp["name"] = "Cleo"
		var owned := Array(Blueprint.missing_items(bp, {}))
		post.write(p, Protocol.HELLO, {"v": Protocol.VERSION, "account": "persona-%d" % p, "name": names[p], "blueprint": bp, "owned": owned, "level": 40, "genes": TestKit.genome(Genetics.wild(9, bp.diet, 4, "openblue")) if p == 3 else {}})
	await wait.call(1.5)
	var s := {}
	for p: int in [1, 2, 3]:
		s[p] = server.sessions.get(p)
		ok("%s è in gioco" % names[p], s[p] != null and s[p].creature != null, post.sent.filter(func(x: Array) -> bool: return x[1] == Protocol.REJECT))
	if s.values().any(func(x: Variant) -> bool: return x == null or x.creature == null):
		server.queue_free()
		return true
	ok("Cleo sta in un altro mondo", s[3].stage == 4 and s[1].stage == 0, [s[1].stage, s[3].stage])
	# Classifica unica e persone sempre presenti con la posizione, in qualunque mondo siano.
	var board: Dictionary = server._board()
	var order: Array = board.top.map(func(r: Dictionary) -> float: return r.m)
	var sorted := order.duplicate()
	sorted.sort()
	sorted.reverse()
	ok("classifica in ordine di punti", order == sorted, order)
	ok("prima chi è nell'oceano", int(board.top[0].st) == 4 and board.top.any(func(r: Dictionary) -> bool: return int(r.st) == 0) or board.top.all(func(r: Dictionary) -> bool: return int(r.st) == 4), board.top.map(func(r: Dictionary) -> int: return r.st))
	ok("tutte le persone, con la posizione", board.who.size() == 3 and board.who.all(func(w: Dictionary) -> bool: return w.has("x") and w.has("y") and w.has("st") and w.up), board.who)
	ok("ognuno riceve la classifica", [1, 2, 3].all(func(p: int) -> bool: return post.sent.any(func(x: Array) -> bool: return x[0] == p and x[1] == Protocol.BOARD and (x[2].who as Array).size() == 3)))
	# Amicizia: la domanda arriva con il codice, la risposta torna a chi ha chiesto.
	post.write(1, Protocol.REQ, {"r": "ask", "k": "friend", "id": s[2].creature.id, "st": 0, "code": "ABC123"})
	await wait.call(0.3)
	var got := post.take(2, "ask")
	ok("Bruno riceve la richiesta di Alba", got.size() == 1 and got[0].k == "friend" and got[0].n == "Alba" and got[0].code == "ABC123", got)
	ok("agli altri non arriva", post.take(3, "ask").is_empty() and post.take(1, "ask").is_empty())
	post.write(2, Protocol.REQ, {"r": "answer", "k": "friend", "id": s[1].creature.id, "n": "Alba", "yes": true, "code": "DEF456"})
	await wait.call(0.3)
	got = post.take(1, "answer")
	ok("Alba riceve il sì e il codice", got.size() == 1 and got[0].yes and got[0].code == "DEF456", got)
	post.write(2, Protocol.REQ, {"r": "answer", "k": "friend", "id": s[1].creature.id, "n": "Alba", "yes": true})
	await wait.call(0.3)
	ok("una risposta vale una volta sola", post.take(1, "answer").is_empty())
	# Party: nessuno può rispondere a una domanda mai fatta.
	post.write(3, Protocol.REQ, {"r": "answer", "k": "party", "id": s[1].creature.id, "n": "Alba", "yes": true})
	await wait.call(0.3)
	ok("sì senza domanda: ignorato", s[1].party == "" and s[3].party == "")
	post.write(1, Protocol.REQ, {"r": "ask", "k": "party", "id": s[2].creature.id, "st": 0})
	await wait.call(0.3)
	ok("invito nel party", post.take(2, "ask").size() == 1)
	post.write(2, Protocol.REQ, {"r": "answer", "k": "party", "id": s[1].creature.id, "n": "Alba", "yes": false})
	await wait.call(0.3)
	got = post.take(1, "answer")
	ok("rifiutato: nessun party", got.size() == 1 and not got[0].yes and s[1].party == "", got)
	post.write(1, Protocol.REQ, {"r": "ask", "k": "party", "id": s[2].creature.id, "st": 0})
	await wait.call(0.3)
	got = post.take(1, "answer")
	ok("chi insiste deve aspettare", post.take(2, "ask").is_empty() and got.size() == 1 and got[0].why == "wait", got)
	server._clock += 25.0
	for x: Variant in server.sessions.values():
		x.last_recv = server._clock
	for pair: Array in [[1, 2], [1, 3]]:      # il secondo invito attraversa i mondi
		post.write(pair[0], Protocol.REQ, {"r": "ask", "k": "party", "id": s[pair[1]].creature.id, "st": s[pair[1]].stage})
		await wait.call(0.3)
		ok("%s riceve l'invito" % names[pair[1]], post.take(pair[1], "ask").size() == 1)
		post.write(pair[1], Protocol.REQ, {"r": "answer", "k": "party", "id": s[1].creature.id, "n": "Alba", "yes": true})
		await wait.call(0.3)
	var party: String = s[1].party
	ok("party di tre, anche da mondi diversi", party != "" and s[2].party == party and s[3].party == party and s[3].creature.party == party, [s[1].party, s[2].party, s[3].party])
	ok("il party sopravvive a un cambio di host", Protocol.team_id(party) == party and Protocol.team_id("tzzz") == "")
	post.write(3, Protocol.REQ, {"r": "party_leave"})
	await wait.call(0.3)
	ok("si può uscire", s[3].party == "" and s[1].party == party and s[2].party == party)
	post.write(2, Protocol.REQ, {"r": "party_leave"})
	await wait.call(0.3)
	ok("un party di uno solo si scioglie", s[1].party == "" and s[2].party == "")
	server.queue_free()
	return true


## In primo piano solo creature del proprio stadio o di quelli precedenti: chi è più grande sta sullo sfondo.
func t_foreground() -> bool:
	for stage in Catalog.stages.size():
		var rules := Catalog.stage(stage)
		for g: Dictionary in rules.crowd + rules.herds:
			ok("stadio %d: niente di stadi successivi" % stage, int(g.era) <= stage, g)
		if stage > 0:
			ok("stadio %d: ci sono anche i più piccoli, da mangiare" % stage, (rules.crowd + rules.herds).any(func(g: Dictionary) -> bool: return int(g.era) < stage))
		var sim := SimWorld.new({"seed": 3, "stage": stage, "biome": rules.main, "radius": 5000.0, "bots": 24, "fauna": 24})
		_run(sim, 3.0)
		ok("stadio %d: nessuno è di un'altra epoca più avanzata" % stage, sim.creatures.values().all(func(c: SimCreature) -> bool: return int(c.blueprint.get("era", 0)) <= stage))
		sim.dispose()
	return true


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


## I potenziamenti rendono poco per volta: il doppio di attacco e vita arriva al grado 50, e i primi cinque quasi non si notano.
func t_upgrade_pace() -> bool:
	for t: String in ["attack", "health"]:
		ok("%s: doppio al grado 50, triplo al 100" % t, is_equal_approx(Upgrades.gain(t, 50), 2.0) and is_equal_approx(Upgrades.gain(t, 100), 3.0), [Upgrades.gain(t, 50), Upgrades.gain(t, 100)])
	for t in Upgrades.TRACKS:
		ok("%s: cinque gradi danno al massimo il 10%%" % t, Upgrades.gain(t, 5) < 1.101 and Upgrades.gain(t, 5) > 1.03, Upgrades.gain(t, 5))
	ok("i primi gradi costano poco", range(1, 6).all(func(n: int) -> bool: return Upgrades.cost(n) < 40))
	ok("c'è qualcosa da comprare solo se bastano DNA e livello", Upgrades.ready({}, 1, 6) and not Upgrades.ready({}, 1, 5) and not Upgrades.ready({"attack": 1, "health": 1, "armor": 1, "speed": 1, "sight": 1, "feeding": 1, "energy": 1}, 1, 9999))
	return true


## Chi entra in un mondo ha una Camera Evolutiva vicina, e per strada trova DNA.
func t_chamber_and_dna_near() -> bool:
	for stage in Catalog.stages.size():
		var sim := SimWorld.new({"seed": 40 + stage, "stage": stage, "bots": 6, "fauna": 20, "events": false})
		var far := 0.0
		for i in 12:
			var p := sim.spawn_point()
			far = maxf(far, p.distance_to(sim.world.chambers[sim.world.nearest_chamber(p)]) / (Catalog.num("world/home_near") * sim.world.view))
		ok("stadio %d: si comincia vicino a una Camera" % stage, far < 1.6, far)
		sim.dispose()
	var sim := _sim({"stage": 0})
	var c := sim.add_player("a", "A", Blueprint.sanitize(Blueprint.default_creature("A")), 5)
	c.protect_until = INF
	var helix := Catalog.food_ids.find("helix")
	var count := func() -> int:
		var n := 0
		for id in sim.foods.ids_near(c.pos(), 6000.0):
			n += int(sim.foods.type[id] == helix)
		return n
	sim.pastures._density = maxf(sim.pastures._density, 0.001)
	var before: int = count.call()
	_run(sim, 30.0)
	ok("fermi non arriva DNA in regalo", count.call() <= before + 1, [before, count.call()])
	var had: int = count.call()
	var to := sim.world.resolve(c.pos() + Vector2.from_angle((-c.pos()).angle()) * sim.world.view_half(c.mass) * 1.6, 60.0)
	c.motion.pos = to
	_run(sim, 6.0)
	ok("esplorando compare un filamento di DNA", count.call() >= had + 2, [had, count.call()])
	sim.dispose()
	return true


func t_ecosystem_stability() -> bool:
	var sim := _sim({"bots": 20, "fauna": 30, "seed": 3})
	var p := sim.add_player("a", "A", Blueprint.default_creature("A"), 1)
	var start := sim.souls.bots.size() + sim.souls.herds.size()
	for step in 6:
		_run(sim, 5.0)
		for c: SimCreature in sim.creatures.values():
			ok("posizioni e valori finiti", c.motion.pos.is_finite() and is_finite(c.mass) and is_finite(c.health) and c.motion.pos.length() <= sim.world.radius + 1.0)
	var now := sim.souls.bots.size() + sim.souls.herds.size()
	ok("popolazione mantenuta", now == start and sim.creatures.size() > 5, "%d → %d, presenti %d" % [start, now, sim.creatures.size()])
	ok("cibo presente", sim.foods.count > 10, sim.foods.count)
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
			others.append(sim.spawn_custom(CreatureGenerator.random(100 + i, 8, "hunter", {}, 0), 14.0, me.motion.pos + Vector2(2800.0, 0.0), SimCreature.Kind.BOT, AiBrain.Mode.DUMMY))
		var unseen := 0
		var checked := 0
		for turn in 6:
			var near := turn % 2 == 0
			for i in others.size():
				var o := others[i]
				o.protect_until = INF
				o.cover = 1.0
				o.far = near and i % 3 == 0       # il conto dei lontani è in ritardo quando ci si muove in fretta
				o.motion.pos = me.motion.pos + Vector2.from_angle(TAU * i / others.size()) * (420.0 if near else 2800.0)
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
	out["upgrades"] = []
	for n in [1, 2, 3, 5, 10, 27, 50, 100, 250]:
		out.upgrades.append([n, Upgrades.cost(n), Array(Upgrades.TRACKS).map(func(t: String) -> int: return roundi(Upgrades.gain(t, n) * 1e4))])
	out["genes"] = []
	var ids := Genetics.ids()
	for i in 400:
		var raw := {}
		for step in 5:
			if hash(i * 31 + step) % 5 > 0:
				raw[str(step + (1 if i % 9 else 0))] = ids[hash(i * 7 + step * 13) % ids.size()] if hash(i + step) % 11 else ["", 4, "drago"][i % 3]
		if i % 2 == 0:      # anche genomi plausibili, non solo a caso
			for step in range(1, 5):
				raw[str(step)] = Genetics.options(["herb", "omni", "carn"][i % 3], step)[hash(i + step) % 4]
		var diet: String = ["herb", "omni", "carn"][i % 3]
		var have := Genetics.clean(raw if i % 4 else {"version": 1, "traits": raw}, diet, i % 5)
		var asked: String = ids[i % ids.size()] if i % 13 else "drago"
		out.genes.append([raw if i % 4 else {"version": 1, "traits": raw}, diet, i % 5, have, asked, i % 6, Genetics.refuse(have, diet, i % 6, asked, i % 5)])
	FileAccess.open("res://tests/output/parity.json", FileAccess.WRITE).store_string(JSON.stringify(out))
	return true
