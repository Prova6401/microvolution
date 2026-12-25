class_name WorldOverlay
extends Control
## Informazioni ancorate al mondo ma disegnate in pixel: nomi, vita, frecce ai bordi, testi fluttuanti, ping.

var client: GameClient
var layer: CreatureLayer
var to_screen: Callable
var guides: Array[Dictionary] = []      ## {p, icon, color, text, always} indicatori di direzione
var sight := 600.0                      ## raggio di percezione in unità mondo
var _floats: Array[Dictionary] = []
var _pings: Array[Dictionary] = []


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


func _names() -> void:
	var show_names: bool = SettingsManager.read("show_names")
	var font := UI.font("medium")
	var fs := UI.text_size("caption")
	var zoom: float = (to_screen.call(Vector2(1, 0)) - to_screen.call(Vector2.ZERO)).x
	for id: int in layer.bodies:
		var b: CreatureLayer.Body = layer.bodies[id]
		var e := b.entity
		if not b.on_screen or e.health <= 0.0:
			continue
		var mine := id == client.my_id
		var a := clampf(b.fade * 1.4 - 0.3, 0.0, 1.0)
		if not mine and not e.mate:
			a *= 1.0 - smoothstep(sight * 0.75, sight * 1.1, e.pos.distance_to(client.render_pos))
		if a < 0.03:
			continue
		var r := b.radius * zoom
		var at: Vector2 = to_screen.call(e.pos) - Vector2(0, r * 1.35 + 12.0)
		var tag: bool = show_names and not mine and e.kind != SimCreature.Kind.FAUNA
		if e.mate:
			draw_arc(to_screen.call(e.pos), r * 1.5, 0, TAU, 40, Color(UI.ACCENT, 0.32 * a), 2.0, true)
		if e.kind == SimCreature.Kind.BOSS:
			tag = true
		if e.health < 0.97:
			var w := clampf(r * 2.0, 40.0, 130.0)
			draw_rect(Rect2(at.x - w * 0.5, at.y - 3, w, 5), Color(0, 0.06, 0.09, 0.65 * a))
			draw_rect(Rect2(at.x - w * 0.5, at.y - 3, w * e.health, 5), Color(UI.good() if e.health > 0.35 else UI.bad(), 0.9 * a))
			at.y -= 11.0
		if tag:
			var c := UI.TEXT
			if e.mate:
				c = UI.ACCENT
			elif b.mass > client.my_mass * 1.6:
				c = UI.bad()
			elif b.mass < client.my_mass * 0.6:
				c = UI.good()
			var text := e.name if e.kind != SimCreature.Kind.BOSS else tr("BOSS_NAME")
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string_outline(font, at - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0.05, 0.08, 0.6 * a))
			draw_string(font, at - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(c, 0.92 * a))


## Icona sul posto se visibile, altrimenti freccia lungo il bordo dello schermo.
func _marker(p: Vector2, icon_name: String, color: Color, text: String, alpha: float, on_spot: bool) -> void:
	var s: Vector2 = to_screen.call(p)
	var area := Rect2(Vector2(70, 90), size - Vector2(140, 210))
	var tex := UI.icon_texture(icon_name)
	var inside := area.has_point(s)
	if inside and not on_spot:
		return
	var at := s - Vector2(0, 44) if inside else _clamp_to(area, s)
	draw_circle(at, 19.0, Color(0.01, 0.09, 0.13, 0.78 * alpha))
	draw_arc(at, 19.0, 0, TAU, 32, Color(color, 0.95 * alpha), 2.0, true)
	draw_texture_rect(tex, Rect2(at - Vector2(11, 11), Vector2(22, 22)), false, Color(color, alpha))
	var dir := (s - at).normalized()
	if dir != Vector2.ZERO:
		var tip := at + dir * 29.0
		var side := dir.orthogonal() * 6.0
		draw_colored_polygon(PackedVector2Array([tip, at + dir * 21.0 + side, at + dir * 21.0 - side]), Color(color, 0.95 * alpha))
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
