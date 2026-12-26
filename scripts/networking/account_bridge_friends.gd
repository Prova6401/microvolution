class_name AccountBridgeFriends
extends AccountBridge
## Partite ospitate da un giocatore. Ogni amico porta la propria creatura e riceve le proprie ricompense,
## che vengono salvate sul SUO dispositivo: l'host non conserva dati degli altri.
## Il blueprint è verificato con le regole complete, ma inventario e livello sono dichiarati dal client:
## è una modalità tra persone che si fidano, separata dall'economia di un futuro server ufficiale.

const TEAM := "amici"

var coop := true
var _own := ""                      ## profilo di chi ospita: salvato direttamente


func _init(p_coop: bool) -> void:
	coop = p_coop
	_own = str(AccountManager.profile.get("id", "local"))


func authenticate(hello: Dictionary) -> Dictionary:
	var account := str(hello.get("account", "")).left(64)
	if account.length() < 6:
		return {"ok": false, "error": "ERR_AUTH"}
	var res := _checked(hello)
	if not res.ok:
		return res
	var found := []
	if hello.get("discovered") is Array:
		for b: Variant in (hello.discovered as Array).slice(0, 24):
			found.append(str(b))
	var mass: Variant = hello.get("mass", -1.0)
	var stage: Variant = hello.get("stage", 0)
	res.merge({"account": account, "name": Blueprint.clean_name(str(hello.get("name", "Cell"))), "party": TEAM if coop else "", "discovered": found,
		"mass": clampf(mass, 10.0, 600.0) if (mass is float or mass is int) and mass > 0 else -1.0,
		"stage": clampi(int(stage), 0, Catalog.stages.size() - 1) if stage is float or stage is int else 0})
	return res


func fetch_creature(_account: String, creature_id: String, msg: Dictionary = {}) -> Dictionary:
	var res := _checked(msg)
	return res if not res.ok or res.blueprint.id == creature_id else {"ok": false, "error": "ERR_CREATURE"}


func _checked(msg: Dictionary) -> Dictionary:
	if msg.get("blueprint") is not Dictionary or msg.get("owned") is not Array or (msg.owned as Array).size() > 400:
		return {"ok": false, "error": "ERR_BP_INVALID"}
	var bp := Blueprint.sanitize(msg.blueprint)
	var owned := {}
	for item: Variant in msg.owned:
		owned[str(item)] = true
	var lv: Variant = msg.get("level", 1)
	var level := clampi(int(lv), 1, 100) if lv is float or lv is int else 1
	var err := Blueprint.validate(bp, owned, level)
	return {"ok": true, "blueprint": bp, "level": level} if err == "" else {"ok": false, "error": err}


func commit(account: String, id: String, payload: Dictionary) -> Dictionary:
	if account != _own:
		return {"ok": true, "relay": true}
	if AccountManager.local == null:
		return {"ok": true, "volatile": true}
	var res := AccountManager.local.commit(id, payload)
	AccountManager.refresh()
	return res


func relays(account: String) -> bool:
	return account != _own


func persistent() -> bool:
	return true
