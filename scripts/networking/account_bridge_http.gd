class_name AccountBridgeHttp
extends AccountBridge
## Ponte verso il backend online: biglietti monouso, ricompense idempotenti, creature salvate.

var _link: BackendLink
var _server_id := ""


func _init(link: BackendLink, server_id: String) -> void:
	_link = link
	_server_id = server_id


func authenticate(hello: Dictionary) -> Dictionary:
	var ticket := str(hello.get("ticket", ""))
	if ticket.length() < 16 or ticket.length() > 512:
		return {"ok": false, "error": "ERR_TICKET"}
	var res := await _link.internal("/internal/tickets/redeem", {"ticket": ticket, "server": _server_id})
	if not res.ok:
		return res
	return _checked(res)


func fetch_creature(account: String, creature_id: String, _msg: Dictionary = {}) -> Dictionary:
	var res := await _link.internal("/internal/creature", {"account": account, "creature": creature_id})
	return _checked(res) if res.ok else res


## Doppio controllo: anche un blueprint già salvato viene rivalidato con le regole complete.
func _checked(res: Dictionary) -> Dictionary:
	var bp := Blueprint.sanitize(res.blueprint)
	var owned := {}
	for item: String in res.owned:
		owned[item] = true
	var err := Blueprint.validate(bp, owned, int(res.level))
	if err != "":
		return {"ok": false, "error": err}
	res["blueprint"] = bp
	res["paths"] = Passage.all(res.stats if res.get("stats") is Dictionary else {})
	return res


func commit(account: String, id: String, payload: Dictionary) -> Dictionary:
	var body := payload.duplicate()
	body["account"] = account
	body["id"] = id
	body["server"] = _server_id
	return await _link.internal("/internal/match/commit", body)


func report(account: String, target: String, reason: String) -> void:
	_link.internal("/internal/report", {"account": account, "target": target, "reason": reason, "server": _server_id})


func notify_leave(account: String) -> void:
	_link.internal("/internal/presence/leave", {"account": account, "server": _server_id})


func persistent() -> bool:
	return true
