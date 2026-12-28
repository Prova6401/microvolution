extends Node
## Navigazione tra schermate, transizioni, finestre modali e notifiche.

signal screen_changed(id: String)

const SCREENS := {
	"onboarding": "res://scripts/ui/screens/onboarding.gd", "menu": "res://scripts/ui/screens/main_menu.gd",
	"editor": "res://scripts/ui/screens/creature_editor.gd", "genes": "res://scripts/ui/screens/gene_choice.gd",
	"world": "res://scripts/gameplay/view/world_screen.gd",
}

var current_id := ""
var current: Control
var _host: CanvasLayer
var _modals: CanvasLayer
var _toasts: VBoxContainer
var _wash: ColorRect
var _busy := false
var _stack: Array[Control] = []
var _lift := 0.0                      ## di quanto la schermata è salita per far posto alla tastiera


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.theme = UI.build_theme()
	RenderingServer.set_default_clear_color(UI.DEEP)
	get_tree().auto_accept_quit = false
	_host = _layer(0)
	_modals = _layer(60)
	var toast_layer := _layer(80)
	_toasts = UI.vbox(UI.S2)
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toasts.position.y = 86
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_layer.add_child(_toasts)
	var fade := _layer(100)
	_wash = ColorRect.new()
	_wash.material = ShaderMaterial.new()
	_wash.material.shader = preload("res://assets/shaders/wash.gdshader")
	_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wash.visible = false
	UI.full(_wash)
	fade.add_child(_wash)
	SettingsManager.changed.connect(func(key: String) -> void:
		if key in ["text_scale", "high_contrast"]:
			get_tree().root.theme = UI.build_theme()
			if current:
				current.theme = get_tree().root.theme
			reload())
	LocalizationManager.language_changed.connect(reload)
	PartyManager.invited.connect(func(inv: Dictionary) -> void:
		toast(tr("TOAST_INVITE") % inv.from.name, "party"))
	PartyManager.request_received.connect(func(r: Dictionary) -> void:
		toast(tr("TOAST_REQUEST") % r.name, "user_plus"))
	AccountManager.friends.request_received.connect(func(player: String) -> void:
		toast(tr("TOAST_REQUEST") % player, "user_plus"))
	AccountManager.friends.came_online.connect(func(player: String) -> void:
		toast(tr("TOAST_FRIEND_ON") % player, "friends"))


func _layer(order: int) -> CanvasLayer:
	var l := CanvasLayer.new()
	l.layer = order
	add_child(l)
	return l


## cut: senza sipario, per i passaggi che devono sembrare continui.
func go(id: String, args: Dictionary = {}, cut: bool = false) -> void:
	if _busy:
		return
	_busy = true
	var animate := current != null and not cut
	if animate:
		await _wash_to(1.0)
	if current:
		_host.remove_child(current)
		current.queue_free()
	close_all()
	current = (load(SCREENS[id]) as GDScript).new()
	current.set_meta("args", args)
	current_id = id
	current.theme = get_tree().root.theme      # il tema non attraversa i CanvasLayer
	UI.full(current)
	_host.add_child(current)
	screen_changed.emit(id)
	_busy = false
	if animate:
		await get_tree().process_frame
		await _wash_to(0.0)


## Ricostruisce la schermata dopo un cambio di lingua o di dimensione del testo.
func reload() -> void:
	if current and current.has_method("rebuild"):
		current.rebuild.call_deferred()


func _wash_to(v: float) -> void:
	_wash.visible = true
	_wash.material.set_shader_parameter("view", get_viewport().get_visible_rect().size)
	if UI.reduced_motion():
		_wash.material.set_shader_parameter("amount", v)
		await get_tree().process_frame
	else:
		var tw := create_tween()
		tw.tween_method(func(x: float) -> void: _wash.material.set_shader_parameter("amount", x), 1.0 - v, v, 0.42)
		await tw.finished
	_wash.visible = v > 0.0


# --- finestre modali ----------------------------------------------------------------

## Mostra un pannello al centro con sfondo oscurato. Restituisce il contenitore da chiudere.
## Quando si apre la tastiera del telefono la schermata sale quanto basta: il campo in cui si scrive resta visibile.
func _process(delta: float) -> void:
	var root := get_tree().root
	var kb := 0.0
	if SettingsManager.pretend.has("keyboard"):
		kb = float(SettingsManager.pretend.keyboard)      # prove: altezza in unità dell'interfaccia
	elif OS.has_feature("mobile") and not OS.has_feature("web"):
		kb = DisplayServer.virtual_keyboard_get_height() * root.get_visible_rect().size.y / maxf(DisplayServer.window_get_size().y, 1.0)
	var goal := 0.0
	var f := root.gui_get_focus_owner()
	if kb > 0.0 and (f is LineEdit or f is TextEdit):
		goal = maxf(f.get_global_rect().end.y + 12.0 - (root.get_visible_rect().size.y - kb), 0.0)
	if absf(goal - _lift) < 0.5 and _lift == goal:
		return
	_lift = goal if absf(goal - _lift) < 1.0 else lerpf(_lift, goal, 1.0 - exp(-14.0 * delta))
	root.global_canvas_transform = Transform2D(0.0, Vector2(0.0, -_lift))


func modal(content: Control, width: float = 560.0, dismissable: bool = true) -> Control:
	var root := Control.new()
	UI.full(root)
	root.theme = get_tree().root.theme
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.03, 0.05, 0.62)
	UI.full(shade)
	root.add_child(shade)
	var center := CenterContainer.new()
	UI.inset(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var touch := UI.touch()
	var pad := UI.S5 if not touch else UI.S4
	var room: Vector2 = get_viewport().get_visible_rect().size - Vector2(UI.safe.x + UI.safe.z, UI.safe.y + UI.safe.w)
	var panel := UI.panel(UI.Glass.DEEP if not touch else UI.Glass.SOLID, pad)
	panel.custom_minimum_size.x = minf(width, room.x - (40.0 if not touch or not dismissable else 150.0))
	panel.add_child(FitScroll.wrap(content, room.y - pad * 2.0 - 16.0))
	if touch and dismissable:      # col dito serve un tasto vero per chiudere, sempre nello stesso posto
		var frame := Control.new()
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var quit := UI.icon_button("close", tr("CLOSE"), func() -> void: close(root))
		quit.focus_mode = Control.FOCUS_NONE
		quit.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		quit.position = Vector2(-UI.TOUCH - 10.0, 10.0)
		frame.add_child(quit)
		root.add_child(UI.inset(frame))
	center.add_child(panel)
	root.set_meta("dismiss", dismissable)
	root.set_meta("focus", get_viewport().gui_get_focus_owner())
	if dismissable:
		shade.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed:
				close(root))
	_modals.add_child(root)
	_stack.append(root)
	UI.appear(panel)
	AudioManager.ui("open")
	_focus_first.call_deferred(content.get_instance_id())      # la finestra può chiudersi prima: un identificativo resta valido
	return root


func _focus_first(id: int) -> void:
	var node := instance_from_id(id) as Node
	if node == null:
		return
	var c := _find_focus(node)
	if c:
		c.grab_focus(true)


func _find_focus(node: Node) -> Control:
	for child in node.get_children():
		if child is Control and child.visible:
			if child.focus_mode == Control.FOCUS_ALL and not (child is BaseButton and child.disabled):
				return child
			var deep := _find_focus(child)
			if deep:
				return deep
	return null


func close(root: Control = null) -> void:
	if root == null and not _stack.is_empty():
		root = _stack.back()
	if root == null or not _stack.has(root):
		return
	_stack.erase(root)
	if root.has_meta("on_close"):
		(root.get_meta("on_close") as Callable).call()
	var back: Variant = root.get_meta("focus", null)
	root.queue_free()
	if is_instance_valid(back) and back is Control and back.is_inside_tree():
		back.grab_focus(true)


func close_all() -> void:
	for m in _stack.duplicate():
		close(m)


func has_modal() -> bool:
	return not _stack.is_empty()


func _input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel") and not _stack.is_empty():
		if _stack.back().get_meta("dismiss"):
			close()
		get_viewport().set_input_as_handled()


func confirm(title: String, text: String, ok_key: String = "OK", danger: bool = false, cancel_key: String = "CANCEL") -> bool:
	var answer := [false, false]
	var v := UI.vbox(UI.S4, [UI.label(title, "heading"), UI.label(text, "body", UI.MUTED, true)])
	var row := UI.hbox(UI.S3)
	row.alignment = BoxContainer.ALIGNMENT_END
	var root: Control = modal(v, 520)
	if cancel_key != "":
		row.add_child(UI.button(cancel_key, "", "normal", func() -> void: close(root)))
	row.add_child(UI.button(ok_key, "", "danger" if danger else "primary", func() -> void:
		answer[0] = true
		close(root)))
	v.add_child(row)
	root.set_meta("on_close", func() -> void: answer[1] = true)
	while not answer[1]:
		await get_tree().process_frame
	return answer[0]


func toast(text: String, icon_name: String = "info", color: Color = UI.ACCENT) -> void:
	var p := UI.panel(UI.Glass.DEEP, 0, UI.CAPSULE)
	p.set_padding(Vector4(18, 11, 24, 11))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.add_child(UI.hbox(10, [UI.icon(icon_name, 22, color), UI.label(text, "body")]))
	_toasts.position.y = (196.0 if current_id == "world" else 86.0) if not UI.touch() else (128.0 if current_id == "world" else 66.0)      # in partita non coprono tutorial e avvisi
	_toasts.add_child(p)
	while _toasts.get_child_count() > 4:
		var old := _toasts.get_child(0)
		_toasts.remove_child(old)
		old.queue_free()
	UI.appear(p)
	var tw := p.create_tween()
	tw.tween_interval(3.4)
	tw.tween_property(p, "modulate:a", 0.0, 0.35)
	tw.tween_callback(p.queue_free)


## Mostra l'errore tradotto, se c'è. Restituisce true quando l'operazione è riuscita.
func check(res: Dictionary, success_key: String = "") -> bool:
	if res.get("ok", false):
		if success_key != "":
			toast(tr(success_key), "check")
			AudioManager.ui("confirm")
		return true
	toast(tr(str(res.get("error", "ERR_SERVER"))), "warning", UI.WARN)
	AudioManager.ui("error")
	return false


func quit_game() -> void:
	SettingsManager.save()
	await NetworkManager.stop()
	await AccountManager.cloud.flush()
	if OS.has_feature("web"):
		# Nel browser il motore va in errore smontando l'audio: si chiude ricaricando la pagina, a salvataggi scritti.
		await get_tree().create_timer(0.6).timeout
		JavaScriptBridge.eval("mvEsci()")
		return
	get_tree().quit()


func _exit_tree() -> void:
	WorldMap.finish()
	PortOpener.finish()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Tasto Indietro di Android: stesso percorso di Esc, quindi chiude finestre e apre la pausa.
		for down: bool in [true, false]:
			var e := InputEventKey.new()
			e.keycode = KEY_ESCAPE
			e.physical_keycode = KEY_ESCAPE
			e.pressed = down
			Input.parse_input_event(e)
