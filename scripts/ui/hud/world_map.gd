class_name WorldMap
extends Control
## Minimappa e mappa estesa. Mostra biomi, camere, eventi, party e ping; mai i nemici fuori dalla percezione.

signal picked(p: Vector2)

const RES := 144

var client: GameClient
var layer: CreatureLayer
var overlay: WorldOverlay
var full := false
var waypoint := Vector2.INF
var span := 1900.0                     ## unità mondo mostrate dal centro al bordo (minimappa)
var _zoom := 1.0
var _pan := Vector2.ZERO
var _drag := false
var _moved := 0.0

static var _tex: ImageTexture
static var _tex_seed := -1


## Mappa dei biomi calcolata una volta per mondo.
static func paint(world: WorldDef) -> ImageTexture:
	var key := hash([world.seed_value, world.radius, world.main_biome, world.stage])
	if _tex and _tex_seed == key:
		return _tex
	var img := Image.create(RES, RES, false, Image.FORMAT_RGBA8)
	var k := world.radius * 2.0 / RES
	for y in RES:
		for x in RES:
			var p := Vector2((x + 0.5) * k - world.radius, (y + 0.5) * k - world.radius)
			var d := p.length() / world.radius
			if d > 1.0:
				continue
			var c := Color(0, 0, 0)
			for b: Array in world.biome_blend(p):
				var bio: Dictionary = Catalog.biomes[b[0]]
				c += Color(bio.mid).lerp(Color(bio.light), 0.22) * float(b[1])
			img.set_pixel(x, y, Color(c, smoothstep(1.0, 0.97, d)))
	_tex = ImageTexture.create_from_image(img)
	_tex_seed = key
	return _tex


func _init(p_full: bool = false) -> void:
	full = p_full
	clip_contents = p_full
	mouse_filter = Control.MOUSE_FILTER_STOP if p_full else Control.MOUSE_FILTER_PASS
	focus_mode = Control.FOCUS_ALL if p_full else Control.FOCUS_NONE


func _process(_d: float) -> void:
	if is_visible_in_tree():
		queue_redraw()
	if full and is_visible_in_tree():
		var v := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
		if v.length() > 0.25:
			_pan -= v * 9.0


func _scale() -> float:
	return (minf(size.x, size.y) * 0.5 / client.world.radius) * 0.96 * _zoom if full else minf(size.x, size.y) * 0.5 / (span * client.world.view)


func _at(p: Vector2) -> Vector2:
	return size * 0.5 + (p * _scale() + _pan if full else (p - client.render_pos) * _scale())


func _gui_input(e: InputEvent) -> void:
	if not full:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			picked.emit(Vector2.INF)
			accept_event()
		return
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and e.pressed:
			zoom_by(1.2 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2, e.position)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_drag = true
				_moved = 0.0
			else:
				_drag = false
				if _moved < 8.0:
					var p: Vector2 = (e.position - size * 0.5 - _pan) / _scale()
					if p.length() < client.world.radius:
						picked.emit(p)
	elif e is InputEventMouseMotion and _drag:
		_moved += e.relative.length()
		_pan += e.relative
	elif e is InputEventMagnifyGesture:
		zoom_by(e.factor, e.position)


func zoom_by(f: float, at: Vector2 = size * 0.5) -> void:
	var before := (at - size * 0.5 - _pan) / _zoom
	_zoom = clampf(_zoom * f, 1.0, 6.0)
	_pan = at - size * 0.5 - before * _zoom
	if _zoom == 1.0:
		_pan = Vector2.ZERO


func _draw() -> void:
	if client == null or client.world == null:
		return
	var w := client.world
	var k := _scale()
	var r := w.radius * k
	var half := minf(size.x, size.y) * 0.5
	var c := _at(Vector2.ZERO)
	if full:
		draw_texture_rect(paint(w), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1, 1, 1, 0.9))
		draw_arc(c, r, 0, TAU, 96, Color(UI.ACCENT, 0.5), 2.0, true)
		for t in w.thickets:
			draw_circle(_at(t.pos), float(t.r) * k, Color(Color(Catalog.biomes[t.biome].flora[0]), 0.55))
		for rock in w.rocks:
			draw_circle(_at(rock.pos), maxf(float(rock.r) * k, 1.0), Color(Color(Catalog.biomes[w.biome_at(rock.pos)].rock).darkened(0.35), 0.9))
		var font := UI.font("bold")
		for s in w.sites:
			var text := tr("BIOME_" + str(s.biome).to_upper())
			var fs := UI.text_size("small")
			var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var p := _at(s.pos * 0.93) - Vector2(tw * 0.5, 0)
			draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0.05, 0.08, 0.65))
			draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UI.TEXT, 0.9))
	else:
		# Porzione circolare della mappa: poligono con coordinate texture.
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		for i in 48:
			var v := Vector2.from_angle(TAU * i / 48.0) * half
			pts.append(size * 0.5 + v)
			uvs.append(((client.render_pos + v / k) / w.radius) * 0.5 + Vector2(0.5, 0.5))
		draw_colored_polygon(pts, Color(0.01, 0.07, 0.1, 0.72))
		draw_colored_polygon(pts, Color(1, 1, 1, 0.8), uvs, paint(w))
	# Nella minimappa bastano le camere più vicine: in mare sono molte e affollerebbero il bordo.
	var near := range(w.chambers.size())
	if not full:
		near.sort_custom(func(i: int, j: int) -> bool: return w.chambers[i].distance_squared_to(client.render_pos) < w.chambers[j].distance_squared_to(client.render_pos))
		near = near.slice(0, 5)
	for i: int in near:
		_dot(w.chambers[i], half, "chamber", UI.ACCENT, 20.0 if full else 17.0)
	for id: int in client.events:
		var e: Dictionary = client.events[id]
		var p := Vector2(e.x, e.y)
		if full:
			draw_arc(_at(p), float(e.r) * k, 0, TAU, 40, Color(UI.WARN, 0.75), 1.6, true)
		_dot(p, half, "star" if e.type != "predator" else "skull", UI.WARN if e.type != "predator" else UI.bad(), 18.0)
	if not full and layer:
		for id: int in layer.bodies:
			var b: CreatureLayer.Body = layer.bodies[id]
			var d := b.entity.pos.distance_to(client.render_pos)
			if id != client.my_id and not b.entity.mate and d < overlay.sight * 1.05 and b.fade > 0.5 and d < span * client.world.view:
				draw_circle(_at(b.entity.pos), 2.6 if b.mass < client.my_mass * 1.6 else 4.0, Color(UI.bad() if b.mass > client.my_mass * 1.6 else UI.TEXT, 0.85))
	for m: Dictionary in client.party:
		if int(m.id) != client.my_id and int(m.get("st", 0)) == client.stage:
			var p := Vector2(m.x, m.y)
			_dot(p, half, "", UI.ACCENT if m.s != "dead" else UI.FAINT, 11.0)
			if full:
				draw_string(UI.font("medium"), _at(p) + Vector2(10, 4), m.n, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.text_size("caption"), UI.TEXT)
	if overlay:
		for g in overlay.pings():
			_dot(g.p, half, WorldOverlay.ping_icon(g.k), WorldOverlay.ping_color(g.k), 18.0)
	if waypoint != Vector2.INF:
		_dot(waypoint, half, "flag", UI.WARN, 20.0)
	var me := _at(client.render_pos)
	var f := Vector2.from_angle(client.render_angle)
	draw_colored_polygon(PackedVector2Array([me + f * 9.0, me + f.rotated(2.5) * 7.0, me - f * 2.5, me + f.rotated(-2.5) * 7.0]), Color.WHITE)
	if not full:
		draw_arc(size * 0.5, half, 0, TAU, 64, Color(UI.ACCENT, 0.45), 2.0, true)
		draw_arc(size * 0.5, half - 3.0, -2.4, -0.7, 24, Color(1, 1, 1, 0.25), 1.5, true)


## Punto sulla mappa; nella minimappa quelli lontani restano sul bordo.
func _dot(p: Vector2, half: float, icon_name: String, color: Color, s: float) -> void:
	var at := _at(p)
	if not full:
		var v := at - size * 0.5
		if v.length() > half - 9.0:
			at = size * 0.5 + v.normalized() * (half - 9.0)
			s *= 0.72
	if icon_name == "":
		draw_circle(at, s * 0.5, Color(color, 0.95))
		draw_arc(at, s * 0.5, 0, TAU, 20, Color(0, 0.1, 0.14, 0.8), 1.5, true)
		return
	draw_circle(at, s * 0.62, Color(0.01, 0.08, 0.12, 0.7))
	draw_texture_rect(UI.icon_texture(icon_name), Rect2(at - Vector2(s, s) * 0.5, Vector2(s, s)), false, color)
