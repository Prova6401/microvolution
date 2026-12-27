class_name PortFan
extends RefCounted
## Collegamento diretto tra una rete che cambia porta a ogni destinazione (i dati mobili) e una che non la cambia (quasi tutte
## quelle di casa). Dalla prima partono molti passaggi insieme verso l'altra (PortFan); l'altra bussa a tante porte della prima
## finché ne trova uno (PortFan.Knock). Trovato il passaggio, il gioco usa proprio quella porta: nessun servizio in mezzo.

const HOLES := 110                   ## un iPhone può tenere aperti in tutto 256 file
const LAST := 9000                   ## ms concessi alla ricerca
const HELLO := [0]

var ip := ""
var _port := 0
var _socks: Array[PacketPeerUDP] = []
var _next := 0


static func open(target: String) -> PortFan:
	var f := PortFan.new()
	f.ip = target.get_slice(":", 0)
	f._port = int(target.get_slice(":", 1))
	for i in HOLES:
		var s := PacketPeerUDP.new()
		if s.bind(0, "0.0.0.0") != OK:
			break
		s.set_dest_address(f.ip, f._port)
		f._socks.append(s)
	return f


## Porta locale su cui è arrivato l'altro, 0 se ancora niente.
func poll() -> int:
	var now := Time.get_ticks_msec()
	if now >= _next:
		_next = now + 1200
		for s in _socks:
			s.put_packet(PackedByteArray(HELLO))
	for s in _socks:
		while s.get_available_packet_count() > 0:
			s.get_packet()
			if s.get_packet_ip() == ip:
				for i in 3:
					s.put_packet(PackedByteArray(HELLO))      # chi bussava scopre così quale porta è quella giusta
				return s.get_local_port()
	return 0


func close() -> void:
	for s in _socks:
		s.close()
	_socks.clear()


## Chi bussa. seen: porte con cui la rete dell'altro si è già mostrata; di solito le successive sono lì vicino.
class Knock:
	const RATE := 400.0              ## colpi al secondo, da 1 byte
	var ip := ""
	var until := 0
	var _near: Array[int] = []
	var _tried := {}
	var _turn := 0
	var _due := 0.0
	var _last := 0

	func _init(pub: String, seen: Variant) -> void:
		ip = pub.get_slice(":", 0)
		_last = Time.get_ticks_msec()
		until = _last + LAST
		var from: Array[int] = [int(pub.get_slice(":", 1))]
		for p: Variant in (seen as Array).slice(0, 4) if seen is Array else []:
			if (p is float or p is int) and not from.has(int(p)):
				from.append(int(p))
		var done := 0
		for reach: int in [80, 240, 80, 700]:      # le più vicine si riprovano: l'altro potrebbe non aver ancora aperto i passaggi
			for d in range(0 if reach == 80 else done, reach):
				for p in from:
					_near.append(p + d + 1)
					_near.append(p - d)
			done = maxi(done, reach)

	func port() -> int:
		_turn += 1
		if _turn % 2 == 0:
			while not _near.is_empty():
				var p: int = _near.pop_front()
				if p > 1023 and p < 65536:
					_tried[p] = true
					return p
		var r := randi_range(1024, 65535)
		while _tried.has(r) and _tried.size() < 60000:
			r = randi_range(1024, 65535)
		_tried[r] = true
		return r

	## send(ip, porta): spedisce un byte dalla porta di gioco. false quando il tempo è finito.
	func step(send: Callable) -> bool:
		var now := Time.get_ticks_msec()
		_due = minf(_due + RATE * float(now - _last) / 1000.0, 40.0)      # dopo un rallentamento non parte una raffica
		_last = now
		while _due >= 1.0:
			_due -= 1.0
			send.call(ip, port())
		return now < until
