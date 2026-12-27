extends MenuPage
## Missioni e obiettivi, con premi riscuotibili.

const CATS := ["intro", "daily", "weekly", "biome", "evolution", "permanent", "party"]
const ICONS := {"intro": "info", "daily": "clock", "weekly": "clock", "biome": "map", "evolution": "evolution", "permanent": "star", "party": "party"}

static var tab := "missions"


func build() -> void:
	var seg := Segmented.new([["missions", "NAV_MISSIONS"], ["achievements", "ACHIEVEMENTS"]], tab)
	seg.selected.connect(func(v: String) -> void:
		tab = v
		rebuild())
	var ready := _ready_list()
	var all := UI.button(tr("CLAIM_ALL") % ready.size(), "trophy", "primary", _claim_all)
	header("NAV_MISSIONS", [all, seg] if ready.size() > 1 else [seg])
	var v := panel(self)
	if tab == "achievements":
		for a: Dictionary in _sorted(AccountManager.profile.achievements, Catalog.achievements):
			v.add_child(_entry(a, Catalog.achievements[a.id], "ACH_", "achievement", "trophy"))
		return
	var now := Time.get_unix_time_from_system()
	for cat: String in CATS:
		var list: Array = AccountManager.profile.missions.filter(func(m: Dictionary) -> bool: return Catalog.missions.has(m.id) and Catalog.missions[m.id].cat == cat)
		if list.is_empty() or (cat == "intro" and list.all(func(m: Dictionary) -> bool: return m.claimed)):
			continue
		var head := UI.hbox(UI.S3, [UI.expand(UI.label("MCAT_" + cat.to_upper(), "heading"))])
		var left := MissionRules.seconds_left(cat, now)
		if left > 0:
			head.add_child(UI.label(tr("RENEWS_IN") % LocalizationManager.duration(left), "small", UI.MUTED))
		v.add_child(head)
		for m: Dictionary in _sorted(list, Catalog.missions):
			v.add_child(_entry(m, Catalog.missions[m.id], "MISSION_", "mission", ICONS[cat]))


## Premi pronti da riscuotere: [tipo, id].
func _ready_list() -> Array:
	var out := []
	for x: Array in [["mission", AccountManager.profile.missions, Catalog.missions], ["achievement", AccountManager.profile.achievements, Catalog.achievements]]:
		for m: Dictionary in x[1]:
			if x[2].has(m.id) and not m.claimed and m.progress >= float(x[2][m.id].goal):
				out.append([x[0], m.id])
	return out


func _claim_all() -> void:
	var got := 0
	for r: Array in _ready_list():
		if (await AccountManager.claim(r[0], r[1])).get("ok", false):
			got += 1
	if got > 0:
		SceneManager.toast(tr("CLAIMED"), "check")
		AudioManager.ui("coin")


func _sorted(list: Array, defs: Dictionary) -> Array:
	var out := list.filter(func(m: Dictionary) -> bool: return defs.has(m.id))
	var rank := func(m: Dictionary) -> float: return 2.0 if m.claimed else (0.0 if m.progress >= float(defs[m.id].goal) else 1.0 - 0.9 * m.progress / float(defs[m.id].goal))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rank.call(a) < rank.call(b))
	return out


func _entry(m: Dictionary, def: Dictionary, prefix: String, kind: String, icon_name: String) -> Control:
	var goal := float(def.goal)
	var done: bool = m.progress >= goal
	var shown := MissionRules.shown_progress(m, def)
	var right := []
	if not m.claimed:
		var bar := Meter.make(shown / goal, UI.DNA if done else UI.ACCENT, 7)
		bar.custom_minimum_size.x = 130 if not UI.touch() else 84
		var count := UI.label("%s / %s" % [LocalizationManager.number(floorf(shown)), LocalizationManager.number(goal)], "small", UI.MUTED)
		count.custom_minimum_size.x = 96
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		right = [bar, count, MenuPage.dna_label(int(def.dna), true), UI.label("+%d XP" % int(def.xp), "small", UI.ACCENT_2)]
	if m.claimed:
		right.append(UI.icon("check", 24, UI.ACCENT))
	elif done:
		right.append(UI.button("CLAIM", "", "primary", func() -> void:
			if SceneManager.check(await AccountManager.claim(kind, m.id), "CLAIMED"):
				AudioManager.ui("coin")))
	var p := MenuPage.row(icon_name, prefix + str(m.id).to_upper(), "", right, UI.DNA if done and not m.claimed else UI.ACCENT)
	if m.claimed:
		p.modulate.a = 0.55
	return p
