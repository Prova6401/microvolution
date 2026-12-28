class_name GameServer
extends Node
## Server di gioco autorevole: sessioni, input, interest management, snapshot e ricompense.
## Indipendente dal trasporto e dalla persistenza (Transport e AccountBridge).

signal log_line(text: String)

var sims := {}                     ## stadio -> SimWorld; quelli successivi nascono quando qualcuno ci arriva
var _coming := {}                  ## stadio -> WorldDef.Job: mondi che stanno per servire
var sim: SimWorld:                 ## mondo di partenza
	get: return null if sims.is_empty() else sims.values()[0]
var transport: Transport
var bridge: AccountBridge
var config := {}
var match_id := ""
var sessions := {}                 ## peer -> Session
var draining := false
var paused := false                ## chiesto da chi ospita: vale solo finché è da solo
var stats := {"tick_ms": 0.0, "tick_max_ms": 0.0, "snap_ms": 0.0, "rejected": 0, "suspicious": 0, "ticks": 0}

var _grace: Array[Session] = []
var _acc := 0.0
var _dt := 0.05
var _clock := 0.0


func setup(p_transport: Transport, p_bridge: AccountBridge, p_config: Dictionary = {}) -> void:
	transport = p_transport
	bridge = p_bridge
	config = p_config
	_dt = 1.0 / float(config.get("tick_rate", Catalog.num("net/tick_rate")))
	match_id = Crypto.new().generate_random_bytes(8).hex_encode()
	world_at(int(config.get("start_stage", 0)))


## Mondo di uno stadio, creato alla prima richiesta. Le dimensioni in config valgono per la goccia:
## gli altri stadi le seguono in proporzione.
func world_at(stage: int) -> SimWorld:
	if not sims.has(stage):
		var c := _world_config(stage)
		if _coming.has(stage):      # già in preparazione su un altro thread
			c["world"] = (_coming[stage] as WorldDef.Job).take()
			_coming.erase(stage)
			c["lazy"] = true
		sims[stage] = SimWorld.new(c)
	return sims[stage]


func _world_config(stage: int) -> Dictionary:
	var c := config.duplicate()
	c["stage"] = stage
	if stage > 0:
		var base := Catalog.stage(0)
		var def := Catalog.stage(stage)
		var k := float(config.get("radius", base.radius)) / float(base.radius)
		c["radius"] = float(def.radius) * k
		c["bots"] = roundi(float(def.bots) * float(config.get("bots", base.bots)) / float(base.bots))
		c["fauna"] = roundi(float(def.fauna) * float(config.get("fauna", base.fauna)) / float(base.fauna))
		c["biome"] = def.main
	elif float(config.get("plenty", 1.0)) > 1.0:      # tutorial: mare ricco, per provare tutto senza cercare a lungo
		c["food"] = float(Catalog.stage(0).food) * float(config.plenty)
		c["kin_near"] = 0      # niente simili accanto a chi sta imparando a mordere
	return c


## Metamorfosi in arrivo: il mondo successivo si genera adesso, così al momento del passaggio è pronto.
func _foresee(stage: int) -> Dictionary:
	var c := _world_config(stage)
	var info := {"seed": int(c.get("seed", 1)), "biome": str(c.biome), "radius": float(c.radius), "stage": stage}
	if not sims.has(stage) and not _coming.has(stage):
		_coming[stage] = WorldDef.Job.new(info.seed, info.biome, info.radius, stage)
	return info


func _grow_worlds() -> void:
	for stage: int in _coming.keys():
		if (_coming[stage] as WorldDef.Job).ready():
			world_at(stage)
			return
	for w: SimWorld in sims.values():
		if w.players == 0 and w.filling():
			w.fill(4000)
			return


func _sim(s: Session) -> SimWorld:
	return world_at(s.stage)


func max_players() -> int:
	return int(config.get("max_players", Catalog.num("world/max_players")))


func player_count() -> int:
	return sessions.size() + _grace.size()


func held() -> bool:
	return paused and sessions.size() <= 1


func _process(delta: float) -> void:
	if sims.is_empty():
		return
	if held():
		_poll()      # il mondo aspetta, ma chi vuole entrare trova la porta aperta
		_acc = 0.0
		return
	_clock += delta
	_poll()
	_acc = minf(_acc + delta, _dt * 5.0)
	while _acc >= _dt:
		_acc -= _dt
		_tick()


func _poll() -> void:
	transport.poll()
	for id in transport.joined:
		var s := Session.new()
		s.peer = id
		s.last_recv = _clock
		sessions[id] = s
	transport.joined.clear()
	var packets := transport.inbox.duplicate()
	transport.inbox.clear()
	for packet in packets:
		var s: Session = sessions.get(packet[0])
		if s:
			_receive(s, packet[1])
	for id in transport.left:
		var s: Session = sessions.get(id)
		if s:
			_drop(s)
	transport.left.clear()


# --- ricezione ----------------------------------------------------------------

func _receive(s: Session, data: PackedByteArray) -> void:
	s.last_recv = _clock
	if data.is_empty() or data.size() > int(Catalog.num("net/max_message_bytes")):
		_suspect(s, "dimensione")
		return
	match data[0]:
		Protocol.INPUT:
			if s.phase == Session.Phase.PLAYING:
				_read_input(s, data)
		Protocol.PING:
			if data.size() == 9:
				s.rtt = data.decode_u32(5) * 0.001
				var pong := PackedByteArray([Protocol.PONG])
				pong.append_array(data.slice(1, 5))
				transport.send(s.peer, pong, false)
		Protocol.HELLO, Protocol.REQ:
			if s.req_budget < 1.0:
				_suspect(s, "frequenza richieste")
				return
			s.req_budget -= 1.0
			var msg: Variant = Protocol.unpack_json(data, 65536)
			if msg is not Dictionary:
				_suspect(s, "json")
			elif data[0] == Protocol.HELLO:
				_hello(s, msg)
			elif s.phase in [Session.Phase.PLAYING, Session.Phase.DEAD]:
				_request(s, msg)
		_:
			_suspect(s, "tipo sconosciuto")


func _suspect(s: Session, why: String) -> void:
	s.violations += 1
	stats.suspicious += 1
	if s.violations == 5 or s.violations % 50 == 0:
		log_line.emit("sospetto account=%s motivo=%s totale=%d" % [s.account, why, s.violations])
	if s.violations > 200:
		transport.kick(s.peer)


## I campi numerici arrivano dal client: qualunque altro tipo vale il valore predefinito.
static func _num(msg: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = msg.get(key)
	return clampf(v, -1e9, 1e9) if v is float or v is int else fallback


func _read_input(s: Session, data: PackedByteArray) -> void:
	if data.size() < 4 or data.size() != 4 + data[3] * 5 or data[3] > 4:
		_suspect(s, "input malformato")
		return
	s.ack_snap = data.decode_u16(1)
	for i in data[3]:
		var o := 4 + i * 5
		var seq := data.decode_u16(o)
		var ahead := (seq - s.last_seq) & 0xFFFF
		var queued := s.inputs.any(func(x: Array) -> bool: return x[0] == seq)
		if ahead == 0 or ahead > 0x7FFF or queued:
			continue
		if s.input_budget < 1.0:
			_suspect(s, "frequenza input")
			return
		s.input_budget -= 1.0
		var dir := Vector2(data.decode_s8(o + 2), data.decode_s8(o + 3)) / 127.0
		s.inputs.append([seq, dir.limit_length(1.0), data[o + 4]])
	s.inputs.sort_custom(func(a: Array, b: Array) -> bool: return ((a[0] - s.last_seq) & 0xFFFF) < ((b[0] - s.last_seq) & 0xFFFF))
	while s.inputs.size() > 12:
		s.inputs.pop_front()


func _hello(s: Session, msg: Dictionary) -> void:
	if s.phase != Session.Phase.NEW:
		return
	if roundi(_num(msg, "v", 0)) != Protocol.VERSION:
		_reject(s, "ERR_VERSION")
		return
	var resume := str(msg.get("resume", ""))
	if resume != "" and _resume(s, resume):
		return
	if draining:
		_reject(s, "ERR_DRAINING")
		return
	if player_count() > max_players():
		_reject(s, "ERR_FULL")
		return
	s.phase = Session.Phase.AUTH
	var auth: Dictionary = await bridge.authenticate(msg)
	if not sessions.has(s.peer) or sessions[s.peer] != s:
		return
	if not auth.get("ok", false):
		_reject(s, str(auth.get("error", "ERR_AUTH")))
		return
	# Un account, una sola presenza nel mondo.
	for other: Session in sessions.values() + _grace:
		if other != s and other.account == auth.account:
			_end_session(other)
			if other.phase != Session.Phase.GRACE:
				_reject(other, "ERR_REPLACED")
				sessions.erase(other.peer)
			_grace.erase(other)
	s.account = auth.account
	s.display = auth.name
	s.level = int(auth.level)
	s.party = str(auth.get("party", ""))
	s.blueprint = auth.blueprint
	s.upgrades = Upgrades.clean(auth.get("upgrades"), s.level)
	_breed(s, auth)
	if _lacks_genes(s, _era(s.blueprint)):
		_reject(s, "ERR_GENES_MISSING")
		return
	for b: String in auth.get("discovered", []):
		s.discovered[b] = true
	s.paths = Passage.clean_all(auth.get("paths"))
	if config.get("mode", "") == "sandbox":
		for p: Dictionary in s.paths:
			p.free = true
	s.token = Crypto.new().generate_random_bytes(18).hex_encode()
	s.stage = _era(s.blueprint)       # un corpo vive solo nel mondo per cui è fatto
	_spawn(s, true, float(auth.get("mass", -1.0)))
	if auth.get("carry") is Dictionary:
		_restore(s, auth.carry)
	s.sturdy = msg.get("sturdy", false) is bool and msg.get("sturdy", false)
	s.joined = _clock
	_welcome(s, false)
	_tell_others(s, "joined")
	log_line.emit("ingresso account=%s nome=%s party=%s" % [s.account, s.display, s.party])


## Prende il genoma della creatura arrivata. Quello che un essere ha già mostrato in questa partita non cambia più.
func _breed(s: Session, got: Dictionary) -> void:
	var fresh := Genetics.clean(got.get("genes", {}), str(got.blueprint.diet))
	var line := str(got.blueprint.get("line", got.blueprint.get("id", "")))
	if line == s.lineage:
		fresh.merge(Genetics.clean(s.genome, str(got.blueprint.diet)), true)
	s.genome = fresh
	s.lineage = line


## Per vivere in un mondo servono i caratteri di tutti i passaggi che ci portano. Nelle prove libere no.
func _lacks_genes(s: Session, stage: int) -> bool:
	return config.get("mode", "") != "sandbox" and bridge.persistent() and not Genetics.missing(s.genome, stage).is_empty()


func _reject(s: Session, error: String) -> void:
	stats.rejected += 1
	transport.send(s.peer, Protocol.pack_json(Protocol.REJECT, {"error": error}), true)
	s.phase = Session.Phase.NEW


func _resume(s: Session, token: String) -> bool:
	for old in _grace:
		if old.token == token:
			_grace.erase(old)
			old.peer = s.peer
			old.last_recv = _clock
			old.phase = Session.Phase.PLAYING if old.creature and old.creature.alive else Session.Phase.DEAD
			old.forget_view()
			sessions[s.peer] = old
			_welcome(old, true)
			_flush_commits(old)
			log_line.emit("riconnessione account=%s" % old.account)
			return true
	return false


func _welcome(s: Session, resumed: bool, ascended: bool = false) -> void:
	var active := []
	var here := _sim(s)
	for e in here.events.active:
		active.append(here.events.public_info(e))
	transport.send(s.peer, Protocol.pack_json(Protocol.WELCOME, {
		"seed": here.world.seed_value, "biome": here.world.main_biome, "radius": here.world.radius, "stage": s.stage, "ascended": ascended, "tick": roundi(1.0 / _dt),
		"id": s.creature.id if s.creature else 0, "token": s.token, "time": here.time, "resumed": resumed, "morph": s.morph, "sig": here.world.signature, "alive": s.phase == Session.Phase.PLAYING,
		"seq": s.last_seq, "persistent": bridge.persistent(), "mode": config.get("mode", "ecosystem"), "events": active, "party": s.party, "path": Passage.told(s.creature) if s.creature else s.paths[s.stage]}), true)


func _spawn(s: Session, near_party: bool = true, mass: float = -1.0) -> void:
	s.creature = _sim(s).add_player(s.account, s.display, s.blueprint, s.level, s.party if near_party else "", mass, s.upgrades, Genetics.listed(s.genome))
	s.creature.party = s.party
	_guide(s)
	s.peak_mass = s.creature.mass
	s.phase = Session.Phase.PLAYING
	s.inputs.clear()
	s.debt = 0


## Regioni, luoghi e sfide già fatti seguono il giocatore da una vita all'altra.
func _guide(s: Session) -> void:
	s.creature.path = s.paths[s.stage]
	if not s.visited.has(s.stage):
		s.visited[s.stage] = {}
	s.creature.visited = s.visited[s.stage]


static func _era(bp: Dictionary) -> int:
	return clampi(int(bp.get("era", 0)), 0, Catalog.stages.size() - 1)


## Metamorfosi: la creatura si chiude in sé stessa finché il giocatore non le ha dato un corpo adatto al mondo successivo.
func _ascend(s: Session) -> void:
	var c := s.creature
	if c == null or not c.alive or s.stage + 1 >= Catalog.stages.size():
		return
	s.morph = s.stage + 1
	s.near = _sim(s).neighbours(c)
	_queue_commit(s)
	_event(s, {"t": "morph", "to": s.morph})
	log_line.emit("metamorfosi account=%s stadio=%d" % [s.account, s.morph])


## Riprende una vita iniziata con un altro host: posizione, salute, energia e statistiche dichiarate da chi rientra.
func _restore(s: Session, d: Dictionary) -> void:
	var c := s.creature
	var here := _sim(s)
	if d.has("x") and d.has("y"):
		c.motion.pos = here.world.resolve(Vector2(_num(d, "x", 0), _num(d, "y", 0)).limit_length(here.world.radius), c.radius())
		c.motion.angle = _num(d, "a", 0)
	c.health = c.stats.max_health(c.mass) * clampf(_num(d, "h", 1.0), 0.05, 1.0)
	c.energy = c.stats.max_energy() * clampf(_num(d, "e", 1.0), 0.0, 1.0)
	c.born = here.time - clampf(_num(d, "t", 0), 0.0, 86400.0)
	if config.has("near") and s.account == bridge.owner():
		# Chi prende il posto di chi ospitava ricorda le creature che aveva attorno: per lui il mondo non cambia.
		for n: Dictionary in (config.near as Array).slice(0, 40):
			var o := here.spawn_custom(n.bp, maxf(float(n.m) / here.world.scale, 1.2), n.at, SimCreature.Kind.BOT if n.bot else SimCreature.Kind.FAUNA, AiBrain.Mode.BOT if n.bot else AiBrain.Mode.FAUNA)
			o.motion.angle = n.a
			o.level = n.l
		config.erase("near")
	for k: String in ["kills", "food", "events"]:
		c.life[k] = int(clampf(_num(d, k, 0), 0, 1e6))
	c.life.max_mass = maxf(c.life.max_mass, clampf(_num(d, "top", 0), 0.0, here.shown(c) * 1.5))


func _change_stage(s: Session, stage: int) -> void:
	var old := s.creature
	var from := _sim(s)
	from.remove_creature(old.id)
	s.stage = stage
	s.morph = -1
	s.creature = _sim(s).adopt(old, from, s.near)
	s.near = []
	_guide(s)
	s.peak_mass = s.creature.mass
	s.forget_view()
	_welcome(s, true, true)


func _request(s: Session, msg: Dictionary) -> void:
	var c := s.creature
	var here := _sim(s)
	match str(msg.get("r", "")):
		"geometry":
			if s.mapped != here.world.stage:
				s.mapped = here.world.stage
				var out := PackedByteArray([Protocol.GEOMETRY, here.world.stage])
				out.append_array(here.world.pack())
				transport.send(s.peer, out, true)
		"respawn":
			if s.phase == Session.Phase.DEAD:
				if str(msg.get("creature", "")) != "":
					var got: Dictionary = await bridge.fetch_creature(s.account, str(msg.creature), msg)
					if got.get("ok", false):
						s.blueprint = got.blueprint
						s.level = int(got.get("level", s.level))
						s.upgrades = Upgrades.clean(got.get("upgrades"), s.level)
						_breed(s, got)
				if s.phase != Session.Phase.DEAD:
					return
				if _lacks_genes(s, _era(s.blueprint)):
					_event(s, {"t": "error", "error": "ERR_GENES_MISSING"})
					return
				s.stage = _era(s.blueprint)
				_spawn(s, bool(msg.get("party", false)), SimWorld.reborn(Catalog.stage(s.stage), s.peak_mass if s.stage == here.world.stage else 0.0))
				if s.stage != here.world.stage:
					s.forget_view()
					_welcome(s, true)
				_event(s, {"t": "respawned", "id": s.creature.id})
		"dock":
			if s.phase == Session.Phase.PLAYING:
				var err := here.begin_dock(c)
				_event(s, {"t": "dock_begin" if err == "" else "error", "error": err})
		"undock":
			if s.phase == Session.Phase.PLAYING and c.docked and s.morph < 0:
				here.undock(c)
				_event(s, {"t": "undocked"})
		"evolve":
			if s.phase == Session.Phase.PLAYING and c.docked:
				var got: Dictionary = await bridge.fetch_creature(s.account, str(msg.get("creature", "")), msg)
				var want := s.morph if s.morph >= 0 else s.stage
				if got.get("ok", false) and _era(got.blueprint) != want:
					got = {"error": "ERR_BP_ERA"}
				if got.get("ok", false):
					_breed(s, got)
					if _lacks_genes(s, want):
						got = {"error": "ERR_GENES_MISSING"}
				if got.get("ok", false) and s.creature == c and c.alive:
					s.blueprint = got.blueprint
					s.level = int(got.get("level", s.level))
					c.level = s.level
					s.upgrades = Upgrades.clean(got.get("upgrades"), s.level)
					c.upgrades = s.upgrades
					c.genes = Genetics.listed(s.genome)
					here.evolve(c, got.blueprint)
					if s.morph >= 0:
						_change_stage(s, s.morph)
				else:
					_event(s, {"t": "error", "error": str(got.get("error", "ERR_CREATURE"))})
		"upgrade":      # potenziamenti comprati in una Camera Evolutiva: valgono subito
			if c == null or not c.docked:
				return
			var got: Dictionary = await bridge.fetch_creature(s.account, str(s.blueprint.get("id", "")), msg)
			if got.get("ok", false) and s.creature == c and c != null and c.alive:
				s.level = int(got.get("level", s.level))
				s.upgrades = Upgrades.clean(got.get("upgrades"), s.level)
				_sim(s).raise(c, s.upgrades, s.level)
		"ping":
			var kind := str(msg.get("k", "")).left(12)
			if kind in ["follow", "danger", "food", "help", "retreat", "attack", "evolve", "done", "mark"] and s.party != "":
				var p := Vector2(_num(msg, "x", 0), _num(msg, "y", 0)).limit_length(here.world.radius)
				for o: Session in sessions.values():
					if o.party == s.party and o.stage == s.stage:
						_event(o, {"t": "ping", "k": kind, "x": p.x, "y": p.y, "from": s.display, "id": c.id if c else 0})
		"ask": _ask(s, msg)
		"answer": _answer(s, msg)
		"party_leave":
			if s.party.begins_with("t"):
				_set_party(s, "")
		"report":
			for o: Session in sessions.values():
				if o != s and o.stage == s.stage and o.creature and o.creature.id == roundi(_num(msg, "id", 0)) and not s.reported.has(o.account) and s.reported.size() < 5:
					s.reported[o.account] = true
					bridge.report(s.account, o.account, "in-game")
					log_line.emit("segnalazione da=%s verso=%s" % [s.account, o.account])
		"info":      # il client non ha più l'aspetto di queste creature
			if msg.get("ids") is Array:
				for id: Variant in (msg.ids as Array).slice(0, 32):
					if id is float or id is int:
						s.known.erase(roundi(id))
		"leave":
			_end_session(s)
			if msg.get("wait", false):
				_event(s, {"t": "bye"})      # il client chiude da sé dopo aver ricevuto le ultime ricompense
				s.phase = Session.Phase.NEW
				sessions.erase(s.peer)
				return
			sessions.erase(s.peer)
			transport.kick(s.peer)
		"dev":
			if config.get("dev", false):
				_dev(s, msg)
			else:
				_suspect(s, "comando sviluppo")
		_:
			_suspect(s, "richiesta sconosciuta")


## Comandi degli strumenti di sviluppo: attivi solo in sandbox e server locali con dev=true.
func _dev(s: Session, msg: Dictionary) -> void:
	var c := s.creature
	if c == null:
		return
	var sim := _sim(s)
	var ahead := c.pos() + Vector2.from_angle(c.motion.angle) * (c.radius() + 260.0)
	match str(msg.get("cmd", "")):
		"mass": c.mass = clampf(_num(msg, "v", 10) / sim.world.scale, 1.0, 1e9)
		"stage":
			var next := clampi(roundi(_num(msg, "v", 1)), 0, Catalog.stages.size() - 1)
			if next != s.stage and c.alive and not c.docked:
				s.blueprint = Blueprint.sanitize(Blueprint.recast(s.blueprint, next))
				c.set_blueprint(s.blueprint)
				c.mass = float(Catalog.stage(next).start) * float(Catalog.stage(next).scale) / sim.world.scale
				_change_stage(s, next)
		"heal":
			c.health = c.stats.max_health(c.mass)
			c.energy = c.stats.max_energy()
		"food":
			for i in 40:
				sim.add_food(sim.world.resolve(ahead + Vector2(sim.rng.randfn(), sim.rng.randfn()) * 130.0, 10.0), str(msg.get("v", "algae")))
		"bot": sim.spawn_custom(CreatureGenerator.random(sim.rng.randi(), 10, str(msg.get("v", "")), {}, sim.world.stage), c.mass * _num(msg, "m", 1.0), ahead, SimCreature.Kind.BOT, AiBrain.Mode.BOT)
		"dummy": sim.spawn_custom(CreatureGenerator.random(sim.rng.randi(), 5, "tank", {}, sim.world.stage), c.mass * 1.5, ahead, SimCreature.Kind.BOT, AiBrain.Mode.DUMMY)
		"event":
			if Catalog.events.types.has(str(msg.get("v", ""))):
				sim.events.start(msg.v, ahead)
		"clear":
			for o: SimCreature in sim.creatures.values():
				if o.kind != SimCreature.Kind.PLAYER:
					sim.remove_creature(o.id)
		"tp": c.motion.pos = sim.world.resolve(Vector2(_num(msg, "x", 0), _num(msg, "y", 0)), c.radius())


# --- fine sessione e ricompense -------------------------------------------------

func _drop(s: Session) -> void:
	sessions.erase(s.peer)
	if s.phase in [Session.Phase.PLAYING, Session.Phase.DEAD] and not draining:
		s.phase = Session.Phase.GRACE
		s.grace_until = _clock + Catalog.num("net/reconnect_grace_s")
		if s.creature:
			s.creature.dir = Vector2.ZERO
		_grace.append(s)
		_queue_commit(s)
	else:
		_end_session(s)


## Tra giocatori che si ospitano a vicenda ingressi e uscite si annunciano a tutti.
func _tell_others(s: Session, what: String) -> void:
	if config.get("mode", "") == "friends":
		for o: Session in sessions.values():
			if o != s and o.account != s.account and o.phase in [Session.Phase.PLAYING, Session.Phase.DEAD]:
				_event(o, {"t": what, "n": s.display})


func _end_session(s: Session) -> void:
	if s.account != "" and not draining:
		_tell_others(s, "gone")
	_queue_commit(s)
	if s.creature and s.creature.alive:
		_sim(s).remove_creature(s.creature.id)
	if s.account != "":
		bridge.notify_leave(s.account)
	s.creature = null


## Trasferisce dalla creatura al registro delle transazioni. Le frazioni restano per il prossimo invio.
func _queue_commit(s: Session) -> void:
	var c := s.creature
	if c == null or not _sim(s).rewards_enabled:
		return
	var dna := int(c.pending_dna)
	var xp := int(c.pending_xp)
	if dna == 0 and xp == 0 and c.counters.is_empty() and s.discoveries.is_empty():
		return
	c.pending_dna -= dna
	c.pending_xp -= xp
	s.commit_serial += 1
	s.pending_commits.append({"id": "%s:%s:%d" % [match_id, s.token.left(12), s.commit_serial],
		"data": {"dna": dna, "xp": xp, "counters": c.counters.duplicate(), "discoveries": s.discoveries.duplicate(), "creature": s.blueprint.get("id", "")}})
	c.counters.clear()
	s.discoveries.clear()
	_flush_commits(s)


func _flush_commits(s: Session) -> void:
	if s.committing:
		return
	s.committing = true
	while not s.pending_commits.is_empty():
		var item: Dictionary = s.pending_commits[0]
		if bridge.relays(s.account):
			if sessions.get(s.peer) != s:
				break      # scollegato: consegna al rientro
			_event(s, {"t": "commit", "id": item.id, "data": item.data})
			s.pending_commits.pop_front()
			continue
		var res: Dictionary = await bridge.commit(s.account, item.id, item.data)
		if not res.get("ok", false):
			if not res.get("retry", true):
				s.pending_commits.pop_front()
				log_line.emit("commit rifiutato account=%s errore=%s" % [s.account, res.get("error", "?")])
				continue
			break   # stesso id al prossimo tentativo: nessun doppio accredito
		s.pending_commits.pop_front()
		if int(res.get("level", 0)) > s.level:
			s.level = int(res.level)
			if s.creature:
				s.creature.level = s.level
			_event(s, {"t": "level", "level": s.level})
		if sessions.get(s.peer) == s:
			_event(s, {"t": "account", "dna": res.get("dna", 0), "level": res.get("level", s.level), "xp": res.get("xp", 0), "volatile": res.get("volatile", false)})
	s.committing = false


## Arresto controllato: consolida tutto e attende la persistenza.
## Saluto immediato a tutti, senza aspettare: serve quando il telefono di chi ospita va in pausa.
func farewell() -> void:
	draining = true
	for s: Session in sessions.values():
		if bridge.relays(s.account):
			_queue_commit(s)
			_event(s, {"t": "shutdown"})
	transport.poll()


func shutdown() -> void:
	draining = true
	for s: Session in sessions.values() + _grace:
		_event(s, {"t": "shutdown"})
		_queue_commit(s)
	var deadline := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < deadline:
		var waiting := false
		for s: Session in sessions.values() + _grace:
			if not s.pending_commits.is_empty() and not bridge.relays(s.account):
				waiting = true
				_flush_commits(s)
		if not waiting:
			break
		await get_tree().create_timer(0.1).timeout
	if sessions.values().any(func(s: Session) -> bool: return bridge.relays(s.account)):
		# Le ultime ricompense viaggiano sulla rete: diamo loro il tempo di arrivare.
		for i in 12:
			transport.poll()
			await get_tree().create_timer(0.03).timeout
	transport.poll()
	transport.close()
	for w: SimWorld in sims.values():
		w.dispose()
	sims.clear()
	_coming.clear()


# --- tick -----------------------------------------------------------------------

func _tick() -> void:
	var t0 := Time.get_ticks_usec()
	for s: Session in sessions.values():
		_apply_inputs(s)
	# Un mondo rimasto senza giocatori si ferma, tranne quando è l'unico.
	var live := sims.values().filter(func(w: SimWorld) -> bool: return w.players > 0 or sims.size() == 1 or not w.out.is_empty())
	for w: SimWorld in live:
		w.tick(_dt)
	for s: Session in sessions.values():
		if s.creature and s.phase == Session.Phase.PLAYING:
			s.peak_mass = maxf(s.peak_mass, s.creature.mass)
	for w: SimWorld in live:
		_dispatch_events(w)
	var t1 := Time.get_ticks_usec()
	for w: SimWorld in live:
		_broadcast(w)
		w.foods.flush()
	_grow_worlds()
	var t2 := Time.get_ticks_usec()
	stats.ticks += 1
	stats.tick_ms = lerpf(stats.tick_ms, (t2 - t0) / 1000.0, 0.05)
	stats.snap_ms = lerpf(stats.snap_ms, (t2 - t1) / 1000.0, 0.05)
	stats.tick_max_ms = maxf(stats.tick_max_ms * 0.999, (t2 - t0) / 1000.0)
	_housekeeping()


func _apply_inputs(s: Session) -> void:
	var rate := Catalog.num("net/max_inputs_per_s")
	s.input_budget = minf(s.input_budget + rate * _dt, rate * 1.5)
	s.req_budget = minf(s.req_budget + Catalog.num("net/max_requests_per_s") * _dt, 16.0)
	s.tokens = minf(s.tokens + 1.0, 6.0)
	var c := s.creature
	if s.phase != Session.Phase.PLAYING or c == null or not c.alive:
		return
	var sim := _sim(s)
	var steps := 2 if s.inputs.size() > 2 else 1
	var moved := false
	while steps > 0 and not s.inputs.is_empty():
		var cmd: Array = s.inputs.pop_front()
		s.last_seq = cmd[0]
		s.last_dir = cmd[1]
		s.last_flags = cmd[2]
		Strikes.hold(sim, c, cmd[2] & Protocol.IN_ATTACK != 0)
		for k in 3:
			if cmd[2] & (Protocol.IN_ABILITY << k):
				sim.try_ability(c, k)
		if s.debt > 0:
			s.debt -= 1       # passo già simulato mentre l'input era in ritardo
			moved = true
			continue
		if s.tokens < 1.0:
			_suspect(s, "velocità input")
			break
		s.tokens -= 1.0
		sim.step_motion(c, s.last_dir, s.last_flags & Protocol.IN_SPRINT != 0, _dt)
		moved = true
		steps -= 1
	if not moved and s.debt < 8:
		s.debt += 1
		s.tokens -= 1.0
		sim.step_motion(c, s.last_dir, s.last_flags & Protocol.IN_SPRINT != 0, _dt)


func _event(s: Session, data: Dictionary) -> void:
	transport.send(s.peer, Protocol.pack_json(Protocol.EVENT, [data]), true)


func _dispatch_events(sim: SimWorld) -> void:
	if sim.out.is_empty():
		return
	var by_creature := {}
	var here := sessions.values().filter(func(s: Session) -> bool: return s.stage == sim.world.stage)
	for s: Session in here:
		if s.creature:
			by_creature[s.creature.id] = s
	var batches := {}
	var ascending: Array[Session] = []
	for e in sim.out:
		match e.t:
			"death":
				var s: Session = by_creature.get(e.id)
				if s:
					_on_player_death(s, e)
				elif e.cause == "combat" or e.by != 0:
					for g in _grace:
						if g.stage == sim.world.stage and g.creature and g.creature.id == e.id:
							_queue_commit(g)
				for o: Session in here:
					if o.creature and (o.creature.pos().distance_to(e.p) < sim.world.view_half(o.creature.mass) * 1.4 or o == s):
						_batch(batches, o, {"t": "death", "id": e.id, "x": roundi(e.p.x), "y": roundi(e.p.y), "by": e.by, "s": 1 if e.cause == "swallow" else 0, "m": roundi(float(e.get("m", 0.0)) * sim.world.scale)})
			"fx", "evolve", "tier", "boost", "raise":
				var data: Dictionary = e.duplicate()
				data["x"] = roundi(e.p.x)
				data["y"] = roundi(e.p.y)
				data.erase("p")
				for o: Session in here:
					if o.creature and o.creature.pos().distance_to(e.p) < _reach(sim, o.creature) * 1.2:
						_batch(batches, o, data)
			"event":
				for o: Session in here:
					_batch(batches, o, e)
			"ascend_begin":
				var s: Session = by_creature.get(e.id)
				if s and s.stage + 1 < Catalog.stages.size():
					var data: Dictionary = e.duplicate()
					data["w"] = _foresee(s.stage + 1)
					_batch(batches, s, data)
			"ascend":
				var s: Session = by_creature.get(e.id)
				if s:
					ascending.append(s)
			"biome":
				var s: Session = by_creature.get(e.id)
				if s:
					var fresh: bool = not s.discovered.has(e.biome)
					if fresh:
						s.discovered[e.biome] = true
						s.discoveries.append(e.biome)
					_batch(batches, s, {"t": "biome", "biome": e.biome, "fresh": fresh})
			_:
				var s: Session = by_creature.get(e.id)
				if s:
					if e.t in ["docked", "path"]:
						_queue_commit(s)
					_batch(batches, s, e)
	sim.out.clear()
	for s: Session in batches:
		transport.send(s.peer, Protocol.pack_json(Protocol.EVENT, batches[s]), true)
	for s in ascending:
		_ascend(s)


func _batch(batches: Dictionary, s: Session, e: Dictionary) -> void:
	if not batches.has(s):
		batches[s] = []
	batches[s].append(e)


func _on_player_death(s: Session, e: Dictionary) -> void:
	var c := s.creature
	s.phase = Session.Phase.DEAD
	_queue_commit(s)
	var l := c.life
	var sim := _sim(s)
	_event(s, {"t": "dead", "killer": e.killer, "cause": e.cause, "time": sim.time - c.born, "max_mass": l.max_mass, "xp": roundi(l.xp), "dna": roundi(l.dna),
		"kills": l.kills, "food": l.food, "biomes": l.biomes, "events": l.events, "party_xp": roundi(l.party_xp), "rank": _place(s), "volatile": not bridge.persistent()})


func _self_state(s: Session) -> Array:
	var c := s.creature
	if c == null or not c.alive:
		return []
	var sim := _sim(s)
	var cds := [maxf(float(c.cooldowns.get("bite", 0.0)) - sim.time, 0.0), 0.0, 0.0, 0.0]
	for i in c.stats.abilities.size():
		cds[i + 1] = maxf(float(c.cooldowns.get(c.stats.abilities[i], 0.0)) - sim.time, 0.0)
	return [c.id, c.motion.pos.x, c.motion.pos.y, c.motion.vel.x, c.motion.vel.y, c.motion.angle, c.mass, c.health / c.stats.max_health(c.mass), c.energy,
		c.life.dna, c.life.xp, clampi(roundi(c.speed_mult(sim.time) * 10000.0), 0, 65535), cds]


## Fin dove arriva ciò che si trasmette a un giocatore: il suo campo visivo, o quello che avverte senza vederlo.
## Il resto non gli viene mandato affatto, così il buio non si può aggirare modificando il gioco.
static func _reach(sim: SimWorld, c: SimCreature) -> float:
	var st := c.stats
	return sim.world.view_half(c.mass) * st.lens() * clampf(maxf(st.field() * 1.25, st.feel()), 0.55, 1.0) + Catalog.num("net/view_margin")


func _broadcast(sim: SimWorld) -> void:
	var q := {}      # stato quantizzato, calcolato una sola volta per tutti i client
	for s: Session in sessions.values():
		if s.stage != sim.world.stage or s.creature == null or (s.phase != Session.Phase.PLAYING and s.phase != Session.Phase.DEAD):
			continue
		var center := s.creature.motion.pos
		var view := _reach(sim, s.creature)
		var visible := {}
		var strangers := []      # [distanza, creatura]: di queste il client non conosce ancora l'aspetto
		# Tutto ciò che è entro la vista viene trasmesso, senza eccezioni: nessuno deve poter mordere senza essere visto.
		for c: SimCreature in sim.grid.query(center, view):
			if not c.alive:
				continue
			var d := c.motion.pos.distance_to(center)
			if d > view + c.radius():
				continue
			if not q.has(c.id):
				q[c.id] = Protocol.quantize(c, sim.time)
			visible[c.id] = q[c.id]
			if int(s.known.get(c.id, -1)) != c.bp_version:
				strangers.append([d if c != s.creature else -1.0, c])
		if strangers.size() > 6:
			strangers.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])      # prima i più vicini
		for row: Array in strangers.slice(0, 6):
			var c: SimCreature = row[1]
			s.known[c.id] = c.bp_version
			transport.send(s.peer, Protocol.pack_json(Protocol.INFO, {"id": c.id, "v": c.bp_version, "n": c.name, "k": c.kind, "l": c.level, "u": c.upgrades if c.kind == SimCreature.Kind.PLAYER else {}, "p": c != s.creature and s.party != "" and c.party == s.party, "g": Genetics.pack(c.stats.genes), "s": c.folk, "b": c.blueprint}), true)
		s.snap_seq = (s.snap_seq + 1) % 0xFFFF
		var base := s.ack_snap if s.history.has(s.ack_snap) else Protocol.NO_BASE
		transport.send(s.peer, SnapshotCodec.encode(s.snap_seq, base, sim.time, s.last_seq, _self_state(s), visible, s.history.get(base, {})), false)
		s.history[s.snap_seq] = visible
		s.history.erase((s.snap_seq - int(Catalog.num("net/history")) + 0xFFFF) % 0xFFFF)
		_send_food(sim, s, center, view)


func _send_food(sim: SimWorld, s: Session, center: Vector2, view: float) -> void:
	var b := StreamPeerBuffer.new()
	b.put_u8(Protocol.FOOD)
	var fresh: Array[Vector2i] = []
	var gone: Array[Vector2i] = []
	if (sim.tick_count + s.peer) % 5 == 0 or s.cells.is_empty():
		var a := FoodField.cell_of(center - Vector2(view, view * 0.72))
		var z := FoodField.cell_of(center + Vector2(view, view * 0.72))
		var want := {}
		for y in range(a.y, z.y + 1):
			for x in range(a.x, z.x + 1):
				want[Vector2i(x, y)] = true
				if not s.cells.has(Vector2i(x, y)):
					fresh.append(Vector2i(x, y))
		for cell: Vector2i in s.cells:
			if not want.has(cell):
				gone.append(cell)
		s.cells = want
	var fresh_set := {}
	b.put_u16(fresh.size())
	for cell in fresh:
		fresh_set[cell] = true
		var ids: PackedInt32Array = sim.foods.cells.get(cell, PackedInt32Array())
		b.put_16(cell.x)
		b.put_16(cell.y)
		b.put_u16(ids.size())
		for id in ids:
			_put_food(sim, b, id)
	b.put_u16(gone.size())
	for cell in gone:
		b.put_16(cell.x)
		b.put_16(cell.y)
	var adds: Array[int] = []
	for id in sim.foods.added:
		var cell := FoodField.cell_of(sim.foods.pos[id])
		if sim.foods.alive[id] == 1 and s.cells.has(cell) and not fresh_set.has(cell):
			adds.append(id)
	b.put_u16(adds.size())
	for id in adds:
		var cell := FoodField.cell_of(sim.foods.pos[id])
		b.put_16(cell.x)
		b.put_16(cell.y)
		_put_food(sim, b, id)
	var count_at := b.get_position()
	var removed := 0
	b.put_u16(0)
	for r in sim.foods.removed:
		var cell := Vector2i(r.y, r.z)
		if s.cells.has(cell) and not fresh_set.has(cell):
			removed += 1
			b.put_u16(r.x)
			b.put_u16(int(sim.eaten.get(r.x, 0)))
	if fresh.is_empty() and gone.is_empty() and adds.is_empty() and removed == 0:
		return
	b.seek(count_at)
	b.put_u16(removed)
	transport.send(s.peer, b.data_array, true)


## Un alimento dentro la sua cella: la posizione sta in un byte per asse, a qualunque distanza dal centro del mondo.
func _put_food(sim: SimWorld, b: StreamPeerBuffer, id: int) -> void:
	var p := (sim.foods.pos[id] - Vector2(FoodField.cell_of(sim.foods.pos[id])) * FoodField.CELL) * 256.0 / FoodField.CELL
	b.put_u16(id)
	b.put_u8(clampi(roundi(p.x), 0, 255))
	b.put_u8(clampi(roundi(p.y), 0, 255))
	b.put_u8(sim.foods.type[id])
	b.put_u8(clampi(roundi(sim.foods.value[id] * 16.0), 1, 255))


## Partite tra giocatori: ognuno sa in anticipo se tocca a lui ospitare quando chi ospita sparisce, e dove ritrovarsi.
func _line_up() -> void:
	var list: Array = sessions.values().filter(func(s: Session) -> bool: return s.creature != null and bridge.relays(s.account))
	list.sort_custom(func(a: Session, b: Session) -> bool: return a.joined < b.joined if a.sturdy == b.sturdy else a.sturdy)
	for i in list.size():
		if list[i].heir != i:
			list[i].heir = i
			_event(list[i], {"t": "heir", "i": i, "code": config.get("succession", "")})


func _housekeeping() -> void:
	if stats.ticks % 20 == 0:
		if config.get("mode", "") == "friends":
			_line_up()
		var board := _board()
		for s: Session in sessions.values():
			if s.phase == Session.Phase.PLAYING or s.phase == Session.Phase.DEAD:
				board["me"] = _place(s)
				transport.send(s.peer, Protocol.pack_json(Protocol.BOARD, board), true)
				_show_above(s)
			if _clock - s.last_recv > Catalog.num("net/timeout_s"):
				transport.kick(s.peer)
				_drop(s)
	if stats.ticks % 10 == 0:
		_send_parties()
	if stats.ticks % 100 == 0:
		for s: Session in sessions.values():
			# Chi gioca da ospite salva da sé: consegne frequenti, così se chi ospita sparisce si perde pochissimo.
			if s.phase == Session.Phase.PLAYING and (stats.ticks % 400 == 0 or bridge.relays(s.account)):
				_queue_commit(s)
			elif not s.pending_commits.is_empty():
				_flush_commits(s)
	for i in range(_grace.size() - 1, -1, -1):
		if _clock > _grace[i].grace_until:
			var s := _grace[i]
			_grace.remove_at(i)
			_end_session(s)
			log_line.emit("uscita account=%s" % s.account)


## Classifica unica: chi è in un altro stadio conta come gli altri, a punti mostrati. Insieme viaggiano le persone presenti,
## con la posizione: sulla mappa si vedono sempre.
func _board() -> Dictionary:
	var top := []
	var who := []
	var bots := 0
	for stage: int in sims:
		var w: SimWorld = sims[stage]
		if w.players > 0:
			for row: Dictionary in w.leaderboard():
				row["st"] = stage
				top.append(row)
			bots += w.souls.bots.size()
	top.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.m > b.m)
	for s: Session in sessions.values():
		if s.creature:
			var p := s.creature.pos()
			who.append({"i": s.creature.id, "n": s.display, "m": floorf(_sim(s).shown(s.creature)), "st": s.stage, "x": roundi(p.x), "y": roundi(p.y), "up": s.creature.alive})
	return {"top": top.slice(0, 8), "n": who.size(), "bots": bots, "who": who}


## Posto nella classifica unica.
func _place(s: Session) -> int:
	if s.creature == null:
		return 0
	var mine := _sim(s).shown(s.creature)
	var rank := 1
	for w: SimWorld in sims.values():
		if w.players > 0:
			rank += w.above(mine / w.world.scale, s.creature)
	return rank


## Chi vive già negli stadi successivi: da qui si vede solo sullo sfondo, enorme. Si manda l'aspetto quando cambia qualcosa.
func _show_above(s: Session) -> void:
	var list := []
	var key := str(s.stage)
	for o: Session in sessions.values():
		if o != s and o.stage > s.stage and o.creature and o.creature.alive:
			key += "|%d.%d" % [o.creature.id, o.creature.bp_version]
			list.append({"n": o.display, "st": o.stage, "b": o.blueprint})
	if key != s.above:
		s.above = key
		_event(s, {"t": "above", "list": list.slice(0, 6)})


# --- richieste tra giocatori ----------------------------------------------------------

func _by_creature(id: int, stage: int) -> Session:
	for o: Session in sessions.values():
		if o.creature and o.creature.id == id and (stage < 0 or o.stage == stage):
			return o
	return null


## Amicizia o party chiesti durante la partita: chi li riceve vede un avviso e risponde senza fermarsi.
func _ask(s: Session, msg: Dictionary) -> void:
	var kind := str(msg.get("k", ""))
	var to := _by_creature(roundi(_num(msg, "id", 0)), roundi(_num(msg, "st", -1)))
	if to == null or to == s or kind not in ["friend", "party"] or config.get("mode", "") != "friends":
		return
	var key := "%s:%s" % [kind, s.account]
	if _clock < float(to.asked.get(key, {}).get("again", -1.0)):
		_event(s, {"t": "answer", "k": kind, "n": to.display, "yes": false, "why": "wait"})
		return
	if kind == "party" and s.party != "" and (s.party == to.party or _crew(s.party) >= int(Catalog.num("party/max_members"))):
		_event(s, {"t": "answer", "k": kind, "n": to.display, "yes": false, "why": "full" if s.party != to.party else "already"})
		return
	to.asked[key] = {"until": _clock + 45.0, "again": _clock + 20.0}
	_event(to, {"t": "ask", "k": kind, "id": s.creature.id if s.creature else 0, "st": s.stage, "n": s.display, "code": _code(msg)})


func _answer(s: Session, msg: Dictionary) -> void:
	var kind := str(msg.get("k", ""))
	var to := _by_creature(roundi(_num(msg, "id", 0)), -1)
	for o: Session in sessions.values():      # chi ha chiesto può essere rinato o aver cambiato mondo nel frattempo
		if o.display == str(msg.get("n", "")) and s.asked.has("%s:%s" % [kind, o.account]):
			to = o
	if to == null or to == s:
		return
	var key := "%s:%s" % [kind, to.account]
	if _clock > float(s.asked.get(key, {}).get("until", -1.0)):
		return
	var yes: bool = msg.get("yes", false) is bool and msg.get("yes", false)
	s.asked[key].until = -1.0
	if yes and kind == "party":
		yes = _team_up(to, s)
	_event(to, {"t": "answer", "k": kind, "n": s.display, "yes": yes, "why": str(msg.get("why", "")).left(12), "code": _code(msg)})


static func _code(msg: Dictionary) -> String:
	var c := str(msg.get("code", "")).left(12)
	return c if c.is_valid_identifier() or c.is_valid_int() or c.replace("-", "").is_valid_hex_number() else FriendsRoom.clean_code(c)


func _crew(party: String) -> int:
	return (sessions.values() + _grace).filter(func(o: Session) -> bool: return o.party == party).size()


## Chi ha chiesto apre il party, o fa entrare l'altro nel proprio.
func _team_up(a: Session, b: Session) -> bool:
	if a.party == "":
		a.party = "t" + Crypto.new().generate_random_bytes(6).hex_encode()
	if _crew(a.party) >= int(Catalog.num("party/max_members")):
		return false
	_set_party(b, a.party)
	_set_party(a, a.party)
	return true


func _set_party(s: Session, party: String) -> void:
	var old := s.party
	s.party = party
	if s.creature:
		s.creature.party = party
		for o: Session in sessions.values():      # chi mi vede deve sapere se ora sono un compagno
			o.known.erase(s.creature.id)
	s.known.clear()
	_event(s, {"t": "team", "id": party})
	if old != "" and old != party:
		var left: Array = sessions.values().filter(func(o: Session) -> bool: return o.party == old)
		if left.size() == 1:
			_set_party(left[0], "")
	if party == "":
		transport.send(s.peer, Protocol.pack_json(Protocol.PARTY, []), true)


func _send_parties() -> void:
	var groups := {}
	for s: Session in sessions.values() + _grace:
		if s.party != "":
			if not groups.has(s.party):
				groups[s.party] = []
			groups[s.party].append(s)
	for party: String in groups:
		var list := []
		for s: Session in groups[party]:
			var c := s.creature
			if c:
				var sim := _sim(s)
				list.append({"a": s.account, "id": c.id, "n": s.display, "h": snappedf(clampf(c.health / c.stats.max_health(c.mass), 0, 1), 0.01), "e": snappedf(c.energy / c.stats.max_energy(), 0.01),
					"m": roundi(sim.shown(c)), "st": s.stage, "x": roundi(c.pos().x), "y": roundi(c.pos().y),
					"s": "away" if s.phase == Session.Phase.GRACE else ("dead" if not c.alive else ("evolving" if c.docked else ("fighting" if sim.time - c.last_combat < 4.0 else "ok")))})
		var data := Protocol.pack_json(Protocol.PARTY, list)
		for s: Session in groups[party]:
			if s.phase != Session.Phase.GRACE:
				transport.send(s.peer, data, true)


## Metriche pubbliche per health check e strumenti di debug.
func metrics() -> Dictionary:
	var creatures := 0
	var food := 0
	var ai := 0
	for w: SimWorld in sims.values():
		creatures += w.creatures.size()
		food += w.foods.count
		ai += w.ai_time_us
	return {"match": match_id, "players": sessions.size(), "grace": _grace.size(), "worlds": sims.size(), "creatures": creatures, "food": food, "tick_ms": snappedf(stats.tick_ms, 0.01),
		"tick_max_ms": snappedf(stats.tick_max_ms, 0.01), "snap_ms": snappedf(stats.snap_ms, 0.01), "ai_ms": ai / 1000.0, "ticks": stats.ticks, "bytes_in": transport.bytes_in, "bytes_out": transport.bytes_out,
		"rejected": stats.rejected, "suspicious": stats.suspicious, "uptime": roundi(_clock), "draining": draining}
