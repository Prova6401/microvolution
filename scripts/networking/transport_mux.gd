class_name TransportMux
extends Transport
## Unisce più trasporti in un unico spazio di id: client ENet e WebSocket
## condividono la stessa simulazione.

var _links: Array[Transport] = []
var _to_global: Array[Dictionary] = []
var _to_local := {}
var _next := 1


func add(link: Transport) -> void:
	_links.append(link)
	_to_global.append({})


func poll() -> void:
	bytes_in = 0
	bytes_out = 0
	for i in _links.size():
		var link := _links[i]
		link.poll()
		for id in link.joined:
			_to_global[i][id] = _next
			_to_local[_next] = [i, id]
			joined.append(_next)
			_next += 1
		link.joined.clear()
		for packet in link.inbox:
			if _to_global[i].has(packet[0]):
				inbox.append([_to_global[i][packet[0]], packet[1]])
		link.inbox.clear()
		for id in link.left:
			if _to_global[i].has(id):
				var g: int = _to_global[i][id]
				left.append(g)
				_to_local.erase(g)
				_to_global[i].erase(id)
		link.left.clear()
		bytes_in += link.bytes_in
		bytes_out += link.bytes_out


func send(peer: int, data: PackedByteArray, reliable: bool) -> void:
	var route: Variant = _to_local.get(peer)
	if route != null:
		_links[route[0]].send(route[1], data, reliable)


func kick(peer: int) -> void:
	var route: Variant = _to_local.get(peer)
	if route != null:
		_links[route[0]].kick(route[1])


func close() -> void:
	for link in _links:
		link.close()
