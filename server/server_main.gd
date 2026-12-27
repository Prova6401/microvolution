extends Node
## Server dedicato headless. Tutta la configurazione arriva da variabili d'ambiente (vedi docs/DEPLOYMENT.md).

var game: GameServer
var _http := TCPServer.new()
var _clients: Array[Array] = []
var _secret := ""
var _backend: BackendLink
var _register_timer := 0.0


func _ready() -> void:
	Engine.max_fps = int(_env("MV_SERVER_FPS", "60"))
	_secret = _env("MV_SERVER_SECRET", "")
	var enet_port := int(_env("MV_PORT", str(int(Catalog.num("net/default_port")))))
	var ws_port := int(_env("MV_WS_PORT", str(int(Catalog.num("net/default_ws_port")))))
	var health_port := int(_env("MV_HEALTH_PORT", str(int(Catalog.num("net/default_health_port")))))
	var backend_url := _env("MV_BACKEND_URL", "")
	var mux := TransportMux.new()
	var ok := false
	if enet_port > 0:
		var enet := TransportPeer.listen_enet(enet_port, 64)
		if enet:
			mux.add(enet)
			ok = true
		else:
			_log("ERRORE porta ENet %d non disponibile" % enet_port)
	if ws_port > 0:
		var ws := TransportPeer.listen_ws(ws_port)
		if ws:
			mux.add(ws)
			ok = true
		else:
			_log("ERRORE porta WebSocket %d non disponibile" % ws_port)
	if not ok:
		get_tree().quit(2)
		return
	var bridge: AccountBridge
	if backend_url != "":
		if _secret == "":
			_log("ERRORE MV_SERVER_SECRET obbligatorio con un backend")
			get_tree().quit(2)
			return
		_backend = BackendLink.new()
		_backend.base_url = backend_url
		_backend.server_secret = _secret
		add_child(_backend)
		bridge = AccountBridgeHttp.new(_backend, _env("MV_SERVER_ID", "local-1"))
	else:
		bridge = AccountBridgeEphemeral.new()
		_log("ATTENZIONE nessun backend: ospiti temporanei, progressione non salvata")
	game = GameServer.new()
	add_child(game)
	game.log_line.connect(_log)
	game.setup(mux, bridge, {
		"seed": int(_env("MV_SEED", str(randi() % 100000))), "biome": _env("MV_BIOME", "surface"), "bots": int(_env("MV_BOTS", str(Catalog.stage(0).bots))), "fauna": int(_env("MV_FAUNA", str(Catalog.stage(0).fauna))),
		"max_players": int(_env("MV_MAX_PLAYERS", "16")), "tick_rate": float(_env("MV_TICK", "20")), "radius": float(_env("MV_RADIUS", str(Catalog.stage(0).radius))),
		"dev": _env("MV_DEV", "") == "1", "mode": "ecosystem"})
	if health_port > 0 and _http.listen(health_port, "127.0.0.1" if _env("MV_HEALTH_PUBLIC", "") == "" else "*") != OK:
		_log("ERRORE porta health %d non disponibile" % health_port)
	_log("pronto enet=%d ws=%d health=%d bioma=%s backend=%s" % [enet_port, ws_port, health_port, game.sim.world.main_biome, backend_url if backend_url != "" else "nessuno"])
	_register()


func _env(key: String, fallback: String) -> String:
	var v := OS.get_environment(key)
	return v if v != "" else fallback


func _log(text: String) -> void:
	print("%s [server] %s" % [Time.get_datetime_string_from_system(true), text])


func _process(delta: float) -> void:
	_serve_http()
	_register_timer += delta
	if _register_timer > 5.0:
		_register_timer = 0.0
		_register()


## Heartbeat verso il registro server del backend, usato da browser e matchmaking.
func _register() -> void:
	if _backend == null or game == null or game.sim == null:
		return
	var m := game.metrics()
	await _backend.internal("/internal/servers/heartbeat", {
		"id": _env("MV_SERVER_ID", "local-1"), "name": _env("MV_NAME", "Ecosystem"), "region": _env("MV_REGION", "local"), "biome": game.sim.world.main_biome, "mode": "ecosystem",
		"enet": _env("MV_PUBLIC_ENET", "enet://127.0.0.1:" + _env("MV_PORT", "24560")), "ws": _env("MV_PUBLIC_WS", "ws://127.0.0.1:" + _env("MV_WS_PORT", "24561")),
		"players": m.players + m.grace, "bots": m.creatures - m.players, "capacity": game.max_players(), "tick_ms": m.tick_ms, "draining": game.draining})


func _serve_http() -> void:
	while _http.is_listening() and _http.is_connection_available():
		_clients.append([_http.take_connection(), PackedByteArray(), Time.get_ticks_msec()])
	for i in range(_clients.size() - 1, -1, -1):
		var c: StreamPeerTCP = _clients[i][0]
		c.poll()
		var n := c.get_available_bytes()
		if n > 0:
			_clients[i][1].append_array(c.get_data(mini(n, 8192))[1])
		var text: String = (_clients[i][1] as PackedByteArray).get_string_from_utf8()
		if text.contains("\r\n\r\n"):
			_answer(c, text)
			_clients.remove_at(i)
		elif Time.get_ticks_msec() - int(_clients[i][2]) > 3000 or c.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			c.disconnect_from_host()
			_clients.remove_at(i)


func _answer(c: StreamPeerTCP, req: String) -> void:
	var line := req.get_slice("\r\n", 0)
	var code := "200 OK"
	var body := ""
	if line.begins_with("GET /health"):
		body = JSON.stringify({"ok": game != null and not game.draining, "version": ProjectSettings.get_setting("application/config/version")})
		if game == null or game.draining:
			code = "503 Service Unavailable"
	elif line.begins_with("GET /metrics"):
		body = JSON.stringify(game.metrics())
	elif line.begins_with("POST /shutdown") and _secret != "" and req.to_lower().contains("x-server-secret: " + _secret.to_lower() + "\r\n"):
		body = "{\"ok\":true}"
		_stop.call_deferred()
	else:
		code = "404 Not Found"
		body = "{\"ok\":false}"
	c.put_data(("HTTP/1.1 %s\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" % [code, body.to_utf8_buffer().size(), body]).to_utf8_buffer())
	c.disconnect_from_host()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_stop()


func _stop() -> void:
	_log("arresto controllato")
	await game.shutdown()
	_register_timer = -1e9
	_log("arresto completato")
	get_tree().quit(0)
