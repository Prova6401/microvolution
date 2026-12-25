extends Node
## Avvia e chiude le sessioni di gioco. Offline e sandbox usano lo stesso GameServer dell'online.

signal session_started
signal session_failed(error: String)
signal session_ended(reason: String)

enum Kind { NONE, OFFLINE, SANDBOX, ONLINE }

var kind := Kind.NONE
var client: GameClient
var server: GameServer
var server_info := {}


func version() -> String:
	return ProjectSettings.get_setting("application/config/version")


func _hello(blueprint: Dictionary) -> Dictionary:
	return {"name": AccountManager.profile.get("name", "Cell"), "blueprint": blueprint}


func start_offline(options: Dictionary = {}) -> void:
	_start_host(Kind.OFFLINE, options, AccountManager.active_creature().get("blueprint", {}))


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
	var pair := TransportLocal.pair()
	server = GameServer.new()
	add_child(server)
	server.setup(pair[0], AccountBridgeLocal.new(), {"seed": int(options.get("seed", randi() % 1000000)), "biome": options.get("biome", "surface"), "bots": int(options.get("bots", 8 if sandbox else 34)), "fauna": int(options.get("fauna", 20 if sandbox else 46)),
		"difficulty": float(options.get("difficulty", 1.0)), "rewards": not sandbox and AccountManager.local != null, "dev": sandbox, "mode": "sandbox" if sandbox else "offline", "max_players": 1, "radius": 3000.0 if sandbox else Catalog.num("world/radius")})
	server_info = {"name": "MODE_SANDBOX" if sandbox else "MODE_OFFLINE", "region": "local"}
	_make_client()
	client.start_local(pair[1], _hello(blueprint))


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
		await stop()
		session_failed.emit(error))
	client.connection_lost.connect(func() -> void:
		await stop()
		session_ended.emit("ERR_CONNECTION_LOST"))


func stop() -> void:
	var was := kind
	kind = Kind.NONE
	if client:
		var c := client
		client = null
		c.stop()
		c.queue_free()
	if server:
		var s := server
		server = null
		await s.shutdown()
		s.queue_free()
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
