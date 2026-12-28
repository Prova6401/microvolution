class_name GameClient
extends Node
## Client di gioco: handshake, input, predizione del proprio organismo, riconciliazione
## e interpolazione delle entità remote. Nessun rendering: la vista legge da qui.

signal welcomed(info: Dictionary)
signal rejected(error: String)
signal connection_lost
signal reconnecting
signal creature_known(id: int)
signal creature_gone(id: int)
signal food_added(id: int)
signal food_removed(id: int, eater: int)
signal game_event(e: Dictionary)
signal board_changed(data: Dictionary)
signal party_changed(list: Array)

enum Phase { IDLE, CONNECTING, HANDSHAKE, PLAYING, DEAD, RECONNECTING }

class Entity:
	var id := 0
	var name := ""
	var kind := 0
	var level := 1
	var mate := false
	var blueprint: Dictionary = {}
	var stats: CreatureStats
	var folk := ""                    ## animale vero a cui appartiene o somiglia (vedi Species)
	var genes := PackedStringArray()  ## caratteri genetici attivi in questo mondo
	var version := -1
	var seen := 0.0
	var samples: Array[Array] = []    ## [tempo, pos, angolo, velocità]
	var pos := Vector2.ZERO
	var angle := 0.0
	var speed := 0.0
	var mass := 10.0
	var health := 1.0
	var flags := 0
	var boosts := 0                   ## potenziamenti attivi e segni particolari (SimCreature.boost_bits)
	var signs := 0                    ## effetti dei caratteri che si vedono (Biology.Sign)

var phase := Phase.IDLE
var world: WorldDef
var stage := 0                       ## stadio del mondo: 0 goccia, 1 acque basse, 2 mare
var path := Passage.empty()          ## cammino verso il mondo successivo (vedi Passage); "v": luoghi già visitati
var morph := -1                      ## metamorfosi in attesa del nuovo corpo: stadio di arrivo, -1 = nessuna
var my_id := 0
var my_agility := 1.0                 ## prontezza nel girare data dal momento (vedi Biology)
var bio := {}                          ## condizioni che accendono i propri caratteri, dal server
var borrowed := 0                    ## quante volte si è dovuta usare la geometria di chi ospita
var _greeting := {}                  ## benvenuto in attesa della geometria esatta
var _exact: WorldDef
var _next_world: WorldDef.Job        ## mondo della metamorfosi, generato mentre la creatura si gonfia
var entities := {}                   ## id -> Entity
var food_pos := {}                   ## id -> Vector2
var food_type := {}
var food_value := {}
var board := {}
var party: Array = []
var events := {}                     ## id -> info evento attivo
var persistent := false
var decorate := Callable()               ## completa le richieste prima dell'invio
var max_retries := 4
var patience := 5.0                    ## secondi di silenzio prima di considerare caduto il collegamento
var mode := ""
var ping_ms := 0.0
var snapshots := 0
var corrections := 0.0
var bytes_in_rate := 0.0

# Stato proprio.
var me := Motion.State.new()
var my_stats: CreatureStats
var my_mass := 10.0
var my_health := 1.0
var my_energy := 100.0
var my_dna := 0.0
var my_xp := 0.0
var my_speed_mult := 1.0
var above: Array = []                 ## giocatori degli stadi successivi, da mostrare sullo sfondo: {n, st, b}
var team := ""                        ## party formato in partita
var boosts := {}                      ## miei potenziamenti attivi -> istante in cui finiscono
var my_cooldowns := [0.0, 0.0, 0.0, 0.0]
var render_pos := Vector2.ZERO
var render_angle := 0.0

# Input impostato dalla vista.
var input_dir := Vector2.ZERO
var input_sprint := false
var frozen := false

var _transport: Transport
var _url := ""
var _hello := {}
var _token := ""
var _dt := 0.05
var _acc := 0.0
var _seq := 0
var _pending: Array[Array] = []       ## [seq, dir, flag]
var _action_flags := 0
var input_attack := false:             ## tasto di attacco tenuto premuto; anche il tocco più breve conta
	set(v):
		_tap = _tap or (v and not input_attack)
		input_attack = v
var _tap := false
var _pressed := false                   ## il tasto era premuto nell'ultimo comando mandato
var _trigger := Strikes.Trigger.new()
var _strike_at := 0.0                  ## da quando si può colpire di nuovo
var _strike_rest := 0.5
var _combo := 0
var _combo_time := -100.0
var _echo := 0                         ## colpi propri già mostrati, di cui il server deve ancora dare conferma
var _history := {}
var _last_snap := Protocol.NO_BASE
var _time_offset := -INF
var _err := Vector2.ZERO
var _err_angle := 0.0
var _food_cells := {}
var _heartbeat := 0.0
var _since_recv := 0.0
var _connect_timer := 0.0
var _retries := 0
var _last_bytes := 0
var _rate_timer := 0.0


func start_local(transport: Transport, hello: Dictionary) -> void:
	_transport = transport
	_hello = hello
	_hello["v"] = Protocol.VERSION
	phase = Phase.CONNECTING


func start_url(url: String, hello: Dictionary, lag: Dictionary = {}) -> bool:
	_url = url
	_hello = hello
	_hello["v"] = Protocol.VERSION
	_connect_timer = 0.0
	var t: Transport = TransportPeer.connect_url(url)
	if t == null:
		rejected.emit("ERR_CONNECT")
		return false
	_transport = t if lag.is_empty() else TransportLag.new(t, lag.get("latency", 0), lag.get("jitter", 0), lag.get("loss", 0))
	phase = Phase.CONNECTING
	return true


## Usa un canale già aperto (partite tra amici). url serve per la riconnessione.
func start_transport(transport: Transport, url: String, hello: Dictionary) -> void:
	_url = url
	start_local(transport, hello)


func stop() -> void:
	if _transport and phase in [Phase.PLAYING, Phase.DEAD]:
		request({"r": "leave"})
		_transport.poll()
	if _transport:
		_transport.close()
	_transport = null
	phase = Phase.IDLE


func request(msg: Dictionary) -> void:
	if decorate.is_valid():
		decorate.call(msg)
	if _transport:
		_transport.send(1, Protocol.pack_json(Protocol.REQ, msg), true)


## Il tasto di attacco nel prossimo comando. Rilasciato e premuto di nuovo tra due comandi: prima si manda il rilascio,
## altrimenti i colpi veloci si fondono in una pressione lunga.
func next_press(frozen: bool) -> bool:
	var again := _tap and _pressed and not frozen
	_pressed = (input_attack or _tap) and not frozen and not again
	_tap = again
	return _pressed


## Un colpo semplice. Per caricare quello potente si tiene input_attack a true.
func attack() -> void:
	_tap = true


## Quanto è carico il colpo potente, da 0 a 1.
func charge() -> float:
	return _trigger.level(server_time())


## Tempo che manca al prossimo colpo, da 0 (pronto) a 1.
func attack_rest() -> float:
	return clampf((_strike_at - server_time()) / maxf(_strike_rest, 0.1), 0.0, 1.0)


func ability(slot: int) -> void:
	if slot >= 0 and slot < 3:
		_action_flags |= Protocol.IN_ABILITY << slot


## Massa come la vede il giocatore: prosegue da uno stadio all'altro.
func shown_mass() -> float:
	return my_mass * (world.scale if world else 1.0)


func server_time() -> float:
	return Time.get_ticks_msec() * 0.001 + _time_offset if _time_offset > -INF else 0.0


func _process(delta: float) -> void:
	if _transport == null:
		return
	_transport.poll()
	var packets := _transport.inbox.duplicate()
	_transport.inbox.clear()
	_since_recv += delta
	for packet in packets:
		_since_recv = 0.0
		_receive(packet[1])
		if _transport == null:
			return
	_connection(delta)
	if _transport == null or world == null:
		return
	if phase == Phase.PLAYING:
		_acc = minf(_acc + delta, 0.25)
		while _acc >= _dt:
			_acc -= _dt
			_input_tick()
		_render_self(delta)
	elif phase == Phase.DEAD:
		_acc += delta
		if _acc >= _dt * 2.0:
			_acc = 0.0
			_send_inputs()
	_interpolate()
	_rate_timer += delta
	if _rate_timer >= 1.0:
		bytes_in_rate = (_transport.bytes_in - _last_bytes) / _rate_timer
		_last_bytes = _transport.bytes_in
		_rate_timer = 0.0


func _connection(delta: float) -> void:
	var st := _transport.status()
	if phase == Phase.CONNECTING or phase == Phase.RECONNECTING:
		_connect_timer += delta
		if st == 1 and not _hello.get("_sent", false):
			var msg := _hello.duplicate()
			msg.erase("_sent")
			if _token != "":
				msg["resume"] = _token
			_hello["_sent"] = true
			_transport.send(1, Protocol.pack_json(Protocol.HELLO, msg), true)
		elif st == 2 or _connect_timer > (6.0 if phase == Phase.CONNECTING else patience):
			_retry()
		return
	if st == 2 or (_since_recv > patience and _url != ""):
		_begin_reconnect()
		return
	_heartbeat += delta
	if _heartbeat >= Catalog.num("net/heartbeat_s"):
		_heartbeat = 0.0
		var b := PackedByteArray([Protocol.PING])
		b.resize(9)
		b.encode_u32(1, Time.get_ticks_msec() & 0xFFFFFFFF)
		b.encode_u32(5, int(ping_ms))
		_transport.send(1, b, false)


func _begin_reconnect() -> void:
	if _url == "" or _token == "":
		_transport = null
		phase = Phase.IDLE
		connection_lost.emit()
		return
	reconnecting.emit()
	_retries = 0
	_reopen()


func _reopen() -> void:
	_transport.close()
	_hello.erase("_sent")
	_since_recv = 0.0
	_connect_timer = 0.0
	_transport = TransportRelay.join(_url.substr(8)) if _url.begins_with("relay://") else TransportPeer.connect_url(_url)
	phase = Phase.RECONNECTING
	if _transport == null:
		phase = Phase.IDLE
		connection_lost.emit()


func _retry() -> void:
	_retries += 1
	if phase == Phase.CONNECTING or _retries > max_retries:
		_transport.close()
		_transport = null
		var first := phase == Phase.CONNECTING
		phase = Phase.IDLE
		if first:
			rejected.emit("ERR_CONNECT")
		else:
			connection_lost.emit()
		return
	_reopen()


## Solo test: interrompe il canale senza avvisare il server.
func debug_drop() -> void:
	_transport.close()


# --- ricezione ------------------------------------------------------------------

func _receive(data: PackedByteArray) -> void:
	if data.is_empty():
		return
	match data[0]:
		Protocol.WELCOME: _on_welcome(Protocol.unpack_json(data))
		Protocol.SNAP: _on_snapshot(data)
		Protocol.GEOMETRY: _on_geometry(data)
		Protocol.INFO: _on_info(Protocol.unpack_json(data))
		Protocol.FOOD: _on_food(data)
		Protocol.EVENT:
			for e: Dictionary in Protocol.unpack_json(data):
				_on_event(e)
		Protocol.PONG:
			var rtt := float((Time.get_ticks_msec() - data.decode_u32(1)) & 0xFFFFFFFF)
			ping_ms = rtt if ping_ms == 0.0 else lerpf(ping_ms, rtt, 0.25)
		Protocol.BOARD:
			var b: Variant = Protocol.unpack_json(data)
			board = b if b is Dictionary else {}
			board_changed.emit(board)
		Protocol.PARTY:
			party = Protocol.unpack_json(data)
			party_changed.emit(party)
		Protocol.REJECT:
			var msg: Dictionary = Protocol.unpack_json(data)
			_token = ""
			_transport.close()
			_transport = null
			phase = Phase.IDLE
			rejected.emit(str(msg.get("error", "ERR_CONNECT")))


## Le persone nella partita: tutte se ospita un giocatore, quelle in classifica su un server dedicato.
func people() -> Array:
	var list: Variant = board.get("who", [])
	if list is not Array or list.is_empty():
		list = (board.get("top", []) as Array).filter(func(r: Variant) -> bool: return r is Dictionary and not r.get("b", true))
	return list.filter(func(r: Variant) -> bool: return r is Dictionary and r.has("i") and r.has("n") and r.has("m"))


## Nelle partite tra giocatori chi ospita è uno sconosciuto: un mondo impossibile non deve bloccare il gioco.
static func _world_ok(w: Dictionary) -> bool:
	var numbers := ["seed", "radius", "stage"].all(func(k: String) -> bool: return (w.get(k) is float or w.get(k) is int) and is_finite(w[k]))
	return numbers and Catalog.biomes.has(w.get("biome")) and w.radius >= 500.0 and w.radius <= 130000.0 and w.stage >= 0 and w.stage < Catalog.stages.size()


func _on_welcome(raw: Variant) -> void:
	var w: Dictionary = raw if raw is Dictionary else {}
	if not _world_ok(w) or w.get("token") is not String or w.get("events") is not Array or float(w.get("tick", 0)) < 5.0 or float(w.get("tick", 0)) > 60.0:
		_token = ""
		_transport.close()
		_transport = null
		phase = Phase.IDLE
		rejected.emit("ERR_CONNECT")
		return
	_dt = 1.0 / float(w.tick)
	my_id = int(w.id)
	_token = w.token
	persistent = w.persistent
	mode = w.mode
	team = Protocol.team_id(w.get("party"))      # anche dopo una riconnessione o un cambio di host
	stage = int(w.get("stage", 0))
	if world == null or world.seed_value != int(w.seed) or world.stage != stage or world.main_biome != w.biome or absf(world.radius - float(w.radius)) > 0.5:
		if _next_world and _next_world.key == [int(w.seed), str(w.biome), roundi(float(w.radius)), stage]:
			world = _next_world.take()
		else:
			world = WorldDef.generate(int(w.seed), w.biome, float(w.radius), stage)
		_next_world = null
	if int(w.get("sig", world.signature)) != world.signature and _exact == null:
		# Calcolato diverso (altro processore, altra piattaforma): chi ospita manda il suo, e si riparte da qui.
		_greeting = w
		phase = Phase.HANDSHAKE
		request({"r": "geometry"})
		return
	if _exact:
		world = _exact
		_exact = null
		borrowed += 1
	path = Passage.clean(w.get("path"))
	morph = clampi(int(w.get("morph", -1)), -1, Catalog.stages.size() - 1)
	if w.resumed:
		_seq = int(w.seq)
	for id: int in entities.keys():
		creature_gone.emit(id)
	entities.clear()
	for id: int in food_pos.keys():
		food_removed.emit(id, 0)
	food_pos.clear()
	food_type.clear()
	food_value.clear()
	_food_cells.clear()
	_history.clear()
	_last_snap = Protocol.NO_BASE
	_pending.clear()
	_time_offset = float(w.time) - Time.get_ticks_msec() * 0.001
	events.clear()
	for e: Dictionary in w.events:
		events[int(e.id)] = e
		_flow(e, true)
	boosts.clear()
	bio = {}
	my_agility = 1.0
	phase = Phase.PLAYING if w.alive else Phase.DEAD
	_infos.clear()
	_trigger = Strikes.Trigger.new()
	_echo = 0
	_strike_at = 0.0
	_err = Vector2.ZERO
	_err_angle = 0.0
	welcomed.emit(w)


func _on_geometry(data: PackedByteArray) -> void:
	if _greeting.is_empty() or world == null:
		return
	var w := _greeting
	_greeting = {}
	_exact = world.with_geometry(data.slice(2))
	if _exact == null:
		push_warning("Geometria di chi ospita non valida: si tiene quella calcolata qui")
		_exact = world
	_on_welcome(w)


func _on_snapshot(data: PackedByteArray) -> void:
	if world == null or phase == Phase.CONNECTING or phase == Phase.HANDSHAKE or phase == Phase.RECONNECTING:
		return     # gli snapshot non affidabili possono precedere il messaggio di benvenuto
	var snap := SnapshotCodec.decode(data, _history)
	if snap.is_empty():
		_last_snap = Protocol.NO_BASE     # base persa: chiedi uno snapshot completo
		return
	var seq: int = snap.seq
	if _last_snap != Protocol.NO_BASE and ((seq - _last_snap + 0xFFFF) % 0xFFFF) > 0x7FFF:
		return
	_last_snap = seq
	_history[seq] = snap.state
	if _history.size() > 60:
		for old: int in _history.keys():
			if ((seq - old + 0xFFFF) % 0xFFFF) > 45:
				_history.erase(old)
	snapshots += 1
	var offset: float = snap.time - Time.get_ticks_msec() * 0.001
	_time_offset = offset if absf(offset - _time_offset) > 0.5 else lerpf(_time_offset, offset, 0.06)

	var state: Dictionary = snap.state
	var faceless := []      # in vista ma senza aspetto: senza rimedio resterebbero invisibili
	for id: int in entities.keys():
		if not state.has(id):
			entities.erase(id)
			creature_gone.emit(id)
	for id: int in state:
		var q: PackedInt32Array = state[id]
		var e: Entity = entities.get(id)
		if e == null:
			e = Entity.new()
			e.id = id
			entities[id] = e
			e.seen = snap.time
		if e.version != q[7]:
			if _infos.has(id) and int(_infos[id].v) == q[7]:
				_apply_info(e, _infos[id])
			elif e.version < 0 and snap.time - e.seen > 0.6:
				faceless.append(id)
		var p := Protocol.dequantize_pos(q)
		e.samples.append([snap.time, p, q[2] / 256.0 * TAU, q[3] / 0.35])
		if e.samples.size() > 12:
			e.samples.pop_front()
		e.mass = Protocol.dequantize_mass(q[4])
		e.health = q[5] / 255.0
		e.flags = q[6]
		e.boosts = q[8] & 0xff
		e.signs = q[8] >> 8
	if not faceless.is_empty() and absf(snap.time - _asked) > 0.5:
		_asked = snap.time
		request({"r": "info", "ids": faceless.slice(0, 32)})
	if snap.self.size() > 0:
		_reconcile(snap.self, snap.ack)


var _infos := {}                      ## id -> aspetto ricevuto: chi esce dalla vista e poi torna si riconosce subito
var _asked := 0.0


func _on_info(d: Dictionary) -> void:
	var id := int(d.id)
	_infos.erase(id)      # chi arriva va in fondo: si dimenticano i più vecchi
	_infos[id] = d
	if _infos.size() > 600:
		_infos.erase(_infos.keys()[0])
	var e: Entity = entities.get(id)
	if e:
		_apply_info(e, d)


func _apply_info(e: Entity, d: Dictionary) -> void:
	e.name = Blueprint.clean_name(str(d.n))
	e.kind = int(d.k)
	e.level = int(d.l)
	e.mate = d.p
	e.blueprint = Blueprint.sanitize(d.b)
	e.folk = str(d.get("s", ""))
	if not Species.has(e.folk):
		e.folk = ""
	e.stats = StatsCalculator.compute(e.blueprint)
	e.stats.grade = world.scale if world else 1.0
	Upgrades.apply(e.stats, Upgrades.clean(d.get("u"), int(Catalog.balance.progression.max_level)) if e.kind == SimCreature.Kind.PLAYER else Upgrades.wild(stage), e.kind as SimCreature.Kind)
	e.genes = Genetics.unpack(d.get("g"), str(e.blueprint.diet))
	Genetics.apply(e.stats, e.genes, stage)
	e.version = int(d.v)
	if e.id == my_id:
		my_stats = e.stats
	creature_known.emit(e.id)


func _on_event(e: Dictionary) -> void:
	match e.t:
		"fx":
			if str(e.get("k", "")) == "bite" and int(e.get("id", 0)) == my_id:
				_combo = int(e.get("n", 0))
				if _echo > 0:
					_echo -= 1
					return      # già visto quando è partito
		"ascend_begin":
			if e.get("w") is Dictionary and _world_ok(e.w):
				_next_world = WorldDef.Job.new(int(e.w.seed), str(e.w.biome), float(e.w.radius), int(e.w.stage))
		"path":
			if int(e.id) == my_id:
				path = Passage.clean(e.path)
		"bio":
			if int(e.id) == my_id:
				bio = e
				my_agility = clampf(float(e.get("ag", 1.0)), 0.5, 1.5)
		"morph":
			morph = clampi(int(e.get("to", 1)), 1, Catalog.stages.size() - 1)
		"event":
			if e.on:
				events[int(e.e.id)] = e.e
			else:
				events.erase(int(e.e.id))
			_flow(e.e, e.on)
		"game":      # punteggio e classifica del minigioco vicino; il pesce d'oro intanto si sposta
			if events.has(int(e.get("e", 0))):
				var g: Dictionary = events[int(e.e)]
				g["game"] = e
				g["x"] = float(e.get("x", g.x))
				g["y"] = float(e.get("y", g.y))
				g["_until"] = server_time() + float(e.get("left", 0.0))
		"boost":
			if int(e.id) == my_id and float(e.s) > 0.0:
				boosts[str(e.k)] = server_time() + float(e.s)
		"above":
			above = _clean_above(e.get("list"))
		"team":
			team = str(e.get("id", "")).left(16)
		"dead":
			phase = Phase.DEAD
			boosts.clear()
			_pending.clear()
		"respawned":
			my_id = int(e.id)
			phase = Phase.PLAYING
			bio = {}
			my_agility = 1.0
			_trigger = Strikes.Trigger.new()
			_echo = 0
			_strike_at = 0.0
			_pending.clear()
			_err = Vector2.ZERO
			if entities.has(my_id) and entities[my_id].stats:
				my_stats = entities[my_id].stats
	game_event.emit(e)


static func _clean_above(raw: Variant) -> Array:
	var out := []
	for r: Variant in raw if raw is Array else []:
		if r is Dictionary and r.get("b") is Dictionary and out.size() < 6:
			var bp := Blueprint.sanitize(r.b)
			out.append({"n": Blueprint.clean_name(str(r.get("n", ""))), "st": clampi(int(r.get("st", 0)), 0, Catalog.stages.size() - 1) if r.get("st") is float or r.get("st") is int else 0, "b": bp})
	return out


## Correnti e vortici spingono anche la previsione locale, altrimenti la creatura tremerebbe.
## Una prova da superare (minigioco o guardiano), non un tesoro o un fenomeno del mare.
static func is_challenge(e: Dictionary) -> bool:
	return str(e.get("type", "")) == "predator" or Catalog.events.types.get(str(e.get("type", "")), {}).get("game", false)


## Un mio simile: stessa stirpe, o lo stesso animale. Come SimWorld.akin: tra giocatori non vale.
func kin(e: Entity) -> bool:
	var me: Entity = entities.get(my_id)
	if me == null or e == me or e.kind == SimCreature.Kind.PLAYER or e.blueprint.is_empty() or me.blueprint.is_empty():
		return false
	return str(e.blueprint.line) == str(me.blueprint.line) or (e.folk != "" and e.folk == me.folk)


## Un evento cominciato e abbastanza vicino da riguardarmi.
func around_me(e: Dictionary) -> bool:
	return not e.get("zz", false) and Vector2(e.x, e.y).distance_to(render_pos) < world.view_half(my_mass) * 7.0


## Di che cosa si ha notizia: ciò che succede qui attorno e le sfide, ovunque siano. I tesori lontani si trovano solo passandoci.
func heard_of() -> Array:
	return events.values().filter(func(e: Dictionary) -> bool: return is_challenge(e) or around_me(e))


func _flow(e: Dictionary, on: bool) -> void:
	if e.get("type") in ["current", "vortex"] and not e.get("zz", false):
		world.event_spin = float(e.get("spin", 0.0)) if on else 0.0
		world.event_flow_radius = float(e.r) if on else 0.0
		world.event_flow = Vector2(e.get("fx", 0), e.get("fy", 0))
		world.event_flow_pos = Vector2(e.x, e.y)


func _on_food(data: PackedByteArray) -> void:
	var b := StreamPeerBuffer.new()
	b.data_array = data
	b.get_u8()
	for i in b.get_u16():
		var cell := Vector2i(b.get_16(), b.get_16())
		_food_cells[cell] = {}
		for k in b.get_u16():
			_read_food(b, cell)
	for i in b.get_u16():
		var cell := Vector2i(b.get_16(), b.get_16())
		for id: int in _food_cells.get(cell, {}).keys():
			_erase_food(id, 0)
		_food_cells.erase(cell)
	for i in b.get_u16():
		_read_food(b, Vector2i(b.get_16(), b.get_16()))
	for i in b.get_u16():
		var id := b.get_u16()
		_erase_food(id, b.get_u16())


func _read_food(b: StreamPeerBuffer, cell: Vector2i) -> void:
	var id := b.get_u16()
	var p := (Vector2(cell) + Vector2(b.get_u8(), b.get_u8()) / 256.0) * FoodField.CELL
	if food_pos.has(id):
		_erase_food(id, 0)
	food_pos[id] = p
	food_type[id] = b.get_u8()
	food_value[id] = b.get_u8() / 16.0
	if not _food_cells.has(cell):
		_food_cells[cell] = {}
	_food_cells[cell][id] = true
	food_added.emit(id)


func _erase_food(id: int, eater: int) -> void:
	if not food_pos.has(id):
		return
	var cell := FoodField.cell_of(food_pos[id])
	if _food_cells.has(cell):
		_food_cells[cell].erase(id)
	food_removed.emit(id, eater)
	food_pos.erase(id)
	food_type.erase(id)
	food_value.erase(id)


# --- predizione -------------------------------------------------------------------

func _input_tick() -> void:
	_seq = (_seq + 1) & 0xFFFF
	var flags := _action_flags | (Protocol.IN_SPRINT if input_sprint else 0)
	var press := next_press(frozen)
	if press:
		flags |= Protocol.IN_ATTACK
	_action_flags = 0
	# Stessa quantizzazione vista dal server, altrimenti la predizione diverge.
	var dir := Vector2.ZERO if frozen else input_dir.limit_length(1.0)
	var qx := clampi(roundi(dir.x * 127.0), -127, 127)
	var qy := clampi(roundi(dir.y * 127.0), -127, 127)
	var cmd := [_seq, Vector2(qx, qy) / 127.0, flags, qx, qy, _strike(press)]
	_pending.append(cmd)
	if _pending.size() > 60:
		_pending.pop_front()
	_send_inputs()
	if my_stats:
		_predict(me, cmd, server_time())


## Il proprio colpo parte subito, senza aspettare il giro in rete: il server fa gli stessi conti e poi conferma.
## Restituisce lo slancio in avanti.
func _strike(press: bool) -> float:
	if my_stats == null or world == null or not entities.has(my_id):
		return 0.0
	var t := server_time()
	var flags: int = entities[my_id].flags
	var power := _trigger.update(t, press, flags & SimCreature.Flag.STUN != 0)
	if power <= 0.0 or t < _strike_at or flags & (SimCreature.Flag.STUN | SimCreature.Flag.DOCKED) != 0:
		return 0.0
	var heavy := power > 1.0 and my_energy >= Strikes.cost(my_stats, true)
	if my_energy < Strikes.cost(my_stats, heavy):
		return 0.0
	_trigger.fired()
	_combo = _combo + 1 if t - _combo_time < 2.2 else 0
	_combo_time = t
	var style := Strikes.style_of(my_stats, _combo, heavy)
	_strike_rest = Strikes.rest(my_stats, style, heavy)
	_strike_at = t + _strike_rest
	_echo = mini(_echo + 1, 4)
	game_event.emit({"t": "fx", "k": "bite", "id": my_id, "x": render_pos.x, "y": render_pos.y, "s": Strikes.KINDS.find(style), "c": Strikes.How.HEAVY if heavy else 0, "n": _combo})
	return Strikes.impulse(my_stats, my_mass, world, style, heavy)


func _send_inputs() -> void:
	var n := mini(_pending.size(), 3)
	var b := PackedByteArray([Protocol.INPUT])
	b.resize(4 + n * 5)
	b.encode_u16(1, _last_snap)
	b[3] = n
	for i in n:
		var cmd: Array = _pending[_pending.size() - n + i]
		b.encode_u16(4 + i * 5, cmd[0])
		b.encode_s8(6 + i * 5, cmd[3])
		b.encode_s8(7 + i * 5, cmd[4])
		b[8 + i * 5] = cmd[2]
	_transport.send(1, b, false)


func _predict(state: Motion.State, cmd: Array, time: float) -> void:
	var sprint: bool = cmd[2] & Protocol.IN_SPRINT != 0 and my_energy > 3.0 and (cmd[1] as Vector2).length() > 0.1
	if cmd[5] > 0.0:
		state.vel += Vector2.from_angle(state.angle) * float(cmd[5])
	Motion.step(state, cmd[1], sprint, my_stats, my_mass, my_speed_mult, world, time, _dt, my_agility)


func _reconcile(s: Array, ack: int) -> void:
	my_id = s[0]
	my_mass = s[6]
	my_health = s[7]
	my_energy = s[8]
	my_dna = s[9]
	my_xp = s[10]
	my_speed_mult = s[11] / 10000.0
	my_cooldowns = s[12]
	if _echo == 0:
		_strike_at = maxf(_strike_at, server_time() + float(my_cooldowns[0]) - ping_ms * 0.001)
	var old_pos := me.pos
	var old_angle := me.angle
	me.pos = Vector2(s[1], s[2])
	me.vel = Vector2(s[3], s[4])
	me.angle = s[5]
	while not _pending.is_empty() and ((ack - _pending[0][0]) & 0xFFFF) < 0x7FFF:
		_pending.pop_front()
	if my_stats == null:
		render_pos = me.pos
		return
	var t := server_time()
	for i in _pending.size():
		_predict(me, _pending[i], t - (_pending.size() - i) * _dt)
	var diff := old_pos - me.pos
	if diff.length() < 260.0:
		corrections = lerpf(corrections, diff.length(), 0.05)
	if diff.length() > 260.0:
		_err = Vector2.ZERO
		_err_angle = 0.0
	else:
		_err += diff
		_err_angle += angle_difference(me.angle, old_angle)


## Posizione mostrata: stato previsto estrapolato di una frazione di tick, più l'errore residuo che svanisce.
func _render_self(delta: float) -> void:
	_err *= exp(-9.0 * delta)
	_err_angle *= exp(-9.0 * delta)
	if my_stats == null:
		return
	var view := me.duplicate()
	var sprint := input_sprint and my_energy > 3.0 and input_dir.length() > 0.1
	Motion.step(view, Vector2.ZERO if frozen else input_dir.limit_length(1.0), sprint, my_stats, my_mass, my_speed_mult, world, server_time(), _acc)
	render_pos = view.pos + _err
	render_angle = view.angle + _err_angle


func _interpolate() -> void:
	var t := server_time() - Catalog.num("net/interp_delay_ms") * 0.001
	for id: int in entities:
		var e: Entity = entities[id]
		if id == my_id and phase == Phase.PLAYING:
			e.pos = render_pos
			e.angle = render_angle
			e.speed = me.vel.length()
			continue
		var s := e.samples
		if s.is_empty():
			continue
		while s.size() > 2 and s[1][0] <= t:
			s.pop_front()
		if s.size() == 1 or t <= s[0][0]:
			e.pos = s[0][1]
			e.angle = s[0][2]
			e.speed = s[0][3]
		elif t < s[1][0]:
			var u: float = (t - s[0][0]) / maxf(s[1][0] - s[0][0], 0.001)
			e.pos = (s[0][1] as Vector2).lerp(s[1][1], u)
			e.angle = lerp_angle(s[0][2], s[1][2], u)
			e.speed = lerpf(s[0][3], s[1][3], u)
		else:
			# Estrapolazione breve se gli aggiornamenti tardano.
			var ahead := minf(t - s[1][0], 0.12)
			e.pos = s[1][1] + Vector2.from_angle(s[1][2]) * float(s[1][3]) * ahead
			e.angle = lerp_angle(e.angle, s[1][2], 0.3)
			e.speed = s[1][3]
