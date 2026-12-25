extends Node
## Amici, presenza e party. Interroga il backend con una sola richiesta periodica.

signal changed
signal invited(invite: Dictionary)
signal request_received(from: Dictionary)
signal leader_playing(server: String)

var data := {"friends": [], "incoming": [], "outgoing": [], "blocked": [], "invites": []}
var party := {}
var state := "online"

var _timer := 0.0
var _busy := false
var _seen := {}
var _last_server := ""


func available() -> bool:
	return AccountManager.mode == AccountManager.Mode.ONLINE


func _ready() -> void:
	AccountManager.signed_out.connect(func() -> void:
		data = {"friends": [], "incoming": [], "outgoing": [], "blocked": [], "invites": []}
		party = {}
		_seen.clear()
		changed.emit())


func _process(delta: float) -> void:
	if not available():
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = 3.0
		refresh()


func refresh() -> void:
	if _busy or not available():
		return
	_busy = true
	var res := await AccountManager.api.post("/v1/social", {"state": state})
	_busy = false
	if res.ok:
		_take(res)


func _take(res: Dictionary) -> void:
	var before := JSON.stringify([data, party])
	for key: String in data:
		if res.has(key):
			data[key] = res[key]
	if res.has("party"):
		party = res.party if res.party is Dictionary else {}
	for inv: Dictionary in data.invites:
		if not _seen.has("i" + inv.party):
			_seen["i" + inv.party] = true
			invited.emit(inv)
	for r: Dictionary in data.incoming:
		if not _seen.has("r" + r.id):
			_seen["r" + r.id] = true
			request_received.emit(r)
	var server: String = party.get("server", "")
	if server != _last_server:
		_last_server = server
		if server != "" and not is_leader():
			leader_playing.emit(server)
	if before != JSON.stringify([data, party]):
		changed.emit()


func call_api(path: String, body: Dictionary = {}) -> Dictionary:
	if not available():
		return {"ok": false, "error": "ERR_ONLINE_ONLY"}
	var res := await AccountManager.api.post(path, body)
	if res.ok:
		_take(res)
	return res


func in_party() -> bool:
	return not party.is_empty()


func is_leader() -> bool:
	return party.get("leader", "") == AccountManager.profile.get("id", "-")


func members() -> Array:
	return party.get("members", [])
