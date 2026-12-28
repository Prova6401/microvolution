class_name AccountBridgeLocal
extends AccountBridge
## Ponte per le partite offline: usa la creatura attiva del giocatore.
## Con il profilo locale i progressi vengono salvati; con un account online la partita è un allenamento.

func authenticate(hello: Dictionary) -> Dictionary:
	var p: Dictionary = AccountManager.profile
	var bp: Dictionary = hello.get("blueprint", {})
	return {"ok": true, "account": p.get("id", "local"), "name": p.get("name", "Cell"), "level": int(p.get("level", 1)), "blueprint": Blueprint.sanitize(bp), "party": "", "discovered": p.get("discovered", []), "paths": Passage.all(p.get("stats", {})), "mass": float(hello.get("mass", -1.0)), "upgrades": p.get("upgrades", {}), "genes": AccountManager.genome(str(bp.get("line", "")))}


func fetch_creature(_account: String, creature_id: String, _msg: Dictionary = {}) -> Dictionary:
	var c := AccountManager.creature(creature_id)
	return {"ok": not c.is_empty(), "error": "ERR_CREATURE", "blueprint": c.get("blueprint", {}), "level": int(AccountManager.profile.get("level", 1)), "upgrades": AccountManager.profile.get("upgrades", {}), "genes": AccountManager.genome(Progression.line_of(c)) if not c.is_empty() else {}}


func commit(_account: String, id: String, payload: Dictionary) -> Dictionary:
	if AccountManager.local == null:
		return {"ok": true, "volatile": true}
	var res := AccountManager.local.commit(id, payload)
	AccountManager.refresh()
	return res


func persistent() -> bool:
	return AccountManager.local != null
