extends MenuPage
## Profilo: identità, statistiche, registro DNA, partite, classifiche, account.

const TABS := [["stats", "TAB_STATS"], ["ledger", "TAB_LEDGER"], ["matches", "TAB_MATCHES"], ["boards", "TAB_BOARDS"], ["account", "TAB_ACCOUNT"]]
const AVATARS := ["cell", "spore", "diatom", "star", "worm", "ring"]
const BOARDS := ["xp", "max_mass", "best_life_s", "kills", "algae_eaten", "zones_found", "party_xp"]

static var tab := "stats"
static var board := "xp"
static var scope := "global"


func build() -> void:
	if args.has("tab"):
		tab = args.tab
		args = {}
	var seg := Segmented.new(TABS, tab, menu.compact)
	seg.selected.connect(func(v: String) -> void:
		tab = v
		rebuild())
	header("NAV_PROFILE", [seg])
	call("_tab_" + tab, panel(self))


func _tab_stats(v: VBoxContainer) -> void:
	var p := AccountManager.profile
	var prog := Progression.level_progress(p.xp)
	var face := UI.icon("avatar_" + str(p.avatar), 92, UI.ACCENT)
	var names := UI.vbox(4, [UI.hbox(UI.S2, [UI.label(p.name, "title"), UI.icon_button("pencil", tr("RENAME"), _rename, 40)]), UI.label(tr("LEVEL_LONG") % p.level, "body", UI.ACCENT_2)])
	var bar := Meter.make(float(prog[0]) / maxf(prog[1], 1.0), UI.ACCENT_2, 8)
	bar.custom_minimum_size.x = 320
	names.add_child(bar)
	names.add_child(UI.label(tr("MEMBER_SINCE") % Time.get_date_string_from_unix_time(int(float(p.created) / 1000.0)), "caption", UI.FAINT))
	var pick := UI.flow(6)
	for a: String in AVATARS:
		var b := UI.icon_button("avatar_" + a, tr("AVATAR"), func() -> void: SceneManager.check(await AccountManager.update_profile({"avatar": a})), 46)
		b.toggle_mode = true
		b.button_pressed = p.avatar == a
		pick.add_child(b)
	UI.expand(pick)
	pick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.add_child(UI.hbox(UI.S5, [face, names, pick]))
	v.add_child(UI.separator())
	var g := UI.flow(UI.S3)
	for row_def: Array in [["food_eaten", "diet"], ["kills", "ab_bite"], ["max_mass", "mass"], ["best_life_s", "clock"], ["survival_s", "clock"], ["distance", "map"], ["evolutions", "evolution"], ["species_created", "creature"], ["parts_unlocked", "lock"], ["zones_found", "flag"], ["events_joined", "star"], ["party_xp", "party"]]:
		var value: float = float(p.stats.get(row_def[0], 0.0))
		var text: String = LocalizationManager.duration(value) if row_def[0].ends_with("_s") else LocalizationManager.number(value)
		var card := UI.panel(UI.Glass.CLEAR, UI.S3, 16)
		card.custom_minimum_size.x = 190
		card.add_child(UI.vbox(2, [UI.label(text, "heading"), UI.label("PSTAT_" + row_def[0].to_upper(), "small", UI.MUTED)]))
		g.add_child(card)
	v.add_child(g)


func _rename() -> void:
	var n := await MenuPage.ask_text("RENAME", AccountManager.profile.name, "OK", 16)
	if n != "" and n != AccountManager.profile.name:
		SceneManager.check(await AccountManager.update_profile({"name": n}), "NAME_CHANGED")


func _when(ms: Variant) -> String:
	var bias: int = Time.get_time_zone_from_system().bias * 60
	return Time.get_datetime_string_from_unix_time(int(float(ms) / 1000.0) + bias, true).left(16)


static func reason_text(e: Dictionary) -> String:
	var r := str(e.reason)
	match str(e.type):
		"grant": return "LEDGER_GRANT"
		"purchase", "unlock": return EvolutionTree.title(r) if Catalog.parts.has(r) or r.begins_with("spec:") else r.get_slice(":", 0).to_upper() + "_" + r.get_slice(":", 1).to_upper()
		"mission": return "MISSION_" + r.to_upper()
		"achievement": return "ACH_" + r.to_upper()
		"discovery": return "BIOME_" + r.to_upper()
	return "LEDGER_" + str(e.type).to_upper()


func _tab_ledger(v: VBoxContainer) -> void:
	v.add_child(UI.label("LEDGER_TEXT", "small", UI.MUTED, true))
	var rows := await AccountManager.ledger()
	if not is_instance_valid(v):
		return
	for e: Dictionary in rows:
		var up := int(e.amount) >= 0
		v.add_child(MenuPage.row("dna", reason_text(e), _when(e.created_at), [UI.label(("%+d" % int(e.amount)), "body", UI.good() if up else UI.bad()), UI.label("= " + LocalizationManager.number(int(e.balance_after)), "small", UI.MUTED)], UI.DNA if up else UI.MUTED))
	if rows.is_empty():
		v.add_child(UI.empty_state("dna", "LEDGER_EMPTY"))


func _tab_matches(v: VBoxContainer) -> void:
	var rows := await AccountManager.matches()
	if not is_instance_valid(v):
		return
	for m: Dictionary in rows:
		var local: bool = m.server_id == "offline"
		v.add_child(MenuPage.row("play" if local else "server", tr("LEDGER_MATCH") if local else str(m.server_id), "%s · %s" % [_when(m.started_at), LocalizationManager.duration((float(m.updated_at) - float(m.started_at)) / 1000.0)], [UI.label(tr("MASS_N") % LocalizationManager.number(float(m.max_mass)), "small"), UI.label(tr("KILLS_N") % int(m.kills), "small", UI.MUTED), UI.label("+%d XP" % int(m.xp), "small", UI.ACCENT_2), MenuPage.dna_label(int(m.dna), true)]))
	if rows.is_empty():
		v.add_child(UI.empty_state("history", "MATCHES_EMPTY"))


func _tab_boards(v: VBoxContainer) -> void:
	var online := AccountManager.mode == AccountManager.Mode.ONLINE
	if AccountManager.dedicated() and not online:
		v.add_child(UI.empty_state("offline", "BOARDS_OFFLINE"))
		return
	var seg := Segmented.new([["global", "SCOPE_GLOBAL"], ["friends", "NAV_FRIENDS"]], scope, true)
	seg.visible = online
	seg.selected.connect(func(s: String) -> void:
		scope = s
		rebuild())
	var picks := UI.flow(6)
	for b: String in BOARDS if online else BOARDS.slice(0, -1):
		var btn := UI.button("PSTAT_" + b.to_upper(), "", "primary" if b == board else "normal", func() -> void:
			board = b
			rebuild())
		btn.set_padding(Vector4(12, 6, 12, 7))
		picks.add_child(btn)
	UI.expand(picks)
	v.add_child(UI.hbox(UI.S3, [picks, seg]))
	if not online and not AccountManager.cloud.linked():
		v.add_child(UI.label("BOARDS_JOIN", "small", UI.MUTED, true))
	var res := await AccountManager.leaderboard(board, scope)
	if not is_instance_valid(v):
		return
	if not res.ok:
		v.add_child(UI.empty_state("offline", str(res.error)))
		return
	for i in res.rows.size():
		var r: Dictionary = res.rows[i]
		var text: String = LocalizationManager.duration(r.value) if board.ends_with("_s") else LocalizationManager.number(r.value)
		v.add_child(MenuPage.row("crown" if i == 0 else "trophy", "%d.  %s" % [i + 1, r.name], "", [UI.label(text, "body", UI.ACCENT if r.me else UI.TEXT)], UI.WARN if i == 0 else (UI.ACCENT if r.me else UI.FAINT)))
	if res.rows.is_empty():
		v.add_child(UI.empty_state("trophy", "BOARDS_EMPTY"))


## Account in rete (Supabase): i progressi restano qui e una copia segue il giocatore su ogni dispositivo.
func _cloud_account(v: VBoxContainer) -> void:
	var cloud := AccountManager.cloud
	if not cloud.linked():
		v.add_child(MenuPage.row("offline", "ACC_LOCAL_TITLE", "ACC_LOCAL_TEXT"))
		v.add_child(UI.label("ACC_CLOUD_WHY", "body", UI.MUTED, true))
		v.add_child(UI.hbox(UI.S3, [UI.button("ONB_REGISTER", "user_plus", "primary", func() -> void:
			if await AccountForms.open("register"):
				SceneManager.toast(tr("ACC_REGISTERED"), "check")), UI.button("ONB_LOGIN", "globe", "normal", func() -> void:
			if await AccountForms.open("login"):
				SceneManager.go("menu", {}))]))
		return
	var look := AccountForms.status()
	var acts := []
	match cloud.state:
		CloudAccount.State.EXPIRED: acts.append(UI.button("ACC_LOGIN_GO", "globe", "primary", func() -> void: await AccountForms.open("login")))
		CloudAccount.State.CONFLICT: acts.append(UI.button("CLOUD_CHOOSE", "", "primary", AccountForms.resolve))
		CloudAccount.State.WAITING, CloudAccount.State.OFFLINE, CloudAccount.State.REFUSED: acts.append(UI.button("CLOUD_SAVE_NOW", "reset", "normal", func() -> void:
			if not await cloud.push() and cloud.state != CloudAccount.State.CONFLICT:
				SceneManager.check({"error": "ERR_CLOUD_DATA" if cloud.state == CloudAccount.State.REFUSED else "ERR_NETWORK"})))
	v.add_child(MenuPage.row(look[1], tr("ACC_CLOUD_TITLE") % cloud.username, tr(look[0]) + "\n" + tr("ACC_FULL_TEXT"), acts, look[2]))
	var net := AccountManager.friends
	if not net.changed.is_connected(rebuild):
		net.changed.connect(rebuild)
	if net.code != "":
		v.add_child(MenuPage.row("friends", "FRIEND_CODE", tr("FRIEND_CODE_TEXT"), [UI.label(net.shown_code(), "heading", UI.ACCENT), UI.icon_button("copy", tr("COPY"), FriendsPage.copy_code), UI.button("NAV_FRIENDS", "", "normal", func() -> void: menu.open("friends"))]))
	v.add_child(UI.label("ACC_LINKS", "heading"))
	v.add_child(UI.label("ACC_LINKS_TEXT", "small", UI.MUTED, true))
	v.add_child(UI.hbox(UI.S3, [UI.button("ACC_LOGOUT", "exit", "normal", func() -> void:
		if await SceneManager.confirm("ACC_LOGOUT", "ACC_LOGOUT_TEXT", "ACC_LOGOUT", true):
			SceneManager.check(await AccountManager.logout())), UI.button("ACC_DELETE", "trash", "danger", func() -> void:
		if await AccountForms.erase():
			SceneManager.toast(tr("ACC_DELETED"), "check"))]))


func _tab_account(v: VBoxContainer) -> void:
	if not AccountManager.dedicated():
		_cloud_account(v)
		return
	var online := AccountManager.mode == AccountManager.Mode.ONLINE
	var guest: bool = AccountManager.profile.get("guest", true)
	if not online:
		v.add_child(MenuPage.row("offline", "ACC_LOCAL_TITLE", "ACC_LOCAL_TEXT"))
		var status := UI.label("ONB_CHECKING", "small", UI.MUTED, true)
		v.add_child(status)
		var create := UI.button("ONB_GUEST", "globe", "primary", func() -> void:
			if SceneManager.check(await AccountManager.create_guest(AccountManager.profile.name), "ACC_CREATED"):
				SceneManager.go("onboarding", {"step": "dna"}))
		var log_in := UI.button("ONB_LOGIN", "user_plus", "normal", _login)
		create.disabled = true
		log_in.disabled = true
		v.add_child(UI.hbox(UI.S3, [create, log_in]))
		v.add_child(UI.label("ACC_SEPARATE", "small", UI.WARN, true))
		_server_field(v)
		var ok := await AccountManager.check_backend()
		if is_instance_valid(status):
			status.text = "ONB_ONLINE_OK" if ok else "ONB_ONLINE_NO"
			create.disabled = not ok
			log_in.disabled = not ok
		return
	if guest:
		v.add_child(MenuPage.row("user_plus", "ACC_GUEST_TITLE", "ACC_GUEST_TEXT", [UI.button("ACC_REGISTER_GO", "", "primary", func() -> void:
			if await AccountForms.open("register"):
				SceneManager.toast(tr("ACC_REGISTERED"), "check"))], UI.WARN))
	else:
		v.add_child(MenuPage.row("check", "ACC_FULL_TITLE", "ACC_FULL_TEXT"))
	v.add_child(UI.label("PRIVACY", "heading"))
	var privacy: Dictionary = AccountManager.profile.privacy.duplicate()
	for key: String in ["hidden", "no_invites", "no_requests", "no_join"]:
		var t := GlassToggle.new()
		t.button_pressed = privacy.get(key, false)
		t.toggled.connect(func(on: bool) -> void:
			privacy[key] = on
			SceneManager.check(await AccountManager.update_profile({"privacy": privacy})))
		v.add_child(MenuPage.row("eye_off", "PRIV_" + key.to_upper(), "", [t], UI.MUTED))
	v.add_child(UI.label("ACC_LINKS", "heading"))
	v.add_child(UI.label("ACC_LINKS_TEXT", "small", UI.MUTED, true))
	v.add_child(UI.hbox(UI.S3, [UI.button("ACC_SWITCH", "user_plus", "normal", _login), UI.button("ACC_LOGOUT", "exit", "danger", func() -> void:
		if await SceneManager.confirm("ACC_LOGOUT", "ACC_LOGOUT_GUEST" if guest else "ACC_LOGOUT_TEXT", "ACC_LOGOUT", true):
			await AccountManager.logout())]))
	_server_field(v)


func _login() -> void:
	if await AccountForms.open("login"):
		SceneManager.go("menu", {})


func _server_field(v: VBoxContainer) -> void:
	var f := UI.field("https://")
	f.text = AccountManager.backend_url()
	f.text_submitted.connect(func(t: String) -> void:
		if t.begins_with("http://") or t.begins_with("https://"):
			SettingsManager.write("backend_url", t.strip_edges().trim_suffix("/"))
			SceneManager.toast(tr("SAVED"), "check")
			rebuild())
	v.add_child(UI.separator())
	v.add_child(UI.label("BACKEND_URL", "small", UI.MUTED))
	v.add_child(f)
