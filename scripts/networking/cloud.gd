class_name Cloud
extends RefCounted
## Chiamate alle funzioni pubbliche di Supabase: rubrica delle partite e account in rete.
## La chiave in data/rooms.json è pubblica: permette solo di chiamare le funzioni mv_*.

static var _cfg := {}
static var _learned := 0             ## 0 mai chiesto, 1 in corso, 2 fatto


static func config() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Catalog._read("rooms")
		for pair: Array in [["MV_ROOMS_URL", "url"], ["MV_ROOMS_KEY", "key"], ["MV_ROOMS_RELAY", "relay"]]:
			if OS.has_environment(pair[0]):
				_cfg[pair[1]] = OS.get_environment(pair[0])
		if OS.has_feature("web") and str(JavaScriptBridge.eval("location.hostname", true)) in ["localhost", "127.0.0.1"]:
			var trial: Variant = JSON.parse_string(str(JavaScriptBridge.eval("JSON.stringify(window.MV_PROVA||{})", true)))
			_cfg.merge(trial if trial is Dictionary else {}, true)      # solo dalla pagina di prova su questo computer (tests/web_serve.py)
		if OS.has_environment("MV_ROOMS_STUN"):
			_cfg.stun = OS.get_environment("MV_ROOMS_STUN").split(",", false)
	return _cfg


## Indirizzo del punto di appoggio, se nel frattempo è stato messo in funzione: così basta scriverlo nella rubrica, senza
## distribuire una versione nuova. Si chiede una volta sola; chi arriva mentre la risposta è in viaggio l'aspetta.
static func learn(parent: Node) -> void:
	if _learned == 0 and str(config().get("relay", "")) == "" and not OS.has_environment("MV_ROOMS_RELAY"):
		_learned = 1
		var res := await call_fn(parent, "mv_net", {}, 2.5)
		var at := str(res.get("relay", ""))
		if at.begins_with("wss://"):
			_cfg["relay"] = at
		_learned = 0 if res.get("error", "") == "ERR_NETWORK" else 2
	while _learned == 1 and is_instance_valid(parent):
		await parent.get_tree().process_frame


## Restituisce sempre un dizionario con "ok"; se manca la rete o il servizio, "error" dice quale dei due.
static func call_fn(parent: Node, fn: String, body: Dictionary, timeout: float = 7.0) -> Dictionary:
	var cfg := config()
	var http := HTTPRequest.new()
	http.accept_gzip = not OS.has_feature("web")      # il browser ha già decompresso la risposta: rifarlo la rovina
	http.timeout = timeout
	parent.add_child(http)
	var err := http.request(str(cfg.url) + fn, ["Content-Type: application/json", "apikey: " + str(cfg.key)], HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		http.queue_free()
		return {"ok": false, "error": "ERR_NETWORK"}
	var res: Array = await http.request_completed
	http.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "error": "ERR_NETWORK"}
	var data: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	if res[1] != 200 or data is not Dictionary or data.get("ok") is not bool:
		return {"ok": false, "error": "ERR_ROOMS_DOWN"}
	return data
