class_name TransportRelay
extends Transport
## Collegamento attraverso il punto di appoggio (cartella relay/): per le reti che rifiutano quello diretto, per le VPN
## e per il browser. È un WebSocket sulla porta 443, quindi passa ovunque passi un sito.
## I pacchetti di un istante viaggiano insieme: [numero u16][ultimo ricevuto u16] e poi [lunghezza u32][dati]...

const HOST_GAP := 45                 ## ms tra due invii: chi ospita manda uno stato del mondo ogni 50
const GUEST_GAP := 70
const LATE := 40                     ## invii non ancora confermati oltre i quali si saltano i pacchetti che si possono perdere
const PATIENCE := 8000

enum Why { NONE, LOST, FULL, SPENT, NO_HOST }

var why := Why.NONE                  ## solo ospite: perché si è chiuso

var _ws: WebSocketPeer
var _url := ""
var _host := false
var _ready := false
var _over := false
var _out := {}                       ## destinatario -> pacchetti in attesa
var _line := {}                      ## destinatario -> {seq, got, seen}
var _urgent := false
var _next := 0
var _retry := 0
var _opened := 0
var _alive := 0


## Indirizzo del servizio; vuoto se questa versione non ne ha uno.
static func service() -> String:
	return str(Cloud.config().get("relay", ""))


## Nome pubblico della stanza: si ricava dalla chiave, che resta a chi ospita. Così nessuno può prenderne il posto.
static func room_of(key: String) -> String:
	return key.sha256_text().left(32)


static func is_room(id: Variant) -> bool:
	return id is String and id.length() == 32 and id == id.to_lower() and id.is_valid_hex_number()


static func host(key: String) -> TransportRelay:
	var t := TransportRelay.new()
	t._host = true
	t._open("/h/" + key)
	return t


static func join(room: String) -> TransportRelay:
	var t := TransportRelay.new()
	t._line[1] = {"seq": 0, "got": 0, "seen": 0}
	t._open("/g/" + room)
	return t


func _open(path: String) -> void:
	_url = service() + path
	_connect()


func _connect() -> void:
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 20
	_ws.outbound_buffer_size = 1 << 20
	_ws.max_queued_packets = 4096
	_opened = Time.get_ticks_msec()
	_alive = _opened
	if _ws.connect_to_url(_url) != OK:
		_ws = null


func poll() -> void:
	if _over:
		return
	var now := Time.get_ticks_msec()
	if _ws == null:
		if not _host:
			_finish(Why.LOST)
		elif now >= _next:
			_connect()
		return
	_ws.poll()
	var state := _ws.get_ready_state()
	while state == WebSocketPeer.STATE_OPEN and _ws.get_available_packet_count() > 0:
		var data := _ws.get_packet()
		if _ws.was_string_packet():
			_control(data.get_string_from_utf8())
		else:
			bytes_in += data.size()
			_read(data)
	if state == WebSocketPeer.STATE_CLOSED or (not _ready and now - _opened > PATIENCE):
		_dropped(now)
		return
	if state != WebSocketPeer.STATE_OPEN:
		return
	if now - _alive > 25000:
		_alive = now
		_ws.send_text("p")      # tiene aperto il passaggio nel router di casa
	if not _out.is_empty() and (_urgent or now >= _next):
		_flush(now)


func _dropped(now: int) -> void:
	var code := _ws.get_close_code()
	_ws.close()
	_ws = null
	if not _host:
		_finish(Why.SPENT if code == 4503 else (Why.NO_HOST if code == 4404 else (Why.FULL if code in [4409, 4429] else Why.LOST)))
		return
	# Chi ospita riapre da solo: gli ospiti ancora collegati lo ritrovano. Se il servizio dice basta, si riprova molto più tardi.
	_ready = false
	_retry += 1
	_next = now + (600000 if code == 4503 else mini(1000 * (1 << mini(_retry, 6)), 60000))


func _finish(reason: Why) -> void:
	_over = true
	_ready = false
	why = reason


func _control(text: String) -> void:
	var m: Variant = JSON.parse_string(text) if text.begins_with("{") else null
	if m is not Dictionary:
		return
	match str(m.get("t", "")):
		"ok":
			_ready = not _host
		"hi":
			_ready = true
			_retry = 0
			_next = 0
			var here: Array = (m.get("ids", []) as Array).map(func(x: Variant) -> int: return int(x))
			for id: int in _line.keys():
				if not id in here:
					_gone(id)
			for id: int in here:
				_come(id)
		"join":
			_come(int(m.get("id", 0)))
		"left":
			_gone(int(m.get("id", 0)))


func _come(id: int) -> void:
	if _host and id > 0 and not _line.has(id):
		_line[id] = {"seq": 0, "got": 0, "seen": 0}
		joined.append(id)


func _gone(id: int) -> void:
	if _line.erase(id):
		_out.erase(id)
		left.append(id)


func _read(data: PackedByteArray) -> void:
	var from := 1
	var at := 0
	if _host:
		if data.size() < 2:
			return
		from = data.decode_u16(0)
		at = 2
	var l: Variant = _line.get(from)
	if l == null or data.size() < at + 4:
		return
	l.got = data.decode_u16(at)
	l.seen = data.decode_u16(at + 2)
	at += 4
	while at + 4 <= data.size():
		var n := data.decode_u32(at)
		at += 4
		if n > data.size() - at:
			return
		inbox.append([from, data.slice(at, at + n)])
		at += n


func send(peer: int, data: PackedByteArray, reliable: bool) -> void:
	var l: Variant = _line.get(peer)
	if _over or l == null:
		return
	# Su una rete lenta i pacchetti si accumulerebbero e il mondo arriverebbe in ritardo: meglio saltarne qualcuno.
	if not reliable and (((int(l.seq) - int(l.seen)) & 0xFFFF) > LATE or not _ready):
		return
	var head := PackedByteArray()
	head.resize(4)
	head.encode_u32(0, data.size())
	if not _out.has(peer):
		_out[peer] = PackedByteArray()
	_out[peer] += head + data
	_urgent = _urgent or reliable


func _flush(now: int) -> void:
	if not _ready:
		return
	var all := PackedByteArray()
	for peer: int in _out:
		var l: Dictionary = _line[peer]
		var body: PackedByteArray = _out[peer]
		l.seq = (int(l.seq) + 1) & 0xFFFF
		var head := PackedByteArray()
		if _host:
			head.resize(10)
			head.encode_u16(0, peer)
			head.encode_u32(2, body.size() + 4)
		else:
			head.resize(4)
		head.encode_u16(head.size() - 4, l.seq)
		head.encode_u16(head.size() - 2, l.got)
		all += head + body
	_out.clear()
	_urgent = false
	_alive = now
	_next = now + (HOST_GAP if _host else GUEST_GAP)
	bytes_out += all.size()
	_ws.send(all)


func kick(peer: int) -> void:
	if _host and _ws and _ready:
		_ws.send_text(JSON.stringify({"t": "kick", "id": peer}))


func close() -> void:
	if _ws:
		if _ready and not _out.is_empty():
			_flush(Time.get_ticks_msec())
		_ws.close(1000)
		_ws.poll()
	_finish(Why.LOST)


func status() -> int:
	return 2 if _over else (1 if _ready or _host else 0)
