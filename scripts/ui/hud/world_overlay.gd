class_name WorldOverlay
extends Control
## Informazioni ancorate al mondo ma disegnate in pixel: nomi, vita, frecce ai bordi, testi fluttuanti, ping.

var client: GameClient
var layer: CreatureLayer
var to_screen: Callable
var guides: Array[Dictionary] = []      ## {p, icon, color, text, always} indicatori di direzione
var home := Vector2.INF                 ## centro del proprio territorio, per chi ne ha uno
var sight := INF                        ## raggio del campo visivo in pixel: ciò che è oltre resta nascosto
var _named := {}                        ## creatura -> animale da scrivere (vedi _choose_named)
var feel := INF                         ## fin dove si avverte una presenza nel buio
var giants: DistantGiants               ## sagome sullo sfondo: chi è un giocatore vero porta il nome
var _floats: Array[Dictionary] = []
var _clock := 0.0
var _pings: Array[Dictionary] = []


static var _pill := UI.box(Color.WHITE, 4)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(self)


func float_text(p: Vector2, text: String, color: Color, size_px: int = 18) -> void:
	if _floats.size() > 24:
		_floats.pop_front()
	_floats.append({"p": p, "t": text, "c": color, "a": 0.0, "s": size_px})


func ping(p: Vector2, kind: String, from: String) -> void:
	_pings = _pings.filter(func(x: Dictionary) -> bool: return x.from != from)
	_pings.append({"p": p, "k": kind, "from": from, "a": 0.0})


static func ping_icon(kind: String) -> String:
	return {"follow": "friends", "danger": "warning", "food": "diet", "help": "heart", "retreat": "exit", "attack": "ab_bite", "evolve": "chamber", "done": "check", "mark": "flag"}.get(kind, "flag")


static func ping_color(kind: String) -> Color:
	return {"danger": UI.bad(), "help": UI.WARN, "attack": UI.bad(), "retreat": UI.WARN, "food": UI.good(), "evolve": UI.ACCENT_2}.get(kind, UI.ACCENT)


func pings() -> Array[Dictionary]:
	return _pings


func _process(delta: float) -> void:
	_clock += delta
	for i in range(_floats.size() - 1, -1, -1):
		_floats[i].a += delta
		if _floats[i].a > 1.1:
			_floats.remove_at(i)
	for i in range(_pings.size() - 1, -1, -1):
		_pings[i].a += delta
		if _pings[i].a > 9.0:
			_pings.remove_at(i)
	queue_redraw()


func _draw() -> void:
	if client == null or client.world == null:
		return
	_giant_names()
	_territory()
	_auras()
	_names()
	for p in _pings:
		_marker(p.p, ping_icon(p.k), ping_color(p.k), "%s · %s" % [p.from, tr("PING_" + p.k.to_upper())], 1.0 - smoothstep(8.0, 9.0, p.a), true)
	for g in guides:
		_marker(g.p, g.icon, g.color, g.get("text", ""), 1.0, g.get("always", false))
	var font := UI.font("bold")
	for f in _floats:
		var u: float = f.a / 1.1
		var at: Vector2 = to_screen.call(f.p) + Vector2(0, -26.0 - 34.0 * (1.0 - pow(1.0 - u, 2.0)))
		var w := font.get_string_size(f.t, HORIZONTAL_ALIGNMENT_LEFT, -1, f.s).x
		draw_string_outline(font, at - Vector2(w * 0.5, 0), f.t, HORIZONTAL_ALIGNMENT_LEFT, -1, f.s, 5, Color(0, 0.05, 0.08, 0.7 * (1.0 - u * u)))
		draw_string(font, at - Vector2(w * 0.5, 0), f.t, HORIZONTAL_ALIGNMENT_LEFT, -1, f.s, Color(f.c, 1.0 - u * u))


## Chi è negli stadi successivi: nome tenue sotto la sua sagoma lontana.
func _giant_names() -> void:
	if giants == null or not SettingsManager.read("show_names"):
		return
	var font := UI.font("medium")
	var fs := UI.text_size("small")
	for g in giants.list:
		if g.name == "" or not g.view.visible:
			continue
		var at: Vector2 = giants.position + g.pos * giants.scale.x + Vector2(0, g.share * size.x * 0.16 + 14.0)
		if not _in_sight(at, 0.0):
			continue
		var w := font.get_string_size(g.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_circle(at + Vector2(-w * 0.5 - 11.0, -5.0), 4.0, Color(UI.HUMAN, 0.6))
		draw_string(font, at - Vector2(w * 0.5, 0), g.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UI.TEXT, 0.5))


## Confine del proprio territorio: un cerchio tratteggiato, tenue quando si è dentro.
func _territory() -> void:
	if home == Vector2.INF:
		return
	var zoom: float = (to_screen.call(Vector2(1, 0)) - to_screen.call(Vector2.ZERO)).x
	var c: Vector2 = to_screen.call(home)
	var r := float(Catalog.genetics.home.radius) * zoom
	var inside := home.distance_to(client.render_pos) < float(Catalog.genetics.home.radius)
	for i in 36:
		var a := TAU * i / 36.0
		if Rect2(Vector2.ZERO, size).grow(60.0).has_point(c + Vector2.from_angle(a) * r):
			draw_arc(c, r, a, a + TAU / 72.0, 4, Color(UI.WARN, 0.28 if inside else 0.5), 3.0, true)


## Potenziamenti visibili a tutti: campo della calamita, bolla dello scudo, scintille dei punti doppi; e l'alone del pesce d'oro.
func _auras() -> void:
	var zoom: float = (to_screen.call(Vector2(1, 0)) - to_screen.call(Vector2.ZERO)).x
	for id: int in layer.bodies:
		var b: CreatureLayer.Body = layer.bodies[id]
		var bits := b.entity.boosts
		var signs := b.entity.signs
		if (bits == 0 and signs == 0 and id != client.my_id) or not b.on_screen or b.entity.health <= 0.0:
			continue
		var c: Vector2 = to_screen.call(b.entity.pos)
		var r := maxf(b.radius * zoom, 9.0)
		if not _in_sight(c, r):
			continue
		var load := client.charge() if id == client.my_id else (1.0 if bits & SimCreature.SIGN_CHARGE else 0.0)
		if load > 0.15:      # colpo potente in arrivo: si vede da fuori, e chi è attento fa in tempo a scansarsi
			for i in 2:
				draw_arc(c, r * lerpf(2.3, 1.25, fmod(_clock * 2.2 + i * 0.5, 1.0)), 0, TAU, 40, Color(UI.WARN, 0.5 * load * fmod(_clock * 2.2 + i * 0.5, 1.0)), 2.5, true)
			draw_arc(c, r * 1.25, b.entity.angle - PI * load, b.entity.angle + PI * load, 40, Color(UI.WARN if load < 0.98 else Color.WHITE, 0.85), 3.0, true)
		if bits & SimCreature.SIGN_WOUND:
			for i in 3:
				var u := fmod(_clock * 1.1 + i / 3.0, 1.0)
				draw_circle(c + Vector2(sin(i * 2.6) * r * 0.6, r * (0.5 + u)), 3.2 * (1.0 - u * 0.6), Color(Color("ff6a5c"), 0.8 * (1.0 - u)), true, -1.0, true)
		if signs:
			_signs(signs, c, r, b.entity.angle)
		if bits & 1:
			var tint := BoostRow.color("magnet")
			for i in 3:
				var u := fmod(_clock * 0.9 + i / 3.0, 1.0)
				draw_arc(c, r * lerpf(3.6, 1.3, u), 0, TAU, 48, Color(tint, 0.42 * sin(u * PI)), 2.0, true)
		if bits & 2:
			for i in 5:
				var p := c + Vector2.from_angle(_clock * 1.7 + TAU * i / 5.0) * r * (1.55 + 0.12 * sin(_clock * 5.0 + i))
				_spark(p, 4.5 + 1.5 * sin(_clock * 7.0 + i * 2.0), Color(BoostRow.color("double"), 0.9))
		if bits & 4:
			var back := -Vector2.from_angle(b.entity.angle)
			for i in 3:
				var side := back.orthogonal() * r * 0.45 * (i - 1)
				var from := c + back * r * 1.2 + side
				draw_line(from, from + back * r * (0.9 + 0.35 * sin(_clock * 17.0 + i)), Color(BoostRow.color("turbo"), 0.55), 2.5, true)
		if bits & 8:
			var tint := BoostRow.color("shield")
			draw_circle(c, r * 1.6, Color(tint, 0.13))
			draw_arc(c, r * 1.6, 0, TAU, 56, Color(tint, 0.75 + 0.2 * sin(_clock * 6.0)), 2.6, true)
			draw_arc(c, r * 1.48, -2.5, -1.1, 20, Color(1, 1, 1, 0.45), 2.0, true)
		if bits & SimCreature.MARK_GOLD:
			var gold := Color("ffd34d")
			draw_circle(c, r * (2.1 + 0.15 * sin(_clock * 4.0)), Color(gold, 0.16))
			draw_arc(c, r * 1.9, 0, TAU, 48, Color(gold, 0.6), 2.0, true)
			for i in 6:
				_spark(c + Vector2.from_angle(-_clock * 1.3 + TAU * i / 6.0) * r * 1.9, 5.0 + 2.0 * sin(_clock * 6.0 + i), Color(gold, 0.95))
		if bits & SimCreature.MARK_RIVAL:      # cresce insieme a te: è la concorrenza da tenere d'occhio
			draw_texture_rect(UI.icon_texture("crown"), Rect2(c - Vector2(9, r * 1.35 + 40.0), Vector2(18, 18)), false, Color(UI.WARN, 0.9 * b.fade))


## Caratteri genetici all'opera, visti da chiunque: ognuno ha una forma sua, non solo un colore.
func _signs(signs: int, c: Vector2, r: float, angle: float) -> void:
	if signs & Biology.Sign.GLOW:      # luce che diventa energia: raggi corti che salgono
		for i in 4:
			var u := fmod(_clock * 0.5 + i * 0.25, 1.0)
			var p := c + Vector2.from_angle(TAU * i / 4.0 + _clock * 0.3) * r * lerpf(2.0, 1.2, u)
			draw_circle(p, 3.4, Color(Color("ffe58a"), 0.55 * sin(u * PI)), true, -1.0, true)
	if signs & Biology.Sign.HOOKED:      # agganciato a un corpo: due archi che stringono
		var pull := 1.35 + 0.1 * sin(_clock * 9.0)
		for side in 2:
			draw_arc(c, r * pull, angle - 0.5 + side * PI, angle + 0.5 + side * PI, 16, Color(Color("ff9fb0"), 0.85), 3.5, true)
	if signs & Biology.Sign.TOXIC:      # avvelenato: goccioline verdi
		for i in 3:
			var u := fmod(_clock * 0.8 + i / 3.0, 1.0)
			draw_circle(c + Vector2(sin(i * 2.1 + _clock) * r * 0.8, r * (0.2 - 1.3 * u)), 3.6 * (1.0 - 0.5 * u), Color(Color("b6f23c"), 0.8 * (1.0 - u)), false, 1.6, true)
	if signs & Biology.Sign.RAGE:      # branco in caccia: tacche davanti al muso
		for i in 3:
			var a := angle + (i - 1) * 0.38
			var from := c + Vector2.from_angle(a) * r * (1.55 + 0.06 * sin(_clock * 8.0))
			draw_line(from, from + Vector2.from_angle(a) * r * 0.3, Color(Color("ff9f4d"), 0.7), 3.0, true)
	if signs & Biology.Sign.SIEVE:      # filtro in funzione: trattini che entrano dal davanti
		for i in 4:
			var u := fmod(_clock * 1.2 + i * 0.25, 1.0)
			var a := angle + (i - 1.5) * 0.3
			var p := c + Vector2.from_angle(a) * r * lerpf(2.3, 1.15, u)
			draw_line(p, p - Vector2.from_angle(a) * r * 0.2, Color(Color("9fe8ff"), 0.6 * sin(u * PI)), 2.0, true)
	if signs & Biology.Sign.HOME:      # nel proprio territorio: arco basso, come un nido
		draw_arc(c, r * 1.5, 0.35, PI - 0.35, 24, Color(Color("ffc56b"), 0.6), 3.0, true)
	if signs & Biology.Sign.RUSH:      # in corsa lunga: scie sottili ai fianchi
		var back := -Vector2.from_angle(angle)
		for side: float in [-1.0, 1.0]:
			var from := c + back * r * 0.5 + back.orthogonal() * side * r * 0.75
			draw_line(from, from + back * r * (1.2 + 0.2 * sin(_clock * 6.0 + side)), Color(Color("9fd8ff"), 0.4), 2.0, true)


func _spark(p: Vector2, r: float, color: Color) -> void:
	var k := r * 0.3
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(k, -k), p + Vector2(r, 0), p + Vector2(k, k), p + Vector2(0, r), p + Vector2(-k, k), p + Vector2(-r, 0), p + Vector2(-k, -k)]), color)


## Una creatura è nel campo visivo? Il bordo del corpo basta.
func _in_sight(p: Vector2, r: float) -> bool:
	return sight == INF or p.distance_to(to_screen.call(client.render_pos)) - r < sight


## Presenza avvertita ma non vista (antenne, linea laterale, sonar): un'onda nel buio, senza dire che cos'è.
func _presence(at: Vector2, r: float, big: bool) -> void:
	var u := fmod(_clock * 0.8 + at.x * 0.003, 1.0)
	var tint := UI.bad() if big else UI.ACCENT
	draw_arc(at, clampf(r, 8.0, 46.0) * lerpf(0.5, 1.5, u), 0, TAU, 30, Color(tint, 0.55 * sin(u * PI)), 2.0, true)
	draw_circle(at, 3.0, Color(tint, 0.5), true, -1.0, true)


func _figure(font: Font, at: Vector2, icon_name: String, text: String, fs: int, color: Color, a: float) -> float:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var s := fs * 0.95
	draw_texture_rect(UI.icon_texture(icon_name), Rect2(at + Vector2(0, -s * 0.88), Vector2(s, s)), false, Color(color, a))
	draw_string_outline(font, at + Vector2(s + 1.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0.05, 0.08, 0.7 * a))
	draw_string(font, at + Vector2(s + 1.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UI.TEXT, a))
	return s + 1.0 + w


func _bar(c: Color) -> StyleBoxFlat:
	_pill.bg_color = c
	return _pill


## Che animale è: un solo cartellino per specie, su quello più vicino, così un branco non riempie lo schermo di scritte.
func _choose_named(show_names: bool) -> void:
	var before := _named
	_named = {}
	if not show_names:
		return
	var me: Vector2 = client.render_pos
	var best := {}      # specie -> [distanza, id]
	for id: int in layer.bodies:
		var b: CreatureLayer.Body = layer.bodies[id]
		var e := b.entity
		if id == client.my_id or not b.on_screen or e.health <= 0.0 or b.mass < client.my_mass * 0.02:
			continue
		var kin := client.kin(e)
		if e.folk == "" and not kin or e.kind == SimCreature.Kind.PLAYER:
			continue
		var text := Species.title(e.folk)
		if kin:
			text = tr("KIN") if text == "" else "%s · %s" % [tr("KIN"), text]
		if e.kind == SimCreature.Kind.BOT:
			_named[id] = text
			continue
		var d := e.pos.distance_to(me) * (0.7 if before.has(id) else 1.0)      # chi ha già il cartellino lo tiene, se resta vicino
		if not best.has(text) or d < best[text][0]:
			best[text] = [d, id]
	for text: String in best:
		_named[best[text][1]] = text


func _names() -> void:
	var show_names: bool = SettingsManager.read("show_names")
	var font := UI.font("medium")
	var fs := UI.text_size("caption")
	var zoom: float = (to_screen.call(Vector2(1, 0)) - to_screen.call(Vector2.ZERO)).x
	_choose_named(show_names)
	for id: int in layer.bodies:
		var b: CreatureLayer.Body = layer.bodies[id]
		var e := b.entity
		if not b.on_screen or e.health <= 0.0:
			continue
		var mine := id == client.my_id
		var a := clampf(b.fade * 1.4 - 0.3, 0.0, 1.0)
		if a < 0.03:
			continue
		var r := b.radius * zoom
		var spot: Vector2 = to_screen.call(e.pos)
		if not mine and not e.mate and not _in_sight(spot, r):
			if spot.distance_to(to_screen.call(client.render_pos)) - r < feel:
				_presence(spot, r, b.mass > client.my_mass * 1.3)
			continue
		var at := spot - Vector2(0, r * 1.35 + 12.0)
		var tag: bool = show_names and not mine and e.kind != SimCreature.Kind.FAUNA
		if e.mate:
			draw_arc(to_screen.call(e.pos), r * 1.5, 0, TAU, 40, Color(UI.ACCENT, 0.32 * a), 2.0, true)
		if e.kind == SimCreature.Kind.BOSS:
			tag = true
		var kin := not mine and client.kin(e)
		if kin:      # due archi intorno: è un simile, non si mangia
			for side: float in [0.0, PI]:
				draw_arc(spot, r * 1.4, side - 0.5, side + 0.5, 12, Color(UI.KIN, 0.6 * a), 2.0, true)
		var folk: String = _named.get(id, "")
		# Vita e attacco in numeri, accanto alla barra. Le prede minuscole restano pulite finché non sono ferite.
		if e.health < 0.97 or (not mine and e.stats and (e.kind != SimCreature.Kind.FAUNA or b.mass > client.my_mass * 0.12)):
			var w := clampf(r * 2.0, 46.0, 130.0)
			if e.stats:
				var hp := Progression.short(ceilf(e.health * e.stats.max_health(b.mass)))
				var hit := Progression.short(e.stats.attack_power(b.mass))
				var bold := UI.font("bold")
				var both := bold.get_string_size(hp + hit, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + fs * 1.9 + 10.0
				var x := at.x - both * 0.5
				x += _figure(bold, Vector2(x, at.y - 7.0), "heart", hp, fs, UI.good(), 0.95 * a) + 8.0
				_figure(bold, Vector2(x, at.y - 7.0), "at_" + e.stats.styles[0], hit, fs, UI.WARN, 0.95 * a)
			draw_style_box(_bar(Color(0, 0.05, 0.08, 0.6 * a)), Rect2(at.x - w * 0.5 - 1.5, at.y - 4.5, w + 3.0, 8))
			draw_style_box(_bar(Color(UI.good() if e.health > 0.35 else UI.bad(), 0.95 * a)), Rect2(at.x - w * 0.5, at.y - 3, maxf(w * e.health, 5.0), 5))
			at.y -= 11.0 + (fs + 2.0 if e.stats else 0.0)
		if tag or folk != "":
			var c := UI.TEXT if tag else UI.MUTED
			if kin:
				c = UI.KIN
			elif e.mate:
				c = UI.ACCENT
			elif b.mass > client.my_mass * 1.6:
				c = UI.bad()
			elif b.mass < client.my_mass * 0.6:
				c = UI.good()
			var text := tr("BOSS_NAME") if e.kind == SimCreature.Kind.BOSS else (e.name if tag else folk)
			if tag and folk != "" and e.kind == SimCreature.Kind.BOT:
				text += " · " + folk
			if e.kind == SimCreature.Kind.PLAYER:
				var half_w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5
				draw_circle(at - Vector2(half_w + 9.0, 4.5), 4.5, Color(1, 1, 1, 0.9 * a))
				draw_circle(at - Vector2(half_w + 9.0, 4.5), 3.4, Color(UI.HUMAN, a))
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string_outline(font, at - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0.05, 0.08, 0.6 * a))
			draw_string(font, at - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(c, 0.92 * a))


## Icona sul posto se visibile, altrimenti freccia lungo il bordo dello schermo.
func _marker(p: Vector2, icon_name: String, color: Color, text: String, alpha: float, on_spot: bool) -> void:
	var s: Vector2 = to_screen.call(p)
	var area := Rect2(Vector2(70, 90), size - Vector2(140, 210)) if not UI.touch() else Rect2(Vector2(46, 84) + Vector2(UI.safe.x, UI.safe.y), size - Vector2(92 + UI.safe.x + UI.safe.z, 150 + UI.safe.y + UI.safe.w))
	var tex := UI.icon_texture(icon_name)
	var inside := area.has_point(s)
	if inside and not on_spot:
		return
	var at := s - Vector2(0, 44) if inside else _clamp_to(area, s)
	if UI.touch() and not inside:      # con le dita i bordi sono occupati dai comandi: la freccia gira attorno alla creatura
		var mid := size * 0.5
		at = mid + (s - mid).normalized() * minf(size.x, size.y) * 0.34
	var dir := (s - at).normalized()
	draw_circle(at + Vector2(0, 2.5), 19.5, Color(0, 0.04, 0.07, 0.4 * alpha), true, -1.0, true)
	if dir != Vector2.ZERO:      # goccia: il corpo tondo e la punta verso la meta
		var side := dir.orthogonal() * 13.0
		draw_colored_polygon(PackedVector2Array([at + dir * 33.0, at + dir * 11.0 + side, at + dir * 11.0 - side]), Color(color, alpha))
	draw_circle(at, 18.5, Color(color, alpha), true, -1.0, true)
	draw_arc(at, 15.5, -2.5, -0.9, 20, Color(1, 1, 1, 0.55 * alpha), 2.0, true)
	draw_texture_rect(tex, Rect2(at - Vector2(12, 12), Vector2(24, 24)), false, Color(UI.INK, alpha))
	if text != "":
		var font := UI.font("medium")
		var fs := UI.text_size("caption")
		var meters := "" if inside else "  %d" % roundi(p.distance_to(client.render_pos) / 10.0)
		var w := font.get_string_size(text + meters, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := clampf(at.x - w * 0.5, 8.0, size.x - w - 8.0)
		var y := at.y - 26.0 if inside or at.y > 120.0 else at.y + 38.0
		draw_string_outline(font, Vector2(x, y), text + meters, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0.05, 0.08, 0.7 * alpha))
		draw_string(font, Vector2(x, y), text + meters, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UI.TEXT, alpha))


func _clamp_to(area: Rect2, s: Vector2) -> Vector2:
	var c := area.get_center()
	var d := s - c
	if d == Vector2.ZERO:
		return c
	var k := minf(area.size.x * 0.5 / maxf(absf(d.x), 0.01), area.size.y * 0.5 / maxf(absf(d.y), 0.01))
	return c + d * minf(k, 1.0)
