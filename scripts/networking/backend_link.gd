class_name BackendLink
extends Node
## Client HTTP JSON verso il backend. Usato dal gioco (token di sessione) e dal server (segreto).

var base_url := ""
var token := ""
var server_secret := ""


## Restituisce sempre un Dictionary con "ok"; gli errori di rete hanno retry = true.
func call_api(method: int, path: String, body: Variant = null, extra: PackedStringArray = []) -> Dictionary:
	var http := HTTPRequest.new()
	http.accept_gzip = not OS.has_feature("web")      # il browser ha già decompresso la risposta: rifarlo la rovina
	http.timeout = 8.0
	add_child(http)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if token != "":
		headers.append("Authorization: Bearer " + token)
	headers.append_array(extra)
	var err := http.request(base_url + path, headers, method, JSON.stringify(body) if body != null else "")
	if err != OK:
		http.queue_free()
		return {"ok": false, "error": "ERR_NETWORK", "retry": true}
	var res: Array = await http.request_completed
	http.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "error": "ERR_NETWORK", "retry": true}
	var data: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	if data is not Dictionary:
		return {"ok": false, "error": "ERR_SERVER", "retry": res[1] >= 500}
	data["status"] = res[1]
	if not data.has("ok"):
		data["ok"] = res[1] < 400
	if not data.ok and not data.has("retry"):
		data["retry"] = res[1] >= 500
	return data


func fetch(path: String) -> Dictionary:
	return await call_api(HTTPClient.METHOD_GET, path)


func post(path: String, body: Dictionary = {}) -> Dictionary:
	return await call_api(HTTPClient.METHOD_POST, path, body)


func internal(path: String, body: Dictionary) -> Dictionary:
	return await call_api(HTTPClient.METHOD_POST, path, body, ["X-Server-Secret: " + server_secret])
