class_name LocalNet
extends RefCounted
## iPhone: per parlare con i dispositivi della stessa Wi-Fi serve il permesso «Rete locale». La domanda del sistema compare al
## primo pacchetto e ferma il gioco: la si provoca prima di cercare le partite, così non cade nel mezzo di un collegamento.

static var _asked := false
static var blocked := false          ## il telefono rifiuta i pacchetti verso la propria rete


static func is_home(ip: String) -> bool:
	return ip.begins_with("192.168.") or ip.begins_with("10.") or (ip.begins_with("172.") and int(ip.get_slice(".", 1)) in range(16, 32))


static func ask(tree: SceneTree) -> void:
	if _asked or not OS.has_feature("ios"):
		return
	var home := ""
	for ip in IP.get_local_addresses():
		if is_home(ip):
			home = ip
	if home == "":
		return      # niente Wi-Fi: la domanda non serve
	_asked = true
	var s := PacketPeerUDP.new()
	if s.bind(0, "0.0.0.0") != OK:
		return
	s.set_dest_address(home.substr(0, home.rfind(".")) + ".1", 9)
	s.put_packet(PackedByteArray([0]))
	if not SettingsManager.read("lan_asked"):
		SettingsManager.write("lan_asked", true)
		# Mentre la domanda è sullo schermo iOS non disegna: si riparte da qui quando il giocatore ha risposto.
		var end := Time.get_ticks_msec() + 1500
		while Time.get_ticks_msec() < end:
			await tree.process_frame
	blocked = s.put_packet(PackedByteArray([0])) != OK
	s.close()
