class_name MenuPage
extends VBoxContainer
## Base delle pagine del menu: titolo, contenitori ricorrenti e ricostruzione quando cambiano i dati.

var menu: Control
var args := {}
var on_close := Callable()               ## in partita la pagina è una finestra: il tasto per chiuderla sta nella testata
var _pending := false


func _init() -> void:
	add_theme_constant_override("separation", UI.S4 if not UI.touch() else UI.S2)
	UI.expand(self, true)


## Da ridefinire: crea il contenuto da zero.
func build() -> void:
	pass


func rebuild() -> void:
	if _pending:
		return
	_pending = true
	(func() -> void:
		# Se il dito è già su un pulsante si aspetta che si alzi: rifacendo la pagina sotto al dito il tocco andrebbe perso.
		while is_inside_tree() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			await get_tree().process_frame
		_pending = false
		if is_inside_tree() and is_visible_in_tree():
			var focus := get_viewport().gui_get_focus_owner() as LineEdit
			var typed := [focus.text, focus.caret_column] if focus and is_ancestor_of(focus) else []
			UI.clear(self)
			build()
			if not typed.is_empty():
				for f: LineEdit in find_children("*", "LineEdit", true, false):
					if not f.is_queued_for_deletion():
						f.text = typed[0]
						f.grab_focus()
						f.caret_column = typed[1]
						break).call_deferred()


func header(title: String, extras: Array = []) -> void:
	if UI.touch():      # una riga sola e bassa: titolo, poi schede e azioni che scorrono di lato se non ci stanno
		var tools := UI.hbox(UI.S2)
		tools.alignment = BoxContainer.ALIGNMENT_END
		tools.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tools.size_flags_vertical = Control.SIZE_EXPAND_FILL
		for e: Control in extras:
			e.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			tools.add_child(e)
		var bar := UI.hbox(UI.S3, [UI.label(title, "heading"), UI.strip(tools)])
		bar.custom_minimum_size.y = UI.TOUCH
		if on_close.is_valid():
			bar.add_child(UI.icon_button("close", tr("CLOSE"), on_close))
		add_child(bar)
		return
	var row := UI.hbox(UI.S3, [UI.expand(UI.label(title, "title"))])
	for e: Control in extras:
		row.add_child(e)
	if on_close.is_valid():
		row.add_child(UI.icon_button("close", tr("CLOSE"), on_close, 46))
	add_child(row)


## Pannello di vetro con contenuto verticale scorrevole.
func panel(parent: Node, ratio: float = 1.0, scrollable: bool = true) -> VBoxContainer:
	var p := UI.panel(UI.Glass.DEEP, UI.S4 if not UI.touch() else UI.S3)
	UI.expand(p, true)
	p.size_flags_stretch_ratio = ratio
	var v := UI.vbox(UI.S3)
	UI.expand(v)
	if scrollable:
		p.add_child(UI.scroll(v))
	else:
		p.add_child(v)
	parent.add_child(p)
	return v


## Riga in vetro chiaro: icona, testi, elementi a destra.
static func row(icon_name: String, title: String, subtitle: String = "", right: Array = [], color: Color = UI.ACCENT) -> GlassPanel:
	var p := UI.panel(UI.Glass.CLEAR, 0, 16)
	p.set_padding(Vector4(14, 10, 12, 10))
	var texts := UI.vbox(1, [UI.label(title, "body", UI.TEXT, true)])
	if subtitle != "":
		texts.add_child(UI.label(subtitle, "small", UI.MUTED, true))
	UI.expand(texts)
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var h := UI.hbox(UI.S3, [UI.icon(icon_name, 26, color), texts])
	for c: Control in right:
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(c)
	p.add_child(h)
	return p


static func dna_label(amount: int, sign: bool = false) -> Control:
	var h := UI.hbox(4, [UI.icon("dna", 18, UI.DNA), UI.label(("+" if sign else "") + LocalizationManager.number(amount), "body", UI.DNA)])
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return h


## Messaggio per le sezioni che richiedono un account online.
func online_needed(text: String) -> void:
	var empty := UI.empty_state("offline", text)
	empty.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := UI.vbox(UI.S4, [empty])
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.expand(v, true)
	var b := UI.button("GO_ONLINE", "globe", "primary", func() -> void: menu.open("profile", {"tab": "account"}))
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(b)
	add_child(v)


static func ask_text(title: String, value: String, ok_key: String, max_len: int = 20, multiline_hint: String = "") -> String:
	var state := {"done": false, "text": ""}
	var f := UI.field("")
	f.text = value
	f.max_length = max_len
	var v := UI.vbox(UI.S3, [UI.label(title, "heading")])
	if multiline_hint != "":
		v.add_child(UI.label(multiline_hint, "small", UI.MUTED, true))
	v.add_child(f)
	var root: Control = SceneManager.modal(v, 480)
	root.set_meta("on_close", func() -> void: state.done = true)
	var ok := func(_t: String = "") -> void:
		state.text = f.text.strip_edges()
		SceneManager.close(root)
	f.text_submitted.connect(ok)
	v.add_child(UI.hbox(UI.S3, [UI.spacer(), UI.button("CANCEL", "", "normal", func() -> void: SceneManager.close(root)), UI.button(ok_key, "", "primary", ok)]))
	while not state.done:
		await SceneManager.get_tree().process_frame
	return state.text
