class_name NatProbe
extends RefCounted
## Scopre con quale indirizzo la porta UDP locale è vista da Internet (STUN, RFC 5389).
## Va eseguito PRIMA di aprire ENet sulla stessa porta: il router mantiene la stessa associazione.


## Prima porta UDP libera a partire da quella preferita.
static func free_port(preferred: int) -> int:
	for p: int in [preferred, preferred + 1, preferred + 2, preferred + 3, 0, 0, 0]:
		var port := p if p > 0 else randi_range(30000, 60000)
		var s := PacketPeerUDP.new()
		if s.bind(port) == OK:
			s.close()
			return port
	return 0


## Restituisce {pub: "ip:porta" oppure "", sym: bool, lan: ["ip:porta", ...], stun: [server raggiunti], busy?: porta occupata}.
## sym = il router usa una porta diversa per ogni destinazione: il collegamento diretto può fallire.
static func discover(tree: SceneTree, port: int, servers: Array) -> Dictionary:
	var out := {"pub": "", "sym": false, "lan": local_addresses(port), "v6": global6(port), "stun": []}
	var sock := PacketPeerUDP.new()
	if sock.bind(port, "0.0.0.0") != OK:
		out["busy"] = true      # un altro programma l'ha presa in questo istante
		return out
	var targets := []
	var asked := servers.map(func(s: String) -> int: return IP.resolve_hostname_queue_item(s.get_slice(":", 0), IP.TYPE_IPV4))
	var end := Time.get_ticks_msec() + 2000      # in tutto: senza rete non si resta ad aspettare
	for k in servers.size():
		var s: String = servers[k]
		var id: int = asked[k]
		while IP.get_resolve_item_status(id) == IP.RESOLVER_STATUS_WAITING and Time.get_ticks_msec() < end:
			await tree.process_frame
		var ip := IP.get_resolve_item_address(id)
		IP.erase_resolve_item(id)
		if ip != "":
			out.stun.append("%s:%s" % [ip, s.get_slice(":", 1)])
			targets.append([ip, int(s.get_slice(":", 1)), Crypto.new().generate_random_bytes(12)])
	var found := {}
	var start := Time.get_ticks_msec()
	var last := -1000
	while found.size() < targets.size() and Time.get_ticks_msec() - start < 1600:
		if Time.get_ticks_msec() - last > 450:
			last = Time.get_ticks_msec()
			for t: Array in targets:
				sock.set_dest_address(t[0], t[1])
				sock.put_packet(request(t[2]))
		while sock.get_available_packet_count() > 0:
			var data := sock.get_packet()
			for t: Array in targets:
				var mapped := parse(data, t[2])
				if mapped != "":
					found["%s:%d" % [t[0], t[1]]] = mapped
		await tree.process_frame
	sock.close()
	var seen: Array = found.values()
	if not seen.is_empty():
		out.pub = seen[0]
		out.sym = seen.any(func(x: String) -> bool: return x != seen[0])
		if out.sym:      # chi ci cerca parte da queste porte
			out["seen"] = seen.map(func(x: String) -> int: return int(x.get_slice(":", 1)))
	return out


static func request(id: PackedByteArray) -> PackedByteArray:
	var b := PackedByteArray([0x00, 0x01, 0x00, 0x00, 0x21, 0x12, 0xA4, 0x42])
	b.append_array(id)
	return b


## Estrae XOR-MAPPED-ADDRESS (o MAPPED-ADDRESS) da una risposta con lo stesso identificativo.
static func parse(d: PackedByteArray, id: PackedByteArray) -> String:
	if d.size() < 20 or d[0] != 1 or d[1] != 1 or d.slice(8, 20) != id:
		return ""
	var plain := ""
	var o := 20
	while o + 4 <= d.size():
		var type := (d[o] << 8) | d[o + 1]
		var size := (d[o + 2] << 8) | d[o + 3]
		if o + 4 + size > d.size():
			break
		if (type == 0x0020 or type == 0x0001) and size >= 8 and d[o + 5] == 1:
			var x := type == 0x0020
			var port := ((d[o + 6] << 8) | d[o + 7]) ^ (0x2112 if x else 0)
			var mask := [0x21, 0x12, 0xA4, 0x42] if x else [0, 0, 0, 0]
			var text := "%d.%d.%d.%d:%d" % [d[o + 8] ^ mask[0], d[o + 9] ^ mask[1], d[o + 10] ^ mask[2], d[o + 11] ^ mask[3], port]
			if x:
				return text
			plain = text
		o += 4 + size + (4 - size % 4) % 4
	return plain


## Indirizzo IPv6 pubblico, se la rete ne dà uno: con quello due dispositivi si vedono senza traduzioni del router,
## anche dietro gli operatori mobili che condividono lo stesso IPv4 tra molti clienti. "" se non c'è.
static func global6(port: int) -> String:
	for ip in IP.get_local_addresses():
		if ip.contains(":") and ip.get_slice(":", 0).length() == 4 and ip[0] in ["2", "3"] and not ip.begins_with("2001:0:") and not ip.begins_with("2002:"):
			return "[%s]:%d" % [ip.get_slice("%", 0), port]
	return ""


## Indirizzi IPv4 delle schede di rete, comprese le reti virtuali tra amici (Radmin, Hamachi, Tailscale).
static func local_addresses(port: int) -> Array:
	var out := []
	for ip in IP.get_local_addresses():
		if ip.contains(":") or ip.begins_with("127.") or ip.begins_with("169.254.") or out.size() >= 6:
			continue
		out.append("%s:%d" % [ip, port])
	return out
