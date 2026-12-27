class_name CloudFriends
extends Node
## Amici dell'account in rete: codice amico, richieste e chi sta giocando adesso.
## Il codice amico si può dare a tutti; il codice di recupero della password è un'altra cosa.

signal changed
signal request_received(player: String)
signal came_online(player: String)

const IDLE_S := 30.0
const WATCH_S := 5.0
const AVATARS := ["cell", "spore", "diatom", "star", "worm", "ring"]

var code := ""
var friends: Array = []          ## {name, level, avatar, on, place: {room, open, coop, stage} | {solo} | {}}
var incoming: Array = []
var outgoing: Array = []
var known := false               ## i dati qui sopra vengono dalla rete, non sono solo vuoti
var error := ""

var _due := 0.0
var _busy := false
var _who := ""
var _last_place := {}
var _watch_until := 0


func usable() -> bool:
	return AccountManager.cloud != null and AccountManager.cloud.linked() and AccountManager.cloud.state != CloudAccount.State.EXPIRED


## Codice come si legge e si detta: ABCD-EFGH.
func shown_code() -> String:
	return code.left(4) + "-" + code.substr(4) if code.length() == 8 else code


## Una pagina che mostra gli amici chiede aggiornamenti frequenti finché resta aperta.
func watch() -> void:
	_watch_until = Time.get_ticks_msec() + 2000
	_due = minf(_due, _now() + WATCH_S)


## Ho detto di sì in partita: l'amicizia si completa sull'altro dispositivo, qui la si vede appena succede.
func expect() -> void:
	_watch_until = Time.get_ticks_msec() + 15000
	_due = minf(_due, _now() + 2.0)


func _now() -> float:
	return Time.get_ticks_msec() * 0.001


## Dove sono, detto solo agli amici: serve a farsi raggiungere.
func _place() -> Dictionary:
	if NetworkManager.kind == NetworkManager.Kind.NONE:
		return {}
	if NetworkManager.kind == NetworkManager.Kind.FRIENDS and NetworkManager.server_info.has("code"):
		return {"room": str(NetworkManager.server_info.code), "open": NetworkManager.is_open(), "coop": bool(NetworkManager.server_info.get("coop", false)), "stage": NetworkManager.client.stage if NetworkManager.client else 0}
	return {"solo": true}


func _process(_delta: float) -> void:
	if not usable():
		if known or code != "":
			_reset()
		return
	if AccountManager.cloud.username != _who:
		_reset()
		_who = AccountManager.cloud.username
	var moved := _place() != _last_place
	if not _busy and (_now() >= _due or (moved and _now() > _due - IDLE_S + 2.0)):
		refresh()


func _reset() -> void:
	code = ""
	friends = []
	incoming = []
	outgoing = []
	known = false
	_who = ""
	_due = 0.0
	_last_place = {}
	changed.emit()


func refresh() -> bool:
	if not usable():
		return false
	if _busy:
		while _busy:
			await get_tree().process_frame
		return known
	_busy = true
	var who := AccountManager.cloud.username
	var place := _place()
	var res := await Cloud.call_fn(self, "mv_friends", {"p_token": AccountManager.cloud._token, "p_place": place})
	_busy = false
	_due = _now() + (WATCH_S if Time.get_ticks_msec() < _watch_until else IDLE_S)
	if not usable() or AccountManager.cloud.username != who:
		return false
	_last_place = place
	if not res.ok:
		_due = _now() + IDLE_S
		if error != str(res.error):
			error = str(res.error)
			changed.emit()
		return false
	var before := [code, friends, incoming, outgoing, error, known]
	var old_in := incoming.map(func(r: Dictionary) -> String: return r.name)
	var old_on := friends.filter(func(r: Dictionary) -> bool: return r.on).map(func(r: Dictionary) -> String: return r.name)
	code = str(res.get("code", "")).left(12)
	friends = _people(res.get("friends"))
	incoming = _people(res.get("incoming"))
	outgoing = _people(res.get("outgoing"))
	error = ""
	if known:
		for r: Dictionary in incoming:
			if not r.name in old_in:
				request_received.emit(r.name)
		for r: Dictionary in friends:
			if r.on and not r.name in old_on:
				came_online.emit(r.name)
	known = true
	if before != [code, friends, incoming, outgoing, error, known]:
		changed.emit()
	return true


## I dati arrivano dalla rete: si tiene solo ciò che ha la forma giusta.
static func _people(raw: Variant) -> Array:
	var out := []
	for r: Variant in raw if raw is Array else []:
		if r is not Dictionary or r.get("name") is not String:
			continue
		var avatar := str(r.get("avatar", "cell"))
		var place := {}
		var p: Variant = r.get("place", {})
		if p is Dictionary and p.get("room") is String and FriendsRoom.clean_code(p.room) == p.room and p.room.length() >= 4:
			place = {"room": p.room, "open": p.get("open", false) == true, "coop": p.get("coop", false) == true, "stage": clampi(int(p.stage), 0, Catalog.stages.size() - 1) if p.get("stage") is float else 0}
		elif p is Dictionary and p.get("solo", false) == true:
			place = {"solo": true}
		out.append({"name": Blueprint.clean_name(r.name), "level": Progression.level_from_xp(clampi(int(r.xp), 0, 1000000000)) if r.get("xp") is float else 1, "avatar": avatar if avatar in AVATARS else "cell", "on": r.get("on", false) == true, "place": place})
	return out


## Manda una richiesta. Il risultato dice se si è già diventati amici ("friends") o se si aspetta la risposta.
func add(friend_code: String) -> Dictionary:
	return await _do("mv_friend_add", {"p_code": friend_code})


func accept(player: String) -> Dictionary:
	return await _do("mv_friend_set", {"p_name": player, "p_yes": true})


## Rifiuta, annulla o rimuove: in ogni caso non resta alcun legame.
func remove(player: String) -> Dictionary:
	return await _do("mv_friend_set", {"p_name": player, "p_yes": false})


func _do(fn: String, body: Dictionary) -> Dictionary:
	if not usable():
		return {"ok": false, "error": "FRIENDS_NEED_ACCOUNT"}
	body["p_token"] = AccountManager.cloud._token
	var res := await Cloud.call_fn(self, fn, body)
	if res.ok:
		await refresh()
	return res


## Entra nella partita in cui si trova un amico.
func join(friend: Dictionary) -> void:
	var p: Dictionary = friend.place
	if p.get("room", "") == "":
		return
	if not NetworkManager.can_share():
		SceneManager.toast(tr("FR_NO_WEB"), "warning", UI.WARN)
		return
	# Si arriva nel suo stesso mondo, se lo si è già raggiunto; altrimenti nel più vicino al suo.
	var stage: int = p.stage
	while stage > 0 and (not AccountManager.stage_open(stage) or AccountManager.form_for(stage).is_empty()):
		stage -= 1
	if p.open:
		SceneManager.go("world", {"play": {"code": p.room, "strict": true, "stage": stage}})
	else:
		SceneManager.go("world", {"friends": {"code": p.room, "coop": p.coop, "strict": true, "stage": stage}})
