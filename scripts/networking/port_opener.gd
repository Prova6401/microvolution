class_name PortOpener
extends RefCounted
## Chiede al router (UPnP) di aprire una porta UDP per la durata della partita. Tutto in un thread:
## la ricerca del router può richiedere qualche secondo.

var external := ""                 ## "ip:porta" quando il router ha accettato
var _thread := Thread.new()
var _upnp: UPNP
var _port := 0
static var _closing := []          ## chiusure ancora in corso sul router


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


## Richiude la porta senza fermare il gioco.
func close_later() -> void:
	_closing.append(WorkerThreadPool.add_task(close))


## Alla chiusura del gioco: aspetta le porte che si stanno richiudendo.
static func finish() -> void:
	for task: int in _closing:
		WorkerThreadPool.wait_for_task_completion(task)
	_closing.clear()


## Attende il thread e richiude la porta sul router.
func close() -> void:
	if _thread.is_started():
		_thread.wait_to_finish()
	if _upnp:
		_upnp.delete_port_mapping(_port, "UDP")
		_upnp = null
	external = ""
