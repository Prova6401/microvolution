class_name FriendsRoom
extends Node
## Partita ospitata da un giocatore. Con un codice (amici) il primo che entra ospita e gli altri si collegano a lui;
## con play() si entra nella partita aperta di chi sta già giocando oppure se ne apre una.
## Il servizio esterno fa solo da rubrica (chi ospita e a quale indirizzo): il gioco passa da un dispositivo all'altro.
## Se le due reti rifiutano il collegamento diretto, o nel browser, passa dal punto di appoggio (TransportRelay).

signal status(text: String)
signal opened(link: Transport)        ## solo host: nuovo ingresso, aperto per un ospite che non riusciva a usare quello principale

const TRIES := 4
const BUSY := "BUSY"                 ## porta locale occupata nel frattempo: si riprova subito

var code := ""
var role := ""                      ## "", "host", "guest"
var host_name := ""
var listed := true                  ## solo host: la stanza è raggiungibile da nuovi amici
var port := 0
var count := Callable()             ## solo host: quanti giocatori ci sono adesso
var home := ""                      ## solo dopo un cambio di host: codice noto agli amici, da riprendere appena si libera

var _cfg: Dictionary
var _peer := Crypto.new().generate_random_bytes(16).hex_encode()
var _key := Crypto.new().generate_random_bytes(16).hex_encode()      ## chiave della nostra stanza sul punto di appoggio
var _addr := {}
var _info := {}
var _stun := []
var _listen: TransportPeer
var _opener: PortOpener
var _timer := 0.0
var _stun_timer := 0.0
var _busy := false
var asleep := false                 ## telefono in pausa: la stanza passa a chi continua a giocare
var _closed := false
var missed := 0                     ## partite trovate ma irraggiungibili prima di aprirne una propria
var _finder: HostFinder
var _fan: PortFan                   ## solo host su rete mobile: passaggi aperti verso un ospite
var _fan_until := 0
var _knocks := []                   ## solo host: ospiti su rete mobile a cui si sta bussando
var _helped := {}                   ## indirizzo dell'ospite -> istante dell'ultimo aiuto
var _greet := []                    ## [ingresso, indirizzo dell'ospite, fino a quando]
var _spare := ""                    ## punto di ritrovo della successione, tenuto aperto ancora un po' per chi arriva tardi
var _spare_until := 0


func _init() -> void:
	_cfg = Cloud.config()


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


func _rpc_call(name_: String, body: Dictionary, timeout: float = 7.0) -> Dictionary:
	return await Cloud.call_fn(self, name_, body, 3.0 if _closed else timeout)


## Entra nella stanza con quel codice. Restituisce {ok, role, transport, url, host, info} oppure {ok: false, error}.
func enter(p_code: String, player: String, info: Dictionary, tries: int = TRIES) -> Dictionary:
	code = clean_code(p_code)
	_info = info
	if code.length() < 4:
		return {"ok": false, "error": "ERR_ROOM_CODE"}
	for attempt in tries:
		status.emit("FR_SEARCH")
		if not await _locate():
			return {"ok": false, "error": "CANCEL"}
		var res := await _rpc_call("mv_room_enter", {"p_code": code, "p_peer": _peer, "p_name": player.left(16), "p_version": _version(), "p_addr": _addr, "p_info": info})
		var got := await _take(res, player, 7.0)
		if got.ok or not got.error in [BUSY, "ERR_FRIENDS_NAT"]:
			return got
		if got.error == BUSY:
			continue
		# L'host potrebbe essere appena uscito: la sua stanza scade da sola e al giro dopo ospitiamo noi.
		await get_tree().create_timer(3.0).timeout
		if _closed:
			return {"ok": false, "error": "CANCEL"}
	return {"ok": false, "error": "ERR_FRIENDS_NAT"}


## Dopo l'uscita di chi ospitava ci si ritrova in una stanza con il codice segreto che lui aveva dato a tutti:
## chi viene prima nell'ordine la apre, gli altri lo raggiungono. p_home: il codice che gli amici conoscono.
func succeed(p_code: String, order: int, p_home: String, player: String, info: Dictionary) -> Dictionary:
	status.emit("FR_HANDOVER")
	await get_tree().create_timer(clampi(order, 0, 7) * 0.9).timeout
	if _closed:
		return {"ok": false, "error": "CANCEL"}
	var res := await enter(p_code, player, info, 2)
	if res.ok and res.role == "host":
		home = clean_code(p_home)
	return res


## Partita aperta: entra nella migliore che riesce a raggiungere, altrimenti ne apre una nuova.
## skip: stanze già provate senza successo. Fallisce solo se manca la rete o il servizio.
func play(player: String, info: Dictionary, skip: Array = []) -> Dictionary:
	_info = info
	var avoid := skip.duplicate()
	for attempt in TRIES:
		status.emit("PLAY_SEARCH")
		if not await _locate():
			return {"ok": false, "error": "CANCEL"}
		var res := await _rpc_call("mv_play", {"p_peer": _peer, "p_name": player.left(16), "p_version": _version(), "p_addr": _addr, "p_info": info, "p_skip": avoid.slice(-8), "p_new": avoid.size() >= 2}, 3.5)      # chi preme "Gioca" vuole giocare: se la rete non risponde si parte da soli
		code = str(res.get("code", ""))
		var got := await _take(res, player, 4.0)
		if got.ok or not got.error in [BUSY, "ERR_FRIENDS_NAT"]:
			return got
		if got.error != BUSY:
			avoid.append(code)
			missed += 1
	return {"ok": false, "error": "ERR_FRIENDS_NAT"}


## Porta libera e indirizzi con cui gli altri ci vedono. false se nel frattempo si è annullato.
func _locate() -> bool:
	if OS.has_feature("web"):
		await Cloud.learn(self)
		# Il browser non può ricevere collegamenti: solo punto di appoggio.
		_addr = {"pub": "", "sym": true, "lan": [], "v6": "", "relay": TransportRelay.room_of(_key)}
		return not _closed
	await LocalNet.ask(get_tree())
	await Cloud.learn(self)
	for attempt in 4:
		port = NatProbe.free_port(int(_cfg.port) if attempt < 2 else 0)
		_addr = await NatProbe.discover(get_tree(), port, _cfg.stun)
		if not _addr.has("busy") or _closed:
			break
	_addr.erase("busy")
	_stun = _addr.stun
	_addr.erase("stun")
	_addr["fan"] = 1      # sa cercare i passaggi tra una rete mobile e una di casa
	if TransportRelay.service() != "":
		_addr["relay"] = TransportRelay.room_of(_key)
	return not _closed


## Applica la risposta della rubrica: si ospita oppure ci si collega a chi ospita.
func _take(res: Dictionary, player: String, patience: float) -> Dictionary:
	if _closed:
		_rpc_call("mv_room_leave", {"p_code": code, "p_peer": _peer})
		return {"ok": false, "error": "CANCEL"}
	if not res.ok:
		return res
	if res.role == "host":
		var links: Array[Transport] = []
		if not OS.has_feature("web"):
			_listen = TransportPeer.listen_enet(port, 16)
			if _listen == null:
				await _rpc_call("mv_room_leave", {"p_code": code, "p_peer": _peer})
				return {"ok": false, "error": BUSY}
			links.append(_listen)
			if PortOpener.possible() and SettingsManager.read("upnp"):
				_opener = PortOpener.new()
				_opener.open(port)
		if TransportRelay.service() != "":
			links.append(TransportRelay.host(_key))
		role = "host"
		host_name = player
		return {"ok": true, "role": "host", "links": links}
	host_name = Blueprint.clean_name(str(res.host.get("name", "")))
	status.emit("FR_CONNECT")
	_finder = HostFinder.new(get_tree(), _addr, port, res.host.addr if res.host.get("addr") is Dictionary else {})
	var got := await _finder.run(patience, func(key: String) -> void: status.emit(key))
	if got.ok:
		role = "guest"
		got.merge({"role": "guest", "info": res.host.info if res.host.get("info") is Dictionary else {}})
	return got


## Chi può giocare insieme: resta uguale tra versioni che si capiscono, cambia con le regole o con il formato di rete.
static func _version() -> String:
	return "%s-%d" % [Catalog.balance.net.meets, Protocol.VERSION]


static func _is_address(a: String) -> bool:
	var at := a.rsplit(":", true, 1)
	if at.size() != 2 or not at[1].is_valid_int() or int(at[1]) <= 0 or int(at[1]) > 65535:
		return false
	return at[0].begins_with("[") == at[0].contains(":") and at[0].trim_prefix("[").trim_suffix("]").is_valid_ip_address()


func _process(delta: float) -> void:
	if role != "host" or asleep:
		return
	_stun_timer -= delta
	if _stun_timer <= 0.0 and _listen:
		# Tiene aperta l'associazione sul router anche quando non è collegato nessuno.
		_stun_timer = 15.0
		for s: String in _stun:
			_listen.punch(s, NatProbe.request(Crypto.new().generate_random_bytes(12)))
	_squeeze()
	_timer -= delta
	if _timer <= 0.0 and not _busy:
		_timer = float(_cfg.beat_s)
		_beat()


func _beat() -> void:
	_busy = true
	if _opener and _opener.external != "":
		_addr["upnp"] = _opener.external
	if count.is_valid():
		_info["n"] = count.call()
	var res := await _rpc_call("mv_room_beat", {"p_code": code, "p_peer": _peer, "p_addr": _addr, "p_info": _info})
	if _closed:
		return
	if not res.ok and res.error == "ERR_ROOM_LOST":
		# La stanza era scaduta (connessione caduta per un po'): la riapriamo se nessun altro l'ha presa.
		res = await _rpc_call("mv_room_enter", {"p_code": code, "p_peer": _peer, "p_name": host_name.left(16), "p_version": _version(), "p_addr": _addr, "p_info": _info})
		var mine: bool = res.ok and res.get("role", "") == "host"
		if not mine and res.ok and _info.get("public", false) and not _closed:
			# Il codice ora è di un altro: una partita aperta ne prende semplicemente uno nuovo.
			res = await _rpc_call("mv_play", {"p_peer": _peer, "p_name": host_name.left(16), "p_version": _version(), "p_addr": _addr, "p_info": _info, "p_skip": [], "p_new": true})
			mine = res.ok
			if mine:
				code = str(res.code)
		res = {"ok": mine, "guests": []}
		if _closed:
			_rpc_call("mv_room_leave", {"p_code": code, "p_peer": _peer})
			return
	listed = res.ok
	if home != "" and home != code:
		var back := await _rpc_call("mv_room_enter", {"p_code": home, "p_peer": _peer, "p_name": host_name.left(16), "p_version": _version(), "p_addr": _addr, "p_info": _info})
		if _closed:
			_rpc_call("mv_room_leave", {"p_code": home, "p_peer": _peer})
			return
		if back.ok and back.get("role", "") == "host":
			_spare = code
			_spare_until = Time.get_ticks_msec() + 25000
			code = home
	elif _spare != "":
		if Time.get_ticks_msec() < _spare_until:
			await _rpc_call("mv_room_beat", {"p_code": _spare, "p_peer": _peer, "p_addr": _addr, "p_info": _info})
		else:
			_rpc_call("mv_room_leave", {"p_code": _spare, "p_peer": _peer})
			_spare = ""
		if _closed:
			return
	for g: Variant in res.get("guests", []) if res.ok and _listen else []:
		if g is not Dictionary or g.get("lan") is not Array:
			continue
		# Pacchetti verso chi sta entrando: aprono il passaggio nel nostro router.
		for a: String in [str(g.get("pub", "")), str(g.get("v6", ""))] + (g.get("lan", []) as Array).map(func(x: Variant) -> String: return str(x)):
			if _is_address(a):
				_listen.punch(a, PackedByteArray([0]))
		_help(g)
	_busy = false


## Un ospite che da solo non può passare: una delle due reti, la sua o la nostra, cambia porta a ogni destinazione.
func _help(guest: Dictionary) -> void:
	var pub := str(guest.get("pub", ""))
	var now := Time.get_ticks_msec()
	if now - int(_helped.get(pub, -60000)) < 20000 or not _is_address(pub) or pub.begins_with("["):
		return
	match HostFinder.way_to(_addr, guest):
		HostFinder.Way.FAN:
			if _fan == null:      # una alla volta: sono molte porte
				_helped[pub] = now
				_fan = PortFan.open(pub)
				_fan_until = now + PortFan.LAST + 2500
		HostFinder.Way.KNOCK:
			if _knocks.size() < 6:
				_helped[pub] = now
				_knocks.append(PortFan.Knock.new(pub, guest.get("seen", [])))


func _squeeze() -> void:
	if _listen == null:
		return
	var send := func(ip: String, p: int) -> void: _listen.punch("%s:%d" % [ip, p], PackedByteArray(PortFan.HELLO))
	_knocks = _knocks.filter(func(k: PortFan.Knock) -> bool: return k.step(send))
	if _fan:
		var found := _fan.poll()
		if found > 0 or Time.get_ticks_msec() > _fan_until:
			var guest := "%s:%d" % [_fan.ip, _fan._port]
			_fan.close()
			_fan = null
			var link := TransportPeer.listen_enet(found, 2) if found > 0 else null
			if link:
				opened.emit(link)
				_greet.append([link, guest, Time.get_ticks_msec() + 3000])
	if Engine.get_process_frames() % 12 == 0:
		_greet = _greet.filter(func(g: Array) -> bool:
			(g[0] as TransportPeer).punch(g[1], PackedByteArray(PortFan.HELLO))
			return Time.get_ticks_msec() < g[2])


## Chiude la stanza. L'attesa serve solo a togliersi subito dalla rubrica.
func leave() -> void:
	_closed = true
	var was := role
	role = ""
	_listen = null
	_knocks.clear()
	_greet.clear()
	if _fan:
		_fan.close()
		_fan = null
	if _finder:
		_finder.stopped = true
	if _opener:
		_opener.close_later()
		_opener = null
	if _spare != "":
		_rpc_call("mv_room_leave", {"p_code": _spare, "p_peer": _peer})
	if was != "":
		await _rpc_call("mv_room_leave", {"p_code": code, "p_peer": _peer})
