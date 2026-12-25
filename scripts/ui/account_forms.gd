class_name AccountForms
extends RefCounted
## Finestre per accesso, registrazione, recupero e codice di recupero. Usate da onboarding e profilo.


## Ritorna true se al termine c'è un account online attivo.
static func open(kind: String) -> bool:
	var state := {"done": false, "ok": false, "recovery": ""}
	var v := UI.vbox(UI.S3)
	var root: Control = SceneManager.modal(v, 480)
	root.set_meta("on_close", func() -> void: state.done = true)
	_fill(v, root, kind, state)
	while not state.done:
		await SceneManager.get_tree().process_frame
	if state.recovery != "":
		await show_recovery(state.recovery)
	return state.ok


static func _fill(v: VBoxContainer, root: Control, kind: String, state: Dictionary) -> void:
	UI.clear(v)
	v.add_child(UI.label("ACC_%s_TITLE" % kind.to_upper(), "heading"))
	v.add_child(UI.label("ACC_%s_TEXT" % kind.to_upper(), "small", UI.MUTED, true))
	var user := UI.field(TranslationServer.translate("ACC_USERNAME"))
	user.max_length = 16
	var code := UI.field(TranslationServer.translate("ACC_CODE"))
	var pass_field := UI.field(TranslationServer.translate("ACC_NEW_PASSWORD" if kind == "recover" else "ACC_PASSWORD"), true)
	v.add_child(user)
	if kind == "recover":
		v.add_child(code)
	v.add_child(pass_field)
	if kind != "login":
		v.add_child(UI.label("ACC_PASSWORD_HINT", "caption", UI.FAINT, true))
	var error := UI.label("", "small", UI.WARN, true)
	v.add_child(error)
	var row := UI.hbox(UI.S3)
	if kind == "login":
		row.add_child(UI.button("ACC_FORGOT", "", "ghost", func() -> void: _fill(v, root, "recover", state)))
	row.add_child(UI.spacer())
	row.add_child(UI.button("CANCEL", "", "normal", func() -> void: SceneManager.close(root)))
	var ok := UI.button("ACC_%s_GO" % kind.to_upper(), "", "primary")
	var submit := func(_t: String = "") -> void:
		if ok.disabled:
			return
		ok.disabled = true
		error.text = "PLEASE_WAIT"
		error.add_theme_color_override("font_color", UI.muted())
		var res := {}
		match kind:
			"login": res = await AccountManager.login(user.text.strip_edges(), pass_field.text)
			"register": res = await AccountManager.register(user.text.strip_edges(), pass_field.text)
			"recover": res = await AccountManager.recover(user.text.strip_edges(), code.text.strip_edges(), pass_field.text)
		if not is_instance_valid(root) or state.done:
			return
		ok.disabled = false
		if res.get("ok", false):
			state.ok = true
			state.recovery = res.get("recovery", "")
			AudioManager.ui("confirm")
			SceneManager.close(root)
		else:
			error.text = str(res.get("error", "ERR_SERVER"))
			error.add_theme_color_override("font_color", UI.WARN)
			AudioManager.ui("error")
	ok.pressed.connect(submit)
	pass_field.text_submitted.connect(submit)
	row.add_child(ok)
	v.add_child(row)
	user.grab_focus.call_deferred()


static func show_recovery(code: String) -> void:
	var v := UI.vbox(UI.S3, [UI.label("ACC_RECOVERY_TITLE", "heading"), UI.label("ACC_RECOVERY_TEXT", "body", UI.MUTED, true)])
	var shown := UI.label(code, "heading", UI.ACCENT)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(shown)
	var state := [false]
	var root: Control = SceneManager.modal(v, 520, false)
	root.set_meta("on_close", func() -> void: state[0] = true)
	v.add_child(UI.hbox(UI.S3, [UI.button("COPY", "copy", "normal", func() -> void:
		DisplayServer.clipboard_set(code)
		SceneManager.toast(TranslationServer.translate("COPIED"), "check")), UI.spacer(), UI.button("ACC_SAVED_IT", "check", "primary", func() -> void: SceneManager.close(root))]))
	while not state[0]:
		await SceneManager.get_tree().process_frame
