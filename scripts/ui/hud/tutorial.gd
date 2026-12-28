class_name Tutorial
extends Node
## Prima immersione: passi che avanzano solo quando il giocatore compie davvero l'azione.

signal finished

const STEPS := ["move", "eat", "sprint", "bite", "charge", "grow", "chamber", "evolve", "end"]

var screen: Control
var client: GameClient
var controls: PlayerControls
var step := 0
var _value := 0.0
var _panel: GlassPanel
var _title: Label
var _text: Label
var _bar: Meter
var _count: Label
var _guide := {}
var _guide_in := 0.0


func setup(p_screen: Control, host: Control) -> void:
	screen = p_screen
	client = screen.client
	controls = screen.controls
	_panel = UI.panel(UI.Glass.DEEP, 16, 20)
	_panel.custom_minimum_size.x = 460 if not UI.touch() else 400
	_title = UI.label("", "heading", UI.ACCENT)
	_count = UI.label("", "small", UI.MUTED)
	_text = UI.label("", "body", UI.TEXT, true)
	_bar = Meter.make(0.0, UI.DNA, 6)
	var skip := UI.button("TUT_SKIP", "", "ghost", _skip)
	skip.focus_mode = Control.FOCUS_NONE
	skip.set_padding(Vector4(12, 4, 12, 4))
	_panel.add_child(UI.vbox(6, [UI.hbox(8, [UI.expand(_title), _count, skip]), _text, _bar]))
	host.add_child(_panel)
	host.move_child(_panel, 1)
	client.game_event.connect(_event)
	client.food_removed.connect(func(_id: int, eater: int) -> void:
		if eater == client.my_id and STEPS[step] == "eat":
			_advance(1.0 / 6.0))
	_show()


func covers(p: Vector2) -> bool:
	return _panel.is_visible_in_tree() and _panel.get_global_rect().has_point(p)


func _key(action: String) -> String:
	if controls.device == "pad":
		return {"attack": "RT", "sprint": "LT"}.get(action, SettingsManager.key_label(action, true))
	return SettingsManager.key_label(action)


func _show() -> void:
	var id: String = STEPS[step]
	_title.text = "TUTS_" + id.to_upper()
	_count.text = "%d / %d" % [step + 1, STEPS.size()]
	_value = 0.0
	_bar.value = 0.0
	var kind: String = {"touch": "_TOUCH", "pad": "_PAD"}.get(controls.device, "")
	if SettingsManager.uses_touch():
		kind = "_TOUCH"
	var text := tr("TUTS_%s_D%s" % [id.to_upper(), kind])
	if text.begins_with("TUTS_"):
		text = tr("TUTS_%s_D" % id.to_upper())
	if text.contains("%s"):
		text = text % ("" if kind == "_TOUCH" else _key({"sprint": "sprint", "bite": "attack", "charge": "attack", "chamber": "interact"}.get(id, "attack")))
	_text.text = text
	UI.appear(_panel)
	if id == "end":
		SettingsManager.write("tutorial_done", true)
		AudioManager.sfx("level")
		get_tree().create_timer(7.0).timeout.connect(func() -> void:
			if is_inside_tree() and STEPS[step] == "end":
				_close())


func _advance(amount: float) -> void:
	_value = minf(_value + amount, 1.0)
	_bar.value = _value
	if _value >= 0.999:
		_next()


func _next() -> void:
	AudioManager.ui("confirm")
	step = mini(step + 1, STEPS.size() - 1)
	_show()


func _skip() -> void:
	SettingsManager.write("tutorial_done", true)
	_close()


func _close() -> void:
	screen.overlay.guides = screen.overlay.guides.filter(func(g: Dictionary) -> bool: return not g.get("tutorial", false))
	_panel.queue_free()
	finished.emit()
	queue_free()


func _event(e: Dictionary) -> void:
	match STEPS[step]:
		"bite":
			if e.t == "fx" and e.k == "hit" and int(e.get("a", 0)) == client.my_id:
				_advance(0.5)
			elif e.t == "death" and int(e.by) == client.my_id:      # abbattuta o ingoiata al primo colpo: vale come riuscito
				_advance(1.0)
		"charge":
			if e.t == "fx" and e.k == "bite" and int(e.id) == client.my_id and int(e.get("c", 0)) & Strikes.How.HEAVY:
				_advance(1.0)
		"chamber":
			if e.t == "docked":
				_advance(1.0)
		"evolve":
			if e.t == "undocked" or (e.t == "evolve" and int(e.id) == client.my_id):
				_advance(1.0)


func _process(delta: float) -> void:
	if client == null or client.phase != GameClient.Phase.PLAYING:
		return
	_panel.visible = screen.panel_id == ""
	match STEPS[step]:
		"move":
			if client.input_dir.length() > 0.3:
				_advance(delta / 2.0)
		"sprint":
			if client.input_sprint and client.input_dir.length() > 0.3:
				_advance(delta / 1.2)
		"charge":
			_bar.value = client.charge()
		"grow":
			_value = clampf(inverse_lerp(10.0, 15.0, client.my_mass), 0.0, 1.0)
			_bar.value = _value
			if _value >= 1.0:
				_next()
	_guide_in -= delta
	if _guide_in <= 0.0:
		_guide_in = 0.3
		_update_guide()


func _update_guide() -> void:
	var o: WorldOverlay = screen.overlay
	o.guides = o.guides.filter(func(g: Dictionary) -> bool: return not g.get("tutorial", false))
	var me := client.render_pos
	var best := INF
	var p := Vector2.INF
	var icon_name := ""
	var text := ""
	match STEPS[step]:
		"eat", "grow":
			icon_name = "diet"
			for id: int in client.food_pos:
				var kind: String = Catalog.foods[Catalog.food_ids[client.food_type[id]]].kind
				if client.my_stats and client.my_stats.diet.get(kind, 1.0) < 0.6:
					continue
				var d := me.distance_squared_to(client.food_pos[id])
				if d < best:
					best = d
					p = client.food_pos[id]
		"bite":
			icon_name = "ab_bite"
			for id: int in client.entities:
				var e: GameClient.Entity = client.entities[id]
				if id != client.my_id and e.mass < client.my_mass * 1.3 and not client.kin(e):
					var d := me.distance_squared_to(e.pos)
					if d < best:
						best = d
						p = e.pos
		"chamber":
			icon_name = "chamber"
			text = tr("MAP_CHAMBER")
			for c in client.world.chambers:
				var d := me.distance_squared_to(c)
				if d < best:
					best = d
					p = c
	if p != Vector2.INF:
		o.guides.append({"p": p, "icon": icon_name, "color": UI.WARN, "text": text, "always": true, "tutorial": true})
