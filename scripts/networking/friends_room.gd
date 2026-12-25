class_name FriendsRoom
extends Node
## Stanza tra amici: il primo che entra con un codice ospita, gli altri si collegano direttamente a lui.
## Il servizio esterno fa solo da rubrica (chi ospita e a quale indirizzo): il gioco passa da PC a PC.

signal status(text: String)

const TRIES := 4

var code := ""
var role := ""                      ## "", "host", "guest"
var host_name := ""
var listed := true                  ## solo host: la stanza è raggiungibile da nuovi amici
var port := 0

var _cfg: Dictionary
var _peer := Crypto.new().generate_random_bytes(16).hex_encode()
var _addr := {}
var _info := {}
var _stun := []
var _listen: TransportPeer
var _opener: PortOpener
var _timer := 0.0
var _stun_timer := 0.0
var _busy := false
var _closed := false


func _init() -> void:
	_cfg = Catalog._read("rooms")
	for pair: Array in [["MV_ROOMS_URL", "url"], ["MV_ROOMS_KEY", "key"]]:
		if OS.has_environment(pair[0]):
			_cfg[pair[1]] = OS.get_environment(pair[0])
	if OS.has_environment("MV_ROOMS_STUN"):
		_cfg.stun = OS.get_environment("MV_ROOMS_STUN").split(",", false)


static func clean_code(raw: String) -> String:
	var out := ""
	for ch in raw.to_upper():
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9"):
			out += ch
	return out.left(12)


## Codice casuale senza caratteri ambigui, facile da dettare.
static func random_code() -> String:
	const SET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var out := ""
	for b in Crypto.new().generate_random_bytes(6):
		out += SET[b % SET.length()]
	return out


func _rpc_call(name_: String, body: Dictionary) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 3.0 if _closed else 7.0
	add_child(http)
	var err := http.request(str(_cfg.url) + name_, ["Content-Type: application/json", "apikey: " + str(_cfg.key)], HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		http.queue_free()
		return {"ok": false, "error": "ERR_NETWORK"}
	var res: Array = await http.request_completed
	http.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "error": "ERR_NETWORK"}
	var data: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	if res[1] != 200 or data is not Dictionary or not data.has("ok"):
		return {"ok": false, "error": "ERR_ROOMS_DOWN"}
	return data


## Restituisce {ok, role, transport, url, host, info} oppure {ok: false, error}.
func enter(p_code: String, player: String, info: Dictionary) -> Dictionary:
	code = clean_code(p_code)
	_info = info
	if code.length() < 4:
		return {"ok": false, "error": "ERR_ROOM_CODE"}
	var error := "ERR_FRIENDS_NAT"
	for attempt in TRIES:
		status.emit("FR_SEARCH")
		port = NatProbe.free_port(int(_cfg.port))
		_addr = await NatProbe.discover(get_tree(), port, _cfg.stun)
		_stun = _addr.stun
		_addr.erase("stun")
		if _closed:
			return {"ok": false, "error": "CANCEL"}
		var res := await _rpc_call("mv_room_enter", {"p_code": code, "p_peer": _peer, "p_name": player.left(16), "p_version": _version(), "p_addr": _addr, "p_info": info})
		if _closed:
			_rpc_call("mv_room_leave", {"p_code": code, "p_peer": _peer})
			return {"ok": false, "error": "CANCEL"}
		if not res.ok:
			return res
		if res.role == "host":
			var t := TransportPeer.listen_enet(port, 16)
			if t == null:
				await _rpc_call("mv_room_leave", {"p_code": code, "p_peer": _peer})
				continue
			_listen = t
			role = "host"
			host_name = player
			if not OS.has_environment("MV_NO_UPNP") and SettingsManager.read("upnp"):
				_opener = PortOpener.new()
				_opener.open(port)
			return {"ok": true, "role": "host", "transport": t}
		host_name = str(res.host.get("name", ""))
		status.emit("FR_CONNECT")
		var taken := false
		for target: Array in _candidates(res.host.addr):
			var url := "enet://%s?local=%d" % [target[0], port]
			var t := TransportPeer.connect_url(url)
			if t == null:
				taken = true
				break
			var end := Time.get_ticks_msec() + int(float(target[1]) * 1000.0)
			while t.status() == 0 and Time.get_ticks_msec() < end and not _closed:
				t.poll()
				await get_tree().process_frame
			if _closed:
				t.close()
				return {"ok": false, "error": "CANCEL"}
			if t.status() == 1:
				role = "guest"
				return {"ok": true, "role": "guest", "transport": t, "url": url, "info": res.host.get("info", {})}
			t.close()
		if taken:
			continue      # porta occupata nel frattempo da un altro programma: subito un'altra
		# L'host potrebbe essere appena uscito: la sua stanza scade da sola e al giro dopo ospitiamo noi.
		await get_tree().create_timer(3.0).timeout
		if _closed:
			return {"ok": false, "error": "CANCEL"}
	return {"ok": false, "error": error}


static func _version() -> String:
	return "%s-%d" % [ProjectSettings.get_setting("application/config/version"), Protocol.VERSION]


## Indirizzi da provare, in ordine, con il tempo concesso a ciascuno.
func _candidates(host: Dictionary) -> Array:
	var out := []
	var pub := str(host.get("pub", ""))
	var same_net := pub != "" and pub.get_slice(":", 0) == str(_addr.pub).get_slice(":", 0)
	var lan := []
	for a: Variant in host.get("lan", []):
		if _is_address(str(a)):
			lan.append([str(a), 1.6])
	var wan := []
	for a: String in [str(host.get("upnp", "")), pub]:
		if _is_address(a) and not wan.any(func(x: Array) -> bool: return x[0] == a):
			wan.append([a, 7.0])
	out = lan + wan if same_net or pub == "" else wan + lan
	return out


static func _is_address(a: String) -> bool:
	var p := a.get_slice(":", 1)
	return a.get_slice(":", 0).is_valid_ip_address() and p.is_valid_int() and int(p) > 0 and int(p) < 65536


func _process(delta: float) -> void:
	if role != "host" or _listen == null:
		return
	_stun_timer -= delta
	if _stun_timer <= 0.0:
		# Tiene aperta l'associazione sul router anche quando non è collegato nessuno.
		_stun_timer = 15.0
		for s: String in _stun:
			_listen.punch(s, NatProbe.request(Crypto.new().generate_random_bytes(12)))
	_timer -= delta
	if _timer <= 0.0 and not _busy:
		_timer = float(_cfg.beat_s)
		_beat()


func _beat() -> void:
	_busy = true
	if _opener and _opener.external != "":
		_addr["upnp"] = _opener.external
	var res := await _rpc_call("mv_room_beat", {"p_code": code, "p_peer": _peer, "p_addr": _addr, "p_info": _info})
	if _closed:
		return
	if not res.ok and res.error == "ERR_ROOM_LOST":
		# La stanza era scaduta (connessione caduta per un po'): la riapriamo se nessun altro l'ha presa.
		res = await _rpc_call("mv_room_enter", {"p_code": code, "p_peer": _peer, "p_name": host_name.left(16), "p_version": _version(), "p_addr": _addr, "p_info": _info})
		res = {"ok": res.ok and res.get("role", "") == "host", "guests": []}
		if _closed:
			_rpc_call("mv_room_leave", {"p_code": code, "p_peer": _peer})
			return
	listed = res.ok
	for g: Variant in res.get("guests", []) if res.ok else []:
		if g is not Dictionary:
			continue
		# Pacchetti verso chi sta entrando: aprono il passaggio nel nostro router.
		for a: String in [str(g.get("pub", ""))] + (g.get("lan", []) as Array).map(func(x: Variant) -> String: return str(x)):
			if _is_address(a):
				_listen.punch(a, PackedByteArray([0]))
	_busy = false


## Chiude la stanza. L'attesa serve solo a togliersi subito dalla rubrica.
func leave() -> void:
	_closed = true
	var was := role
	role = ""
	_listen = null
	if _opener:
		var o := _opener
		_opener = null
		WorkerThreadPool.add_task(o.close)
	if was != "":
		await _rpc_call("mv_room_leave", {"p_code": code, "p_peer": _peer})
