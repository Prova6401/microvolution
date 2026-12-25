class_name AccountBridgeEphemeral
extends AccountBridge
## SOLO SVILUPPO: server senza backend. Gli ospiti entrano con un blueprint verificato contro
## l'inventario iniziale più 2.000 DNA di acquisti. Nessuna progressione viene salvata.

var _guests := {}
var _serial := 0


func authenticate(hello: Dictionary) -> Dictionary:
	_serial += 1
	var account := "guest_%d_%d" % [Time.get_ticks_usec(), _serial]
	var bp := _checked(hello.get("blueprint"))
	if bp.is_empty():
		return {"ok": false, "error": "ERR_BP_INVALID"}
	_guests[account] = {bp.id: bp}
	var code := str(hello.get("party", "")).left(12)
	return {"ok": true, "account": account, "name": Blueprint.clean_name(str(hello.get("name", "Guest"))), "level": 1, "blueprint": bp, "party": "dev_" + code if code != "" else "", "discovered": []}


func fetch_creature(account: String, creature_id: String, _msg: Dictionary = {}) -> Dictionary:
	var bp: Dictionary = _guests.get(account, {}).get(creature_id, {})
	return {"ok": not bp.is_empty(), "error": "ERR_CREATURE", "blueprint": bp, "level": 1}


func commit(_account: String, _id: String, _payload: Dictionary) -> Dictionary:
	return {"ok": true, "volatile": true}


func notify_leave(account: String) -> void:
	_guests.erase(account)


func _checked(raw: Variant) -> Dictionary:
	if raw is not Dictionary:
		return {}
	var bp := Blueprint.sanitize(raw)
	var owned := {}
	for item in Catalog.starter_items():
		owned[item] = true
	if Blueprint.missing_cost(bp, owned) > int(Catalog.num("economy/starting_dna")):
		return {}
	for item in Blueprint.required_items(bp):
		owned[item] = true
	return bp if Blueprint.validate(bp, owned, 1) == "" else {}
