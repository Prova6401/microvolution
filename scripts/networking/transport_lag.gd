class_name TransportLag
extends Transport
## Involucro di debug: latenza, jitter e perdita simulati in entrambe le direzioni.

var link: Transport
var latency_ms := 0.0
var jitter_ms := 0.0
var loss := 0.0
var _queue: Array[Array] = []     ## [scadenza, in uscita?, peer, dati, affidabile]
var _last_due := {true: 0.0, false: 0.0}


func _init(p_link: Transport, latency: float, jitter: float, p_loss: float) -> void:
	link = p_link
	latency_ms = latency
	jitter_ms = jitter
	loss = p_loss


func _delay(outgoing: bool, peer: int, data: PackedByteArray, reliable: bool) -> void:
	if not reliable and randf() < loss:
		return
	var due := Time.get_ticks_msec() + latency_ms * 0.5 + randf() * jitter_ms
	if reliable:
		# I pacchetti affidabili arrivano in ordine; una perdita costa una ritrasmissione.
		if randf() < loss:
			due += latency_ms
		due = maxf(due, _last_due[outgoing])
		_last_due[outgoing] = due
	_queue.append([due, outgoing, peer, data, reliable])


func poll() -> void:
	link.poll()
	joined.append_array(link.joined)
	left.append_array(link.left)
	link.joined.clear()
	link.left.clear()
	for packet in link.inbox:
		_delay(false, packet[0], packet[1], (packet[1] as PackedByteArray)[0] != Protocol.SNAP)
	link.inbox.clear()
	var now := Time.get_ticks_msec()
	var keep: Array[Array] = []
	for q in _queue:
		if q[0] > now:
			keep.append(q)
		elif q[1]:
			link.send(q[2], q[3], q[4])
		else:
			inbox.append([q[2], q[3]])
	_queue = keep
	bytes_in = link.bytes_in
	bytes_out = link.bytes_out


func send(peer: int, data: PackedByteArray, reliable: bool) -> void:
	_delay(true, peer, data, reliable)


func close() -> void:
	link.close()


func status() -> int:
	return link.status()
