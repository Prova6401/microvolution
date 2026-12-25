extends MenuPage
## Party: creazione, codice, inviti, ruoli, stato pronto, partita di gruppo.


func build() -> void:
	if AccountManager.mode != AccountManager.Mode.ONLINE:
		header("NAV_PARTY")
		online_needed("PARTY_OFFLINE")
		return
	if not PartyManager.changed.is_connected(rebuild):
		PartyManager.changed.connect(rebuild)
	if not PartyManager.in_party():
		_lobby()
		return
	var p := PartyManager.party
	var lead := PartyManager.is_leader()
	header("NAV_PARTY", [UI.label("PARTY_CODE", "small", UI.MUTED), UI.label(p.code, "heading", UI.ACCENT), UI.icon_button("copy", tr("COPY"), func() -> void:
		DisplayServer.clipboard_set(p.code)
		SceneManager.toast(tr("COPIED"), "check")), UI.button("PARTY_LEAVE", "exit", "danger", func() -> void: SceneManager.check(await PartyManager.call_api("/v1/party/leave")))])
	var line := UI.hbox(UI.S4)
	UI.expand(line, true)
	add_child(line)
	var left := panel(line, 1.5)
	var me: String = AccountManager.profile.id
	var my_ready := false
	var all_ready := true
	left.add_child(UI.label(tr("PARTY_MEMBERS") % [p.members.size(), p.max], "heading"))
	for m: Dictionary in p.members:
		if m.id == me:
			my_ready = m.ready
		elif not m.ready:
			all_ready = false
		var right := []
		if m.id == p.leader:
			right.append(UI.icon("crown", 24, UI.WARN))
		right.append(UI.chip("READY" if m.ready or m.id == p.leader else "NOT_READY", "", UI.good() if m.ready or m.id == p.leader else UI.MUTED))
		if lead and m.id != me:
			right.append(UI.icon_button("crown", tr("PARTY_PROMOTE"), func() -> void: SceneManager.check(await PartyManager.call_api("/v1/party/promote", {"id": m.id})), 42))
			right.append(UI.icon_button("close", tr("PARTY_KICK"), func() -> void: SceneManager.check(await PartyManager.call_api("/v1/party/kick", {"id": m.id})), 42))
		left.add_child(MenuPage.row("avatar_" + str(m.avatar), m.name, "%s · %s" % [tr("LEVEL_SHORT") % int(m.level), tr("PRESENCE_" + str(m.state).to_upper())], right))
	left.add_child(UI.gap(4))
	if lead:
		var go := UI.button("PARTY_PLAY", "play", "primary", func() -> void:
			if all_ready or await SceneManager.confirm("PARTY_NOT_READY", "PARTY_NOT_READY_TEXT", "PARTY_PLAY"):
				SceneManager.go("world", {"online": true, "prefs": {"pings": NetworkManager.known_pings, "region": SettingsManager.read("region")}}))
		left.add_child(go)
	else:
		if p.server != "":
			left.add_child(UI.button("PARTY_JOIN_LEADER", "play", "primary", func() -> void: SceneManager.go("world", {"online": true, "prefs": {"server": p.server}})))
		left.add_child(UI.button("NOT_READY_SET" if my_ready else "READY_SET", "check", "normal" if my_ready else "primary", func() -> void: SceneManager.check(await PartyManager.call_api("/v1/party/ready", {"ready": not my_ready}))))
	_info(panel(line), p.members.size())


func _lobby() -> void:
	header("NAV_PARTY")
	var line := UI.hbox(UI.S4)
	UI.expand(line, true)
	add_child(line)
	var v := panel(line, 1.5)
	for inv: Dictionary in PartyManager.data.invites:
		v.add_child(MenuPage.row("party", tr("TOAST_INVITE") % inv.from.name, tr("LEVEL_SHORT") % int(inv.from.level), [UI.button("JOIN", "", "primary", func() -> void: SceneManager.check(await PartyManager.call_api("/v1/party/join", {"party": inv.party}), "PARTY_JOINED"))]))
	v.add_child(UI.label("PARTY_CREATE", "heading"))
	v.add_child(UI.label("PARTY_CREATE_TEXT", "body", UI.MUTED, true))
	v.add_child(UI.button("PARTY_CREATE", "plus", "primary", func() -> void: SceneManager.check(await PartyManager.call_api("/v1/party/create"))))
	v.add_child(UI.separator())
	v.add_child(UI.label("PARTY_ENTER", "heading"))
	var f := UI.field(tr("PARTY_CODE"))
	f.max_length = 6
	var go := func(_t: String = "") -> void: SceneManager.check(await PartyManager.call_api("/v1/party/join", {"code": f.text}), "PARTY_JOINED")
	f.text_submitted.connect(go)
	v.add_child(UI.hbox(UI.S2, [f, UI.button("JOIN", "", "primary", go)]))
	_info(panel(line), 1)


func _info(v: VBoxContainer, size_now: int) -> void:
	v.add_child(UI.label("PARTY_BONUS", "heading"))
	v.add_child(UI.label("PARTY_BONUS_TEXT", "small", UI.MUTED, true))
	for n in range(2, 6):
		var on := n == size_now
		v.add_child(UI.hbox(UI.S3, [UI.icon("friends", 20, UI.ACCENT if on else UI.FAINT), UI.expand(UI.label(tr("PARTY_SIZE") % n, "body", UI.TEXT if on else UI.MUTED)), UI.label("+%d%% XP" % roundi(float(Catalog.balance.party.xp_bonus[str(n)]) * 100.0), "body", UI.ACCENT_2 if on else UI.MUTED)]))
	v.add_child(UI.separator())
	v.add_child(UI.label("MCAT_PARTY", "heading"))
	for m: Dictionary in AccountManager.profile.missions:
		if Catalog.missions.has(m.id) and Catalog.missions[m.id].cat == "party":
			var goal := float(Catalog.missions[m.id].goal)
			v.add_child(UI.label("MISSION_" + str(m.id).to_upper(), "small", UI.TEXT, true))
			v.add_child(Meter.make(m.progress / goal, UI.ACCENT, 6))
	v.add_child(UI.separator())
	v.add_child(UI.label("PARTY_FRIENDS", "small", UI.MUTED))
	var any := false
	for f: Dictionary in PartyManager.data.friends:
		if f.state != "offline" and not PartyManager.members().any(func(m: Dictionary) -> bool: return m.id == f.id):
			any = true
			v.add_child(MenuPage.row("avatar_" + str(f.avatar), f.name, "PRESENCE_" + str(f.state).to_upper(), [UI.icon_button("plus", tr("PARTY_INVITE"), func() -> void: SceneManager.check(await PartyManager.call_api("/v1/party/invite", {"id": f.id}), "INVITE_SENT"), 42)]))
	if not any:
		v.add_child(UI.label("PARTY_NO_FRIENDS", "small", UI.FAINT, true))
