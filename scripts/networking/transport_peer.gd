class_name TransportPeer
extends Transport
## Trasporto su MultiplayerPeer: ENet (nativi) o WebSocket (browser e reti restrittive).
## Il MultiplayerPeer è usato come semplice canale a pacchetti, senza RPC di Godot.

var _peer: MultiplayerPeer
var _server := false
var _open := {}                        ## solo server: peer ancora collegati


static func listen_enet(port: int, max_clients: int) -> TransportPeer:
	var p := ENetMultiplayerPeer.new()
	return _wrap(p, true) if p.create_server(port, max_clients) == OK else null


static func listen_ws(port: int) -> TransportPeer:
	var p := WebSocketMultiplayerPeer.new()
	p.inbound_buffer_size = 1 << 17
	p.outbound_buffer_size = 1 << 19
	p.max_queued_packets = 4096
	return _wrap(p, true) if p.create_server(port) == OK else null


## url: "enet://host:porta" (con ?local=N per usare una porta locale precisa), "ws://host:porta" oppure "wss://host/percorso".
static func connect_url(url: String) -> TransportPeer:
	if url.begins_with("enet://"):
		if OS.has_feature("web"):
			return null
		var hp := url.substr(7).get_slice("?", 0).rsplit(":", true, 1)
		var local := int(url.get_slice("?local=", 1)) if url.contains("?local=") else 0
		var e := ENetMultiplayerPeer.new()
		return _wrap(e, false) if e.create_client(hp[0].trim_prefix("[").trim_suffix("]"), int(hp[1]), 0, 0, 0, local) == OK else null
	var w := WebSocketMultiplayerPeer.new()
	w.inbound_buffer_size = 1 << 19
	w.outbound_buffer_size = 1 << 17
	w.max_queued_packets = 4096
	return _wrap(w, false) if w.create_client(url) == OK else null


static func _wrap(p: MultiplayerPeer, server: bool) -> TransportPeer:
	var t := TransportPeer.new()
	t._peer = p
	t._server = server
	p.peer_connected.connect(func(id: int) -> void:
		t._open[id] = true
		t.joined.append(id))
	p.peer_disconnected.connect(func(id: int) -> void:
		t._open.erase(id)
		t.left.append(id))
	return t


func poll() -> void:
	_peer.poll()
	while _peer.get_available_packet_count() > 0:
		var from := _peer.get_packet_peer()
		var data := _peer.get_packet()
		bytes_in += data.size()
		inbox.append([from, data])


func send(peer: int, data: PackedByteArray, reliable: bool) -> void:
	if _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	if _server:
		if not _open.has(peer):
			return
		if _peer is ENetMultiplayerPeer and _peer.get_peer(peer).get_state() != ENetPacketPeer.STATE_CONNECTED:
			return      # si sta scollegando: la notifica arriverà al prossimo poll
		if _peer is WebSocketMultiplayerPeer and _peer.get_peer(peer).get_ready_state() != WebSocketPeer.STATE_OPEN:
			return
	_peer.set_target_peer(peer if _server else MultiplayerPeer.TARGET_PEER_SERVER)
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	_peer.put_packet(data)
	bytes_out += data.size()


func kick(peer: int) -> void:
	_peer.disconnect_peer(peer)


func close() -> void:
	_peer.close()


func status() -> int:
	match _peer.get_connection_status():
		MultiplayerPeer.CONNECTION_CONNECTED: return 1
		MultiplayerPeer.CONNECTION_CONNECTING: return 0
	return 2


## Solo server ENet: spedisce un datagramma grezzo dalla porta di gioco, per aprire il passaggio nel router.
func punch(address: String, data: PackedByteArray) -> void:
	var enet := _peer as ENetMultiplayerPeer
	if enet == null or enet.host == null:
		return
	var at := address.rsplit(":", true, 1)
	enet.host.socket_send(at[0].trim_prefix("[").trim_suffix("]"), int(at[1]), data)
