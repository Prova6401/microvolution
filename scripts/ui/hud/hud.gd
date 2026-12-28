class_name GameHud
extends Control
## Interfaccia di gioco. Due impaginazioni con le stesse informazioni: per mouse e tastiera, e per le dita
## (poche cose, grandi, lontane dai pollici; il resto sta nella pausa).

signal action(id: String)

const GAME_ICONS := {"golden": "goldfish", "rings": "rings", "king": "crown", "frenzy": "ab_bite", "siege": "defense",
	"magnets": "magnet", "gifts": "gift", "goldrush": "star", "feast": "diet", "whalefall": "skull", "vortex": "spiral", "predator": "skull"}

var client: GameClient
var map: WorldMap
var abilities: AbilityBar
var genes: GeneRow
var compact := false
var touch := false
var board_open := true
var center: VBoxContainer                ## colonna centrale in alto: evento, tutorial, avvisi

var _layer: CreatureLayer
var _overlay: WorldOverlay
var _root := Control.new()              ## scalata secondo hud_scale
var _solid: Array[Control] = []         ## ciò che si tocca: lì sotto il joystick non nasce
var _party_box: BoxContainer
var _missions_box: VBoxContainer
var _board_box: VBoxContainer
var _badge: PlayerBadge
var passage: PassageChip
var _shade := ColorRect.new()           ## ombra ai bordi: dà risalto a ciò che sta sopra il mare, e avvisa quando la vita è poca
var _danger := 0.0
var _banner: VBoxContainer
var _banner_tween: Tween
var _event_card: PanelContainer
var _event_title: Label
var _event_side: Label
var _event_bubble: HudBubble            ## il liquido è il punteggio, o il tempo che resta
var _event_info: Label
var _event_top: Label
var _prompt: GlassPanel
var _prompt_label: Label
var _prompt_key: Label
var _prompt_action := ""
var _net: Label
var _gain: Label
var _xp_label: Label
var _people_badge: Label
var _map_rim: HudBubble
var _tick := 0.0
var _party_key := ""
var _mission_key := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(c: GameClient, layer: CreatureLayer, overlay: WorldOverlay, p_touch: bool) -> void:
	client = c
	touch = p_touch
	_layer = layer
	_overlay = overlay
	UI.inset(self)
	var m := ShaderMaterial.new()
	m.shader = preload("res://assets/shaders/hud_shade.gdshader")
	_shade.material = m
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	add_child(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	resized.connect(_scale)
	SettingsManager.changed.connect(func(k: String) -> void:
		if k in ["hud_scale", "show_minimap", "show_fps"]:
			_scale())
	_scale()
	client.board_changed.connect(_fill_board)
	client.party_changed.connect(func(_l: Array) -> void: _fill_party())
	AccountManager.profile_changed.connect(func() -> void:
		MissionRules.live.clear()
		_mission_key = ""
		_fill_missions())
	_fill_missions()


func _scale() -> void:
	var k := float(SettingsManager.read("hud_scale"))
	_root.scale = Vector2(k, k)
	_root.size = size / k
	compact = _root.size.x < 1250.0 or _root.size.y < 640.0
	_shade.position = -Vector2(UI.safe.x, UI.safe.y)      # fino ai bordi veri dello schermo
	_shade.size = size + Vector2(UI.safe.x + UI.safe.z, UI.safe.y + UI.safe.w)
	if map:
		map.visible = SettingsManager.read("show_minimap")
		var s := 106.0 if touch else (138.0 if compact else 190.0)
		map.custom_minimum_size = Vector2(s, s)
		if _map_rim:
			_map_rim.radius = s * 0.5
			_map_rim.position = (map.size - _map_rim.size) * 0.5
		_board_box.visible = board_open and (touch or not compact)
		if _missions_box:
			_missions_box.visible = not compact
		_net.visible = SettingsManager.read("show_fps") or (NetworkManager.is_shared() and not touch)


func _build() -> void:
	UI.clear(_root)
	_solid.clear()
	_party_key = ""
	_mission_key = ""
	_missions_box = null
	_people_badge = null
	_gain = UI.label("", "small", UI.DNA)
	_xp_label = UI.label("", "small", UI.ACCENT_2)
	_party_box = UI.hbox(8) if touch else UI.vbox(5)
	_party_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map = WorldMap.new()
	map.client = client
	map.layer = _layer
	map.overlay = _overlay
	map.size_flags_vertical = Control.SIZE_SHRINK_BEGIN      # la colonna dei tasti accanto è più alta: senza, la mappa si allungava
	map.size_flags_horizontal = Control.SIZE_SHRINK_END
	map.picked.connect(func(_p: Vector2) -> void: action.emit("map"))
	_map_rim = HudBubble.new(50.0, HudBubble.COLORS.glass)
	_map_rim.hollow = 1.0
	map.add_child(_map_rim)
	map.resized.connect(func() -> void: _map_rim.position = (map.size - _map_rim.size) * 0.5)
	_board_box = UI.vbox(3)
	_board_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	if touch:
		_build_touch()
	else:
		_build_desktop()
	_build_center()
	_build_bottom()
	if not client.board.is_empty():
		_fill_board(client.board)
	_fill_party()


func _boosts(side: float) -> BoostRow:
	var b := BoostRow.new()
	b.client = client
	b.side = side
	return b


func _traits(side: float) -> GeneRow:
	genes = GeneRow.new()
	genes.client = client
	genes.side = side
	genes.opened.connect(func() -> void: action.emit("genome"))
	return genes


## Testo leggibile sul mare senza un riquadro dietro.
static func outline(l: Label, width: int = 6) -> void:
	l.add_theme_color_override("font_outline_color", Color(0, 0.055, 0.085, 0.62))
	l.add_theme_constant_override("outline_size", width)


func _corner(right: bool) -> VBoxContainer:
	var v := UI.vbox(UI.S2 if touch else UI.S3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(v)
	var edge := 12.0 if touch else 20.0
	if right:
		v.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		v.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		v.offset_right = -edge
		v.offset_left = -edge
		v.offset_top = edge
	else:
		v.position = Vector2(edge - 4.0, edge)
	return v


## Con mouse e tastiera: ritratto, party e missioni a sinistra; mappa e classifica a destra.
func _build_desktop() -> void:
	var left := _corner(false)
	left.custom_minimum_size.x = 268
	_badge = PlayerBadge.new(44.0, 176.0, true)
	_badge.client = client
	for l: Label in [_gain, _xp_label]:
		outline(l, 5)
	for c: Control in [UI.icon("dna", 16, UI.DNA), _gain, UI.gap(4), UI.icon("star", 16, UI.ACCENT_2), _xp_label]:
		_badge.extra.add_child(c)
	left.add_child(_badge)
	_add_passage(20.0, true)
	left.add_child(passage)
	left.add_child(_boosts(44.0))
	left.add_child(_traits(40.0))
	left.add_child(_party_box)
	_missions_box = UI.vbox(6)
	_missions_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(_missions_box)
	var right := _corner(true)
	var buttons := UI.vbox(8)
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for b: Array in [["pause", "pause", "SET_ACT_PAUSE"], ["map", "map", "SET_ACT_MAP"], ["missions", "missions", "SET_ACT_MISSIONS"], ["party", "friends", "PLAY_WHO"]]:
		var hb := HudBubble.button(20.0, b[1], tr(b[2]), func() -> void: action.emit(b[0]))
		if b[0] == "party":
			_add_badge(hb)
		buttons.add_child(hb)
	var top := UI.hbox(UI.S3, [buttons, map])
	top.alignment = BoxContainer.ALIGNMENT_END
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(top)
	_board_box.custom_minimum_size.x = 236
	right.add_child(_board_box)


## Con le dita: a sinistra chi sei, la vita e i primi in classifica; a destra pausa e mappa, e sotto solo i comandi.
## I potenziamenti, che durano poco, stanno al centro sotto l'evento.
func _build_touch() -> void:
	var left := _corner(false)
	_badge = PlayerBadge.new(35.0, 146.0, false)
	_badge.client = client
	_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(_badge)
	_board_box.custom_minimum_size.x = 172
	_board_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(_board_box)
	left.add_child(_party_box)
	var right := _corner(true)
	var pause := HudBubble.button(24.0, "pause", tr("SET_ACT_PAUSE"), func() -> void: action.emit("pause"))
	var people := HudBubble.button(24.0, "friends", tr("PLAY_WHO"), func() -> void: action.emit("party"))
	_add_badge(people)
	people.visible = NetworkManager.is_shared()
	_add_passage(24.0, false)
	var buttons := UI.vbox(9, [pause, people, passage])
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := UI.hbox(UI.S3, [buttons, map])
	top.alignment = BoxContainer.ALIGNMENT_END
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(top)
	_solid = [people, pause, passage, map]


func _add_passage(radius: float, words: bool) -> void:
	passage = PassageChip.new(radius, func() -> void: action.emit("passage"), words)
	passage.client = client


## Quante persone vere ci sono: bollino blu sul tasto dei giocatori.
func _add_badge(on: HudBubble) -> void:
	_people_badge = UI.label("", "caption", Color.WHITE)
	_people_badge.add_theme_font_override("font", UI.font("bold"))
	var badge := PanelContainer.new()
	var sb := UI.box(UI.HUMAN, 10, Color(1, 1, 1, 0.9), 1)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	badge.add_theme_stylebox_override("panel", sb)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.position = Vector2(on.radius * 1.2, -5)
	badge.add_child(_people_badge)
	badge.visible = false
	on.add_child(badge)


## In alto al centro: evento o gioco in corso, tutorial, avvisi.
func _build_center() -> void:
	center = UI.vbox(UI.S2 if touch else UI.S3)
	center.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center.offset_top = 8 if touch else 20
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	_event_bubble = HudBubble.new(21.0 if touch else 24.0, UI.WARN, "star")
	_event_bubble.bursts = false
	_event_bubble.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_event_title = UI.label("", "small")
	_event_title.add_theme_font_override("font", UI.font("bold"))
	_event_side = UI.label("", "small", UI.WARN)
	_event_side.add_theme_font_override("font", UI.font("bold"))
	_event_info = UI.label("", "caption" if touch else "small", UI.TEXT)
	_event_top = UI.label("", "caption", UI.MUTED)
	for l: Label in [_event_info, _event_top, _event_side]:
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_event_card = PanelContainer.new()
	var skin := UI.box(Color(0.0, 0.07, 0.11, 0.55), 30, Color(1, 1, 1, 0.12), 1)
	skin.content_margin_left = 7
	skin.content_margin_top = 5
	skin.content_margin_bottom = 5
	skin.content_margin_right = 20
	_event_card.add_theme_stylebox_override("panel", skin)
	_event_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var texts := UI.vbox(0, [UI.hbox(10, [_event_title, _event_side]), _event_info, _event_top])
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_event_card.add_child(UI.hbox(11, [_event_bubble, texts]))
	_event_card.visible = false
	center.add_child(_event_card)
	if touch:
		var row := _boosts(38.0)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		center.add_child(row)
		var traits := _traits(40.0)
		traits.alignment = BoxContainer.ALIGNMENT_CENTER
		center.add_child(traits)
	_banner = UI.vbox(2)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.modulate.a = 0.0
	center.add_child(_banner)


## In basso al centro: l'azione possibile qui e ora (camere evolutive) e, senza tocco, le abilità.
func _build_bottom() -> void:
	var bottom := UI.vbox(UI.S3)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -10
	if touch:      # fra la leva e i tasti di destra
		bottom.offset_left = -34
		bottom.offset_right = -34
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bottom)
	_prompt = UI.panel(UI.Glass.ACTIVE, 0, UI.CAPSULE)
	_prompt.set_padding(Vector4(18, 12, 22, 12) if touch else Vector4(10, 7, 18, 7))
	_prompt.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_prompt.mouse_filter = Control.MOUSE_FILTER_STOP
	_prompt.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			action.emit("interact"))
	_prompt_key = UI.label("", "small", UI.INK)
	var cap := PanelContainer.new()
	var cap_box := UI.box(UI.ACCENT, 8.0)
	cap_box.set_content_margin_all(4)
	cap_box.content_margin_left = 10
	cap_box.content_margin_right = 10
	cap.add_theme_stylebox_override("panel", cap_box)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.add_child(_prompt_key)
	_prompt_label = UI.label("", "body")
	_prompt.add_child(UI.hbox(10, [UI.icon("chamber", 26, UI.TEXT), cap, _prompt_label]))
	(_prompt.get_child(0).get_child(0) as Control).visible = touch
	_prompt.visible = false
	bottom.add_child(_prompt)
	_solid.append(_prompt)
	abilities = AbilityBar.new()
	abilities.client = client
	abilities.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	abilities.visible = not touch
	bottom.add_child(abilities)
	_net = UI.label("", "caption", UI.MUTED)
	_net.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_net.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_net.offset_left = 22
	_net.offset_bottom = -14 if not touch else -4
	_root.add_child(_net)


## Passaggio da mouse a dita, o viceversa: cambia l'impaginazione. Restituisce true se è stata rifatta.
func set_touch(on: bool) -> bool:
	if on == touch:
		return false
	touch = on
	var guests := center.get_children().filter(func(c: Node) -> bool: return c != _event_card and c != _banner and c is not BoostRow and c is not GeneRow)      # il tutorial resta
	for c: Node in guests:
		center.remove_child(c)
	_build()
	for c: Node in guests:
		center.add_child(c)
		center.move_child(c, 1)
	_scale()
	_fill_missions()
	return true


func set_pad(on: bool) -> void:
	abilities.pad = on


## Punto dello schermo occupato da qualcosa da toccare.
func covers(p: Vector2) -> bool:
	return (_solid + genes.bubbles()).any(func(c: Control) -> bool: return is_instance_valid(c) and c.is_visible_in_tree() and c.get_global_rect().grow(6.0).has_point(p))


func prompt(text: String, key: String = "") -> void:
	_prompt.visible = text != ""
	if text != "" and _prompt_label.text != text:
		_prompt_label.text = text
	_prompt_key.text = key
	(_prompt_key.get_parent() as Control).visible = key != ""


## Avviso centrale temporaneo.
func banner(title: String, subtitle: String = "", color: Color = UI.ACCENT, hold: float = 2.6) -> void:
	UI.clear(_banner)
	var t := UI.label(title, "heading" if touch else "title", color)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_outline_color", Color(0, 0.06, 0.09, 0.55))
	t.add_theme_constant_override("outline_size", 8)
	_banner.add_child(t)
	if subtitle != "":
		var s := UI.label(subtitle, "small" if touch else "body")
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s.add_theme_color_override("font_outline_color", Color(0, 0.06, 0.09, 0.6))
		s.add_theme_constant_override("outline_size", 6)
		_banner.add_child(s)
	if _banner_tween:
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner, "modulate:a", 1.0, 0.25)
	_banner_tween.tween_interval(hold)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.5)


## Conteggi locali per aggiornare subito le missioni; il valore ufficiale arriva dal server.
func count(stat: String, n: float = 1.0) -> void:
	if client.persistent:
		MissionRules.live[stat] = float(MissionRules.live.get(stat, 0.0)) + n


func _process(delta: float) -> void:
	if client == null or not is_visible_in_tree():
		return
	_danger = lerpf(_danger, clampf(inverse_lerp(0.4, 0.1, client.my_health), 0.0, 1.0) if client.phase == GameClient.Phase.PLAYING else 0.0, 1.0 - exp(-5.0 * delta))
	(_shade.material as ShaderMaterial).set_shader_parameter("danger", _danger)
	(_shade.material as ShaderMaterial).set_shader_parameter("calm", 1.0 if UI.reduced_motion() else 0.0)
	if client.phase == GameClient.Phase.PLAYING:
		count("survival_s", delta)
		if client.persistent:
			MissionRules.live["max_mass"] = maxf(MissionRules.live.get("max_mass", 0.0), client.shown_mass())
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.2
	_gain.text = "+" + LocalizationManager.number(client.my_dna)
	_xp_label.text = "+%s XP" % LocalizationManager.number(client.my_xp)
	if _people_badge:
		var n := client.people().size()
		_people_badge.text = str(n)
		(_people_badge.get_parent() as Control).visible = n > 1
	passage.refresh()
	_event()
	_fill_missions()
	if _net.visible:
		var parts := PackedStringArray()
		if SettingsManager.read("show_fps"):
			parts.append("%d FPS" % Engine.get_frames_per_second())
		if NetworkManager.is_open():
			var n := maxi(client.people().size(), 1)
			parts.append((tr("PLAY_OPEN") if n < 2 else tr("PLAY_OPEN_N") % n) + ("" if NetworkManager.is_host() else "  ·  %d ms" % roundi(client.ping_ms)))
		elif NetworkManager.kind == NetworkManager.Kind.FRIENDS:
			parts.append(tr("FR_ROOM_N") % NetworkManager.server_info.get("code", "") + ("  ·  " + tr("FR_YOU_HOST") if NetworkManager.is_host() else "  ·  %d ms" % roundi(client.ping_ms)))
		elif NetworkManager.kind == NetworkManager.Kind.ONLINE:
			parts.append("%s · %d ms" % [NetworkManager.server_info.get("name", ""), roundi(client.ping_ms)])
		_net.text = "   ".join(parts)


## Quale evento mostrare: il gioco a cui sto partecipando, altrimenti il più vicino tra quelli cominciati qui attorno.
func current_event() -> Dictionary:
	var best := {}
	var near := INF
	for id: int in client.events:
		var e: Dictionary = client.events[id]
		if not client.around_me(e):
			continue
		var d := Vector2(e.x, e.y).distance_to(client.render_pos)
		var g: Variant = e.get("game")
		if g is Dictionary and float(g.get("s", 0.0)) > 0.0:
			d *= 0.1
		if d < near:
			near = d
			best = e
	return best


func _event() -> void:
	var e := current_event()
	_event_card.visible = not e.is_empty()
	if e.is_empty():
		return
	if not e.has("_until"):
		e["_until"] = client.server_time() + float(e.left)
	var type := str(e.type)
	var far := Vector2(e.x, e.y).distance_to(client.render_pos)
	var inside := far < float(e.r)
	_event_bubble.icon = GAME_ICONS.get(type, "star")
	_event_bubble.tint = UI.good() if inside else UI.WARN
	_event_title.text = "EVENT_" + type.to_upper()
	var left := LocalizationManager.duration(maxf(e._until - client.server_time(), 0.0))
	var def: Dictionary = Catalog.events.types[type]
	var g: Dictionary = e.game if e.get("game") is Dictionary else {}
	var playing: bool = def.get("game", false) and (float(g.get("s", 0.0)) > 0.0 or inside)
	_event_side.text = left if inside or playing else "%s · %d" % [left, roundi(far / 10.0)]
	_event_bubble.level = clampf((e._until - client.server_time()) / maxf(float(def.get("duration", 60.0)), 1.0), 0.0, 1.0)
	_event_info.visible = playing
	_event_top.visible = playing and not touch and g.get("top") is Array and (g.top as Array).size() > 1
	if not playing:
		return
	var score := float(g.get("s", 0.0))
	var place := int(g.get("n", 0))
	var rank := "  ·  " + tr("GAME_PLACE") % [place, int(g.get("of", 0))] if place > 0 and int(g.get("of", 0)) > 1 else ""
	match type:
		"golden":
			_event_info.text = tr("GAME_GOLDEN")
		"rings":
			var n := (e.get("pts", []) as Array).size()
			_event_bubble.level = score / maxf(n, 1.0)
			_event_info.text = tr("GAME_RINGS") % [int(score), n] + rank
		"king":
			_event_bubble.level = score / maxf(float(def.need) * 2.0, 1.0)
			_event_info.text = tr("GAME_KING") % int(score) + rank
		"frenzy":
			_event_bubble.level = score / maxf(float(def.get("goal", def.need)), 1.0)
			_event_info.text = tr("GAME_FRENZY") % int(score) + rank
		"siege":
			_event_bubble.level = score / maxf(float(def.need), 1.0)
			_event_info.text = tr("GAME_SIEGE") % [int(score), int(def.need)]
	if _event_top.visible:
		var names := PackedStringArray()
		for i in (g.top as Array).size():
			if g.top[i] is Array and (g.top[i] as Array).size() >= 2:
				names.append("%d. %s %d" % [i + 1, Blueprint.clean_name(str(g.top[i][0])), int(g.top[i][1])])
		_event_top.text = "    ".join(names)


## Classifica unica di tutti gli stadi. Chi gioca davvero ha il pallino blu della mappa; se sono fuori dai primi, il mio posto è in fondo.
func _fill_board(data: Dictionary) -> void:
	UI.clear(_board_box)
	var players := int(data.get("n", 1))
	if not touch:
		_board_box.add_child(UI.hbox(8, [UI.expand(UI.label("HUD_BOARD", "small", UI.MUTED)), UI.icon("friends", 15, UI.FAINT), UI.label(str(players), "caption", UI.MUTED), UI.icon("bot", 15, UI.FAINT), UI.label(str(int(data.get("bots", 0))), "caption", UI.MUTED)]))
	var rank := 0
	var seen := false
	for row: Variant in (data.get("top", []) as Array).slice(0, _board_rows()):
		if row is not Dictionary:
			continue
		rank += 1
		var mine := int(row.i) == client.my_id and int(row.get("st", client.stage)) == client.stage
		seen = seen or mine
		_board_row(rank, str(row.n), float(row.m), mine, bool(row.b))
	if not seen and int(data.get("me", 0)) > 0 and client.phase == GameClient.Phase.PLAYING:
		_board_row(int(data.me), str(AccountManager.profile.get("name", "")), client.shown_mass(), true, false)


## Con le dita, se c'è un party la classifica gli lascia il posto di una riga.
func _board_rows() -> int:
	if not touch:
		return 6
	return 3 if client.party.size() < 2 or _root.size.y > 480.0 else 2


func _board_row(rank: int, who: String, mass: float, mine: bool, bot: bool) -> void:
	var kind := "caption" if touch else "small"
	var tall := 22.0 if touch else 26.0
	var c := Color.WHITE if mine else UI.TEXT
	var n := UI.label(who, kind, c)
	n.clip_text = true
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var value := UI.label(LocalizationManager.number(mass), kind, c)
	value.add_theme_font_override("font", UI.font("bold"))
	# Medaglia: oro, argento, bronzo; per gli altri un cerchio di vetro.
	var medal := Panel.new()
	var metal: Color = [Color("ffc94d"), Color("cfe0ea"), Color("e59a63")][rank - 1] if rank <= 3 else (UI.ACCENT if mine else Color(1, 1, 1, 0.16))
	medal.add_theme_stylebox_override("panel", UI.box(metal, tall * 0.5, Color(1, 1, 1, 0.35), 1))
	medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var place := UI.label(str(rank), "caption", UI.INK if rank <= 3 or mine else UI.TEXT)
	place.add_theme_font_override("font", UI.font("bold"))
	place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	place.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	medal.add_child(UI.full(place))
	medal.custom_minimum_size = Vector2(maxf(tall, 12.0 + 8.0 * str(rank).length()), tall)
	var line := UI.hbox(7, [medal, UI.expand(n)])
	if bot:
		pass
	elif not mine:
		var dot := Panel.new()
		dot.add_theme_stylebox_override("panel", UI.box(UI.HUMAN, 5, Color.WHITE, 1))
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(dot)
	line.add_child(value)
	var row := PanelContainer.new()
	var skin := UI.box(Color(0.02, 0.32, 0.36, 0.72) if mine else Color(0.0, 0.07, 0.11, 0.42), tall * 0.5)
	skin.content_margin_right = 10
	row.add_theme_stylebox_override("panel", skin)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	_board_box.add_child(row)


func _pill(pad: Vector4) -> PanelContainer:
	var p := PanelContainer.new()
	var skin := UI.box(Color(0.0, 0.07, 0.11, 0.42), 14)
	skin.content_margin_left = pad.x
	skin.content_margin_top = pad.y
	skin.content_margin_right = pad.z
	skin.content_margin_bottom = pad.w
	p.add_theme_stylebox_override("panel", skin)
	return p


func toggle_board() -> void:
	board_open = not board_open
	_board_box.visible = board_open


func _fill_party() -> void:
	var others := client.party.filter(func(m: Dictionary) -> bool: return int(m.id) != client.my_id)
	if touch:
		others = others.slice(0, 2)
	var key := ""
	for m: Dictionary in others:
		key += "%s%s" % [m.a, m.s]
	if key != _party_key:
		_party_key = key
		UI.clear(_party_box)
		for m: Dictionary in others:
			if touch:
				_party_box.add_child(_mate(m))
				continue
			var p := _pill(Vector4(10, 6, 12, 7) if not touch else Vector4(8, 4, 10, 5))
			p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var icon_name: String = {"dead": "skull", "away": "offline", "evolving": "chamber", "fighting": "ab_bite"}.get(m.s, "friends")
			var h := Meter.make(m.h, UI.good(), 6)
			var n := UI.label(m.n, "small" if not touch else "caption")
			n.clip_text = true
			n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			var info := UI.label("", "caption", UI.MUTED)
			info.visible = not touch
			p.add_child(UI.hbox(8, [UI.icon(icon_name, 18, UI.WARN if m.s == "fighting" else (UI.FAINT if m.s in ["dead", "away"] else UI.ACCENT)), UI.expand(UI.vbox(1, [UI.hbox(6, [UI.expand(n), info]), h]))]))
			p.set_meta("h", h)
			p.set_meta("info", info)
			_party_box.add_child(p)
	for i in others.size():
		var p := _party_box.get_child(i)
		var m: Dictionary = others[i]
		if touch:
			var orb: HudBubble = p.get_meta("h")
			orb.level = clampf(m.h, 0.0, 1.0)
			orb.tint = UI.good() if m.h > 0.35 else UI.bad()
			continue
		p.get_meta("h").value = m.h
		if int(m.get("st", 0)) != client.stage:
			p.get_meta("info").text = "%s · %s" % [LocalizationManager.number(int(m.m)), tr("STAGE_" + str(Catalog.stage(int(m.st)).id).to_upper())]
			continue
		p.get_meta("info").text = "%s · %d" % [LocalizationManager.number(int(m.m)), roundi(Vector2(m.x, m.y).distance_to(client.render_pos) / 10.0)]


## Un compagno in una bolla: il liquido è la sua vita, sotto il nome.
func _mate(m: Dictionary) -> Control:
	var orb := HudBubble.new(17.0, UI.good(), {"dead": "skull", "away": "offline", "evolving": "chamber", "fighting": "jaws"}.get(m.s, "friends"))
	orb.bursts = false
	orb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var n := UI.label(m.n, "caption")
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	n.clip_text = true
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.custom_minimum_size.x = 62
	outline(n, 5)
	var v := UI.vbox(0, [orb, n])
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_meta("h", orb)
	return v


## Le tre missioni attive più vicine al completamento.
func _fill_missions() -> void:
	if _missions_box == null or not is_instance_valid(client) or not _missions_box.visible or client.mode == "sandbox":
		return
	var list := []
	for m: Dictionary in AccountManager.profile.get("missions", []):
		if m.claimed or not Catalog.missions.has(m.id):
			continue
		var def: Dictionary = Catalog.missions[m.id]
		if def.cat == "party" and client.party.size() < 2:
			continue
		var v := MissionRules.shown_progress(m, def)
		list.append([v / float(def.goal), m.id, v, def])
	var rank := func(x: Array) -> float: return (3.0 if x[3].cat == "intro" else 0.0) + (x[0] if x[0] < 1.0 else -1.0)
	list.sort_custom(func(a: Array, b: Array) -> bool: return rank.call(a) > rank.call(b))
	list = list.slice(0, 3)
	var key := ""
	for x: Array in list:
		key += str(x[1])
	if key != _mission_key:
		_mission_key = key
		UI.clear(_missions_box)
		for x: Array in list:
			var p := _pill(Vector4(12, 6, 12, 8))
			p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var bar := Meter.make(x[0], UI.ACCENT, 4)
			var num := UI.label("", "caption", UI.MUTED)
			p.add_child(UI.vbox(2, [UI.hbox(8, [UI.label("MISSION_" + str(x[1]).to_upper(), "small", UI.TEXT, true), num]), bar]))
			p.set_meta("bar", bar)
			p.set_meta("num", num)
			_missions_box.add_child(p)
	for i in list.size():
		var p := _missions_box.get_child(i)
		p.get_meta("bar").value = list[i][0]
		p.get_meta("bar").color = UI.DNA if list[i][0] >= 1.0 else UI.ACCENT
		p.get_meta("num").text = tr("DONE") if list[i][0] >= 1.0 else "%s/%s" % [LocalizationManager.number(floorf(list[i][2])), LocalizationManager.number(list[i][3].goal)]
