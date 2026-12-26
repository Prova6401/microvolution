class_name AccountForms
extends RefCounted
## Finestre per accesso, registrazione, recupero, cancellazione e scelta dei progressi. Usate da onboarding, menu e profilo.


## Stato dell'account in rete: [testo, icona, colore].
static func status() -> Array:
	match AccountManager.cloud.state:
		CloudAccount.State.SAVED: return ["CLOUD_SAVED", "check", UI.good()]
		CloudAccount.State.WAITING: return ["CLOUD_WAITING", "signal", UI.ACCENT]
		CloudAccount.State.OFFLINE: return ["CLOUD_OFFLINE", "offline", UI.WARN]
		CloudAccount.State.EXPIRED: return ["CLOUD_EXPIRED", "warning", UI.WARN]
		CloudAccount.State.CONFLICT: return ["CLOUD_CONFLICT", "warning", UI.WARN]
		CloudAccount.State.REFUSED: return ["CLOUD_REFUSED", "warning", UI.WARN]
	return ["STATUS_LOCAL", "offline", UI.MUTED]


## Progressi diversi qui e in rete: due schede a confronto, sceglie il giocatore.
static func resolve() -> void:
	var cloud := AccountManager.cloud
	if cloud.remote.is_empty() or AccountManager.local == null:
		return
	var v := UI.vbox(UI.S3, [UI.label("CLOUD_PICK_TITLE", "heading"), UI.label("CLOUD_PICK_TEXT", "small", UI.MUTED, true)])
	var root: Control = SceneManager.modal(v, 620, false)
	var state := [false]
	root.set_meta("on_close", func() -> void: state[0] = true)
	var line := UI.hbox(UI.S3)
	v.add_child(line)
	for side: Array in [["CLOUD_PICK_DEVICE", AccountManager.local.d, cloud.keep_device], ["CLOUD_PICK_NET", cloud.remote.doc, cloud.keep_remote]]:
		var doc: Dictionary = side[1]
		var b := UI.button(side[0], "", "primary")
		b.pressed.connect(func() -> void:
			if b.disabled:
				return
			b.disabled = true
			var ok: bool = await side[2].call()
			if not is_instance_valid(root) or state[0]:
				return
			b.disabled = false
			if ok:
				SceneManager.close(root)
				SceneManager.check({"ok": true}, "CLOUD_SAVED")
			elif cloud.state == CloudAccount.State.CONFLICT:
				SceneManager.close(root)      # nel frattempo in rete è cambiato qualcosa: si mostra di nuovo
				resolve.call_deferred()
			else:
				SceneManager.check({"error": "ERR_NETWORK"}))
		var card := UI.panel(UI.Glass.CLEAR, UI.S3, 16)
		card.add_child(UI.vbox(UI.S2, [UI.label(str(doc.get("name", "")), "body"), UI.label(TranslationServer.translate("LEVEL_LONG") % Progression.level_from_xp(int(doc.xp)) + "  ·  " + LocalizationManager.number(int(doc.xp)) + " XP", "small", UI.ACCENT_2),
			MenuPage.dna_label(int(doc.dna)), UI.label(TranslationServer.translate("CLOUD_PICK_CREATURES") % doc.creatures.size(), "small", UI.MUTED), b]))
		line.add_child(UI.expand(card))
	while not state[0]:
		await SceneManager.get_tree().process_frame


## Cancellazione definitiva dell'account in rete, confermata con la password. true se è stato cancellato.
static func erase() -> bool:
	var state := {"done": false, "ok": false}
	var f := UI.field(TranslationServer.translate("ACC_PASSWORD"), true)
	var error := UI.label("", "small", UI.WARN, true)
	var v := UI.vbox(UI.S3, [UI.label("ACC_DELETE", "heading"), UI.label("ACC_DELETE_TEXT", "small", UI.MUTED, true), f, error])
	var root: Control = SceneManager.modal(v, 480)
	root.set_meta("on_close", func() -> void: state.done = true)
	var go := UI.button("ACC_DELETE", "trash", "danger")
	go.pressed.connect(func() -> void:
		if go.disabled:
			return
		go.disabled = true
		var res := await AccountManager.cloud.erase(f.text)
		if not is_instance_valid(root) or state.done:
			return
		go.disabled = false
		if res.ok:
			state.ok = true
			SceneManager.close(root)
		else:
			error.text = "ERR_PASSWORD_WRONG" if res.error == "ERR_LOGIN" else str(res.error)
			AudioManager.ui("error"))
	v.add_child(UI.hbox(UI.S3, [UI.spacer(), UI.button("CANCEL", "", "normal", func() -> void: SceneManager.close(root)), go]))
	while not state.done:
		await SceneManager.get_tree().process_frame
	return state.ok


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
	if state.ok and AccountManager.cloud.state == CloudAccount.State.CONFLICT:
		await resolve()
	return state.ok


static func _fill(v: VBoxContainer, root: Control, kind: String, state: Dictionary) -> void:
	UI.clear(v)
	v.add_child(UI.label("ACC_%s_TITLE" % kind.to_upper(), "heading"))
	v.add_child(UI.label("ACC_%s_TEXT" % kind.to_upper(), "small", UI.MUTED, true))
	var user := UI.field(TranslationServer.translate("ACC_USERNAME"))
	user.max_length = 16
	if kind == "register" and AccountManager.local:
		user.text = AccountManager.local.d.name
	elif AccountManager.cloud.linked():
		user.text = AccountManager.cloud.username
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
	(pass_field if user.text != "" and kind != "recover" else user).grab_focus.call_deferred()


static func show_recovery(code: String) -> void:
	var v := UI.vbox(UI.S3, [UI.label("ACC_RECOVERY_TITLE", "heading"), UI.label("ACC_RECOVERY_TEXT", "body", UI.MUTED, true)])
	var shown := UI.label(code, "heading", UI.ACCENT)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(shown)
	# Due codici diversi: quello di recupero è segreto, quello amico si dà a chi si vuole.
	if AccountManager.friends.usable() and await AccountManager.friends.refresh():
		var mine := AccountManager.friends.shown_code()
		v.add_child(UI.separator())
		v.add_child(UI.hbox(UI.S3, [UI.expand(UI.label("FRIEND_CODE", "body")), UI.label(mine, "heading", UI.ACCENT_2), UI.icon_button("copy", TranslationServer.translate("COPY"), FriendsPage.copy_code, 42)]))
		v.add_child(UI.label("FRIEND_CODE_FIRST", "small", UI.MUTED, true))
	var state := [false]
	var root: Control = SceneManager.modal(v, 520, false)
	root.set_meta("on_close", func() -> void: state[0] = true)
	v.add_child(UI.hbox(UI.S3, [UI.button("COPY", "copy", "normal", func() -> void:
		DisplayServer.clipboard_set(code)
		SceneManager.toast(TranslationServer.translate("COPIED"), "check")), UI.spacer(), UI.button("ACC_SAVED_IT", "check", "primary", func() -> void: SceneManager.close(root))]))
	while not state[0]:
		await SceneManager.get_tree().process_frame
