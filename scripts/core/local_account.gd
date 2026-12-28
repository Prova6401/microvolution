class_name LocalAccount
extends RefCounted
## Profilo di gioco salvato su questo dispositivo: funziona sempre, anche senza rete.
## Con un account in rete CloudAccount ne tiene una copia. Applica le stesse regole del backend.

signal saved

const PATH := "user://local_profile.json"
const VERSION := 1

static var testing_path := ""          ## solo per i test: evita di toccare il profilo reale

var path := testing_path if testing_path != "" else PATH
var d := {}


static func exists() -> bool:
	return FileAccess.file_exists(testing_path if testing_path != "" else PATH)


func load_from_disk() -> bool:
	for candidate: String in [path, path + ".bak"]:
		var f := FileAccess.open(candidate, FileAccess.READ)
		if f == null:
			continue
		if read(JSON.parse_string(f.get_as_text())):
			return true
	return false


## Accetta un profilo letto dal disco o arrivato dalla rete solo se ha la forma giusta.
func read(raw: Variant) -> bool:
	if raw is not Dictionary or not raw.get("dna") is float and not raw.get("dna") is int or not raw.get("xp") is float and not raw.get("xp") is int:
		return false
	for key: String in ["ledger", "creatures", "owned", "commits", "matches"]:
		if raw.get(key) is not Array:
			return false
	for key: String in ["stats", "progress"]:
		if raw.get(key) is not Dictionary:
			return false
	if not (raw.creatures as Array).all(func(c: Variant) -> bool: return c is Dictionary and c.get("blueprint") is Dictionary and c.get("id") is String) \
			or not (raw.ledger as Array).all(func(e: Variant) -> bool: return e is Dictionary and e.has("amount") and e.has("idem") and e.has("type")):
		return false
	d = (raw as Dictionary).duplicate(true)
	d.dna = int(d.dna)
	d.xp = int(d.xp)
	d.name = Blueprint.clean_name(str(d.get("name", "Cell"))).left(16)
	d.merge({"version": VERSION, "id": "local_" + Crypto.new().generate_random_bytes(8).hex_encode(), "avatar": "cell", "created": Time.get_unix_time_from_system() * 1000.0, "active": "", "history": {}, "sizes": {}, "races": {}, "upgrades": {}, "genetics": {}})
	d.upgrades = Upgrades.clean(d.upgrades, level())
	for c: Dictionary in d.creatures:
		c.blueprint = Blueprint.sanitize(c.blueprint)
	_sort_lives()
	for item in Catalog.starter_items():      # parti gratuite arrivate con un aggiornamento
		if not d.owned.has(item):
			d.owned.append(item)
	if d.ledger.size() >= 1500:
		_square()
	return true


## Ogni essere (stirpe) ha la sua razza e le sue vite in corso. Prima erano dell'account: passano all'essere in uso.
func _sort_lives() -> void:
	var beings := {}
	for c: Dictionary in d.creatures:
		beings[Progression.line_of(c)] = true
	var active := line_in_use()
	var races := {}
	for k: Variant in (d.races as Dictionary) if d.races is Dictionary else {}:
		if beings.has(k) and Catalog.balance.diets.has(d.races[k]):
			races[k] = d.races[k]
	if races.is_empty() and active != "" and Catalog.balance.diets.has(d.get("path", "")):
		races[active] = d.path
	d.erase("path")
	d.races = races
	var genetics := {}      # un genoma per ogni essere che ha scelto la razza; ciò che non torna si scarta, il resto non si tocca
	for k: Variant in (d.genetics as Dictionary) if d.get("genetics") is Dictionary else {}:
		var genome := Genetics.clean(d.genetics[k], str(races.get(k, "")))
		if not genome.is_empty():
			genetics[k] = {"version": Genetics.VERSION, "traits": genome}
	d.genetics = genetics
	var sizes := {}
	for k: Variant in (d.sizes as Dictionary) if d.sizes is Dictionary else {}:
		var key := str(k) if str(k).contains(":") else "%s:%s" % [active, k]
		if beings.has(key.get_slice(":", 0)) and key.get_slice(":", 1).is_valid_int() and (d.sizes[k] is float or d.sizes[k] is int) and is_finite(d.sizes[k]):
			sizes[key] = float(d.sizes[k])
	d.sizes = sizes


## Stirpe dell'essere in uso, "" se non ce n'è ancora uno.
func line_in_use() -> String:
	var c := find_creature(str(d.active))
	return Progression.line_of(c) if not c.is_empty() else ""


func _forms(line: String) -> Array:
	return d.creatures.filter(func(c: Dictionary) -> bool: return Progression.line_of(c) == line)


## Copia per l'account in rete: tutto tranne le versioni precedenti delle creature, che pesano molto e restano qui.
func cloud_doc() -> Dictionary:
	var out := d.duplicate()
	out.erase("history")
	return out


## Mette da parte il profilo attuale prima di sostituirlo.
func set_aside() -> void:
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path + ".old"))


## Dopo l'uscita da un account in rete il dispositivo non ne conserva i progressi.
func remove_from_disk() -> void:
	for p: String in [path, path + ".bak"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


## Scrittura atomica con copia di riserva: un'interruzione non può rovinare il profilo.
func save_to_disk() -> void:
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		push_error("Profilo locale non salvabile: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify(d))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path + ".bak"))
	DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"), ProjectSettings.globalize_path(path))
	saved.emit()


func create(player_name: String) -> void:
	_begin(player_name)
	save_to_disk()


## Profilo nuovo, non ancora scritto su disco.
static func fresh(player_name: String) -> LocalAccount:
	var acc := LocalAccount.new()
	acc._begin(player_name)
	return acc


func _begin(player_name: String) -> void:
	d = {"version": VERSION, "id": "local_" + Crypto.new().generate_random_bytes(8).hex_encode(), "name": player_name, "avatar": "cell", "created": Time.get_unix_time_from_system() * 1000.0,
		"xp": 0, "dna": 0, "active": "", "owned": Array(Catalog.starter_items()), "creatures": [], "stats": {}, "progress": {}, "ledger": [], "commits": [], "matches": [], "history": {}, "sizes": {}, "races": {}, "upgrades": {}, "genetics": {}}
	record(int(Catalog.num("economy/starting_dna")), "grant", "signup", "signup:" + d.id)


func level() -> int:
	return Progression.level_from_xp(d.xp)


func owned() -> Dictionary:
	var out := {}
	for item: String in d.owned:
		out[item] = true
	return out


func _has_idem(idem: String) -> bool:
	return d.ledger.any(func(e: Dictionary) -> bool: return e.idem == idem)


func record(amount: int, type: String, reason: String, idem: String) -> bool:
	if d.dna + amount < 0 or _has_idem(idem):
		return false
	d.ledger.append({"id": Crypto.new().generate_random_bytes(8).hex_encode(), "amount": amount, "type": type, "reason": reason, "created_at": Time.get_unix_time_from_system() * 1000.0,
		"balance_before": d.dna, "balance_after": d.dna + amount, "idem": idem})
	d.dna += amount
	# Riunisce solo le voci di partita (o di potenziamento) più vecchie: gli id univoci degli acquisti restano per sempre e la somma torna sempre.
	if d.ledger.size() > 1500:
		for kind: String in ["match", "upgrade"]:
			var oldest := []
			for i in d.ledger.size():
				if d.ledger[i].type == kind:
					oldest.append(i)
					if oldest.size() == 2:
						break
			if oldest.size() == 2:
				var first: Dictionary = d.ledger[oldest[0]]
				first.amount = int(first.amount) + int(d.ledger[oldest[1]].amount)
				first.balance_after = int(first.balance_before) + int(first.amount)
				first.idem = kind + ":earlier"
				d.ledger.remove_at(oldest[1])
				break
	return true


## Fino alla 0.3.0 le voci di partita più vecchie venivano tolte: qui si rimette il loro totale.
func _square() -> void:
	var sum := 0
	for e: Dictionary in d.ledger:
		sum += int(e.amount)
	if sum != int(d.dna):
		d.ledger.push_front({"id": Crypto.new().generate_random_bytes(8).hex_encode(), "amount": int(d.dna) - sum, "type": "match", "reason": "gameplay", "created_at": d.created,
			"balance_before": 0, "balance_after": int(d.dna) - sum, "idem": "match:earlier"})


func add_xp(amount: int) -> void:
	if amount <= 0:
		return
	var before := level()
	d.xp += amount
	for l in range(before + 1, level() + 1):
		record(Progression.level_up_dna(l), "level", "level:%d" % l, "level:%d" % l)


func bump(stat: String, value: float) -> void:
	if value <= 0.0:
		return
	var is_max := stat in MissionRules.MAX_STATS
	d.stats[stat] = maxf(d.stats.get(stat, 0.0), value) if is_max else float(d.stats.get(stat, 0.0)) + value
	var now := Time.get_unix_time_from_system()
	for id in MissionRules.active(now):
		var m: Dictionary = Catalog.missions[id]
		if m.stat == stat:
			var key := id + "|" + MissionRules.period(m.cat, now)
			var row: Array = d.progress.get(key, [0.0, false])
			row[0] = maxf(row[0], value) if is_max else float(row[0]) + value
			d.progress[key] = row


func profile() -> Dictionary:
	var now := Time.get_unix_time_from_system()
	var missions := []
	for id in MissionRules.active(now):
		var m: Dictionary = Catalog.missions[id]
		var row: Array = d.progress.get(id + "|" + MissionRules.period(m.cat, now), [0.0, false])
		missions.append({"id": id, "progress": minf(row[0], float(m.goal)), "claimed": row[1]})
	var ach := []
	for id: String in Catalog.achievements:
		ach.append({"id": id, "progress": minf(d.stats.get(Catalog.achievements[id].stat, 0.0), float(Catalog.achievements[id].goal)), "claimed": _has_idem("achievement:" + id)})
	var found := []
	for e: Dictionary in d.ledger:
		if e.type == "discovery":
			found.append(e.reason)
	return {"id": d.id, "name": d.name, "avatar": d.avatar, "guest": true, "local": true, "friend_code": "", "created": d.created, "xp": d.xp, "level": level(), "dna": d.dna, "active": d.active,
		"privacy": {}, "owned": d.owned.duplicate(), "creatures": d.creatures.duplicate(true), "missions": missions, "achievements": ach, "stats": d.stats.duplicate(), "sizes": d.sizes.duplicate(), "discovered": found, "races": d.races.duplicate(), "upgrades": d.upgrades.duplicate(), "genetics": d.genetics.duplicate(true)}


## Taglia mostrata della vita in corso dell'essere in uso in un mondo, da cui riparte la volta dopo.
func keep_size(stage: int, shown: float) -> void:
	var line := line_in_use()
	if line == "":
		return
	var key := "%s:%d" % [line, stage]
	if shown > 0.0:
		d.sizes[key] = roundf(shown)
	else:
		d.sizes.erase(key)


func _done(error: String = "") -> Dictionary:
	if error != "":
		return {"ok": false, "error": error}
	save_to_disk()
	return {"ok": true, "profile": profile()}


func buy(items: Array) -> Dictionary:
	var error := _buy(items)
	return _done(error)


func _buy(items: Array) -> String:
	var have := owned()
	var total := 0
	var todo := {}
	for item: String in items:
		if have.has(item) or todo.has(item):
			continue
		var info := Catalog.item_info(item)
		if info.is_empty():
			return "ERR_ITEM"
		if int(info.level) > level():
			return "ERR_LEVEL"
		total += int(info.cost)
		todo[item] = int(info.cost)
	if total > d.dna:
		return "ERR_DNA"
	for item: String in todo:
		if todo[item] > 0:
			record(-todo[item], "purchase", item, "item:" + item)
		d.owned.append(item)
		bump("specializations" if item.begins_with("spec:") else "parts_unlocked", 1.0)
	return ""


## Potenzia una famiglia di parti: n gradi in una volta, mai oltre il livello dell'account.
func upgrade(track: String, n: int = 1) -> Dictionary:
	if not Upgrades.TRACKS.has(track) or n < 1:
		return _done("ERR_ITEM")
	var from := int(d.upgrades.get(track, 0))
	if from + n > level():
		return _done("ERR_UPGRADE_LEVEL")
	var total := 0
	for i in n:
		total += Upgrades.cost(from + i + 1)
	if total > d.dna:
		return _done("ERR_DNA")
	if not record(-total, "upgrade", "%s:%d" % [track, from + n], "upgrade:%s:%d" % [track, from + n]):
		return _done("ERR_ITEM")
	d.upgrades[track] = from + n
	bump("upgrades", n)
	return _done()


## Razza di un essere nato prima della 0.7, scelta una volta sola. Per quelli nuovi la decide il primo salvataggio.
func choose_race(line: String, id: String) -> Dictionary:
	if not Catalog.balance.diets.has(id):
		return _done("ERR_ITEM")
	if _forms(line).is_empty():
		return _done("ERR_CREATURE")
	if d.races.has(line):
		return _done("ERR_PATH_CHOSEN")
	_set_race(line, id)
	for c: Dictionary in _forms(line):
		var bp: Dictionary = Blueprint.on_path(c.blueprint, id)
		if Blueprint.validate(bp, owned(), level()) == "":
			c.blueprint = bp
		else:
			c.blueprint["diet"] = id
		c.updated = Time.get_unix_time_from_system() * 1000.0
	return _done()


## Mondo più avanzato aperto a questo profilo.
func reached() -> int:
	return clampi(maxi(int(d.stats.get("world", 0.0)), 1 if float(d.stats.get("ascensions", 0.0)) >= 1.0 else 0), 0, Catalog.stages.size() - 1)


## Carattere genetico di un essere per un passaggio: uno solo, della sua razza, nell'ordine, e per sempre.
func choose_trait(line: String, step: int, id: String) -> Dictionary:
	if _forms(line).is_empty():
		return _done("ERR_CREATURE")
	if not d.races.has(line):
		return _done("ERR_RACE_FIRST")
	var have: Dictionary = d.genetics.get(line, {}).get("traits", {})
	var error := Genetics.refuse(have, str(d.races[line]), step, id, reached())
	if error != "":
		return _done(error)
	have[str(step)] = id
	d.genetics[line] = {"version": Genetics.VERSION, "traits": have}
	return _done()


func _set_race(line: String, id: String) -> void:
	d.races[line] = id
	var mouth := str(Catalog.balance.diets[id].start)
	if not d.owned.has(mouth):
		d.owned.append(mouth)      # la bocca adatta è compresa nella scelta


func find_creature(id: String) -> Dictionary:
	for c: Dictionary in d.creatures:
		if c.id == id:
			return c
	return {}


func save_creature(raw: Dictionary, buy_missing: bool) -> Dictionary:
	var bp := Blueprint.sanitize(raw)
	bp["owner"] = d.id
	var old := find_creature(bp.id)
	if not old.is_empty():
		bp["line"] = Progression.line_of(old)      # una forma non passa a un altro essere
	var born := _forms(bp.line).is_empty()      # un essere nuovo: la razza con cui nasce resta la sua
	bp["diet"] = d.races.get(bp.line, bp.diet)
	var everything := owned()
	for item in Blueprint.required_items(bp):
		everything[item] = true
	var error := Blueprint.validate(bp, everything, level())
	if error != "":
		return _done(error)
	if old.is_empty() and not Progression.has_room(d.creatures, bp, level()):
		return _done("ERR_SLOTS")
	var have := owned()
	if born:
		have[str(Catalog.balance.diets[bp.diet].start)] = true
	var missing := Blueprint.missing_items(bp, have)
	if not missing.is_empty():
		error = _buy(Array(missing)) if buy_missing else "ERR_BP_OWNED"
		if error != "":
			return _done(error)
	if born:
		_set_race(bp.line, bp.diet)
	var now := Time.get_unix_time_from_system() * 1000.0
	if old.is_empty():
		d.creatures.append({"id": bp.id, "name": bp.name, "blueprint": bp, "created": now, "updated": now, "xp": 0, "seconds": 0, "best_mass": 0.0, "versions": 0})
		bump("species_created", 1.0)
	elif JSON.stringify(old.blueprint) != JSON.stringify(bp):
		var log: Array = d.history.get(bp.id, [])
		log.push_front({"version": int(old.versions) + 1, "created": now, "blueprint": old.blueprint})
		d.history[bp.id] = log.slice(0, 20)
		old.versions = int(old.versions) + 1
		old.blueprint = bp
		old.name = bp.name
		old.updated = now
	if d.active == "":
		d.active = bp.id
	return _done()


func set_active(id: String) -> Dictionary:
	if find_creature(id).is_empty():
		return _done("ERR_CREATURE")
	d.active = id
	return _done()


## Elimina l'essere con tutte le sue forme: il posto torna libero. Uno deve restare.
func delete_creature(id: String) -> Dictionary:
	var c := find_creature(id)
	if c.is_empty():
		return _done("ERR_CREATURE")
	var line := Progression.line_of(c)
	var gone := _forms(line)
	if gone.size() == d.creatures.size():
		return _done("ERR_LAST_CREATURE")
	d.creatures = d.creatures.filter(func(o: Dictionary) -> bool: return Progression.line_of(o) != line)
	for o: Dictionary in gone:
		d.history.erase(o.id)
	d.races.erase(line)
	d.genetics.erase(line)
	for key: String in d.sizes.keys():
		if key.begins_with(line + ":"):
			d.sizes.erase(key)
	if find_creature(d.active).is_empty():
		d.active = d.creatures[0].id
	return _done()


func claim(kind: String, id: String) -> Dictionary:
	if kind == "achievement":
		var a: Dictionary = Catalog.achievements.get(id, {})
		if a.is_empty():
			return _done("ERR_MISSION")
		if d.stats.get(a.stat, 0.0) < float(a.goal):
			return _done("ERR_MISSION_PROGRESS")
		if not record(int(a.dna), "achievement", id, "achievement:" + id):
			return _done("ERR_MISSION_CLAIMED")
		add_xp(int(a.xp))
		return _done()
	var now := Time.get_unix_time_from_system()
	if not MissionRules.active(now).has(id):
		return _done("ERR_MISSION")
	var m: Dictionary = Catalog.missions[id]
	var key := id + "|" + MissionRules.period(m.cat, now)
	var row: Array = d.progress.get(key, [0.0, false])
	if row[0] < float(m.goal):
		return _done("ERR_MISSION_PROGRESS")
	if row[1]:
		return _done("ERR_MISSION_CLAIMED")
	d.progress[key] = [row[0], true]
	record(int(m.dna), "mission", id, "mission:" + key)
	add_xp(int(m.xp))
	return _done()


## Ricompense della partita offline, consegnate dallo stesso GameServer usato online.
func commit(id: String, b: Dictionary) -> Dictionary:
	if not d.commits.has(id):
		d.commits.append(id)
		d.commits = d.commits.slice(-300)
		if int(b.dna) > 0:
			record(int(b.dna), "match", "gameplay", "match:" + id)
		for stat: String in b.counters:
			bump(stat, float(b.counters[stat]))
		for biome: String in b.discoveries:
			if record(int(Catalog.num("economy/biome_discovery_dna")), "discovery", biome, "discover:" + biome):
				add_xp(int(Catalog.num("economy/biome_discovery_xp")))
		add_xp(int(b.xp))
		var c := find_creature(str(b.get("creature", "")))
		if not c.is_empty():
			c.xp = int(c.xp) + roundi(int(b.xp) * Catalog.num("progression/creature_xp_share"))
			c.seconds = int(c.seconds) + roundi(b.counters.get("survival_s", 0.0))
			c.best_mass = maxf(c.best_mass, b.counters.get("max_mass", 0.0))
		var key := id.get_slice(":", 0)
		var now := Time.get_unix_time_from_system() * 1000.0
		if d.matches.is_empty() or d.matches[0].key != key:
			d.matches.push_front({"key": key, "server_id": "offline", "started_at": now, "updated_at": now, "dna": 0, "xp": 0, "max_mass": 0.0, "kills": 0})
			d.matches = d.matches.slice(0, 30)
		var match_row: Dictionary = d.matches[0]
		match_row.updated_at = now
		match_row.dna += int(b.dna)
		match_row.xp += int(b.xp)
		match_row.max_mass = maxf(match_row.max_mass, b.counters.get("max_mass", 0.0))
		match_row.kills += int(b.counters.get("kills", 0))
		save_to_disk()
	return {"ok": true, "dna": d.dna, "xp": d.xp, "level": level()}
