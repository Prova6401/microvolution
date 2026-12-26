class_name GameHud
extends Control
## Interfaccia di gioco: identità e vita, party, missioni seguite, minimappa, classifica, avvisi.

signal action(id: String)

var client: GameClient
var map: WorldMap
var abilities: AbilityBar
var compact := false
var touch := false

var _root := Control.new()              ## scalata secondo hud_scale
var _left: VBoxContainer
var _party_box: VBoxContainer
var _missions_box: VBoxContainer
var _board_panel: GlassPanel
var _board_box: VBoxContainer
var _banner: VBoxContainer
var _banner_tween: Tween
var _event_chip: GlassPanel
var _event_label: Label
var _event_icon: TextureRect
var _prompt: GlassPanel
var _prompt_label: Label
var _prompt_key: Label
var _net: Label
var _name: Label
var _tier: Label
var _mass: Label
var _gain: Label
var _health: Meter
var _energy: Meter
var _growth: Meter
var _xp_label: Label
var _tick := 0.0
var _party_key := ""
var _mission_key := ""
var board_open := true
var center: VBoxContainer                ## colonna centrale in alto: evento, tutorial, avvisi


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(self)


func setup(c: GameClient, layer: CreatureLayer, overlay: WorldOverlay, p_touch: bool) -> void:
	client = c
	touch = p_touch
	add_child(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_scale)
	SettingsManager.changed.connect(func(k: String) -> void:
		if k in ["hud_scale", "show_minimap", "show_fps"]:
			_scale())
	_build(layer, overlay)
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
	if map:
		map.get_parent().visible = SettingsManager.read("show_minimap")
		var s := 138.0 if compact else 196.0
		map.custom_minimum_size = Vector2(s, s)
		_board_panel.visible = board_open and not compact
		_missions_box.visible = not compact
		_net.visible = SettingsManager.read("show_fps") or NetworkManager.is_shared()


func _build(layer: CreatureLayer, overlay: WorldOverlay) -> void:
	# In alto a sinistra: identità, massa, vita, energia.
	_left = UI.vbox(UI.S3)
	_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left.position = Vector2(20, 18)
	_left.custom_minimum_size.x = 268
	_root.add_child(_left)
	var card := UI.panel(UI.Glass.DEEP, 14, 20)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name = UI.label("", "body")
	_name.add_theme_font_override("font", UI.font("bold"))
	_name.clip_text = true
	UI.expand(_name)
	_tier = UI.label("", "small", UI.ACCENT)
	_mass = UI.label("", "heading")
	_gain = UI.label("", "small", UI.DNA)
	_xp_label = UI.label("", "small", UI.ACCENT_2)
	_health = Meter.make(1.0, UI.good(), 9)
	_energy = Meter.make(1.0, UI.ACCENT_2, 7)
	_growth = Meter.make(0.0, UI.ACCENT, 5)
	card.add_child(UI.vbox(4, [
		UI.hbox(8, [_name, _tier]),
		UI.hbox(8, [UI.icon("mass", 20, UI.ACCENT), _mass, UI.expand(_growth)]),
		UI.hbox(8, [UI.icon("heart", 18, UI.good()), _health]),
		UI.hbox(8, [UI.icon("energy", 18, UI.ACCENT_2), _energy]),
		UI.hbox(8, [UI.icon("dna", 16, UI.DNA), _gain, UI.gap(4), UI.icon("star", 16, UI.ACCENT_2), _xp_label])]))
	_left.add_child(card)
	_party_box = UI.vbox(5)
	_party_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left.add_child(_party_box)
	_missions_box = UI.vbox(6)
	_missions_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left.add_child(_missions_box)

	# In alto a destra: pulsanti, minimappa, classifica.
	var right := UI.vbox(UI.S3)
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.offset_right = -20
	right.offset_left = -20
	right.offset_top = 18
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(right)
	map = WorldMap.new()
	map.client = client
	map.layer = layer
	map.overlay = overlay
	map.custom_minimum_size = Vector2(196, 196)
	map.picked.connect(func(_p: Vector2) -> void: action.emit("map"))
	var buttons := UI.vbox(6)
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for b: Array in [["pause", "pause", "SET_ACT_PAUSE"], ["map", "map", "SET_ACT_MAP"], ["missions", "missions", "SET_ACT_MISSIONS"], ["party", "party", "SET_ACT_PARTY"]]:
		var ib := UI.icon_button(b[1], tr(b[2]), func() -> void: action.emit(b[0]), 44)
		ib.focus_mode = Control.FOCUS_NONE
		buttons.add_child(ib)
	var top := UI.hbox(UI.S2, [buttons, map])
	top.alignment = BoxContainer.ALIGNMENT_END
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(top)
	_board_panel = UI.panel(UI.Glass.DEEP, 12, 18)
	_board_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_panel.custom_minimum_size.x = 248
	_board_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_board_box = UI.vbox(3)
	_board_panel.add_child(_board_box)
	right.add_child(_board_panel)

	# Al centro in alto: evento in corso e avvisi grandi.
	center = UI.vbox(UI.S3)
	center.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center.offset_top = 20
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	_event_label = UI.label("", "small")
	_event_icon = UI.icon("star", 18, UI.WARN)
	_event_chip = UI.panel(UI.Glass.DEEP, 0, UI.CAPSULE)
	_event_chip.set_padding(Vector4(14, 7, 16, 7))
	_event_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event_chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_event_chip.add_child(UI.hbox(8, [_event_icon, _event_label]))
	_event_chip.visible = false
	center.add_child(_event_chip)
	_banner = UI.vbox(2)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.modulate.a = 0.0
	center.add_child(_banner)

	# In basso: invito a interagire e abilità.
	var bottom := UI.vbox(UI.S3)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -10
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bottom)
	_prompt = UI.panel(UI.Glass.ACTIVE, 0, UI.CAPSULE)
	_prompt.set_padding(Vector4(10, 7, 18, 7))
	_prompt.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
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
	_prompt.add_child(UI.hbox(10, [cap, _prompt_label]))
	_prompt.visible = false
	bottom.add_child(_prompt)
	abilities = AbilityBar.new()
	abilities.client = client
	abilities.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	abilities.visible = not touch
	bottom.add_child(abilities)
	_net = UI.label("", "caption", UI.MUTED)
	_net.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_net.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_net.offset_left = 22
	_net.offset_bottom = -14
	_root.add_child(_net)


func set_touch(on: bool) -> void:
	touch = on
	abilities.visible = not on


func set_pad(on: bool) -> void:
	abilities.pad = on


func prompt(text: String, key: String = "") -> void:
	_prompt.visible = text != ""
	if text != "" and _prompt_label.text != text:
		_prompt_label.text = text
	_prompt_key.text = key
	(_prompt_key.get_parent() as Control).visible = key != ""


## Avviso centrale temporaneo.
func banner(title: String, subtitle: String = "", color: Color = UI.ACCENT, hold: float = 2.6) -> void:
	UI.clear(_banner)
	var t := UI.label(title, "title", color)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_outline_color", Color(0, 0.06, 0.09, 0.55))
	t.add_theme_constant_override("outline_size", 8)
	_banner.add_child(t)
	if subtitle != "":
		var s := UI.label(subtitle, "body")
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
	_health.value = client.my_health
	_health.color = UI.good() if client.my_health > 0.35 else UI.bad()
	if client.my_stats:
		_energy.value = client.my_energy / client.my_stats.max_energy()
	if client.phase == GameClient.Phase.PLAYING:
		count("survival_s", delta)
		if client.persistent:
			MissionRules.live["max_mass"] = maxf(MissionRules.live.get("max_mass", 0.0), client.shown_mass())
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.2
	var mass := client.shown_mass()
	var tier := Progression.tier_of(mass)
	var tiers: Array = Catalog.balance.mass.tiers
	var lo := float(tiers[tier].min)
	var hi := float(tiers[tier + 1].min) if tier + 1 < tiers.size() else mass
	_growth.value = 1.0 if tier + 1 >= tiers.size() else inverse_lerp(lo, hi, mass)
	_mass.text = LocalizationManager.number(floorf(mass))
	_tier.text = tr("TIER_" + Progression.tier_id(tier).to_upper())
	var me: GameClient.Entity = client.entities.get(client.my_id)
	if me and me.blueprint.has("name"):
		_name.text = me.blueprint.name
	_gain.text = "+" + LocalizationManager.number(client.my_dna)
	_xp_label.text = "+%s XP" % LocalizationManager.number(client.my_xp)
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


func _event() -> void:
	var best := {}
	var near := INF
	for id: int in client.events:
		var e: Dictionary = client.events[id]
		var d := Vector2(e.x, e.y).distance_to(client.render_pos)
		if d < near:
			near = d
			best = e
	_event_chip.visible = not best.is_empty()
	if best.is_empty():
		return
	if not best.has("_until"):
		best["_until"] = client.server_time() + float(best.left)
	var inside := near < float(best.r)
	_event_icon.modulate = UI.good() if inside else UI.WARN
	_event_label.text = "%s · %s · %s" % [tr("EVENT_" + str(best.type).to_upper()), LocalizationManager.duration(maxf(best._until - client.server_time(), 0.0)), tr("EVENT_HERE") if inside else "%d" % roundi(near / 10.0)]


func _fill_board(data: Dictionary) -> void:
	UI.clear(_board_box)
	var players := int(data.get("n", 1))
	var bots := int(data.get("bots", 0))
	_board_box.add_child(UI.hbox(8, [UI.expand(UI.label("HUD_BOARD", "small", UI.MUTED)), UI.icon("friends", 15, UI.FAINT), UI.label(str(players), "caption", UI.MUTED), UI.icon("bot", 15, UI.FAINT), UI.label(str(bots), "caption", UI.MUTED)]))
	var rank := 0
	for row: Dictionary in (data.top as Array).slice(0, 6):
		rank += 1
		var mine := int(row.i) == client.my_id
		var c := UI.ACCENT if mine else UI.TEXT
		var n := UI.label(str(row.n), "small", c)
		n.clip_text = true
		n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var line := UI.hbox(8, [UI.label(str(rank), "small", UI.FAINT if not mine else c), UI.expand(n)])
		(line.get_child(0) as Label).custom_minimum_size.x = 16
		if row.b:
			line.add_child(UI.icon("bot", 14, UI.FAINT))
		line.add_child(UI.label(LocalizationManager.number(row.m), "small", c))
		_board_box.add_child(line)


func toggle_board() -> void:
	board_open = not board_open
	_board_panel.visible = board_open


func _fill_party() -> void:
	var others := client.party.filter(func(m: Dictionary) -> bool: return int(m.id) != client.my_id)
	var key := ""
	for m: Dictionary in others:
		key += "%s%s" % [m.a, m.s]
	if key != _party_key:
		_party_key = key
		UI.clear(_party_box)
		for m: Dictionary in others:
			var p := UI.panel(UI.Glass.DEEP, 0, 14)
			p.set_padding(Vector4(10, 6, 12, 7))
			p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var icon_name: String = {"dead": "skull", "away": "offline", "evolving": "chamber", "fighting": "ab_bite"}.get(m.s, "friends")
			var h := Meter.make(m.h, UI.good(), 6)
			var n := UI.label(m.n, "small")
			n.clip_text = true
			n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			var info := UI.label("", "caption", UI.MUTED)
			p.add_child(UI.hbox(8, [UI.icon(icon_name, 18, UI.WARN if m.s == "fighting" else (UI.FAINT if m.s in ["dead", "away"] else UI.ACCENT)), UI.expand(UI.vbox(1, [UI.hbox(6, [UI.expand(n), info]), h]))]))
			p.set_meta("h", h)
			p.set_meta("info", info)
			_party_box.add_child(p)
	for i in others.size():
		var p := _party_box.get_child(i)
		var m: Dictionary = others[i]
		p.get_meta("h").value = m.h
		if int(m.get("st", 0)) != client.stage:
			p.get_meta("info").text = "%s · %s" % [LocalizationManager.number(int(m.m)), tr("STAGE_" + str(Catalog.stage(int(m.st)).id).to_upper())]
			continue
		p.get_meta("info").text = "%s · %d" % [LocalizationManager.number(int(m.m)), roundi(Vector2(m.x, m.y).distance_to(client.render_pos) / 10.0)]


## Le tre missioni attive più vicine al completamento.
func _fill_missions() -> void:
	if not is_instance_valid(client) or not _missions_box.visible or client.mode == "sandbox":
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
			var p := UI.panel(UI.Glass.CLEAR, 0, 14)
			p.set_padding(Vector4(12, 6, 12, 8))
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
