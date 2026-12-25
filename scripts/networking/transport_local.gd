class_name TransportLocal
extends Transport
## Coppia di estremità in memoria, per la modalità offline e i test.

var other: WeakRef
var _peer_id := 1
var _open := true


static func pair() -> Array[TransportLocal]:
	var server := TransportLocal.new()
	var client := TransportLocal.new()
	server.other = weakref(client)
	client.other = weakref(server)
	server.joined.append(1)
	return [server, client]


func send(_peer: int, data: PackedByteArray, _reliable: bool) -> void:
	var o: TransportLocal = other.get_ref()
	if o and _open and o._open:
		bytes_out += data.size()
		o.bytes_in += data.size()
		o.inbox.append([_peer_id, data])


func close() -> void:
	if not _open:
		return
	_open = false
	var o: TransportLocal = other.get_ref()
	if o:
		o._open = false
		o.left.append(1)


func status() -> int:
	return 1 if _open else 2
