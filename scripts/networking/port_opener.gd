class_name PortOpener
extends RefCounted
## Chiede al router (UPnP) di aprire una porta UDP per la durata della partita. Tutto in un thread:
## la ricerca del router può richiedere qualche secondo.

var external := ""                 ## "ip:porta" quando il router ha accettato
var _thread := Thread.new()
var _upnp: UPNP
var _port := 0


func open(port: int) -> void:
	_port = port
	_thread.start(_run)


func _run() -> void:
	var u := UPNP.new()
	if u.discover(2000, 2, "InternetGatewayDevice") != UPNP.UPNP_RESULT_SUCCESS:
		return
	var g := u.get_gateway()
	if g == null or not g.is_valid_gateway():
		return
	if u.add_port_mapping(_port, _port, "MICROVOLUTION", "UDP", 7200) != UPNP.UPNP_RESULT_SUCCESS:
		return
	_upnp = u
	var ip := u.query_external_address()
	if ip != "":
		external = "%s:%d" % [ip, _port]


## Attende il thread e richiude la porta sul router.
func close() -> void:
	if _thread.is_started():
		_thread.wait_to_finish()
	if _upnp:
		_upnp.delete_port_mapping(_port, "UDP")
		_upnp = null
	external = ""
