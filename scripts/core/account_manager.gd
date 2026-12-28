extends Node
## Punto unico per profilo, creature, DNA e progressi. Si gioca sul profilo di questo dispositivo, che l'account
## in rete (CloudAccount) tiene al sicuro. Se è configurato un server dedicato il profilo sta invece nel suo backend:
## l'interfaccia riceve sempre lo stesso formato.

signal profile_changed
signal signed_out
signal dna_changed(before: int, after: int)

enum Mode { NONE, LOCAL, ONLINE }

static var session_path := "user://session.cfg"      ## i test ne usano uno proprio

var mode := Mode.NONE
var profile := {}
var local: LocalAccount
var api: BackendLink
var cloud: CloudAccount
var friends: CloudFriends
var online_ready := false        ## ultimo esito noto del backend


func _ready() -> void:
	api = BackendLink.new()
	api.base_url = backend_url()
	add_child(api)
	cloud = CloudAccount.new()
	add_child(cloud)
	friends = CloudFriends.new()
	add_child(friends)


## true se il gioco è collegato a un server dedicato (backend/), con account e partite gestiti da lui.
func dedicated() -> bool:
	return backend_url() != ""


func backend_url() -> String:
	var from_env := OS.get_environment("MV_BACKEND_URL")
	if from_env != "":
		return from_env
	return str(SettingsManager.read("backend_url"))


func check_backend() -> bool:
	api.base_url = backend_url()
	if api.base_url == "":
		online_ready = false
		return false
	var res := await api.fetch("/health")
	online_ready = res.ok
	return online_ready


func owned() -> Dictionary:
	var out := {}
	for item: String in profile.get("owned", []):
		out[item] = true
	return out


func level() -> int:
	return int(profile.get("level", 1))


## Stirpe dell'essere in uso: tutte le sue forme nei vari mondi.
func line() -> String:
	var c := active_creature()
	return Progression.line_of(c) if not c.is_empty() else ""


## Razza di un essere, di solito quello in uso. "" se è nato prima della 0.7 e non l'ha ancora scelta.
func race(of_line: String = line()) -> String:
	return str(profile.get("races", {}).get(of_line, ""))


func upgrades() -> Dictionary:
	return profile.get("upgrades", {})


## Genoma di un essere, di solito quello in uso: {"1": carattere, …}.
func genome(of_line: String = line()) -> Dictionary:
	return profile.get("genetics", {}).get(of_line, {}).get("traits", {})


## Mondo più avanzato per cui un essere ha già avuto un corpo.
func stage_reached(of_line: String = line()) -> int:
	var top := Genetics.listed(genome(of_line)).size()
	for c: Dictionary in profile.get("creatures", []):
		if Progression.line_of(c) == of_line:
			top = maxi(top, int(c.blueprint.era))
	return clampi(top, 0, Catalog.stages.size() - 1)


## Caratteri che valgono per un corpo dell'account, nel mondo per cui è fatto. Per gli esseri altrui: nessuno.
func traits_of(bp: Dictionary) -> PackedStringArray:
	return Genetics.active(Genetics.listed(genome(str(bp.get("line", "")))), int(bp.get("era", 0)))


## Statistiche di un corpo dell'account, caratteri compresi.
func stats_of(bp: Dictionary) -> CreatureStats:
	var st := StatsCalculator.compute(bp)
	Genetics.apply(st, traits_of(bp), Genetics.STEPS)
	return st


## Caratteri che un essere deve ancora scegliere per vivere in un mondo, dal più antico.
func missing_traits(stage: int, of_line: String = line()) -> PackedInt32Array:
	return Genetics.missing(genome(of_line), stage)


func dna() -> int:
	return int(profile.get("dna", 0))


## Uno stadio si può scegliere come punto di partenza dopo averlo raggiunto almeno una volta.
func stage_open(stage: int) -> bool:
	if stage <= 0:
		return true
	var stats: Dictionary = profile.get("stats", {})
	# Fino alla 0.4 c'erano due soli mondi e le masse erano molto più facili: chi era arrivato in mare riparte dalle acque basse.
	return float(stats.get("world", 0.0)) >= stage or (stage == 1 and float(stats.get("ascensions", 0.0)) >= 1.0)


## Massa di simulazione della vita in corso dell'essere in uso in un mondo: si riprende da lì. -1 se non ce n'è una.
func size_in(stage: int) -> float:
	var size := float(profile.get("sizes", {}).get("%s:%d" % [line(), stage], 0.0))
	return size / float(Catalog.stage(stage).scale) if size > float(Catalog.stage(stage).start) * float(Catalog.stage(stage).scale) else -1.0


## Ricorda la taglia (mostrata) raggiunta in un mondo; 0 la dimentica. save: subito anche su disco.
func keep_size(stage: int, shown: float, save: bool = false) -> void:
	if local == null:
		return
	local.keep_size(stage, shown)
	profile["sizes"] = local.d.sizes.duplicate()
	if save:
		local.save_to_disk()


## Forma con cui un essere (di solito quello in uso) vive in uno stadio. Vuoto se non esiste ancora: va fatta nell'editor.
func form_for(stage: int, of_line: String = line()) -> Dictionary:
	for c: Dictionary in profile.get("creatures", []):
		if int(c.blueprint.era) == stage and Progression.line_of(c) == of_line:
			return c
	return {}


func creature(id: String) -> Dictionary:
	for c: Dictionary in profile.get("creatures", []):
		if c.id == id:
			return c
	return {}


func active_creature() -> Dictionary:
	return creature(str(profile.get("active", "")))


# --- accesso ---------------------------------------------------------------------

## Ripristina l'ultima sessione. Restituisce "" se non ce n'è una utilizzabile, altrimenti "local" o "online".
func restore() -> String:
	var cfg := ConfigFile.new()
	var has_cfg := cfg.load_encrypted_pass(session_path, _device_key()) == OK
	var last: String = cfg.get_value("session", "mode", "") if has_cfg else ""
	if last == "online" and dedicated():
		api.token = cfg.get_value("session", "token", "")
		if await check_backend():
			var res := await api.fetch("/v1/profile")
			if not res.ok and res.get("status", 0) == 401 and cfg.get_value("session", "secret", "") != "":
				res = await _guest_login(cfg.get_value("session", "secret"))
			if res.ok:
				_set_profile(res.profile, Mode.ONLINE)
				return "online"
		return "offline"       # account online esistente ma servizio non raggiungibile
	if LocalAccount.exists() and use_local():
		if has_cfg:
			cloud.resume(cfg)      # il controllo con la rete parte da solo, senza far aspettare
		return "local"
	if has_cfg:
		cloud.resume(cfg)
		if await cloud.download():
			return "local"
		cloud.forget()
	return ""


func use_local() -> bool:
	var acc := LocalAccount.new()
	if not acc.load_from_disk():
		return false
	_play_on(acc)
	return true


func create_local(player_name: String) -> void:
	cloud.forget()
	use(LocalAccount.fresh(_clean(player_name)))


## Da qui in poi si gioca su questo profilo, che viene scritto su disco.
func use(acc: LocalAccount) -> void:
	acc.save_to_disk()
	_play_on(acc)


func _play_on(acc: LocalAccount) -> void:
	local = acc
	if not acc.saved.is_connected(cloud.touch):
		acc.saved.connect(cloud.touch)
	_set_profile(local.profile(), Mode.LOCAL)
	_store({"mode": "local"})


## Sostituisce il profilo di questo dispositivo con quello arrivato dalla rete.
func adopt(doc: Dictionary) -> bool:
	var acc := LocalAccount.new()
	if not acc.read(doc):
		return false
	if local:
		acc.d.history = local.d.get("history", {})
	use(acc)
	return true


func create_guest(player_name: String) -> Dictionary:
	var res := await api.post("/v1/auth/guest", {"name": player_name})
	if res.ok:
		_store({"mode": "online", "token": res.token, "secret": res.secret})
	return await _enter(res)


func _guest_login(secret: String) -> Dictionary:
	var res := await api.post("/v1/auth/guest", {"secret": secret})
	if not res.ok:
		return res
	_store({"token": res.token})
	api.token = res.token
	return await api.fetch("/v1/profile")


func login(username: String, password: String) -> Dictionary:
	if not dedicated():
		return await cloud.login(username, password)
	var res := await api.post("/v1/auth/login", {"username": username, "password": password})
	if res.ok:
		_store({"mode": "online", "token": res.token, "secret": ""})
	return await _enter(res)


func register(username: String, password: String) -> Dictionary:
	if not dedicated():
		return await cloud.register(username, password)
	if mode != Mode.ONLINE:
		api.token = ""
	var res := await api.post("/v1/auth/register", {"username": username, "password": password})
	if res.ok:
		_store({"mode": "online", "token": res.token, "secret": ""})
	return await _enter(res)


func recover(username: String, code: String, password: String) -> Dictionary:
	if not dedicated():
		return await cloud.recover(username, code, password)
	var res := await api.post("/v1/auth/recover", {"username": username, "code": code, "password": password})
	if res.ok:
		_store({"mode": "online", "token": res.token, "secret": ""})
	return await _enter(res)


func _enter(res: Dictionary) -> Dictionary:
	if not res.ok:
		return res
	api.token = res.token
	var got := await api.fetch("/v1/profile")
	if got.ok:
		local = null
		_set_profile(got.profile, Mode.ONLINE)
	got["recovery"] = res.get("recovery", "")
	return got


func logout() -> Dictionary:
	if mode == Mode.ONLINE:
		await api.post("/v1/auth/logout")
	elif cloud.linked():
		var res := await cloud.logout()
		if not res.ok:
			return res
		local.remove_from_disk()
	api.token = ""
	local = null
	profile = {}
	mode = Mode.NONE
	if FileAccess.file_exists(session_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(session_path))
	signed_out.emit()
	return {"ok": true}


func _device_key() -> String:
	return "mv" + OS.get_unique_id() if OS.has_feature("pc") else "mv-session"


func _store(values: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.load_encrypted_pass(session_path, _device_key())
	for key: String in values:
		cfg.set_value("session", key, values[key])
	cfg.save_encrypted_pass(session_path, _device_key())


func _clean(raw: String) -> String:
	var out := Blueprint.clean_name(raw)
	return out.left(16) if out != "" else "Cell"


func _set_profile(p: Dictionary, p_mode: Mode) -> void:
	var before := dna()
	var had := not profile.is_empty()
	for c: Dictionary in p.creatures:
		c.blueprint = Blueprint.sanitize(c.blueprint)
		c["level"] = Progression.creature_level(int(c.get("xp", 0)))
		c["version"] = maxi(int(c.get("versions", 1)), 1)
	profile = p
	mode = p_mode
	profile_changed.emit()
	if had and before != dna():
		dna_changed.emit(before, dna())


func _apply(res: Dictionary) -> Dictionary:
	if res.get("ok", false) and res.has("profile"):
		_set_profile(res.profile, mode)
	return res


# --- operazioni -------------------------------------------------------------------

func refresh() -> void:
	if local:
		_set_profile(local.profile(), Mode.LOCAL)
	elif mode == Mode.ONLINE:
		_apply(await api.fetch("/v1/profile"))


func buy(items: Array) -> Dictionary:
	return _apply(local.buy(items) if local else await api.post("/v1/shop/buy", {"items": items}))


func upgrade(track: String, n: int = 1) -> Dictionary:
	return _apply(local.upgrade(track, n) if local else await api.post("/v1/upgrades/buy", {"track": track, "n": n}))


func choose_race(of_line: String, id: String) -> Dictionary:
	return _apply(local.choose_race(of_line, id) if local else await api.post("/v1/creatures/race", {"line": of_line, "race": id}))


func choose_trait(of_line: String, step: int, id: String) -> Dictionary:
	return _apply(local.choose_trait(of_line, step, id) if local else await api.post("/v1/creatures/genetics", {"line": of_line, "step": step, "trait": id}))


func save_creature(bp: Dictionary, buy_missing: bool) -> Dictionary:
	var clean := Blueprint.sanitize(bp)
	if race(clean.line) != "":
		clean["diet"] = race(clean.line)
	return _apply(local.save_creature(clean, buy_missing) if local else await api.post("/v1/creatures/save", {"blueprint": clean, "buy": buy_missing}))


func set_active(id: String) -> Dictionary:
	return _apply(local.set_active(id) if local else await api.post("/v1/creatures/active", {"id": id}))


func delete_creature(id: String) -> Dictionary:
	return _apply(local.delete_creature(id) if local else await api.post("/v1/creatures/delete", {"id": id}))


func creature_history(id: String) -> Array:
	if local:
		return local.d.history.get(id, [])
	var res := await api.post("/v1/creatures/history", {"id": id})
	return res.get("versions", [])


func claim(kind: String, id: String) -> Dictionary:
	return _apply(local.claim(kind, id) if local else await api.post("/v1/%ss/claim" % kind, {"id": id}))


func ledger() -> Array:
	if local:
		var rows: Array = local.d.ledger.slice(-100)
		rows.reverse()
		return rows
	return (await api.fetch("/v1/ledger")).get("entries", [])


func matches() -> Array:
	return local.d.matches if local else (await api.fetch("/v1/matches")).get("matches", [])


func leaderboard(stat: String, scope: String) -> Dictionary:
	if not dedicated():
		var res := await Cloud.call_fn(self, "mv_board", {"p_stat": stat})
		if res.ok:
			for r: Dictionary in res.get("rows", []):
				r["me"] = str(r.get("name", "")) == cloud.username
		return res
	return await api.post("/v1/leaderboard", {"stat": stat, "scope": scope})


func update_profile(changes: Dictionary) -> Dictionary:
	if local:
		if changes.has("name"):
			local.d.name = _clean(changes.name)
		if changes.has("avatar"):
			local.d.avatar = changes.avatar
		return _apply(local._done())
	return _apply(await api.post("/v1/profile", changes))
