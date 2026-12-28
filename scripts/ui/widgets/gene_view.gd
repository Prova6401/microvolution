class_name GeneView
extends RefCounted
## Come si mostrano i caratteri genetici: gli stessi pezzi per la scelta nella metamorfosi, il genoma e la partita.
## Ogni tipo di effetto ha titolo e simbolo propri, oltre al colore.

enum Fact {GOOD, BAD, SOMETIMES, SOMETIMES_BAD}

const HEADS := [["GV_GOOD", "check"], ["GV_BAD", "minus"], ["GV_WHEN_GOOD", "clock"], ["GV_WHEN_BAD", "warning"]]
## Voci mostrate per prime nelle schede piccole: quelle che cambiano di più il modo di giocare.
const CARD_FACTS := 3
## Stati raccontati in partita: [icona, colore]
const LIVE := {"photo": ["light", Color("ffd86b")], "osmosis": ["nutrients", Color("9fd8ff")], "ambush": ["gene_carn_ambusher", Color("d9b26b")], "camo": ["leaf", Color("7fe08a")],
	"host": ["gene_carn_parasite", Color("ff9fb0")], "filter": ["gene_omni_filter_feeder", Color("8fe9ff")], "home": ["home_zone", Color("ffc56b")], "variety": ["diet", Color("8df5a6")],
	"spite": ["gene_herb_defensive_toxin", Color("d9f24a")], "venom": ["at_venom", Color("d9f24a")], "stress": ["warning", Color("ff7f8a")], "near": ["friends", Color("6cb8ff")], "pack": ["friends", Color("ff9f6b")],
	"herd": ["friends", Color("8df5a6")], "veg": ["leaf", Color("7fe08a")], "benthic": ["seabed", Color("d9b26b")], "pelagic": ["wave", Color("6cb8ff")], "dark": ["dark", Color("b7a4ff")], "migrating": ["compass", Color("8fe9ff")], "bad": ["warning", Color("ffc56b")]}


static func t(key: String) -> String:
	return TranslationServer.translate(key)


static func world(step: int) -> String:
	return t("STAGE_" + str(Catalog.stage(step).id).to_upper())


static func tint(id: String) -> Color:
	return Color(str(Genetics.def(id).tint)).lightened(0.12)


static func plain(text: String, kind: String = "small", color: Color = UI.TEXT, wrap: bool = true) -> Label:
	var l := UI.label(text, kind, color, wrap)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	return l


static func fact(fx: Array) -> Fact:
	if fx.size() > 2:
		return Fact.SOMETIMES if Genetics.helps(fx) else Fact.SOMETIMES_BAD
	return Fact.GOOD if Genetics.helps(fx) else Fact.BAD


static func fact_color(kind: Fact) -> Color:
	return UI.good() if kind == Fact.GOOD else (UI.bad() if kind == Fact.BAD else (UI.ACCENT_2 if kind == Fact.SOMETIMES else UI.WARN))


## Una riga: simbolo, effetto in parole e, in partita, se adesso è acceso.
static func fact_row(fx: Array, live: Dictionary = {}) -> Control:
	var kind := fact(fx)
	var on := fx.size() < 3 or float(live.get(fx[2], 0.0)) > 0.02
	var faded := not live.is_empty() and not on
	var color := UI.FAINT if faded else fact_color(kind)
	var icon := Genetics.effect_icon(fx) if fx.size() > 2 else str(HEADS[kind][1])
	var row := UI.hbox(UI.S2, [UI.icon(icon, 20, color), UI.expand(plain(Genetics.words(fx), "small", UI.MUTED if faded else UI.TEXT))])
	if fx.size() > 2 and not live.is_empty():
		var v := clampf(float(live.get(fx[2], 0.0)), 0.0, 1.0)
		var state := plain(t("GV_OFF") if not on else (t("GV_ON") if v > 0.99 else "%s %d%%" % [t("GV_ON"), roundi(v * 100.0)]), "caption", color, false)
		row.add_child(state)
	return row


## Tutti gli effetti, divisi in quattro gruppi con titolo.
static func facts(id: String, live: Dictionary = {}) -> VBoxContainer:
	var v := UI.vbox(UI.S3)
	UI.expand(v)
	for kind: int in HEADS.size():
		var list: Array = Genetics.def(id).fx.filter(func(fx: Array) -> bool: return fact(fx) == kind)
		if list.is_empty():
			continue
		var group := UI.vbox(5, [UI.label(HEADS[kind][0], "caption", fact_color(kind))])
		for fx: Array in list:
			group.add_child(fact_row(fx, live))
		v.add_child(group)
	return v


## Riassunto breve per le schede: prima i pregi più forti, poi il difetto più pesante.
static func brief(id: String) -> VBoxContainer:
	var v := UI.vbox(4)
	var fx: Array = Genetics.def(id).fx
	var good := fx.filter(func(x: Array) -> bool: return Genetics.helps(x))
	var bad := fx.filter(func(x: Array) -> bool: return not Genetics.helps(x))
	bad.sort_custom(func(a: Array, b: Array) -> bool: return absf(a[1]) > absf(b[1]))
	for x: Array in good.slice(0, CARD_FACTS - mini(bad.size(), 1)) + bad.slice(0, 1):
		v.add_child(fact_row(x))
	return v


static func head(id: String, big: bool, extra: String = "") -> Control:
	var texts := UI.vbox(0, [plain(Genetics.title(id), "title" if big and not UI.touch() else "heading")])
	var role := "ROLE_" + str(Genetics.def(id).role).to_upper()
	texts.add_child(plain(t(role) if extra == "" else "%s · %s" % [t(role), extra], "small", tint(id)))
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return UI.hbox(UI.S3, [UI.icon(Genetics.icon(id), (58 if big else 40) if not UI.touch() else (44 if big else 32), tint(id)), UI.expand(texts)])


## Scheda da premere: una delle quattro alternative.
## bp e have: il corpo su cui mostrare la mutazione, con i caratteri che ha già.
static func card(id: String, action: Callable, bp: Dictionary = {}, have: PackedStringArray = []) -> GlassButton:
	var touch := UI.touch()
	var v := UI.vbox(UI.S3 if not touch else UI.S2, [head(id, false), plain(Genetics.about(id), "small", UI.MUTED)])
	if not touch:
		v.add_child(plain(Genetics.play(id), "small", UI.ACCENT))
		var look := CreatureDisplay.make({}, Vector2(80, 120))
		look.fill = 0.88
		look.set_blueprint(bp, have + PackedStringArray([id]))
		v.add_child(UI.expand(look, true))
	v.add_child(brief(id))
	var b := GlassButton.new()
	b.setup("", "", "normal")
	b.set_content(v, Vector4(18, 18, 18, 18) if not touch else Vector4(12, 9, 12, 9), 22.0)
	b.accessibility_name = Genetics.title(id)
	b.pressed.connect(action)
	return UI.expand(b, true)


static func synergy(s: Dictionary) -> Control:
	var need: Array = s.need
	var names := PackedStringArray()
	for n: String in need:
		names.append(t("SPEC_" + n.get_slice(":", 1).to_upper()) if n.begins_with("spec:") else Genetics.title(n))
	return UI.hbox(UI.S2, [UI.icon("spark", 20, UI.DNA), UI.expand(UI.vbox(1, [plain(" + ".join(names), "small", UI.DNA), plain(t("SYN_" + str(s.id).to_upper()), "small", UI.MUTED)]))])


## Sinergie che questo carattere accenderebbe con ciò che l'essere ha già.
static func new_synergies(id: String, have: PackedStringArray, spec: String) -> Array:
	var before := Genetics.synergies(have, spec)
	return Genetics.synergies(have + PackedStringArray([id]), spec).filter(func(s: Dictionary) -> bool: return not before.has(s))


## Tutto ciò che i caratteri danno insieme: pregi e difetti permanenti già sommati e dentro i limiti, poi quelli che dipendono dal luogo.
static func totals(genes: PackedStringArray, live: Dictionary = {}) -> Control:
	var sum := Genetics.totals(genes)
	var all: Array = sum.keys().map(func(key: String) -> Array: return [key, sum[key]]) + Genetics.sometimes(genes)
	var v := UI.vbox(6)
	for kind: int in HEADS.size():
		var list := all.filter(func(fx: Array) -> bool: return fact(fx) == kind)
		if list.is_empty():
			continue
		v.add_child(UI.label(HEADS[kind][0], "caption", fact_color(kind)))
		var f := UI.flow(6)
		for fx: Array in list:
			f.add_child(_total(fx, kind, live))
		v.add_child(f)
	return v


static func _total(fx: Array, kind: int, live: Dictionary) -> Control:
	var off := fx.size() > 2 and not live.is_empty() and float(live.get(fx[2], 0.0)) <= 0.02
	var c := UI.panel(UI.Glass.CLEAR, 0, 12)
	c.set_padding(Vector4(9, 4, 10, 4))
	c.add_child(UI.hbox(5, [UI.icon(Genetics.effect_icon(fx) if fx.size() > 2 else str(HEADS[kind][1]), 15, UI.FAINT if off else fact_color(kind)), plain(Genetics.words(fx), "caption", UI.FAINT if off else UI.TEXT, false)]))
	return c


## Foglio di un carattere, da aprire in una finestra. state: "" scelto, altrimenti perché non lo è.
static func sheet(id: String, state: String = "", live: Dictionary = {}) -> Control:
	var v := UI.vbox(UI.S3, [head(id, true, world(int(Genetics.def(id).step)))])
	if state != "":
		v.add_child(UI.hbox(UI.S2, [UI.icon("lock" if state == "GV_LOST" else "clock", 20, UI.WARN), UI.expand(UI.label(state, "small", UI.WARN, true))]))
	v.add_child(plain(Genetics.about(id), "body", UI.MUTED))
	v.add_child(plain(Genetics.play(id), "body", UI.ACCENT))
	v.add_child(UI.separator())
	v.add_child(facts(id, live))
	return v


# --- in partita ---------------------------------------------------------------

## Che cosa stanno facendo adesso i caratteri: [{key, icon, tint, level, on, title, text}]. Il primo è il più importante.
static func now(client: GameClient) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var values: Dictionary = client.bio.get("c", {})
	for key: String in values:
		if not LIVE.has(key):
			continue
		var v := float(values[key])
		var on := v > 0.02
		var text := ""
		var pct := roundi(absf(v) * 100.0)
		match key:
			"photo":
				var light := roundi(float(client.bio.get("l", 1.0)) * 100.0)
				text = (t("LIVE_PHOTO_ON") if v >= 0.6 else t("LIVE_PHOTO_LOW")) % light if on else t("LIVE_PHOTO_OFF")
			"osmosis": text = t("LIVE_OSMOSIS_ON") % pct if v > 0.2 else t("LIVE_OSMOSIS_OFF")
			"ambush":
				on = v >= 1.0
				text = t("LIVE_AMBUSH_ON") if on else (t("LIVE_AMBUSH_REST") if v < 0.0 else (t("LIVE_AMBUSH_WAIT") if v > 0.0 else t("LIVE_AMBUSH_OFF")))
			"camo": text = t("LIVE_CAMO_ON") % pct if on else t("LIVE_CAMO_OFF")
			"host":
				on = v >= 1.0
				text = t("LIVE_HOST_ON") if on else (t("LIVE_HOST_REST") if v < 0.0 else t("LIVE_HOST_READY"))
			"filter": text = t("LIVE_FILTER_ON") if on else t("LIVE_FILTER_OFF")
			"home":
				on = v >= 1.0
				text = t("LIVE_HOME_ON") if on else (t("LIVE_HOME_AWAY") if v < 0.0 else (t("LIVE_HOME_WAIT") if v > 0.0 else t("LIVE_HOME_OFF")))
			"variety":
				on = v > 0.0
				text = t("LIVE_VARIETY_ON") if on else (t("LIVE_VARIETY_BAD") if v < 0.0 else t("LIVE_VARIETY_OFF"))
			"stress": text = t("LIVE_STRESS_ON") % pct
			"near", "pack", "herd": text = t("LIVE_%s_ON" % key.to_upper()) % int(client.bio.get("n", 1)) if on else t("LIVE_%s_OFF" % key.to_upper())
			"spite", "venom": text = t("LIVE_%s_%s" % [key.to_upper(), "ON" if on else "OFF"])
			_: text = t("LIVE_%s_ON" % key.to_upper()) % pct if on else t("LIVE_%s_OFF" % key.to_upper())
		out.append({"key": key, "icon": LIVE[key][0], "tint": LIVE[key][1], "level": v, "on": on, "bad": key in ["stress", "bad"] or (key == "variety" and v < 0.0), "title": t("LIVE_" + key.to_upper()), "text": text})
	return out


static func live_row(s: Dictionary) -> Control:
	var color: Color = (UI.WARN if s.bad else s.tint) if s.on or s.bad else UI.FAINT
	return UI.hbox(UI.S3, [UI.icon(s.icon, 26, color), UI.expand(UI.vbox(0, [plain(s.title, "small", UI.TEXT if s.on else UI.MUTED), plain(s.text, "small", color if s.on else UI.MUTED)]))])
