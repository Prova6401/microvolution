class_name AccountBridgeFriends
extends AccountBridge
## Partite ospitate da un giocatore. Ogni amico porta la propria creatura e riceve le proprie ricompense,
## che vengono salvate sul SUO dispositivo: l'host non conserva dati degli altri.
## Il blueprint è verificato con le regole complete, ma inventario e livello sono dichiarati dal client:
## chi modifica il gioco può quindi avere parti non sue. Un server ufficiale (backend/) non lo permetterebbe.

const TEAM := "amici"

var coop := true
var trust_mass_until := -1          ## partite aperte: fino a quando si accetta la massa dichiarata da chi entra (-1 = sempre)
var roster := []                    ## dopo un cambio di host: [nome, massa mostrata] di chi giocava, per non credere a chiunque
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
	# Vita già cominciata altrove: tra amici, per chi ospita o subito dopo un cambio di host si riprende com'era. In una partita
	# aperta la taglia è solo dichiarata: vale fin dove un giocatore di quel mondo può davvero arrivare, mai oltre.
	var mass: Variant = hello.get("mass", -1.0)
	var st := Catalog.stage(int(res.blueprint.era))
	var trusted := trust_mass_until < 0 or account == _own or Time.get_ticks_msec() <= trust_mass_until
	if trusted and account != _own and not roster.is_empty():
		var name_ := Blueprint.clean_name(str(hello.get("name", "Cell")))
		var claim := float(mass) * float(st.scale) if mass is float or mass is int else 0.0
		trusted = roster.any(func(r: Array) -> bool: return r[0] == name_ and claim <= float(r[1]) * 1.4 + 60.0)
	var most := float(st.ascend) / float(st.scale) if float(st.ascend) > 0.0 else 1e12      # nell'ultimo mondo non c'è un tetto
	var claimed := float(mass) if mass is float or mass is int else -1.0
	var room := most * 1.5 if trusted else minf(most, float(st.ascend) / float(st.scale) if float(st.ascend) > 0.0 else float(st.bot_max))
	res.merge({"account": account, "name": Blueprint.clean_name(str(hello.get("name", "Cell"))), "party": TEAM if coop else Protocol.team_id(hello.get("team")), "discovered": found, "paths": Passage.clean_all(hello.get("paths")),
		"mass": clampf(claimed, float(st.start) * 0.5, room) if is_finite(claimed) and claimed > 0.0 else -1.0})
	if trusted and hello.get("carry") is Dictionary and not (hello.carry as Dictionary).is_empty():
		res["carry"] = hello.carry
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
	var level := clampi(int(lv), 1, int(Catalog.balance.progression.max_level)) if lv is float or lv is int else 1
	var err := Blueprint.validate(bp, owned, level)
	return {"ok": true, "blueprint": bp, "level": level, "upgrades": Upgrades.clean(msg.get("upgrades"), level), "genes": Genetics.clean(msg.get("genes"), str(bp.diet))} if err == "" else {"ok": false, "error": err}


func commit(account: String, id: String, payload: Dictionary) -> Dictionary:
	if account != _own:
		return {"ok": true, "relay": true}
	if AccountManager.local == null:
		return {"ok": true, "volatile": true}
	var res := AccountManager.local.commit(id, payload)
	AccountManager.refresh()
	return res


## Ricompensa arrivata da chi ospita, che nelle partite aperte è uno sconosciuto: si accettano solo valori
## possibili per il tempo giocato. so_far tiene il conto della sessione.
static func clean_reward(raw: Variant, so_far: Dictionary) -> Dictionary:
	var d: Dictionary = raw if raw is Dictionary else {}
	var minutes := float(Time.get_ticks_msec() - int(so_far.get("since", 0))) / 60000.0
	var out := {"dna": 0, "xp": 0, "counters": {}, "discoveries": [], "creature": str(d.get("creature", "")).left(32)}
	for k: String in ["dna", "xp"]:
		var v: Variant = d.get(k, 0)
		var room := Catalog.num("economy/max_commit_" + k) + Catalog.num("economy/relay_%s_per_minute" % k) * minutes - float(so_far.get(k, 0))
		out[k] = clampi(int(v), 0, maxi(int(room), 0)) if (v is float or v is int) and is_finite(v) else 0
		so_far[k] = int(so_far.get(k, 0)) + int(out[k])
	if d.get("counters") is Dictionary:
		for stat: Variant in (d.counters as Dictionary):
			var v: Variant = d.counters[stat]
			if stat is String and stat.length() < 32 and out.counters.size() < 48 and (v is float or v is int) and is_finite(v) and v > 0.0:
				var most := 1e6 if stat != "max_mass" else 1e14
				if stat.length() > 1 and stat[0] == "w" and stat[1].is_valid_int():      # passi verso il mondo successivo: arrivano uno alla volta
					most = 10.0
				out.counters[stat] = minf(v, most)
	if d.get("discoveries") is Array:
		for b: Variant in d.discoveries:
			if Catalog.biomes.has(b) and not out.discoveries.has(b):
				out.discoveries.append(b)
	return out


func owner() -> String:
	return _own


func relays(account: String) -> bool:
	return account != _own


func persistent() -> bool:
	return true
