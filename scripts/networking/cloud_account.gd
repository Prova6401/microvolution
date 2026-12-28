class_name CloudAccount
extends Node
## Account in rete (Supabase): nome utente, password e una copia dei progressi.
## Si gioca sempre sul profilo di questo dispositivo, che funziona anche senza rete; la copia si aggiorna appena possibile.

signal changed
signal conflict                     ## progressi diversi qui e in rete: decide il giocatore

enum State { NONE, SAVED, WAITING, OFFLINE, EXPIRED, CONFLICT, REFUSED }

const SALT := "microvolution|"

var username := ""
var state := State.NONE
var remote := {}                    ## in caso di conflitto: {rev, doc} trovati in rete

var _token := ""
var _rev := 0
var _dirty := false                 ## ci sono progressi non ancora copiati in rete
var _due := INF
var _checked := false               ## in questa sessione abbiamo già visto cosa c'è in rete
var _busy := false


func linked() -> bool:
	return username != ""


func resume(cfg: ConfigFile) -> void:
	username = str(cfg.get_value("session", "cloud_name", ""))
	_token = str(cfg.get_value("session", "cloud_token", ""))
	_rev = int(cfg.get_value("session", "cloud_rev", 0))
	_dirty = bool(cfg.get_value("session", "cloud_dirty", false))
	_checked = false
	_due = 0.0
	state = State.NONE if not linked() else (State.EXPIRED if _token == "" else (State.WAITING if _dirty else State.SAVED))


func _store() -> void:
	AccountManager._store({"cloud_name": username, "cloud_token": _token, "cloud_rev": _rev, "cloud_dirty": _dirty})


func _set_state(s: State) -> void:
	if state != s:
		state = s
		changed.emit()


## Il profilo locale è appena stato scritto su disco.
func touch() -> void:
	if not linked():
		return
	if not _dirty:
		_dirty = true
		_store()
	if state == State.SAVED:
		_set_state(State.WAITING)
	_due = minf(_due, _now() + (120.0 if NetworkManager.kind != NetworkManager.Kind.NONE else 3.0))


## Fine partita: la copia parte subito.
func hurry() -> void:
	if _dirty and state in [State.WAITING, State.OFFLINE]:
		_due = 0.0


func _now() -> float:
	return Time.get_ticks_msec() * 0.001


func _process(_delta: float) -> void:
	if linked() and not _busy and _now() >= _due and not state in [State.EXPIRED, State.CONFLICT] and AccountManager.local:
		_due = INF
		if not _checked:
			pull()
		elif _dirty:
			push()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and is_inside_tree() and _dirty:
		_due = 0.0


func _call(fn: String, body: Dictionary, timeout: float = 12.0) -> Dictionary:
	while _busy:
		await get_tree().process_frame
	_busy = true
	var res := await Cloud.call_fn(self, fn, body, timeout)
	_busy = false
	return res


## Controlla se un altro dispositivo ha salvato progressi più recenti.
func pull() -> void:
	var who := username
	var res := await _call("mv_acc_load", {"p_token": _token, "p_rev": _rev})
	if username != who or AccountManager.local == null:
		return
	if not res.ok:
		_failed(res)
		return
	_checked = true
	if res.get("doc") is Dictionary:
		_settle(res)
	else:
		_set_state(State.WAITING if _dirty else State.SAVED)
		if _dirty:
			_due = 0.0


## Il profilo su questo dispositivo è andato perso ma l'account è ancora collegato: si riprende dalla rete.
func download() -> bool:
	if not linked() or _token == "":
		return false
	var res := await _call("mv_acc_load", {"p_token": _token, "p_rev": -1})
	if not res.ok or res.get("doc") is not Dictionary or not AccountManager.adopt(res.doc):
		return false
	_rev = int(res.rev)
	_dirty = false
	_checked = true
	_due = INF
	_store()
	_set_state(State.SAVED)
	return true


## Copia in rete i progressi di questo dispositivo.
func push(force: bool = false, timeout: float = 12.0) -> bool:
	if not linked() or _token == "" or AccountManager.local == null:
		return false
	var who := username
	_dirty = false
	var res := await _call("mv_acc_save", {"p_token": _token, "p_rev": _rev, "p_doc": AccountManager.local.cloud_doc(), "p_force": force}, timeout)
	if username != who:
		return false
	if not res.ok:
		_dirty = true
		if res.error == "ERR_CLOUD_CONFLICT":
			_settle(res)
			return false
		_failed(res)
		return false
	_rev = int(res.rev)
	remote = {}
	_store()
	_set_state(State.WAITING if _dirty else State.SAVED)
	return true


func _failed(res: Dictionary) -> void:
	match str(res.error):
		"ERR_SESSION":
			_token = ""
			_store()
			_set_state(State.EXPIRED)
		"ERR_CLOUD_DATA":
			_due = _now() + 600.0
			_set_state(State.REFUSED)
		_:
			_due = _now() + 45.0
			_set_state(State.OFFLINE)


## In rete ci sono progressi diversi dai nostri. Se uno dei due contiene l'altro non serve chiedere nulla.
func _settle(res: Dictionary) -> void:
	var doc: Dictionary = res.doc
	if not LocalAccount.new().read(doc):
		_failed({"error": "ERR_CLOUD_DATA"})
		return
	var here := AccountManager.local.d
	remote = {"rev": int(res.rev), "doc": doc}
	if not _dirty or contains(doc, here):
		keep_remote(false)
	elif contains(here, doc):
		here.stats["world"] = maxf(float(here.stats.get("world", 0.0)), float(doc.stats.get("world", 0.0)))      # un mondo sbloccato non si perde
		AccountManager.refresh()
		_rev = remote.rev
		remote = {}
		_due = 0.0
		_set_state(State.WAITING)
	else:
		_set_state(State.CONFLICT)
		conflict.emit()


## true se a comprende tutto ciò che c'è in b: movimenti, esperienza e creature.
static func contains(a: Dictionary, b: Dictionary) -> bool:
	if float(a.get("xp", 0)) < float(b.get("xp", 0)) or a.get("ledger") is not Array or a.get("creatures") is not Array:
		return false
	var races: Dictionary = a.get("races") if a.get("races") is Dictionary else {}
	for l: Variant in (b.get("races") as Dictionary) if b.get("races") is Dictionary else {}:
		if str(races.get(l, "")) != str(b.races[l]):
			return false
	var genetics: Dictionary = a.get("genetics") if a.get("genetics") is Dictionary else {}
	for l: Variant in (b.get("genetics") as Dictionary) if b.get("genetics") is Dictionary else {}:
		var mine: Variant = genetics.get(l, {}).get("traits", {})
		for step: Variant in b.genetics[l].get("traits", {}):      # stesso passaggio, scelte diverse: decide il giocatore, mai un miscuglio
			if mine is not Dictionary or str(mine.get(step, "")) != str(b.genetics[l].traits[step]):
				return false
	var got: Dictionary = a.get("upgrades") if a.get("upgrades") is Dictionary else {}
	for t: Variant in (b.get("upgrades") as Dictionary) if b.get("upgrades") is Dictionary else {}:
		if float(got.get(t, 0)) < float(b.upgrades[t]):
			return false
	var idem := {}
	var oldest := INF      # prima di questo momento a ha riunito le partite in una voce sola (vedi LocalAccount.record)
	for e: Dictionary in a.ledger:
		idem[e.get("idem", "")] = true
		if e.get("type", "") == "match" and e.get("idem", "") != "match:earlier":
			oldest = minf(oldest, float(e.get("created_at", 0)))
	for e: Dictionary in b.ledger:
		var folded: bool = idem.has("match:earlier") and e.get("type", "") == "match" and float(e.get("created_at", 0)) <= oldest
		if not idem.has(e.get("idem", "")) and not folded and e.get("type", "") != "upgrade":
			return false
	var born := {}
	for c: Dictionary in a.creatures:
		born[c.get("id", "")] = float(c.get("updated", 0))
	for c: Dictionary in b.creatures:
		if float(born.get(c.get("id", ""), -1)) < float(c.get("updated", 0)):
			return false
	return true


## Scelta del giocatore: valgono i progressi in rete. Quelli di questo dispositivo restano in una copia di riserva.
func keep_remote(backup: bool = true) -> bool:
	if remote.is_empty():
		return false
	var got := remote
	if backup and AccountManager.local:
		AccountManager.local.set_aside()
	if not AccountManager.adopt(got.doc):
		_failed({"error": "ERR_CLOUD_DATA"})
		return false
	_rev = got.rev
	remote = {}
	_dirty = false
	_due = INF
	_store()
	_set_state(State.SAVED)
	return true


## Scelta del giocatore: valgono i progressi di questo dispositivo. I caratteri genetici già confermati in rete per lo
## stesso essere restano quelli: sono permanenti, e cambiare dispositivo non è un modo per sceglierli di nuovo.
func keep_device() -> bool:
	if AccountManager.local and remote.get("doc") is Dictionary:
		confirm_traits(AccountManager.local.d, remote.doc)
		AccountManager.refresh()
	return await push(true)


static func confirm_traits(here: Dictionary, there: Dictionary) -> void:
	for l: Variant in (there.get("genetics") as Dictionary) if there.get("genetics") is Dictionary else {}:
		if here.races.has(l) and str(here.races[l]) == str(there.get("races", {}).get(l, "")):
			var sure := Genetics.clean(there.genetics[l], str(here.races[l]))
			if not sure.is_empty():
				var mine: Dictionary = here.genetics.get(l, {}).get("traits", {})
				here.genetics[l] = {"version": Genetics.VERSION, "traits": mine.merged(sure, true)}


# --- accesso -----------------------------------------------------------------------------

## La password non lascia mai il dispositivo: in rete va un'impronta, che il servizio protegge di nuovo con bcrypt.
static func _seal(user: String, password: String) -> String:
	return (SALT + user.strip_edges().to_lower() + "|" + password).sha256_text()


static func _refuse(user: String, password: String) -> String:
	if user.length() < 3 or user.length() > 16 or Blueprint.clean_name(user) != user:
		return "ERR_USERNAME"
	return "ERR_PASSWORD" if password.length() < 8 else ""


## Crea l'account con i progressi di questo dispositivo, oppure con un profilo nuovo se non ce ne sono.
func register(user: String, password: String) -> Dictionary:
	user = user.strip_edges()
	var error := _refuse(user, password)
	if error != "":
		return {"ok": false, "error": error}
	var acc := AccountManager.local if AccountManager.local else LocalAccount.fresh(user)
	var doc := acc.cloud_doc()
	doc["name"] = user
	var res := await _call("mv_acc_register", {"p_name": user, "p_pass": _seal(user, password), "p_doc": doc})
	if not res.ok:
		return res
	acc.d.name = str(res.name)
	_enter(acc, res)
	return {"ok": true, "recovery": str(res.recovery)}


func login(user: String, password: String) -> Dictionary:
	return _welcome(await _call("mv_acc_login", {"p_name": user, "p_pass": _seal(user, password)}))


func recover(user: String, code: String, password: String) -> Dictionary:
	if password.length() < 8:
		return {"ok": false, "error": "ERR_PASSWORD"}
	return _welcome(await _call("mv_acc_recover", {"p_name": user, "p_code": code.strip_edges().to_upper(), "p_pass": _seal(user, password)}))


func _enter(acc: LocalAccount, res: Dictionary) -> void:
	username = ""      # il salvataggio qui sotto non deve segnare progressi da copiare
	AccountManager.use(acc)
	username = str(res.name)
	_token = str(res.token)
	_rev = int(res.rev)
	_dirty = false
	_checked = true
	_due = INF
	remote = {}
	_store()
	state = State.SAVED
	changed.emit()


## Dopo l'accesso: progressi del dispositivo, della rete o scelta. Restituisce anche il codice di recupero nuovo, se c'è.
func _welcome(res: Dictionary) -> Dictionary:
	if not res.ok:
		return res
	if res.get("doc") is not Dictionary:
		return {"ok": false, "error": "ERR_ROOMS_DOWN"}
	var out := {"ok": true, "recovery": str(res.get("recovery", ""))}
	var here := AccountManager.local
	if here == null:
		here = LocalAccount.new()
		if not LocalAccount.exists() or not here.load_from_disk():
			here = null
	var same := username != "" and username.to_lower() == str(res.name).to_lower()
	if here == null or here.d.creatures.is_empty():
		var acc := LocalAccount.new()
		if not acc.read(res.doc):
			return {"ok": false, "error": "ERR_CLOUD_DATA"}
		_enter(acc, res)
		return out
	var mine := same and _dirty
	var old_rev := _rev
	_enter(here, res)
	if same and old_rev == int(res.rev):
		_dirty = mine
		_store()
		if mine:
			_due = 0.0
			_set_state(State.WAITING)
		return out
	_dirty = mine or not same
	_settle(res)
	return out


## Esce dall'account. Prima mette al sicuro i progressi; se non ci riesce, non esce.
func logout() -> Dictionary:
	if state == State.CONFLICT:
		return {"ok": false, "error": "ERR_CLOUD_CONFLICT"}
	if state == State.EXPIRED:
		return {"ok": false, "error": "CLOUD_EXPIRED"}
	if _dirty and not await push():
		return {"ok": false, "error": "ERR_CLOUD_DATA" if state == State.REFUSED else "ERR_CLOUD_UNSAVED"}
	await _call("mv_acc_logout", {"p_token": _token}, 5.0)
	forget()
	return {"ok": true}


## Cancella l'account in rete. I progressi restano su questo dispositivo come profilo offline.
func erase(password: String) -> Dictionary:
	var res := await _call("mv_acc_delete", {"p_token": _token, "p_pass": _seal(username, password)})
	if res.ok:
		forget()
	return res


func forget() -> void:
	username = ""
	_token = ""
	_rev = 0
	_dirty = false
	_due = INF
	remote = {}
	_store()
	_set_state(State.NONE)


## Prima di chiudere il gioco: un ultimo tentativo, senza far aspettare troppo.
func flush() -> void:
	if linked() and _dirty and state in [State.WAITING, State.OFFLINE] and _checked:
		await push(false, 3.0)
