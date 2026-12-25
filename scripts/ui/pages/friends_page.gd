extends MenuPage
## Amici: codice, richieste, presenza, inviti e blocchi.


func build() -> void:
	if AccountManager.mode != AccountManager.Mode.ONLINE:
		header("NAV_FRIENDS")
		online_needed("FRIENDS_OFFLINE")
		return
	PartyManager.refresh()
	if not PartyManager.changed.is_connected(rebuild):
		PartyManager.changed.connect(rebuild)
	var my_code: String = AccountManager.profile.friend_code
	header("NAV_FRIENDS", [UI.label("FRIEND_CODE", "small", UI.MUTED), UI.label(my_code, "heading", UI.ACCENT), UI.icon_button("copy", tr("COPY"), func() -> void:
		DisplayServer.clipboard_set(my_code)
		SceneManager.toast(tr("COPIED"), "check"))])
	var line := UI.hbox(UI.S4)
	UI.expand(line, true)
	add_child(line)
	var left := panel(line, 1.5)
	var right := panel(line)
	var data := PartyManager.data
	left.add_child(UI.label(tr("FRIENDS_N") % data.friends.size(), "heading"))
	var order := {"game": 0, "party": 1, "matchmaking": 1, "editor": 2, "online": 2, "offline": 9}
	var friends: Array = data.friends.duplicate()
	friends.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return [order.get(a.state, 5), a.name] < [order.get(b.state, 5), b.name])
	for f: Dictionary in friends:
		var on: bool = f.state != "offline"
		var acts := []
		if f.get("server", "") != "":
			acts.append(UI.button("JOIN", "play", "primary", func() -> void: SceneManager.go("world", {"online": true, "prefs": {"server": f.server}})))
		if on:
			acts.append(UI.icon_button("party", tr("PARTY_INVITE"), func() -> void: SceneManager.check(await PartyManager.call_api("/v1/party/invite", {"id": f.id}), "INVITE_SENT")))
		acts.append(UI.icon_button("trash", tr("FRIEND_REMOVE"), func() -> void:
			if await SceneManager.confirm(tr("FRIEND_REMOVE_TITLE") % f.name, "FRIEND_REMOVE_TEXT", "FRIEND_REMOVE", true):
				SceneManager.check(await PartyManager.call_api("/v1/friends/remove", {"id": f.id}))))
		acts.append(UI.icon_button("block", tr("BLOCK"), func() -> void:
			if await SceneManager.confirm(tr("BLOCK_TITLE") % f.name, "BLOCK_TEXT", "BLOCK", true):
				SceneManager.check(await PartyManager.call_api("/v1/friends/block", {"id": f.id}))))
		left.add_child(MenuPage.row("avatar_" + str(f.avatar), f.name, "%s · %s" % [tr("LEVEL_SHORT") % int(f.level), tr("PRESENCE_" + str(f.state).to_upper())], acts, UI.good() if on else UI.FAINT))
	if friends.is_empty():
		left.add_child(UI.empty_state("friends", "FRIENDS_EMPTY"))
	right.add_child(UI.label("FRIEND_ADD", "heading"))
	var f := UI.field(tr("FRIEND_ADD_HINT"))
	f.max_length = 24
	var send := func(_t: String = "") -> void:
		if SceneManager.check(await PartyManager.call_api("/v1/friends/request", {"query": f.text}), "REQUEST_SENT") and is_instance_valid(f):
			f.clear()
	f.text_submitted.connect(send)
	right.add_child(UI.hbox(UI.S2, [f, UI.icon_button("user_plus", tr("FRIEND_ADD"), send)]))
	if not data.incoming.is_empty():
		right.add_child(UI.label("REQUESTS_IN", "small", UI.MUTED))
		for r: Dictionary in data.incoming:
			right.add_child(MenuPage.row("avatar_" + str(r.avatar), r.name, tr("LEVEL_SHORT") % int(r.level), [UI.icon_button("check", tr("ACCEPT"), func() -> void: SceneManager.check(await PartyManager.call_api("/v1/friends/accept", {"id": r.id}), "FRIEND_ADDED"), 42), UI.icon_button("close", tr("REJECT"), func() -> void: SceneManager.check(await PartyManager.call_api("/v1/friends/remove", {"id": r.id})), 42)]))
	if not data.outgoing.is_empty():
		right.add_child(UI.label("REQUESTS_OUT", "small", UI.MUTED))
		for r: Dictionary in data.outgoing:
			right.add_child(MenuPage.row("avatar_" + str(r.avatar), r.name, "", [UI.icon_button("close", tr("CANCEL"), func() -> void: SceneManager.check(await PartyManager.call_api("/v1/friends/remove", {"id": r.id})), 42)], UI.MUTED))
	if not data.blocked.is_empty():
		right.add_child(UI.label("BLOCKED", "small", UI.MUTED))
		for r: Dictionary in data.blocked:
			right.add_child(MenuPage.row("block", r.name, "", [UI.button("UNBLOCK", "", "normal", func() -> void: SceneManager.check(await PartyManager.call_api("/v1/friends/unblock", {"id": r.id})))], UI.FAINT))
