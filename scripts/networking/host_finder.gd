class_name HostFinder
extends RefCounted
## Come un ospite raggiunge chi ospita: indirizzi diretti in ordine, passaggi multipli se una delle due reti cambia porta
## a ogni destinazione (PortFan), infine il punto di appoggio (TransportRelay).

const RELAY_AFTER := 1200            ## ms di tentativi diretti dopo i quali si prepara anche il punto di appoggio
const DIRECT_MAX := 4000             ## se il punto di appoggio è pronto, dopo questo tempo si smette di cercare la strada diretta
const SQUEEZE_MAX := 6000            ## lo stesso, quando c'è da cercare un passaggio

enum Way { PLAIN, FAN, KNOCK, NONE }

static var _hard_until := 0          ## da poco la strada diretta non ha funzionato: fino ad allora si va subito al punto di appoggio

var stopped := false
var way := Way.PLAIN
var _tree: SceneTree
var _me: Dictionary
var _host: Dictionary
var _port := 0
var _room: Variant = ""
var _relay: TransportRelay
var _fan: PortFan
var _start := 0
var _limit := DIRECT_MAX


func _init(tree: SceneTree, me: Dictionary, port: int, host: Dictionary) -> void:
	_tree = tree
	_me = me
	_host = host
	_port = port
	_room = host.get("relay", "")
	way = way_to(me, host)


## Che cosa ci si può aspettare dalle due reti.
static func way_to(me: Dictionary, host: Dictionary) -> Way:
	var there := str(host.get("pub", ""))
	if same_net(me, host) or not FriendsRoom._is_address(there) or str(me.get("pub", "")) == "":
		return Way.PLAIN
	var hard := [me.get("sym", false) == true, host.get("sym", false) == true]
	if not hard[0] and not hard[1]:
		return Way.PLAIN
	if hard[0] and hard[1]:
		return Way.PLAIN if str(host.get("upnp", "")) != "" or (str(host.get("v6", "")) != "" and str(me.get("v6", "")) != "") else Way.NONE
	if not host.has("fan"):
		return Way.PLAIN      # versione precedente: non sa cercare i passaggi
	return Way.FAN if hard[0] else Way.KNOCK


static func same_net(me: Dictionary, host: Dictionary) -> bool:
	var pub := str(host.get("pub", ""))
	return pub != "" and pub.get_slice(":", 0) == str(me.get("pub", "")).get_slice(":", 0)


## Restituisce {ok, transport, url} oppure {ok: false, error}. patience: secondi per gli indirizzi pubblici.
func run(patience: float, notice: Callable) -> Dictionary:
	_start = Time.get_ticks_msec()
	var web := OS.has_feature("web")
	var can_relay := TransportRelay.service() != "" and TransportRelay.is_room(_room)
	if way == Way.NONE and not can_relay:
		return {"ok": false, "error": "ERR_FRIENDS_NAT"}      # nessuna strada possibile: inutile far aspettare
	var hurry: bool = _start < _hard_until or (way == Way.NONE and can_relay)
	_limit = 400 if hurry else (SQUEEZE_MAX if way in [Way.FAN, Way.KNOCK] else DIRECT_MAX)
	if hurry and can_relay:
		_relay = TransportRelay.join(_room)
	if way == Way.FAN and not web:
		_fan = PortFan.open(str(_host.pub))
	var found := 0
	for target: Array in candidates(_me, _host, patience, way) if not web else []:
		if _settled() or found > 0:
			break
		var url := "enet://%s?local=%d" % [target[0], _port]
		var t := TransportPeer.connect_url(url)
		if t == null:
			return _end({"ok": false, "error": FriendsRoom.BUSY})
		var end := Time.get_ticks_msec() + int(float(target[1]) * 1000.0)
		while t.status() == 0 and Time.get_ticks_msec() < end and not stopped and not _settled() and found == 0:
			t.poll()
			_wait_relay(can_relay)
			found = _fan.poll() if _fan else 0
			await _tree.process_frame
		if t.status() == 1 and not stopped:
			return _end({"ok": true, "transport": t, "url": url})
		t.close()
		if stopped:
			return _end({"ok": false, "error": "CANCEL"})
	if way in [Way.FAN, Way.KNOCK] and not web and not _settled():
		notice.call("FR_SQUEEZE")
		var url := await _squeeze(found, can_relay)
		if url == FriendsRoom.BUSY:
			return _end({"ok": false, "error": FriendsRoom.BUSY})
		if url != "":
			var t := TransportPeer.connect_url(url)
			if t == null:
				return _end({"ok": false, "error": FriendsRoom.BUSY})
			var end := Time.get_ticks_msec() + 3500
			while t.status() == 0 and Time.get_ticks_msec() < end and not stopped:
				t.poll()
				_wait_relay(can_relay)
				await _tree.process_frame
			if t.status() == 1 and not stopped:
				return _end({"ok": true, "transport": t, "url": url})
			t.close()
	if stopped:
		return _end({"ok": false, "error": "CANCEL"})
	if not can_relay:
		return _end({"ok": false, "error": "ERR_FRIENDS_NAT"})
	if _relay == null:
		_relay = TransportRelay.join(_room)
	while _relay.status() == 0 and not stopped:
		_relay.poll()
		await _tree.process_frame
	if stopped or _relay.status() == 2:
		return _end({"ok": false, "error": "CANCEL" if stopped else ("ERR_RELAY_SPENT" if _relay.why == TransportRelay.Why.SPENT else "ERR_FRIENDS_NAT")})
	_hard_until = Time.get_ticks_msec() + 600000
	return {"ok": true, "transport": _relay, "url": "relay://" + str(_room)}


func _settled() -> bool:
	return _relay != null and _relay.status() == 1 and Time.get_ticks_msec() - _start > _limit


func _wait_relay(can_relay: bool) -> void:
	if _relay:
		_relay.poll()
	elif can_relay and Time.get_ticks_msec() - _start > RELAY_AFTER:
		_relay = TransportRelay.join(_room)


## Cerca il passaggio tra una rete mobile e una di casa; restituisce l'indirizzo con cui collegarsi, "" se non c'è,
## BUSY se nel frattempo un altro programma ha preso la porta.
func _squeeze(found: int, can_relay: bool) -> String:
	if way == Way.FAN:
		while found == 0 and Time.get_ticks_msec() - _start < PortFan.LAST + 1500 and not stopped and not _settled():
			_wait_relay(can_relay)
			found = _fan.poll()
			await _tree.process_frame
		_fan.close()
		return "enet://%s?local=%d" % [_host.pub, found] if found > 0 else ""
	# È chi ospita ad avere la rete mobile: apre i passaggi al prossimo battito, intanto si aspetta.
	while Time.get_ticks_msec() - _start < 1700 and not stopped:
		_wait_relay(can_relay)
		await _tree.process_frame
	var sock := PacketPeerUDP.new()
	if sock.bind(_port, "0.0.0.0") != OK:
		return FriendsRoom.BUSY
	var knock := PortFan.Knock.new(str(_host.pub), _host.get("seen", []))
	var send := func(ip: String, p: int) -> void:
		sock.set_dest_address(ip, p)
		sock.put_packet(PackedByteArray(PortFan.HELLO))
	while found == 0 and not stopped and not _settled() and knock.step(send):
		_wait_relay(can_relay)
		while sock.get_available_packet_count() > 0:
			sock.get_packet()
			if sock.get_packet_ip() == knock.ip:
				found = sock.get_packet_port()
		await _tree.process_frame
	sock.close()
	return "enet://%s:%d?local=%d" % [knock.ip, found, _port] if found > 0 else ""


func _end(res: Dictionary) -> Dictionary:
	if _fan:
		_fan.close()
	if _relay:
		_relay.close()
	if res.ok:
		_hard_until = 0
	return res


## Indirizzi da provare, in ordine, con il tempo concesso a ciascuno.
static func candidates(me: Dictionary, host: Dictionary, patience: float, by: Way = Way.PLAIN) -> Array:
	var pub := str(host.get("pub", ""))
	var lan := []
	for a: Variant in (host.get("lan", []) as Array).slice(0, 4) if host.get("lan") is Array else []:
		if FriendsRoom._is_address(str(a)):
			lan.append([str(a), 2.5 if OS.has_feature("ios") else 1.6])
	var wan := []
	for a: String in [str(host.get("upnp", "")), pub if by != Way.KNOCK else ""]:
		if FriendsRoom._is_address(a) and not wan.any(func(x: Array) -> bool: return x[0] == a):
			wan.append([a, patience])
	# IPv6 solo se ce l'hanno entrambi: è la strada più diretta tra due reti diverse.
	var six := str(host.get("v6", ""))
	if FriendsRoom._is_address(six) and str(me.get("v6", "")) != "":
		wan.push_front([six, 2.5])
	return lan + wan if same_net(me, host) or pub == "" else wan + lan
