extends Node
## Avvia e chiude le sessioni di gioco. Offline e sandbox usano lo stesso GameServer dell'online.
## "Gioca" (start_play) entra nella partita aperta di un altro giocatore oppure ne apre una; senza rete si gioca da soli.

signal session_started
signal session_failed(error: String)
signal session_ended(reason: String)
signal progress(text: String)              ## avanzamento del collegamento tra amici

enum Kind { NONE, OFFLINE, SANDBOX, ONLINE, FRIENDS }

var kind := Kind.NONE
var client: GameClient
var server: GameServer
var server_info := {}
var room: FriendsRoom
var _bye := false
var _host_gone := false
var _open := {}                    ## opzioni della partita aperta in corso, per riprovare altrove
var heir := {}                     ## {i, code}: posto nella successione e punto di ritrovo, se chi ospita sparisce
var _slept := 0.0                  ## quando il telefono di chi ospitava è andato in pausa: la partita è passata a un altro
var _relay := {}                   ## quanto ci ha accreditato chi ospita in questa sessione


var _page_seen: JavaScriptObject


func _ready() -> void:
	if OS.has_feature("web"):
		Cloud.learn(self)      # il menu deve sapere subito se dal browser si gioca con gli altri; altrove si chiede solo entrando in partita
		# Scheda nascosta: il browser ferma il gioco, come quando un telefono va in pausa.
		_page_seen = JavaScriptBridge.create_callback(func(_args: Array) -> void:
			get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED if JavaScriptBridge.eval("document.hidden", true) else NOTIFICATION_APPLICATION_RESUMED))
		JavaScriptBridge.get_interface("document").addEventListener("visibilitychange", _page_seen)


func version() -> String:
	return ProjectSettings.get_setting("application/config/version")


func _hello(blueprint: Dictionary) -> Dictionary:
	return {"name": AccountManager.profile.get("name", "Cell"), "blueprint": blueprint}


## Taglia con cui entrare: quella di prima del cambio di host, altrimenti quella a cui si era arrivati in questo mondo.
func _mass(options: Dictionary, stage: int) -> float:
	var m := float(options.get("mass", -1.0))
	return m if m > 0.0 else AccountManager.size_in(stage)


## Creatura con cui entrare: quella già in vita, oppure la forma adatta allo stadio scelto.
func _body(options: Dictionary) -> Dictionary:
	var c := AccountManager.creature(str(options.get("creature", "")))
	return c if not c.is_empty() else AccountManager.form_for(int(options.get("stage", 0)))


func start_offline(options: Dictionary = {}) -> void:
	_start_host(Kind.OFFLINE, options, _body(options).get("blueprint", {}))


## Sandbox: nessuna ricompensa, comandi di prova attivi, anche con creature non ancora salvate.
func start_sandbox(blueprint: Dictionary, options: Dictionary = {}) -> void:
	_start_host(Kind.SANDBOX, options, blueprint)


func _start_host(p_kind: Kind, options: Dictionary, blueprint: Dictionary) -> void:
	await stop()
	if blueprint.is_empty():
		session_failed.emit("ERR_NO_CREATURE")
		return
	kind = p_kind
	var sandbox := p_kind == Kind.SANDBOX
	var stage := int(blueprint.get("era", 0))
	var pair := TransportLocal.pair()
	server = GameServer.new()
	add_child(server)
	server.setup(pair[0], AccountBridgeLocal.new(), {"seed": int(options.get("seed", randi() % 1000000)), "biome": options.get("biome", "surface"), "bots": int(options.get("bots", 4 if sandbox else int(Catalog.stage(0).bots))), "fauna": int(options.get("fauna", 12 if sandbox else int(Catalog.stage(0).fauna))),
		"difficulty": float(options.get("difficulty", 1.0)), "rewards": not sandbox and AccountManager.local != null, "dev": sandbox, "mode": "sandbox" if sandbox else "offline", "max_players": 1, "radius": 3000.0 if sandbox else float(Catalog.stage(0).radius), "start_stage": stage, "plenty": float(options.get("plenty", 1.0))})
	server_info = {"name": "MODE_SANDBOX" if sandbox else "MODE_OFFLINE", "region": "local"}
	_make_client()
	var hello := _hello(blueprint)
	hello["mass"] = _mass(options, stage) if not sandbox else -1.0
	client.start_local(pair[1], hello)


## prefs: {server?, region?, biome?, pings?}
func start_online(prefs: Dictionary = {}) -> void:
	await stop()
	if AccountManager.mode != AccountManager.Mode.ONLINE:
		session_failed.emit("ERR_ONLINE_ONLY")
		return
	kind = Kind.ONLINE
	PartyManager.state = "matchmaking"
	var res := await AccountManager.api.post("/v1/play", prefs)
	PartyManager.state = "online"
	if kind != Kind.ONLINE:
		return      # annullato dal giocatore nel frattempo
	if not res.ok:
		kind = Kind.NONE
		session_failed.emit(res.error)
		return
	server_info = res.server
	_make_client()
	var hello := {"ticket": res.ticket}
	client.start_url(res.server.ws if OS.has_feature("web") else res.server.enet, hello, _debug_lag())


## true quando il mondo è condiviso con altre persone: la pausa non lo ferma.
func is_shared() -> bool:
	return kind == Kind.ONLINE or kind == Kind.FRIENDS


func is_host() -> bool:
	return room != null and room.role == "host"


## true quando la pausa può fermare il mondo: lo simuliamo noi e non c'è nessun altro.
func can_hold() -> bool:
	return server != null and (not is_shared() or server.sessions.size() <= 1)


## true in una partita aperta a chiunque preme "Gioca".
func is_open() -> bool:
	return kind == Kind.FRIENDS and server_info.get("open", false)


static func can_open() -> bool:
	return can_share() and SettingsManager.read("open_game")


## Dal browser si gioca con gli altri solo attraverso il punto di appoggio.
static func can_share() -> bool:
	return not OS.has_feature("web") or TransportRelay.service() != ""


## "Gioca". options: {stage, biome}; dopo l'uscita di chi ospitava anche {code, seed, mass}.
func start_play(options: Dictionary = {}) -> void:
	if can_open():
		await _start_room(options, true)
	else:
		start_offline(options)


## Partita tra amici. options: {code, coop, biome, seed?, mass?}. Il primo che entra ospita.
func start_friends(options: Dictionary) -> void:
	await _start_room(options, false)


func _start_room(options: Dictionary, open: bool) -> void:
	await stop()
	heir = {}
	var body := _body(options)
	if body.is_empty():
		session_failed.emit("ERR_NO_CREATURE")
		return
	kind = Kind.FRIENDS
	var r := FriendsRoom.new()
	room = r
	add_child(r)
	r.status.connect(progress.emit)
	var coop := not open and bool(options.get("coop", true))
	var info := {"coop": coop, "biome": options.get("biome", "surface")}
	var res := {"ok": false, "error": "ERR_ROOM_CODE"}
	var home := "" if open else str(options.get("code", ""))
	if open:
		info.merge({"public": true, "max": int(r._cfg.max_rivals), "n": 1})
	if options.get("strict", false):
		# Si vuole raggiungere proprio quell'amico: se la sua partita non c'è più non se ne apre un'altra.
		res = await r.enter(str(options.code), str(AccountManager.profile.name), info, 1)
		if room == r and res.ok and res.role == "host":
			res = {"ok": false, "error": "ERR_FRIEND_GONE"}
		if room == r and not res.ok:
			await stop()
			session_failed.emit(res.error)
			return
	elif options.has("heir"):
		res = await r.succeed(str(options.heir.code), int(options.heir.i), home, str(AccountManager.profile.name), info)
	if open:
		if options.has("code") and not res.ok and room == r and not options.has("heir"):
			res = await r.enter(str(options.code), str(AccountManager.profile.name), info, 2)
		if room == r and not res.ok and res.error != "ERR_NETWORK":
			res = await r.play(str(AccountManager.profile.name), info, options.get("skip", []))
	elif room == r and not res.ok and res.error != "CANCEL":
		res = await r.enter(home, str(AccountManager.profile.name), info)
	if room != r:
		return      # annullato dal giocatore
	if not res.ok:
		await stop()
		if open:
			# Niente rete o rubrica ferma: "Gioca" fa comunque giocare, da soli.
			start_offline(options)
			server_info["solo"] = res.error
		else:
			session_failed.emit(res.error)
		return
	_open = options.duplicate() if open and not options.get("strict", false) else {}
	_relay = {"since": Time.get_ticks_msec(), "dna": 0, "xp": 0}
	var shown := r.code if home == "" else FriendsRoom.clean_code(home)
	server_info = {"missed": r.missed if res.role == "host" else 0, "name": shown, "code": shown, "open": open, "coop": coop if res.role == "host" else bool(res.info.get("coop", true)), "biome": info.biome}
	var hello := _friend_card({"name": AccountManager.profile.name, "account": AccountManager.profile.id, "discovered": AccountManager.profile.get("discovered", []), "paths": Passage.all(AccountManager.profile.get("stats", {})), "mass": _mass(options, int(body.blueprint.era)), "carry": options.get("carry", {}), "team": str(options.get("team", "")),
		"sturdy": not OS.has_feature("mobile") and not OS.has_feature("web") and not bool(r._addr.get("sym", false)) and str(r._addr.get("pub", "")) != ""}, body)
	if res.role == "host":
		var pair := TransportLocal.pair()
		var mux := TransportMux.new()
		mux.add(pair[0])
		for link: Transport in res.links:
			mux.add(link)
		r.opened.connect(mux.add)
		server = GameServer.new()
		add_child(server)
		var bridge := AccountBridgeFriends.new(coop)
		if open and options.has("seed"):
			bridge.trust_mass_until = Time.get_ticks_msec() + 45000      # chi rientra dopo il cambio di host conserva la massa
			bridge.roster = options.get("roster", [])
		elif open:
			bridge.trust_mass_until = 0
		server.setup(mux, bridge, {"seed": int(options.get("seed", randi() % 1000000)), "biome": info.biome, "bots": int(r._cfg.open_bots if open else r._cfg.bots), "fauna": int(r._cfg.open_fauna),
			"near": options.get("near", []), "succession": FriendsRoom.random_code() + FriendsRoom.random_code(), "mode": "friends", "max_players": int(r._cfg.max_coop if coop else r._cfg.max_rivals), "radius": float(Catalog.stage(0).radius)})
		r.count = server.player_count
		_make_client()
		client.decorate = _friend_request
		client.start_local(pair[1], hello)
	else:
		_make_client()
		client.max_retries = 0
		client.patience = 3.0      # se chi ospita sparisce si deve ripartire in fretta
		client.decorate = _friend_request
		client.start_transport(res.transport, res.url, hello)
	client.game_event.connect(_on_friend_event)


func _friend_card(msg: Dictionary, creature: Dictionary = {}) -> Dictionary:
	msg["blueprint"] = (creature if not creature.is_empty() else AccountManager.active_creature()).get("blueprint", {})
	msg["owned"] = AccountManager.profile.get("owned", [])
	msg["level"] = AccountManager.level()
	msg["upgrades"] = AccountManager.upgrades()
	msg["genes"] = AccountManager.genome(str(msg.blueprint.get("line", "")))
	return msg


## L'host non ha un archivio delle nostre creature: gliela mandiamo quando serve.
func _friend_request(msg: Dictionary) -> void:
	if msg.get("r", "") in ["evolve", "respawn", "upgrade"] and str(msg.get("creature", "")) != "":
		_friend_card(msg, AccountManager.creature(str(msg.creature)))


func _on_friend_event(e: Dictionary) -> void:
	match str(e.t):
		"commit":
			if AccountManager.local == null:
				return
			var before := AccountManager.level()
			var data := AccountBridgeFriends.clean_reward(e.get("data"), _relay)
			AccountManager.local.commit(str(e.id).left(80), data)
			AccountManager.refresh()
			if AccountManager.level() > before and client:
				client.game_event.emit({"t": "level", "level": AccountManager.level()})
		"heir":
			var code := FriendsRoom.clean_code(str(e.get("code", "")))
			heir = {"i": clampi(int(e.get("i", 0)), 0, 7), "code": code} if code.length() == 12 else {}
		"bye":
			_bye = true
		"shutdown":
			_host_left.call_deferred()


## L'host ha chiuso: aspettiamo un attimo le ultime ricompense, poi la schermata riapre la stanza.
func _host_left() -> void:
	await get_tree().create_timer(0.35).timeout
	if kind == Kind.FRIENDS and not is_host() and client:
		_host_gone = true
		await stop()
		_host_gone = false
		session_ended.emit("ERR_HOST_LEFT")


## Telefono in tasca o app in secondo piano: chi ospita non può più far girare il mondo, quindi lo cede subito.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and is_host() and server and server.player_count() > 1:
		server.farewell()
		room.asleep = true
		heir = {"i": 3, "code": str(server.config.get("succession", ""))}
		_slept = Time.get_unix_time_from_system()
	elif what == NOTIFICATION_APPLICATION_RESUMED and _slept > 0.0:
		if Time.get_unix_time_from_system() - _slept > 20.0 and not is_open():
			heir = {}      # a quest'ora gli altri sono già tornati al codice che conosciamo
		_slept = 0.0
		if kind == Kind.FRIENDS:
			_host_gone = true
			await stop()
			_host_gone = false
			session_ended.emit("ERR_HOST_LEFT")


func _debug_lag() -> Dictionary:
	var raw := OS.get_environment("MV_TEST_LAG") if OS.is_debug_build() else ""
	return {} if raw == "" else {"latency": float(raw), "jitter": float(raw) * 0.2, "loss": 0.03}


func _make_client() -> void:
	client = GameClient.new()
	add_child(client)
	client.welcomed.connect(func(w: Dictionary) -> void:
		if not w.resumed:
			session_started.emit())
	client.rejected.connect(func(error: String) -> void:
		var again := _open.duplicate() if room and room.role == "guest" and error != "ERR_REPLACED" else {}
		var at := room.code if room else ""
		await stop()
		if not again.is_empty():
			# Partita piena o chiusa proprio adesso: si prova la prossima, e alla peggio se ne apre una.
			again.erase("code")
			again["skip"] = (again.get("skip", []) as Array) + [at]
			start_play(again)
			return
		session_failed.emit(error))
	client.connection_lost.connect(func() -> void:
		var lost := "ERR_HOST_LEFT" if kind == Kind.FRIENDS else "ERR_CONNECTION_LOST"
		await stop()
		session_ended.emit(lost))


func stop() -> void:
	var was := kind
	kind = Kind.NONE
	_open = {}
	var r := room
	room = null
	if r and r.role == "host":
		await r.leave()      # prima fuori dalla rubrica: chi resta non deve ritrovare noi come host
	if client:
		var c := client
		client = null
		if r and r.role == "guest" and not _host_gone and c.phase in [GameClient.Phase.PLAYING, GameClient.Phase.DEAD]:
			# Uscita pulita: l'host consegna le ultime ricompense prima dei saluti.
			_bye = false
			c.request({"r": "leave", "wait": true})
			var end := Time.get_ticks_msec() + 700
			while not _bye and Time.get_ticks_msec() < end:
				await get_tree().process_frame
			c.phase = GameClient.Phase.IDLE
		c.stop()
		c.queue_free()
	if server:
		var s := server
		server = null
		await s.shutdown()
		s.queue_free()
	if r:
		await r.leave()
		r.queue_free()
	if was != Kind.NONE:
		AccountManager.cloud.hurry()
	if was == Kind.ONLINE:
		AccountManager.refresh()
		# Il server registra le ultime ricompense subito dopo l'uscita: una seconda lettura le mostra.
		get_tree().create_timer(2.0).timeout.connect(AccountManager.refresh)


## Latenza HTTP verso il backend e, dai server, misurata con ENet non è possibile senza connettersi:
## il browser mostra quindi il ping rilevato nell'ultima connessione a quel server.
var known_pings := {}


func _process(_delta: float) -> void:
	if kind == Kind.ONLINE and client and client.ping_ms > 0.0 and server_info.has("id"):
		known_pings[server_info.id] = roundi(client.ping_ms)
