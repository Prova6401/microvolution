class_name WorldScreen
extends Control
## Schermata di gioco: collega sessione di rete, resa del mondo, comandi e interfaccia.
## Args: {play:{stage}} | {online, prefs} | {friends:{code, coop, biome}} | {offline:{...}} | {sandbox, blueprint, back} ; tutorial

const TIPS := 16                        ## consigli TIP_1…TIP_16 mostrati durante il caricamento

var client: GameClient
var controls := PlayerControls.new()
var overlay := WorldOverlay.new()
var creatures := CreatureLayer.new()
var panel_id := ""

var _args := {}
var _bg := WaterBackground.new()
var _space := Node2D.new()
var _decor: WorldDecor
var _giants := DistantGiants.new()      ## chi è più avanti di stadio, solo sullo sfondo
var _asks := AskCard.new()              ## richieste di amicizia o party ricevute
var _asked := {}                        ## richieste mandate: "tipo:nome" -> istante
var _people_key := ""
var _panel_box: GlassPanel
var _food: FoodView
var _fx: FxLayer
var _zones := {}                        ## id evento -> MeshInstance2D
var _dark := ColorRect.new()
var _hud: GameHud
var _touch: TouchControls
var _wheel := CommWheel.new()
var _debug: DebugOverlay
var _tutorial: Tutorial
var _panel_root: Control
var _loading: Control
var _loading_label: Label
var _carry := {}                        ## mondo, corpo e stato da portare in una nuova stanza
var _body_id := ""
var _seen := {}                         ## creature e persone attorno, rilette due volte al secondo
var _look_timer := 0.0
var _life := {"t": 0.0, "kills": 0, "food": 0, "top": 0.0}      ## vita in corso, contata anche da qui
var _notice: GlassPanel
var _notice_label: Label
var _sandbox_box: Control

var _cam := Vector2.ZERO
var _zoom := 1.0
var _light := -1.0                      ## luce nel punto in cui ci si trova, riletta cinque volte al secondo
var _sight := 0.5                      ## campo visivo, come parte di mezzo schermo
var _dark_now := 0.0
var _shake := 0.0
var _hurt := 0.0
var _danger := 0.0
var _last_hit := -20.0
var _news := {}                         ## ultimo passo verso il mondo successivo, da raccontare con l'avviso che arriva insieme
var _path_seen := {}                    ## quanto era già stato fatto, per riconoscere le novità
var _told_ready := false                ## in questa vita si è già detto che la taglia da sola non basta
var _keep_timer := 0.0
var _slow_tick := 0.0
var _biome := ""
var _dock_start := -1.0
var _docked := false
var _waypoint := Vector2.INF
var _respawn_creature := ""
var _death := {}
var _claimable := 0
var _ready_world := false
var _leaving := false
var _surge := ColorRect.new()           ## ondata che copre il cambio di mondo
var _swell := -1.0                      ## avanzamento della metamorfosi in secondi, -1 = nessuna
var _swell_s := 1.0
var _reveal := false
var _morph_sent := false                ## nuovo corpo inviato, si attende il mondo successivo


func _ready() -> void:
	_args = get_meta("args", {})
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.drift = 0.0
	add_child(_bg)
	add_child(_giants)
	add_child(_space)
	_dark.material = ShaderMaterial.new()
	_dark.material.shader = preload("res://assets/shaders/darkness.gdshader")
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(_dark)
	add_child(_dark)
	_surge.material = ShaderMaterial.new()
	_surge.material.shader = preload("res://assets/shaders/surge.gdshader")
	_surge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surge.visible = false
	UI.full(_surge)
	add_child(controls)
	controls.to_screen = to_screen
	controls.acted.connect(_act)
	controls.device_changed.connect(_on_device)
	NetworkManager.session_started.connect(_build)
	NetworkManager.session_failed.connect(_failed)
	NetworkManager.session_ended.connect(_ended)
	NetworkManager.progress.connect(func(text: String) -> void:
		if is_instance_valid(_loading_label):
			_loading_label.text = text)
	_start()


func _exit_tree() -> void:
	MissionRules.live.clear()
	AudioManager.set_danger(0.0)


func _start() -> void:
	_show_loading()
	if _args.has("sandbox"):
		NetworkManager.start_sandbox(_args.get("blueprint", AccountManager.active_creature().get("blueprint", {})), {"biome": _args.get("biome", "surface")})
	elif _args.has("offline"):
		NetworkManager.start_offline(_args.offline)
	elif _args.has("friends"):
		NetworkManager.start_friends(_args.friends)
	elif _args.has("play"):
		NetworkManager.start_play(_args.play)
	else:
		NetworkManager.start_online(_args.get("prefs", {}))


func rebuild() -> void:
	pass      # lingua e dimensione testo cambiano al prossimo pannello: la partita non si interrompe


func back_to_editor() -> bool:
	return _args.get("back", "") == "editor"


# --- caricamento ed errori --------------------------------------------------------------

func _show_loading() -> void:
	if _loading:
		_loading.queue_free()
	_loading = Control.new()
	UI.full(_loading)
	if _args.get("still") is Texture2D:
		_still_loading()
		return
	var c := CenterContainer.new()
	UI.full(c)
	_loading.add_child(c)
	var v := UI.vbox(UI.S4)
	var bp: Dictionary = _args.get("blueprint", AccountManager.active_creature().get("blueprint", {}))
	if not bp.is_empty():
		var d := CreatureDisplay.make(bp, Vector2(320, 190))
		d.swim = 0.8
		v.add_child(d)
	var searching: bool = _args.has("play") and NetworkManager.can_open()
	var l := UI.label("LOADING_ONLINE" if _args.has("online") else ("FR_SEARCH" if _args.has("friends") else ("PLAY_SEARCH" if searching else "LOADING_WORLD")), "heading")
	_loading_label = l
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	if SettingsManager.read("show_tips"):
		# Chi ha già un carattere genetico riceve spesso un consiglio che lo riguarda.
		var genes := AccountManager.traits_of(bp)
		var tip := UI.label("TIP_%d" % (randi() % TIPS + 1), "body", UI.MUTED, true)
		if not genes.is_empty() and randf() < 0.5:
			var one := genes[randi() % genes.size()]
			tip = GeneView.plain("%s: %s" % [Genetics.title(one), Genetics.play(one)], "body", UI.MUTED)
		tip.custom_minimum_size.x = 520
		tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(tip)
	if _args.has("friends"):
		var code := UI.label(tr("FR_ROOM_N") % str(_args.friends.code), "body", UI.ACCENT)
		code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(code)
	if _args.has("online") or _args.has("friends") or searching:
		var b := UI.button("CANCEL", "", "normal", leave)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(b)
	c.add_child(v)
	add_child(_loading)


## Cambio di host: l'ultima immagine ferma e un avviso, senza schermata di caricamento.
func _still_loading() -> void:
	var t := TextureRect.new()
	t.texture = _args.still
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.modulate = Color(0.62, 0.72, 0.78)
	UI.full(t)
	_loading.add_child(t)
	var p := UI.panel(UI.Glass.DEEP, 0, UI.CAPSULE)
	p.set_padding(Vector4(20, 12, 22, 12))
	_loading_label = UI.label("FR_HANDOVER", "body")
	p.add_child(UI.hbox(10, [UI.icon("friends", 22, UI.ACCENT), _loading_label]))
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	_loading.add_child(p)
	add_child(_loading)


## Tra giocatori la partita non finisce con chi ospita: chi resta si ritrova da solo in un'altra stanza e continua da dov'era.
func _ended(reason: String) -> void:
	if _leaving:
		return
	for way: String in ["friends", "play"]:
		if reason == "ERR_HOST_LEFT" and _args.has(way) and _ready_world:
			var next: Dictionary = _args[way].duplicate()
			for old: String in ["carry", "roster", "near", "heir", "mass", "creature", "strict", "team"]:
				next.erase(old)
			next.merge(_carry, true)
			if not NetworkManager.heir.is_empty():
				next["heir"] = NetworkManager.heir
			SceneManager.toast(tr("FR_HOST_LEFT"), "friends", UI.WARN)
			SceneManager.go("world", {way: next, "still": _still()}, true)
			return
	_failed(reason)


## Ultima immagine della partita: resta sullo schermo mentre si cambia host, al posto del caricamento.
func _still() -> Texture2D:
	if DisplayServer.get_name() == "headless":
		return null
	return ImageTexture.create_from_image(get_viewport().get_texture().get_image())


func _failed(error: String) -> void:
	if _leaving:
		return
	if error == "ERR_GENES_MISSING":      # partite in cui si entra senza passare dalla scelta: la si fa adesso, poi si riprova
		var body := AccountManager.creature(str(_args.get("blueprint", AccountManager.active_creature().get("blueprint", {})).get("id", "")))
		var to := maxi(int((body if not body.is_empty() else AccountManager.active_creature()).get("blueprint", {}).get("era", 0)), int((_args.get("play", _args.get("friends", _args.get("offline", {}))) as Dictionary).get("stage", 0)))
		if to > 0 and not AccountManager.missing_traits(to).is_empty():
			SceneManager.go("genes", {"stage": to, "then": _args})
			return
	controls.enabled = false
	if _loading:
		_loading.queue_free()
		_loading = null
	var v := UI.vbox(UI.S4, [UI.icon("offline", 54, UI.WARN), UI.label("SESSION_FAILED", "title"), UI.label(tr(error), "body", UI.MUTED, true)])
	(v.get_child(1) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	(v.get_child(2) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.custom_minimum_size.x = 420
	v.add_child(UI.button("RETRY", "reset", "primary", func() -> void: SceneManager.go("world", _args)))
	v.add_child(UI.button("MENU", "home", "normal", leave))
	_open("error", v, 480, false)


# --- costruzione ------------------------------------------------------------------------

func _build() -> void:
	client = NetworkManager.client
	controls.client = client
	if NetworkManager.server_info.get("solo", "") != "":
		SceneManager.toast(tr("PLAY_SOLO"), "offline", UI.WARN)
	if LocalNet.blocked:
		SceneManager.toast(tr("NET_LAN_BLOCKED"), "offline", UI.WARN)
	elif int(NetworkManager.server_info.get("missed", 0)) > 0:
		SceneManager.toast(tr("PLAY_MISSED"), "offline", UI.WARN)
	_food = FoodView.new()
	_space.add_child(_food)
	creatures.setup(client)
	controls.layer = creatures
	_giants.client = client
	_space.add_child(creatures)
	_fx = FxLayer.new()
	_space.add_child(_fx)
	_build_scenery()
	overlay.client = client
	overlay.layer = creatures
	overlay.to_screen = to_screen
	overlay.giants = _giants
	add_child(overlay)
	var touch := SettingsManager.uses_touch()
	_touch = TouchControls.new()
	_touch.client = client
	_touch.visible = touch
	_touch.acted.connect(_act)
	add_child(_touch)
	controls.touch = _touch
	_touch.blocked = _covered
	_hud = GameHud.new()
	_hud.action.connect(_act)
	add_child(_hud)
	add_child(_surge)
	move_child(_surge, _hud.get_index())
	_hud.setup(client, creatures, overlay, touch)
	_hook_abilities()
	if client.mode == "sandbox" and not UI.touch():
		_sandbox_box = WorldPanels.sandbox(client)
		_hud.add_child(_sandbox_box)
		_sandbox_box.position = Vector2(20, 218)
	_debug = DebugOverlay.new()
	_debug.client = client
	_debug.layer = creatures
	_debug.visible = false
	add_child(_debug)
	_wheel.stick = func() -> Vector2: return controls.stick()
	_wheel.chosen.connect(_send_ping)
	add_child(_wheel)
	_notice = UI.panel(UI.Glass.DEEP, 0, UI.CAPSULE)
	_notice.set_padding(Vector4(18, 9, 20, 9))
	_notice_label = UI.label("RECONNECTING", "body", UI.WARN)
	_notice.add_child(UI.hbox(8, [UI.icon("signal", 20, UI.WARN), _notice_label]))
	_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notice.visible = false
	add_child(_notice)
	add_child(_asks)
	_asks.answered.connect(_reply)
	client.board_changed.connect(func(_b: Dictionary) -> void: _refresh_people())
	client.party_changed.connect(func(_l: Array) -> void: _refresh_people())

	for id: int in client.food_pos:
		_food.add(id, client.food_pos[id], client.food_type[id])
	for id: int in client.entities:
		if client.entities[id].version >= 0:
			creatures._known(id)
	client.food_added.connect(func(id: int) -> void: _food.add(id, client.food_pos[id], client.food_type[id]))
	client.food_removed.connect(_on_food_removed)
	client.game_event.connect(_on_event)
	client.reconnecting.connect(func() -> void: _notice.visible = true)
	client.welcomed.connect(func(w: Dictionary) -> void:
		_notice.visible = false
		if w.get("ascended", false):
			_enter_stage())
	AudioManager.music("explore")
	_claimable = _done_missions()
	_ready_world = true
	if client.morph >= 0:
		_begin_swell(0.5)      # metamorfosi lasciata a metà: si riprende dall'editor
	get_tree().create_timer(6.0).timeout.connect(func() -> void:
		if is_inside_tree() and client:
			_hint_genes())
	if _args.get("tutorial", false):
		_tutorial = Tutorial.new()
		add_child(_tutorial)
		_tutorial.setup(self, _hud.center)


func _hook_abilities() -> void:
	_hud.abilities.used.connect(func(i: int) -> void:
		if i < 0:
			client.attack()
		else:
			client.ability(i))


## Punto occupato da un pulsante o da un avviso: lì il dito non muove la creatura.
func _covered(p: Vector2) -> bool:
	return _hud.covers(p) or _asks.covers(p) or (_tutorial != null and is_instance_valid(_tutorial) and _tutorial.covers(p))


## Fondale, mappa ed eventi del mondo corrente. Richiamata a ogni cambio di stadio.
func _build_scenery() -> void:
	if _decor:
		for n: Node in [_decor.far, _decor.front, _decor]:
			n.queue_free()
	_zones.clear()
	_bg.world_radius = client.world.radius
	_decor = WorldDecor.new()
	add_child(_decor.far)
	move_child(_decor.far, _space.get_index())
	_space.add_child(_decor)
	_space.move_child(_decor, 0)
	_space.add_child(_decor.front)
	_decor.build(client.world)
	WorldMap.prepare(client.world)
	AudioManager.warm(client.world)
	for id: int in client.events:
		_add_zone(client.events[id])


# --- metamorfosi --------------------------------------------------------------------------

func _begin_swell(seconds: float) -> void:
	if panel_id != "" and panel_id != "error":
		close_panel()
	_dock_start = -1.0
	_swell = 0.0
	_swell_s = maxf(seconds, 0.5)
	_reveal = false
	_morph_sent = false
	_surge.visible = true
	_surge.material.set_shader_parameter("open_", 0.0)
	_surge.material.set_shader_parameter("plain", UI.reduced_motion())
	AudioManager.sfx("ascend")
	controls.vibrate(0.5, _swell_s)
	var to := str(Catalog.stage(client.stage + 1).id).to_upper()
	_hud.banner(tr("ASCEND_TO_" + to), tr("ASCEND_TO_%s_D" % to), UI.ACCENT_2)


## Il server ci ha già spostati nel mondo successivo: si ricostruisce tutto sotto l'ondata.
func _enter_stage() -> void:
	if _swell < 0.0:
		_begin_swell(0.5)
	AccountManager.keep_size(client.stage - 1, 0.0, true)      # quel mondo è finito: chi ci torna ricomincia
	_path_seen = {}
	_told_ready = false
	_swell = _swell_s
	_paint_surge(1.0, 0.0)
	_waypoint = Vector2.INF
	_hud.map.waypoint = Vector2.INF
	overlay.guides.clear()
	_docked = false
	_build_scenery()
	await _await_body()
	if not is_inside_tree() or client == null:
		return
	_zoom = _target_zoom() * 1.18      # stessa taglia di prima sullo schermo: cambia il mondo, non la creatura
	_decor.stream(_cam, size * 0.5 / _target_zoom(), true)
	_biome = ""
	_bg.set_biomes(client.world.biome_blend(_cam), true)
	_set_biome(client.world.biome_at(client.render_pos), false)
	_reveal = true
	_swell = _swell_s
	if panel_id == "" and not _leaving:
		controls.enabled = client.phase == GameClient.Phase.PLAYING      # spenti dall'editor della metamorfosi
	var here := str(Catalog.stage(client.stage).id).to_upper()
	_hud.banner(tr("ASCEND_%s" % here), tr("ASCEND_%s_D" % here), UI.ACCENT_2)
	_hud.count("ascensions")


func _paint_surge(cover: float, open_: float) -> void:
	var m: ShaderMaterial = _surge.material
	m.set_shader_parameter("view", size)
	m.set_shader_parameter("center", to_screen(client.render_pos))
	m.set_shader_parameter("t", Time.get_ticks_msec() * 0.001)
	m.set_shader_parameter("cover", cover)
	m.set_shader_parameter("open_", open_)


## La taglia c'è, il resto no: si dice che cosa manca.
func _tell_ready() -> void:
	var steps := Passage.progress(client.world, client.path, client.shown_mass())
	if steps.is_empty() or steps.mass[0] < steps.mass[1] or Passage.open(client.world, client.path, client.shown_mass()):
		return
	_told_ready = true
	var left := PackedStringArray()
	for k: String in ["b", "z", "g"]:
		if steps[k][0] < steps[k][1]:
			left.append(tr("PASS_LEFT_" + k.to_upper()) % (int(steps[k][1]) - int(steps[k][0])))
	_hud.banner(tr("PASS_READY"), "  ·  ".join(left), UI.WARN, 5.0)
	_hud.passage.flash()


func _update_swell(delta: float, me: CreatureLayer.Body) -> void:
	var before := _swell
	_swell += delta
	var u := clampf(_swell / _swell_s, 0.0, 1.0)
	if _reveal:
		var out := clampf((_swell - _swell_s) / 1.5, 0.0, 1.0)
		_paint_surge(1.0, out * out * (3.0 - 2.0 * out))
		if out >= 1.0:
			_swell = -1.0
			_surge.visible = false
		return
	# Onde sempre più fitte attorno alla creatura che si gonfia, poi l'ondata copre tutto.
	if me and u < 1.0 and int(pow(before / _swell_s, 1.6) * 7.0) != int(pow(u, 1.6) * 7.0):
		_fx.ring(me.entity.pos, me.radius, me.radius * (4.0 + 5.0 * u), Color(UI.ACCENT_2, 0.85), 0.9, 6.0)
		_fx.burst(me.entity.pos, 16, Color(0.8, 1.0, 1.0, 0.8), 130.0 + 200.0 * u, 9.0, 1.2, FxLayer.BUBBLE)
		_shake = maxf(_shake, 0.12 + 0.2 * u)
	creatures.swell = 1.0 + 0.55 * u * u
	var c := clampf((u - 0.7) / 0.27, 0.0, 1.0)
	_paint_surge(c * c, 0.0)
	if client.morph >= 0:
		if u >= 1.0 and not _morph_sent and panel_id == "":
			open_morph()
		return
	if _swell > _swell_s + 6.0:
		_swell = -1.0       # il passaggio non è arrivato (connessione persa o partita finita)
		creatures.swell = 1.0
		_surge.visible = false


func _begin_play() -> void:
	_cam = client.render_pos
	_zoom = _target_zoom()
	controls.enabled = true
	if _loading:
		var l := _loading
		_loading = null
		var tw := l.create_tween()
		tw.tween_property(l, "modulate:a", 0.0, 0.35)
		tw.tween_callback(l.queue_free)
	_set_biome(client.world.biome_at(client.render_pos), false)


# --- camera e ciclo ----------------------------------------------------------------------

func to_screen(p: Vector2) -> Vector2:
	return (p - _cam) * _zoom + size * 0.5


func _target_zoom() -> float:
	var half := client.world.view_half(client.my_mass)
	half = minf(half * float(SettingsManager.read("zoom")), half + 190.0)
	if client.my_stats:
		half *= client.my_stats.lens()      # occhi molto potenziati: si vede più lontano
	if _swell >= 0.0 and not _reveal:
		half *= 1.0 + 0.3 * clampf(_swell / _swell_s, 0.0, 1.0)
	return size.x * 0.5 / half


## Tutto ciò che serve per continuare la stessa vita con un altro host: mondo, corpo, posizione e stato.
func _remember(alive: bool) -> void:
	_carry = {"seed": client.world.seed_value, "biome": client.world.main_biome, "coop": NetworkManager.server_info.get("coop", true), "code": NetworkManager.server_info.code, "stage": client.stage, "mass": client.my_mass if alive else -1.0, "team": client.team}
	_look_timer -= get_process_delta_time()
	if _look_timer <= 0.0:
		_look_timer = 0.5
		_seen = {"near": _surroundings(), "roster": client.people().map(func(r: Dictionary) -> Array: return [Blueprint.clean_name(str(r.n)), float(r.m)])}
	_carry.merge(_seen)
	var me: GameClient.Entity = client.entities.get(client.my_id)
	if me and me.blueprint.has("id"):
		_carry["creature"] = me.blueprint.id
		_body_id = me.blueprint.id
	elif _body_id != "":
		_carry["creature"] = _body_id
	if alive:
		_carry["carry"] = {"x": client.render_pos.x, "y": client.render_pos.y, "a": client.render_angle, "h": client.my_health,
			"e": client.my_energy / maxf(client.my_stats.max_energy(), 1.0) if client.my_stats else 1.0, "t": _life.t, "kills": _life.kills, "food": _life.food, "top": maxf(float(_life.top), client.shown_mass())}


## Le creature in vista, per chi dovrà far girare il mondo al posto di chi è uscito.
func _surroundings() -> Array:
	var out := []
	for id: int in client.entities:
		var e: GameClient.Entity = client.entities[id]
		if id != client.my_id and e.version >= 0 and e.kind in [SimCreature.Kind.BOT, SimCreature.Kind.FAUNA] and e.health > 0.0:
			out.append({"bp": e.blueprint, "m": e.mass * client.world.scale, "at": e.pos, "a": e.angle, "l": e.level, "bot": e.kind == SimCreature.Kind.BOT})
	return out


func _process(delta: float) -> void:
	if not _ready_world or client == null or not is_instance_valid(client) or client.world == null:
		return
	_thaw()
	if _loading and creatures.bodies.has(client.my_id):
		_begin_play()
	var time := client.server_time()
	_keep_timer -= delta
	if _keep_timer <= 0.0:
		_keep_timer = 2.0
		_keep()
		if client.phase == GameClient.Phase.PLAYING and not _told_ready and client.morph < 0 and _swell < 0.0 and panel_id == "":
			_tell_ready()
	var me := creatures.body(client.my_id)
	var alive := client.phase == GameClient.Phase.PLAYING and me != null
	if NetworkManager.kind == NetworkManager.Kind.FRIENDS and client.phase in [GameClient.Phase.PLAYING, GameClient.Phase.DEAD]:      # a collegamento caduto resta l'ultimo stato buono
		if alive:
			_life.t += delta
		_remember(alive)
	controls.body_px = (me.radius if me else 20.0) * _zoom
	controls.update(delta)
	if alive:
		var lead := client.me.vel * 0.13
		_cam = _cam.lerp(client.render_pos + lead, 1.0 - exp(-7.0 * delta))
		if _cam.distance_to(client.render_pos) > 1.6 * client.world.view_half(client.my_mass):
			_cam = client.render_pos
	_zoom = lerpf(_zoom, _target_zoom(), 1.0 - exp(-1.8 * delta))
	_shake = maxf(_shake - delta * 2.6, 0.0)
	var cam := _cam
	if _shake > 0.0 and not UI.reduced_motion():
		cam += Vector2(sin(time * 71.0), cos(time * 83.0)) * _shake * _shake * 15.0 * float(SettingsManager.read("shake"))
	_space.position = size * 0.5 - cam * _zoom
	_space.scale = Vector2(_zoom, _zoom)
	_decor.far.position = size * 0.5 - cam * _zoom * 0.72
	_decor.far.scale = _space.scale
	_bg.cam = cam
	_bg.zoom = _zoom
	var half := size * 0.5 / _zoom
	_giants.position = size * 0.5 - cam * _zoom * DistantGiants.PARALLAX
	_giants.scale = _space.scale
	_giants.update(delta, cam, half)
	_food.set_grow(clampf(0.4 / _zoom, 1.0, 3.2))
	if _swell >= 0.0:
		_update_swell(delta, me)
	else:
		creatures.swell = 1.0
	_decor.stream(cam, half)
	creatures.update(delta, Rect2(cam - half, half * 2.0), time)
	_atmosphere(delta, alive)
	_decor.update(size, to_screen(client.render_pos), (me.radius if me else 20.0) * _zoom * 4.5 + 40.0)
	_slow_tick -= delta
	if _slow_tick <= 0.0:
		_slow_tick = 0.2
		_slow(alive, time)
	if _touch.visible and not _touch.editing:
		_touch.party = client.party.size() > 1


func _atmosphere(delta: float, alive: bool) -> void:
	var b: Dictionary = Catalog.biomes[_biome if _biome != "" else client.world.main_biome]
	var light := client.world.light_at(client.render_pos) if _light < 0.0 or _slow_tick <= 0.0 else _light
	_light = light
	var murk := 1.0
	for id: int in client.events:
		var e: Dictionary = client.events[id]
		if e.type == "murk" and not e.get("zz", false) and client.render_pos.distance_to(Vector2(e.x, e.y)) < float(e.r):
			murk = 0.55
	var want := clampf((1.0 - float(b.visibility) * murk) * 0.6 + (1.0 - light) * 0.3, 0.0, 0.45)      # il buio dà atmosfera, non nasconde chi ti attacca
	_dark_now = lerpf(_dark_now, want if alive else want * 0.6, 1.0 - exp(-1.4 * delta))
	if client.my_stats:
		_sight = lerpf(_sight, client.my_stats.field(light) * murk * float(client.bio.get("si", 1.0)), 1.0 - exp(-2.0 * delta))
	var full := Catalog.num("sight/full")
	var blind := (1.0 - smoothstep(full * 0.88, full, _sight)) if alive else 0.0      # da morti si vede tutto
	var reach := _sight * size.x * 0.5
	overlay.sight = reach if blind > 0.05 else INF
	overlay.feel = (client.my_stats.feel() * size.x * 0.5) if client.my_stats else reach
	creatures.light = lerpf(0.85, 1.0, light)
	_hurt = maxf(_hurt - delta * 1.5, 0.0)
	var pulse := 0.0
	if alive and client.my_health < 0.3:
		pulse = (0.3 - client.my_health) * 2.2 * (0.75 + 0.25 * sin(client.server_time() * 5.0))
	var m: ShaderMaterial = _dark.material
	m.set_shader_parameter("view", size)
	m.set_shader_parameter("center", to_screen(client.render_pos))
	m.set_shader_parameter("radius", reach)
	m.set_shader_parameter("blind", 0.98 * blind)
	m.set_shader_parameter("dark", _dark_now)
	m.set_shader_parameter("hurt", clampf(maxf(_hurt, pulse), 0.0, 1.0))
	m.set_shader_parameter("hurt_col", UI.bad())
	_dark.visible = blind > 0.01 or _dark_now > 0.01 or _hurt > 0.01 or pulse > 0.0


## Controlli che non servono a ogni fotogramma.
func _slow(alive: bool, time: float) -> void:
	_bg.set_biomes(client.world.biome_blend(_cam))
	_docked = alive and client.entities.has(client.my_id) and client.entities[client.my_id].flags & SimCreature.Flag.DOCKED != 0
	var near := 0.0
	if alive:
		for id: int in creatures.bodies:
			var o: CreatureLayer.Body = creatures.bodies[id]
			if o.entity.flags & SimCreature.Flag.SURGE and o.on_screen:
				var wake := -Vector2.from_angle(o.entity.angle)
				_fx.burst(o.entity.pos + wake * o.radius, 7, Color(0.8, 1.0, 1.0, 0.85), 46.0, 7.0, 0.8, FxLayer.BUBBLE, wake * 90.0)
			if id != client.my_id and not o.entity.mate and o.mass > client.my_mass * 1.5 and o.entity.kind != SimCreature.Kind.FAUNA:
				near = maxf(near, 1.0 - o.entity.pos.distance_to(client.render_pos) / (620.0 * client.world.sight_scale(client.my_mass)))
	_danger = maxf(clampf(near, 0.0, 0.7), 1.0 - (time - _last_hit) / 6.0)
	AudioManager.set_danger(clampf(_danger, 0.0, 1.0) if alive else 0.0)
	# Camere Evolutive.
	var ch := client.world.chamber_at(client.render_pos) if alive else -1
	var progress := 0.0
	if _dock_start >= 0.0:
		progress = clampf((time - _dock_start) / Catalog.num("chamber/activation_s"), 0.0, 1.0)
	_decor.set_chamber(ch, 1.0, progress)
	if panel_id != "":
		_hud.prompt("")
	elif _docked:
		_hud.prompt(tr("PROMPT_DOCKED_T" if _hud.touch else "PROMPT_DOCKED"), _key("interact"))
	elif _dock_start >= 0.0:
		_hud.prompt(tr("PROMPT_DOCKING_T" if _hud.touch else "PROMPT_DOCKING") % roundi(progress * 100.0))
	elif ch >= 0:
		_hud.prompt(tr("PROMPT_CHAMBER_T" if _hud.touch else "PROMPT_CHAMBER"), _key("interact"))
	else:
		_hud.prompt("")
	if _waypoint != Vector2.INF and _waypoint.distance_to(client.render_pos) < 220.0 * client.world.view:
		_set_waypoint(Vector2.INF)
	_guide_event()
	_guide_genes(alive)
	_guide_chamber(alive and ch < 0 and not _docked)


## Fiuto e territorio: una freccia verso ciò che si sente ma non si vede, e il segno del proprio luogo quando se ne è fuori.
## Spiegazioni date una volta sola, quando servono: un carattere per volta all'inizio di una partita, il resto al primo incontro.
func _hint(id: String, title: String, text: String, color: Color) -> bool:
	var seen: Array = SettingsManager.read("hints")
	if seen.has(id) or not SettingsManager.read("show_tips"):
		return false
	SettingsManager.write("hints", seen + [id])
	_hud.banner(title, text, color, 5.5)
	return true


func _hint_genes() -> void:
	if (_tutorial and is_instance_valid(_tutorial)) or panel_id != "" or not client.entities.has(client.my_id):
		return
	for id: String in client.entities[client.my_id].genes:
		if _hint(id, Genetics.title(id), Genetics.play(id), GeneView.tint(id)):
			return


func _guide_genes(alive: bool) -> void:
	overlay.guides = overlay.guides.filter(func(g: Dictionary) -> bool: return not g.get("gene", false))
	overlay.home = Vector2.INF
	if not alive:
		return
	var smell: Array = client.bio.get("sm", [])
	if smell.size() == 3:
		var meat := int(smell[2]) == 0
		overlay.guides.append({"p": Vector2(smell[0], smell[1]), "icon": "skull" if meat else "leaf", "color": Color("ffb38a") if meat else Color("7fe08a"), "text": tr("SMELL_CARCASS" if meat else "SMELL_PLANT"), "always": false, "gene": true})
	var nest: Array = client.bio.get("hm", [])
	if nest.size() == 2:
		var at := Vector2(nest[0], nest[1])
		overlay.home = at
		if at.distance_to(client.render_pos) > float(Catalog.genetics.home.radius):
			overlay.guides.append({"p": at, "icon": "home_zone", "color": UI.WARN, "text": tr("LIVE_HOME"), "always": false, "gene": true})


## La Camera Evolutiva più vicina è sempre indicata: è il solo posto dove ci si evolve e ci si potenzia durante la partita.
func _guide_chamber(on: bool) -> void:
	overlay.guides = overlay.guides.filter(func(g: Dictionary) -> bool: return not g.get("home", false))
	if not on or overlay.guides.any(func(g: Dictionary) -> bool: return g.icon == "chamber"):
		return
	var i := client.world.nearest_chamber(client.render_pos)
	if i < 0:
		return
	var rich := Upgrades.ready(AccountManager.upgrades(), AccountManager.level(), AccountManager.dna())
	overlay.guides.push_front({"p": client.world.chambers[i], "icon": "chamber", "color": UI.DNA if rich else UI.ACCENT, "text": tr("GUIDE_UPGRADE" if rich else "MAP_CHAMBER"), "always": true, "home": true})


## Dove andare per l'evento mostrato in alto: prossimo anello, pesce d'oro o centro dell'area.
func _guide_event() -> void:
	overlay.guides = overlay.guides.filter(func(g: Dictionary) -> bool: return not g.get("event", false))
	var e := _hud.current_event()
	if e.is_empty():
		return
	var p := Vector2(e.x, e.y)
	var tight := false
	if _zones.get(int(e.id)) is RingCourse:
		p = (_zones[int(e.id)] as RingCourse).next()
		tight = true
	elif e.type == "golden":
		tight = true
		for id: int in client.entities:
			if client.entities[id].boosts & SimCreature.MARK_GOLD:
				p = client.entities[id].pos
	var far := p.distance_to(client.render_pos) if p != Vector2.INF else INF
	if far > client.world.view_half(client.my_mass) * 7.0 or (not tight and far < float(e.r)):
		return
	overlay.guides.append({"p": p, "icon": GameHud.GAME_ICONS.get(str(e.type), "star"), "color": UI.WARN, "text": "", "always": false, "event": true})


func _key(action: String) -> String:
	return "" if controls.device == "touch" or UI.touch() else SettingsManager.key_label(action, controls.device == "pad")


func _on_device(device: String) -> void:
	if _hud == null:
		return
	_hud.set_pad(device == "pad")
	var touch := SettingsManager.uses_touch() or device == "touch"
	_touch.visible = touch and device != "pad" and panel_id == ""
	if _hud.set_touch(touch and device != "pad"):
		_hook_abilities()


# --- azioni --------------------------------------------------------------------------------

func _act(id: String) -> void:
	if client == null or not _ready_world:
		return
	if id == "debug":
		if not OS.is_debug_build():
			return      # strumento di sviluppo, assente nelle versioni pubbliche
		_debug.visible = not _debug.visible
		_debug.position = Vector2(size.x - _debug.custom_minimum_size.x - 20, size.y - 312)
		_debug.size = _debug.custom_minimum_size
		return
	if _touch.editing:
		return
	if id in ["accept", "decline"]:
		if _asks.open():
			_asks.reply(id == "accept")
		return
	if id == "wheel":
		if client.party.size() > 1 and panel_id == "" and client.phase == GameClient.Phase.PLAYING:
			_wheel.open(controls.device == "touch")
		elif panel_id == "":
			SceneManager.toast(tr("WHEEL_NEEDS_PARTY"), "party")
		return
	if id == "wheel_off":
		if not _wheel.sticky:
			_wheel.close(true)
		return
	if id == "pause":
		if _wheel.visible:
			_wheel.close(false)
		elif panel_id in ["death", "error", "editor"]:
			return
		elif panel_id != "":
			close_panel()
		else:
			open_panel("pause")
		return
	if id in ["map", "missions", "party", "passage", "genome"]:
		if panel_id == id:
			close_panel()
		elif panel_id == "":
			open_panel(id)
		return
	if panel_id != "" or client.phase != GameClient.Phase.PLAYING:
		return
	match id:
		"ability_1", "ability_2", "ability_3":
			client.ability(int(id.right(1)) - 1)
		"leaderboard":
			_hud.toggle_board()
		"interact":
			if _docked:
				open_panel("chamber")
			elif client.world.chamber_at(client.render_pos) >= 0 and _dock_start < 0.0:
				client.request({"r": "dock"})


func _send_ping(kind: String) -> void:
	client.request({"r": "ping", "k": kind, "x": roundi(client.render_pos.x), "y": roundi(client.render_pos.y)})


func _set_waypoint(p: Vector2) -> void:
	_waypoint = p
	_hud.map.waypoint = p
	overlay.guides = overlay.guides.filter(func(g: Dictionary) -> bool: return not g.get("waypoint", false))
	if p != Vector2.INF:
		overlay.guides.append({"p": p, "icon": "flag", "color": UI.WARN, "text": "", "always": true, "waypoint": true})


# --- finestre ---------------------------------------------------------------------------------

func open_panel(id: String) -> void:
	match id:
		"pause": _open("pause", WorldPanels.pause(self), 420 if not UI.touch() else 640)
		"settings": _open("settings", WorldPanels.page("res://scripts/ui/pages/settings_page.gd", close_panel), 1160, true, 0.9)
		"missions": _open("missions", WorldPanels.page("res://scripts/ui/pages/missions_page.gd", close_panel), 1160, true, 0.9)
		"genome":
			var page := WorldPanels.page("res://scripts/ui/pages/genome_page.gd", close_panel)
			(page as MenuPage).args = {"client": client}
			_open("genome", page, 1220, true, 0.9)
		"upgrades":
			var page := WorldPanels.page("res://scripts/ui/pages/upgrades_page.gd", close_panel)
			(page as MenuPage).args = {"done": func() -> void:
				if client.phase == GameClient.Phase.PLAYING:
					client.request({"r": "upgrade", "creature": _body_now()})}
			_open("upgrades", page, 1160, true, 0.72)
		"chamber": _open("chamber", WorldPanels.chamber(self), 640)
		"map": _open("map", WorldPanels.map(client, creatures, overlay, _waypoint, _pick_on_map, close_panel), 900 if not UI.touch() else 1400, true, 0.94)
		"party":
			_people_key = _people()
			_open("party", WorldPanels.social(self, close_panel), 700)
		"passage": _open("passage", WorldPanels.passage(self, close_panel), 700 if not UI.touch() else 960)
		"tools": _open("tools", UI.scroll(WorldPanels.sandbox(client)), 420, true, 0.9)


## Dall'elenco del passaggio: il luogo diventa la meta, segnata sulla mappa e sullo schermo.
func guide_to(p: Vector2) -> void:
	if p == Vector2.INF:
		return
	_set_waypoint(p)
	close_panel()
	SceneManager.toast(tr("PASS_HERE"), "flag", UI.WARN)


## Regioni, luoghi e sfide in più rispetto a prima.
func _on_path() -> void:
	var steps := Passage.progress(client.world, client.path, client.shown_mass())
	_news = {}
	for k: String in ["b", "z", "g"]:
		if steps.has(k) and int(steps[k][0]) > int(_path_seen.get(k, 0)):
			_news = {"k": k, "text": "%s  %s" % [tr("PASS_" + k.to_upper()), PassageChip.count_text(steps[k])], "until": client.server_time() + 1.0}
		_path_seen[k] = int(steps[k][0]) if steps.has(k) else 0
	if not _news.is_empty():
		_hud.passage.flash()
		if _news.k == "g":
			SceneManager.toast(_news.text, "trophy", UI.WARN)


func _news_or(k: String, text: String) -> String:
	return str(_news.text) if _news.get("k", "") == k and client.server_time() < float(_news.until) else text


## La taglia della vita in corso resta per la prossima volta. Chi esce mentre lo stanno attaccando perde quanto perderebbe morendo.
func _keep(save: bool = false) -> void:
	if client == null or client.world == null or client.mode == "sandbox" or not client.persistent:
		return
	var st := Catalog.stage(client.world.stage)
	if client.phase == GameClient.Phase.PLAYING and client.morph < 0 and client.my_mass > 0.0:
		var m := client.my_mass
		if save and client.server_time() - _last_hit < 6.0 and client.my_health < 0.7:
			m = SimWorld.reborn(st, m)
		AccountManager.keep_size(client.world.stage, m * float(st.scale), save)


func _pick_on_map(p: Vector2) -> void:
	_set_waypoint(p)
	if p != Vector2.INF and client.party.size() > 1:
		client.request({"r": "ping", "k": "mark", "x": roundi(p.x), "y": roundi(p.y)})


## Finestra centrale. height: frazione dello schermo, 0 = secondo il contenuto.
func _open(id: String, content: Control, width: float, dismissable: bool = true, height: float = 0.0) -> void:
	if _panel_root:
		_panel_root.queue_free()
	panel_id = id
	controls.enabled = false
	_touch.release() if _touch else null
	_panel_root = Control.new()
	UI.full(_panel_root)
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.03, 0.05, 0.5)
	UI.full(shade)
	_panel_root.add_child(shade)
	if dismissable:
		shade.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.device != InputEvent.DEVICE_ID_EMULATION:
				close_panel())
	var center := CenterContainer.new()
	UI.inset(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_root.add_child(center)
	var touch := UI.touch()
	var room := size - Vector2(UI.safe.x + UI.safe.z, UI.safe.y + UI.safe.w)
	var p := UI.panel(UI.Glass.DEEP if not touch else UI.Glass.SOLID, UI.S5 if not touch else UI.S4)
	p.custom_minimum_size = Vector2(minf(width, room.x - (32.0 if not touch else 16.0)), room.y * height if not touch or height == 0.0 else room.y - 16.0)
	p.add_child(content)
	_panel_box = p
	center.add_child(p)
	add_child(_panel_root)
	_hud_visible(id in ["pause", "party", "error"] and not touch)
	move_child(_asks, -1)      # una richiesta si può accettare anche con una finestra aperta
	UI.appear(p)
	AudioManager.ui("open")
	SceneManager._focus_first.call_deferred(content.get_instance_id())
	_freeze(id not in ["death", "error", "chamber", "upgrades"])


func close_panel() -> void:
	if panel_id in ["", "death", "error"]:
		return
	if panel_id == "upgrades":      # si aprono solo dentro una Camera Evolutiva: chiudendoli si torna lì
		open_panel("chamber")
		return
	if panel_id == "chamber":
		client.request({"r": "undock"})
	if _panel_root:
		_panel_root.queue_free()
		_panel_root = null
	panel_id = ""
	_hud_visible(true)
	_freeze(false)
	AudioManager.ui("back")
	if not _death.is_empty() and client.phase == GameClient.Phase.DEAD:
		_open("death", WorldPanels.death(_death, _death_context(), self), 720, false)
		return
	controls.enabled = client.phase == GameClient.Phase.PLAYING
	var f := get_viewport().gui_get_focus_owner()
	if f:
		f.release_focus()


func _hud_visible(on: bool) -> void:
	if _hud:
		_hud.visible = on
		overlay.visible = on
		_touch.visible = on and controls.device != "pad" and (SettingsManager.uses_touch() or controls.device == "touch")


# --- giocatori in partita -------------------------------------------------------------------

func _people() -> String:
	var key := client.team
	for r: Dictionary in client.people() + client.party:
		key += "|%s.%s" % [r.get("i", r.get("id", 0)), r.n]
	for k: String in _asked:
		key += k if asked_key(k) else ""
	return key


## La finestra dei giocatori si aggiorna quando entra o esce qualcuno, o quando cambia una richiesta.
func _refresh_people() -> void:
	if panel_id != "party" or not is_instance_valid(_panel_box):
		return
	var key := _people()
	if key != _people_key:
		_people_key = key
		UI.clear(_panel_box)
		_panel_box.add_child(WorldPanels.social(self, close_panel))


func asked_key(key: String) -> bool:
	return Time.get_ticks_msec() - int(_asked.get(key, -100000)) < 30000


func asked(kind: String, r: Dictionary) -> bool:
	return asked_key("%s:%s" % [kind, r.n])


## Chiede l'amicizia o il party a un giocatore: gli arriva un avviso a cui può rispondere senza fermarsi.
func ask(kind: String, r: Dictionary) -> void:
	var net := AccountManager.friends
	if kind == "friend" and not net.usable():
		SceneManager.toast(tr("ASK_NEEDS_ACCOUNT"), "friends", UI.WARN)
		return
	_asked["%s:%s" % [kind, r.n]] = Time.get_ticks_msec()
	client.request({"r": "ask", "k": kind, "id": int(r.i), "st": int(r.get("st", client.stage)), "code": net.code if kind == "friend" else ""})
	SceneManager.toast(tr("ASK_SENT") % Blueprint.clean_name(str(r.n)), "check")
	_refresh_people()


func _reply(a: Dictionary, yes: bool) -> void:
	var net := AccountManager.friends
	var why := ""
	if yes and a.k == "friend":
		if not net.usable():
			yes = false
			why = "account"
			SceneManager.toast(tr("ASK_NEEDS_ACCOUNT"), "friends", UI.WARN)
		else:
			var res := await net.add(str(a.code))
			yes = SceneManager.check(res)
			why = "" if yes else "failed"
			if yes:
				SceneManager.toast(tr("ASK_FRIEND_YES") % a.n, "check")
	if yes and a.k == "friend":
		net.expect()
	if client:
		client.request({"r": "answer", "k": a.k, "id": int(a.id), "n": a.n, "yes": yes, "why": why, "code": net.code if yes and a.k == "friend" else ""})


## Risposta a una mia richiesta.
func _answered(e: Dictionary) -> void:
	var who := Blueprint.clean_name(str(e.get("n", "")))
	var kind := str(e.get("k", ""))
	_asked.erase("%s:%s" % [kind, who])
	if e.get("yes", false):
		if kind == "friend":
			var res := await AccountManager.friends.add(str(e.get("code", "")))
			if not SceneManager.check(res):
				return
		SceneManager.toast(tr("ASK_FRIEND_DONE" if kind == "friend" else "ASK_PARTY_DONE") % who, "check")
		AudioManager.ui("confirm")
	else:
		var why := str(e.get("why", ""))
		SceneManager.toast(tr({"wait": "ASK_NO_WAIT", "already": "ASK_NO_ALREADY", "full": "ASK_NO_FULL", "account": "ASK_NO_ACCOUNT", "failed": "ASK_NO_FAILED"}.get(why, "ASK_NO")) % who, "info", UI.MUTED)
	_refresh_people()


func leave_party() -> void:
	client.request({"r": "party_leave"})


## Offline la pausa ferma davvero la simulazione; online il mondo continua. Chi ospita ed è da solo
## può fermarlo, ma se entra qualcuno il mondo riparte.
func _freeze(on: bool) -> void:
	if NetworkManager.server and client and NetworkManager.is_shared():
		NetworkManager.server.paused = on
		client.process_mode = Node.PROCESS_MODE_DISABLED if NetworkManager.server.held() else Node.PROCESS_MODE_INHERIT
	elif NetworkManager.server and client:
		var m := Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
		NetworkManager.server.process_mode = m
		client.process_mode = m


## Qualcuno è entrato mentre il mondo era fermo: si riparte.
func _thaw() -> void:
	if client and client.process_mode == Node.PROCESS_MODE_DISABLED and NetworkManager.is_shared() and NetworkManager.server and not NetworkManager.server.held():
		client.process_mode = Node.PROCESS_MODE_INHERIT
		if panel_id == "pause":
			open_panel("pause")


func edit_touch() -> void:
	close_panel()
	controls.enabled = false
	_freeze(true)
	_touch.visible = true
	_touch.editing = true
	_hud.visible = false
	var bar := UI.hbox(UI.S3)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.add_child(UI.button("TOUCH_RESET", "reset", "normal", _touch.reset_layout))
	bar.add_child(UI.button("DONE_EDIT", "check", "primary", func() -> void:
		_touch.editing = false
		_touch.release()
		_hud.visible = true
		_freeze(false)
		controls.enabled = client.phase == GameClient.Phase.PLAYING
		bar.queue_free()))
	add_child(bar)


## Editor in partita: dentro una Camera Evolutiva oppure dopo la morte.
func open_editor(after_death: bool) -> void:
	if _panel_root:
		_panel_root.queue_free()
	panel_id = "editor"
	controls.enabled = false
	var bp: Dictionary = client.entities[client.my_id].blueprint if client.entities.has(client.my_id) and client.entities[client.my_id].blueprint.has("id") else _args.get("blueprint", AccountManager.active_creature().get("blueprint", {}))
	var ed := CreatureEditor.new()
	ed.set_meta("args", {"embedded": true, "blueprint": bp, "baseline": bp})
	ed.theme = theme
	UI.full(ed)
	_panel_root = ed
	ed.closed.connect(func(id: String) -> void:
		panel_id = ""
		_world_visible(true)
		_hud_visible(true)
		_panel_root = null
		ed.queue_free()
		if after_death:
			if id != "":
				_respawn_creature = id
				respawn(false)
			else:
				_open("death", WorldPanels.death(_death, _death_context(), self), 720, false)
			return
		if id != "":
			client.request({"r": "evolve", "creature": id})
		client.request({"r": "undock"})
		controls.enabled = client.phase == GameClient.Phase.PLAYING)
	add_child(ed)
	_world_visible(false)
	_hud_visible(false)


## La goccia non ci contiene più: prima il carattere genetico, poi un corpo adatto al mondo successivo.
func open_morph() -> void:
	if _panel_root:
		_panel_root.queue_free()
	panel_id = "editor"
	controls.enabled = false
	var bp: Dictionary = client.entities[client.my_id].blueprint if client.entities.has(client.my_id) and client.entities[client.my_id].blueprint.has("id") else AccountManager.active_creature().blueprint
	if not AccountManager.missing_traits(client.morph, str(bp.line)).is_empty():
		var pick := GeneChoice.new()
		pick.set_meta("args", {"embedded": true, "blueprint": bp, "line": str(bp.line), "stage": client.morph})
		pick.theme = theme
		UI.full(pick)
		_panel_root = pick
		pick.quit.connect(leave)
		pick.done.connect(open_morph, CONNECT_DEFERRED)
		add_child(pick)
		UI.appear(pick)
		_world_visible(false)
		_hud_visible(false)
		return
	var ed := CreatureEditor.new()
	ed.set_meta("args", {"embedded": true, "blueprint": bp, "morph": client.morph})
	ed.theme = theme
	UI.full(ed)
	_panel_root = ed
	ed.quit.connect(leave)
	ed.closed.connect(func(id: String) -> void:
		panel_id = ""
		_panel_root = null
		ed.queue_free()
		_world_visible(true)
		_hud_visible(true)
		_morph_sent = true
		client.request({"r": "evolve", "creature": id}))
	add_child(ed)
	UI.appear(ed)
	_world_visible(false)
	_hud_visible(false)


func _world_visible(on: bool) -> void:
	_space.visible = on
	_bg.visible = on
	_decor.far.visible = on
	_giants.visible = on


func respawn(with_party: bool) -> void:
	client.request({"r": "respawn", "creature": _respawn_creature, "party": with_party})
	_respawn_creature = ""


## Corpo in gioco adesso: con lui il server rilegge i potenziamenti.
func _body_now() -> String:
	var me: GameClient.Entity = client.entities.get(client.my_id)
	return str(me.blueprint.get("id", "")) if me else ""


func leave() -> void:
	if _leaving:
		return
	_leaving = true
	controls.enabled = false
	_freeze(false)
	_keep(true)
	NetworkManager.stop()
	if back_to_editor():
		SceneManager.go("editor", {"resume": true})
	else:
		SceneManager.go("menu", {"page": "home"})


# --- eventi dal server -----------------------------------------------------------------------

func _on_food_removed(id: int, eater: int) -> void:
	var p: Vector2 = client.food_pos[id]
	var type: int = client.food_type[id]
	_food.remove(id)
	var b := creatures.body(eater)
	if b == null or not b.on_screen:
		return
	b.view.open_mouth()
	var c := _food.color_of(type)
	var def: Dictionary = Catalog.foods[Catalog.food_ids[type]]
	var gap := maxf(p.distance_to(b.entity.pos) - b.radius, 0.0) * _zoom      # con la calamita il cibo arriva da lontano
	_fx.swallow(p, c, float(def.radius) * 1.5, func() -> Vector2:
		return b.entity.pos + Vector2.from_angle(b.entity.angle) * b.radius * 0.9, clampf(0.22 + gap / 700.0, 0.22, 0.6))
	if def.kind == "boost":
		return      # il suo effetto lo racconta l'evento «boost»
	if eater == client.my_id:
		_life.food += 1
		AudioManager.sfx("eat_rare" if def.rare else "eat", -3.0 if def.rare else -9.0, 1.0 if def.rare else randf_range(0.85, 1.2))
		_hud.count("food_eaten")
		_hud.count(def.stat)
		if def.tags.has("carcass"):
			_hint("carrion", tr("FOOD_CARRION"), tr("HINT_CARRION"), Color("ffb38a"))
		if def.rare:
			_fx.burst(p, 14, c, 120.0, 7.0, 0.8)
			overlay.float_text(p, "+%d DNA" % int(def.dna), UI.DNA)


func _on_event(e: Dictionary) -> void:
	match str(e.t):
		"fx": _on_fx(e)
		"death": _on_death(e)
		"path": _on_path()
		"dead":
			_death = e
			AccountManager.keep_size(client.world.stage, SimWorld.reborn(Catalog.stage(client.world.stage), float(e.get("max_mass", 0.0)) / client.world.scale) * client.world.scale, true)
			controls.enabled = false
			_dock_start = -1.0
			AudioManager.sfx("death")
			controls.vibrate(0.8, 0.4)
			if panel_id == "editor":
				_panel_root.queue_free()
				_panel_root = null
				panel_id = ""
				_world_visible(true)
			await get_tree().create_timer(1.3).timeout
			if is_inside_tree() and client and client.phase == GameClient.Phase.DEAD:
				_open("death", WorldPanels.death(_death, _death_context(), self), 720, false)
		"respawned":
			_death = {}
			_told_ready = false
			_life = {"t": 0.0, "kills": 0, "food": 0, "top": 0.0}
			_docked = false
			panel_id = ""
			if _panel_root:
				_panel_root.queue_free()
				_panel_root = null
			_hud_visible(true)
			_claimable = _done_missions()
			controls.enabled = true
			_last_hit = -20.0
			AudioManager.sfx("respawn")
			_await_body()
		"kin":
			var b := creatures.body(int(e.o))
			if b:
				overlay.float_text(b.entity.pos, tr("KIN_NO"), UI.KIN, 16)
				AudioManager.ui("error")
			_hint("kin", tr("KIN"), tr("HINT_KIN"), UI.KIN)
		"evolve":
			var b := creatures.body(int(e.id))
			if b and b.on_screen:
				b.view.celebrate()
				_fx.ring(b.entity.pos, b.radius, b.radius * 4.0, Color(UI.ACCENT, 0.9), 0.8, 5.0)
				_fx.burst(b.entity.pos, 26, UI.ACCENT, 170.0, 8.0, 1.1)
			if int(e.id) == client.my_id:
				AudioManager.sfx("evolve")
				_hud.banner(tr("BANNER_EVOLVED"), "", UI.ACCENT)
				_hud.count("evolutions")
		"tier":
			var b := creatures.body(int(e.id))
			var grade := int(e.tier)
			var fresh := grade == 0 or Progression.tier_id(grade) != Progression.tier_id(grade - 1)      # una specie nuova, non solo un grado in più
			if b and fresh:
				_fx.ring(b.entity.pos, b.radius, b.radius * 5.0, Color(UI.ACCENT_2, 0.8), 0.9, 6.0)
			if int(e.id) == client.my_id:
				AudioManager.sfx("tier", 0.0 if fresh else -9.0)
				if fresh:
					controls.vibrate(0.4, 0.2)
					_hud.banner(Progression.species_name(grade), tr("BANNER_SIZE") % Progression.size_text(maxf(client.shown_mass(), Progression.tier_min(grade))), UI.ACCENT_2)
				else:
					overlay.float_text(client.render_pos, Progression.tier_name(grade), UI.ACCENT_2, 18)
		"raise":
			var b := creatures.body(int(e.id))
			if b:
				_fx.ring(b.entity.pos, b.radius, b.radius * 3.0, Color(UI.DNA, 0.9), 0.7, 5.0)
				_fx.burst(b.entity.pos, 18, UI.DNA, 140.0, 6.0, 0.9)
		"ascend_begin":
			if int(e.id) == client.my_id:
				_begin_swell(float(e.s))
			else:
				var b := creatures.body(int(e.id))
				if b:
					_fx.ring(b.entity.pos, b.radius, b.radius * 8.0, Color(UI.ACCENT_2, 0.8), 1.4, 7.0)
		"biome":
			_set_biome(e.biome, e.fresh)
		"zone":
			_hud.banner(tr("ZONE_" + str(e.kind).to_upper()), _news_or("z", tr("ZONE_%s_D" % str(e.kind).to_upper())), UI.WARN)
			_hud.count("zones_found")
		"event":
			if e.on:
				_add_zone(e.e)
				if client.around_me(e.e):      # quelli lontani o che ancora aspettano restano sulla mappa
					AudioManager.sfx("event", -4.0)
					_hud.banner(tr("EVENT_" + str(e.e.type).to_upper()), tr("EVENT_%s_D" % str(e.e.type).to_upper()), UI.WARN)
			elif _zones.has(int(e.e.id)):
				var z: Node2D = _zones[int(e.e.id)]
				_zones.erase(int(e.e.id))
				var tw := z.create_tween()
				tw.tween_property(z, "modulate:a", 0.0, 0.8)
				tw.tween_callback(z.queue_free)
		"boost": _on_boost(e)
		"ring":
			AudioManager.sfx("ring", -2.0, 1.0 + 0.05 * int(e.n))
			controls.vibrate(0.3, 0.06)
			var at := Vector2(e.x, e.y)
			_fx.ring(at, client.my_stats.radius(client.my_mass) if client.my_stats else 30.0, 260.0 / maxf(_zoom, 0.05) * 0.6, Color(UI.WARN, 0.9), 0.6, 5.0 / maxf(_zoom, 0.05))
			overlay.float_text(at, "%d / %d" % [int(e.n), int(e.of)], UI.WARN, 26)
		"prize": _on_prize(e)
		"ask":
			if str(e.get("k", "")) in ["friend", "party"]:
				_asks.push({"k": str(e.k), "id": int(e.get("id", 0)), "n": Blueprint.clean_name(str(e.get("n", ""))), "code": str(e.get("code", "")).left(12)})
				controls.vibrate(0.4, 0.15)
		"answer": _answered(e)
		"team": _refresh_people()
		"dock_begin":
			_dock_start = client.server_time()
			AudioManager.sfx("dock")
		"dock_cancel":
			_dock_start = -1.0
			SceneManager.toast(tr("DOCK_CANCELLED"), "warning", UI.WARN)
		"docked":
			_dock_start = -1.0
			_docked = true
			open_panel("chamber")
		"undocked":
			_docked = false
		"ping":
			var sender := ""
			for m: Dictionary in client.party:
				if int(m.id) == int(e.id):
					sender = m.a
			if not (SettingsManager.read("muted") as Array).has(sender):
				overlay.ping(Vector2(e.x, e.y), e.k, e.from)
				AudioManager.sfx("ping", -2.0)
		"level":
			AudioManager.sfx("level")
			_hud.banner(tr("LEVEL_UP") % int(e.level), tr("LEVEL_UP_D"), UI.ACCENT_2)
		"account":
			if NetworkManager.kind == NetworkManager.Kind.ONLINE:
				AccountManager.refresh()
		"error":
			SceneManager.check({"error": e.error})
			_morph_sent = false      # corpo rifiutato: l'editor si riapre
		"joined":
			SceneManager.toast(tr("PLAY_JOINED") % Blueprint.clean_name(str(e.get("n", ""))), "user_plus")
		"gone":
			SceneManager.toast(tr("PLAY_GONE") % Blueprint.clean_name(str(e.get("n", ""))), "exit", UI.MUTED)
		"shutdown":
			if not NetworkManager.is_shared() or NetworkManager.kind == NetworkManager.Kind.ONLINE:
				SceneManager.toast(tr("SERVER_CLOSING"), "warning", UI.WARN)


func _await_body() -> void:
	while is_inside_tree() and client and not creatures.bodies.has(client.my_id):
		await get_tree().process_frame
	if client:
		_cam = client.render_pos


func _death_context() -> Dictionary:
	var bp: Dictionary = client.entities[client.my_id].blueprint if client.entities.has(client.my_id) else {}
	if bp.is_empty():
		bp = _args.get("blueprint", AccountManager.active_creature().get("blueprint", {}))
	return {"blueprint": bp, "missions_done": maxi(_done_missions() - _claimable, 0)}


func _done_missions() -> int:
	var n := 0
	for m: Dictionary in AccountManager.profile.get("missions", []):
		if Catalog.missions.has(m.id) and m.progress >= float(Catalog.missions[m.id].goal):
			n += 1
	return n


func _on_death(e: Dictionary) -> void:
	var b := creatures.body(int(e.id))
	if int(e.by) == client.my_id and int(e.get("m", 0)) > 0:
		overlay.float_text(Vector2(e.x, e.y), "+" + LocalizationManager.number(int(e.m)), UI.good(), 26)
	if int(e.get("s", 0)) == 1 and b and _gulp(b, int(e.by)):
		return
	creatures.die(int(e.id))
	if b == null or not b.on_screen:
		return
	var c := Color(b.entity.blueprint.colors.p) if b.entity.blueprint.has("colors") else UI.ACCENT
	_fx.burst(b.entity.pos, 30, c.lightened(0.25), 60.0 + b.radius * 2.0, 6.0 + b.radius * 0.18, 1.3)
	_fx.burst(b.entity.pos, 10, Color(0.8, 1.0, 1.0, 0.7), 70.0, 7.0, 1.4, FxLayer.BUBBLE)
	_fx.ring(b.entity.pos, b.radius * 0.5, b.radius * 2.6, Color(c.lightened(0.4), 0.6), 0.6)
	if int(e.by) == client.my_id:
		_life.kills += 1
		AudioManager.sfx("kill")
		_hud.count("kills")
		controls.vibrate(0.5, 0.15)


## Preda ingoiata intera: scivola in bocca e sparisce, senza esplosioni.
func _gulp(prey: CreatureLayer.Body, by: int) -> bool:
	var eater := creatures.body(by)
	if eater == null:
		return false
	creatures.gulp(prey.id, eater)
	if not eater.on_screen:
		return true
	eater.view.open_mouth(1.6)
	var ahead := Vector2.from_angle(eater.entity.angle) * eater.radius
	_fx.burst(eater.entity.pos + ahead, 7, Color(0.8, 1.0, 1.0, 0.7), 60.0, 6.0, 0.7, FxLayer.BUBBLE)
	if by == client.my_id:
		AudioManager.sfx("gulp", -4.0, randf_range(0.9, 1.15))
		_hud.count("swallowed")
		_hud.count("meat_eaten")
		_hud.count("food_eaten")
		controls.vibrate(0.25, 0.06)
	else:
		AudioManager.at("gulp", to_screen(eater.entity.pos), -10.0)
	return true


func _on_fx(e: Dictionary) -> void:
	var p := Vector2(e.x, e.y)
	var id := int(e.id)
	var mine := id == client.my_id
	var b := creatures.body(id)
	var s := to_screen(p)
	match str(e.k):
		"bite":
			var style := Strikes.KINDS[clampi(int(e.get("s", 0)), 0, Strikes.KINDS.size() - 1)]
			var heavy := int(e.get("c", 0)) & Strikes.How.HEAVY != 0
			if b:
				if Catalog.attacks[style].from == "mouth":
					b.view.open_mouth(1.9 if heavy else 1.4)
				_fx.strike(b, style, heavy)
			var tone := (0.8 if heavy else 1.0) * float({"crush": 0.75, "peck": 1.35, "slash": 1.5, "whip": 0.65, "volt": 1.9, "venom": 1.15, "drain": 0.9, "impale": 1.2}.get(style, 1.0))
			if mine:
				AudioManager.sfx("bite", -7.0 if not heavy else -3.0, tone)
				if heavy:
					_shake = maxf(_shake, 0.18)
			else:
				AudioManager.at("bite", s, -9.0)
		"hit":
			if b:
				b.view.hurt()
			var how := int(e.get("c", 0))
			var drip := str(e.get("d", ""))      # ferita aperta o veleno: numeri piccoli, niente scossa
			var tint: Color = {"bleed": Color("ff6a5c"), "poison": Color("a6f25c")}.get(drip, UI.bad())
			var shown := Progression.short(maxf(float(e.v), 0.1)) + ("!" if how & Strikes.How.CRIT else "")
			_fx.burst(p, (9 if drip == "" else 4) + (12 if how & Strikes.How.HEAVY else 0), Color(tint, 0.9), 130.0 if how == 0 else 210.0, 5.0, 0.45)
			if drip != "":
				if mine or int(e.get("a", 0)) == client.my_id:
					overlay.float_text(p, ("-" if mine else "") + shown, tint, 15)
			elif mine:
				_last_hit = client.server_time()
				var bite := float(e.v) / maxf(client.my_stats.max_health(client.my_mass) if client.my_stats else 100.0, 1.0)
				_hurt = clampf(_hurt + 0.35 + bite, 0.0, 1.0)
				_shake = clampf(_shake + 0.35 + bite * 2.0, 0.0, 1.0)
				AudioManager.sfx("hurt", -3.0)
				controls.vibrate(0.6, 0.12)
				overlay.float_text(p, "-" + shown, UI.bad(), 20 if how == 0 else 27)
			elif int(e.get("a", 0)) == client.my_id:
				AudioManager.sfx("hit", -4.0)
				_last_hit = client.server_time()
				_shake = maxf(_shake, 0.22 if how == 0 else 0.4)
				controls.vibrate(0.25 if how == 0 else 0.5, 0.05)
				overlay.float_text(p, shown, UI.TEXT if how == 0 else UI.WARN, 21 if how == 0 else 30)
			else:
				AudioManager.at("hit", s, -10.0)
		"block":
			_fx.ring(p, 6.0, (b.radius if b else 20.0) * 1.5, Color(BoostRow.color("shield"), 0.9), 0.35, 5.0)
			if mine or int(e.get("a", 0)) == client.my_id:
				AudioManager.sfx("ab_fortify", -6.0, 1.3)
		"jet":
			var back := -Vector2.from_angle(b.entity.angle) if b else Vector2.LEFT
			_fx.burst(p + back * float(e.r), 18, Color(0.8, 1.0, 1.0, 0.8), 70.0, 7.0, 0.9, FxLayer.BUBBLE, back * 240.0)
		"fortify":
			_fx.ring(p, float(e.r) * 1.9, float(e.r) * 1.25, Color(UI.WARN, 0.9), 0.6, 6.0)
		"surge":
			_fx.ring(p, float(e.r), float(e.r) * 2.4, Color(0.7, 1.0, 0.95, 0.8), 0.5, 5.0)
		"grab":
			_fx.ring(p, float(Catalog.abilities.grab.range) + float(e.r), float(e.r), Color(UI.ACCENT_2, 0.6), 0.4, 3.0)
		"shock":
			var r := float(Catalog.abilities.shock.range) + float(e.r)
			_fx.ring(p, float(e.r) * 0.6, r, Color(0.6, 0.85, 1.0, 1.0), 0.35, 8.0)
			_fx.burst(p, 26, Color(0.65, 0.88, 1.0), r * 3.2, 5.0, 0.35)
			if mine:
				_shake = maxf(_shake, 0.3)
		"cloud":
			_fx.cloud(p, float(Catalog.abilities.cloud.range) + float(e.r), float(Catalog.abilities.cloud.duration), Color(0.36, 0.22, 0.5) if b == null else Color(b.entity.blueprint.colors.s).darkened(0.35))
		"gene":      # un carattere genetico è scattato: colpo dall'agguato, aggancio a un corpo più grande
			var sort := str(e.g)
			var c: Color = {"ambush": Color("ffd23d"), "host": Color("ff9fb0")}.get(sort, UI.ACCENT)
			var r := (b.radius if b else 20.0)
			_fx.ring(p, r * 0.4, r * (2.6 if sort == "ambush" else 1.5), Color(c, 0.9), 0.4, maxf(4.0, r * 0.14))
			_fx.burst(p, 14 if sort == "ambush" else 8, c, r * 6.0, maxf(5.0, r * 0.16), 0.5)
			if mine:
				AudioManager.sfx("ab_grab" if sort == "host" else "boost", -5.0, 0.8 if sort == "host" else 1.35)
				controls.vibrate(0.4, 0.08)
				overlay.float_text(p, tr("LIVE_AMBUSH" if sort == "ambush" else "LIVE_HOST") + "!", c, 24)
			else:
				AudioManager.at("ab_grab", s, -9.0)
		"heal":
			_fx.ring(p, float(e.r), float(Catalog.abilities.heal.range), Color(UI.DNA, 0.75), 0.7, 5.0)
			_fx.burst(p, 18, UI.DNA, 130.0, 6.0, 0.9)
	if Catalog.abilities.has(e.k) and e.k != "bite":
		if mine:
			AudioManager.sfx("ab_" + str(e.k), -3.0)
			_hud.count("abilities_used")
		else:
			AudioManager.at("ab_" + str(e.k), s, -6.0)


## Potenziamento preso da qualcuno in vista; se sono io, si spiega anche che cosa fa.
func _on_boost(e: Dictionary) -> void:
	var kind := str(e.k)
	if not BoostRow.ICONS.has(kind):
		return
	var p := Vector2(e.x, e.y)
	var mine := int(e.id) == client.my_id
	var c := BoostRow.color(kind)
	var b := creatures.body(int(e.id))
	var r := b.radius if b else 20.0
	var reach := float(e.r) if kind in ["wave", "feast", "magnet"] else r * 5.0
	_fx.ring(p, r, reach, Color(c, 0.95), 0.75, maxf(6.0, r * 0.2))
	if kind == "wave":
		_fx.ring(p, r * 0.6, reach * 0.75, Color(1, 1, 1, 0.6), 0.6, maxf(4.0, r * 0.12))
	_fx.burst(p, 22, c.lightened(0.3), r * 7.0, maxf(7.0, r * 0.22), 0.9)
	if mine:
		AudioManager.sfx("boost", -2.0)
		controls.vibrate(0.4, 0.1)
		_hud.count("boosts_taken")
		_hud.banner(tr("FOOD_" + kind.to_upper()), tr("BOOST_%s_D" % kind.to_upper()), c, 1.6)
		if kind == "wave":
			_shake = maxf(_shake, 0.35)


func _on_prize(e: Dictionary) -> void:
	var place := int(e.place)
	AudioManager.sfx("win" if place == 1 else "level", -1.0)
	controls.vibrate(0.6, 0.25)
	var gains := PackedStringArray(["+%s" % LocalizationManager.number(float(e.m))])
	if int(e.dna) > 0:
		gains.append("+%d DNA" % int(e.dna))
	if int(e.xp) > 0:
		gains.append("+%d XP" % int(e.xp))
	var alone: bool = str(e.k) in ["golden", "siege"]
	_hud.banner(tr("PRIZE_WIN") if place == 1 or alone else tr("PRIZE_PLACE") % place, "  ·  ".join(gains), UI.WARN, 3.4)
	overlay.float_text(client.render_pos, gains[0], UI.WARN, 28)
	if place == 1:
		_hud.count("games_won")
	if str(e.k) == "golden":
		_hud.count("golden_caught")
	var b := creatures.body(client.my_id)
	var r := b.radius if b else 20.0
	for c: Color in [UI.WARN, UI.ACCENT, UI.ACCENT_2]:
		_fx.burst(client.render_pos, 16, c, r * 9.0, maxf(8.0, r * 0.25), 1.4)
	_fx.ring(client.render_pos, r, r * 7.0, Color(UI.WARN, 0.9), 0.9, maxf(6.0, r * 0.2))


func _set_biome(id: String, fresh: bool) -> void:
	if id == _biome:
		return
	var first := _biome == ""
	_biome = id
	AudioManager.ambience(Catalog.biomes[id].ambient)
	if not first or fresh:
		_hud.banner(tr("BIOME_" + id.to_upper()), _news_or("b", tr("BIOME_FRESH") if fresh else tr("BIOME_%s_D" % id.to_upper())), Color(Catalog.biomes[id].accent))


## Aspetto dell'area di un evento. Gli anelli hanno un disegno proprio; il pesce d'oro si vede da sé.
func _add_zone(e: Dictionary) -> void:
	var type := str(e.type)
	if not Catalog.events.types.has(type) or e.get("zz", false):
		return
	if type == "rings":
		var course := RingCourse.new(e)
		_decor.add_child(course)
		_zones[int(e.id)] = course
		return
	if type == "golden":
		return
	var z := WorldDecor.patch(preload("res://assets/shaders/zone.gdshader"), Vector2(e.x, e.y), float(e.r))
	var mode: int = {"current": 3, "murk": 2, "eruption": 1, "vortex": 4, "king": 5, "frenzy": 5, "siege": 5}.get(type, 0)
	z.material.set_shader_parameter("mode", mode)
	z.material.set_shader_parameter("dir", Vector2(e.get("fx", 1.0), e.get("fy", 0.0)) if type != "vortex" else Vector2(signf(float(e.get("spin", 1.0))), 0.0))
	z.material.set_shader_parameter("col", {"murk": Color(0.12, 0.13, 0.1), "current": Color(0.75, 1.0, 1.0), "predator": UI.DANGER, "rare": UI.ACCENT_2, "shoal": Color("a9f5e6"), "glow": Color("c9a2ff"), "eruption": Color(0.3, 0.4, 0.2),
		"magnets": Color("ff6f91"), "gifts": UI.ACCENT, "goldrush": Color("ffd34d"), "whalefall": Color("d8a080"), "vortex": Color("a8dcff"), "king": Color("ffd34d"), "frenzy": UI.WARN, "siege": UI.DANGER}.get(type, UI.DNA))
	_decor.add_child(z)
	_zones[int(e.id)] = z
