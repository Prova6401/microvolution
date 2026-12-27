class_name WorldMap
extends Control
## Minimappa e mappa estesa. Mostra biomi, camere, eventi, party e ping. I giocatori veri si vedono sempre, in blu;
## le altre creature solo quando sono percepite.

signal picked(p: Vector2)

const RES := 160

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
var _pinch := {}                       ## dita appoggiate sulla mappa estesa: con due si ingrandisce

var _flora: MultiMesh                  ## rifugi e rocce della mappa estesa: due sole chiamate di disegno
var _stones: MultiMesh
var _docks := PackedInt32Array()       ## camere più vicine, ricalcolate ogni tanto
var _docks_in := 0.0

static var _tex: ImageTexture
static var _tex_key := 0
static var _job := -1
static var _job_key := 0
static var _box := []


static func _key(world: WorldDef) -> int:
	return hash([world.seed_value, world.radius, world.main_biome, world.stage])


## Dipinge la mappa dei biomi su un altro thread: un solo calcolo per mondo, senza fermare il gioco.
static func prepare(world: WorldDef) -> void:
	var key := _key(world)
	if _tex_key == key or _job_key == key:
		return
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
	_job_key = key
	_box = []
	var box := _box
	_job = WorkerThreadPool.add_task(func() -> void: box.append(_image(world)))


## Alla chiusura del gioco: aspetta il disegno in corso, altrimenti il motore si smonta mentre lo si sta usando.
static func finish() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1


## Mappa dei biomi, o null finché non è pronta.
static func paint(world: WorldDef) -> ImageTexture:
	prepare(world)
	if _job >= 0 and WorkerThreadPool.is_task_completed(_job):
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		_tex = ImageTexture.create_from_image(_box[0])
		_tex_key = _job_key
		_job_key = 0
	return _tex if _tex_key == _key(world) else null


static func _image(world: WorldDef) -> Image:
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
	return img


## Un disco per elemento, tutti in una mesh sola.
static func _discs(items: Array[Dictionary], color: Callable) -> MultiMesh:
	var v := PackedVector2Array()
	for i in 12:
		v.append(Vector2.from_angle(TAU * i / 12.0))
	var idx := PackedInt32Array()
	for i in range(1, 11):
		idx.append_array(PackedInt32Array([0, i, i + 1]))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.mesh = WorldDecor._mesh(v, v, idx)
	mm.instance_count = items.size()
	for i in items.size():
		var r := float(items[i].r)
		mm.set_instance_transform_2d(i, Transform2D(0.0, Vector2(r, r), 0.0, items[i].pos))
		mm.set_instance_color(i, color.call(items[i]))
	return mm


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
	return (minf(size.x, size.y) * 0.5 / client.world.radius) * 0.96 * _zoom if full else minf(size.x, size.y) * 0.5 / (span * client.world.view * maxf(client.world.view_half(client.my_mass) / client.world.lens, 1.0))


func _at(p: Vector2) -> Vector2:
	return size * 0.5 + (p * _scale() + _pan if full else (p - client.render_pos) * _scale())


## Due dita: si ingrandisce attorno al punto in mezzo, e intanto si può spostare.
func _input(e: InputEvent) -> void:
	if not full or not is_visible_in_tree():
		return
	if e is InputEventScreenTouch:
		if e.pressed and get_global_rect().has_point(e.position):
			_pinch[e.index] = e.position
		else:
			_pinch.erase(e.index)
		if _pinch.size() > 1:
			_drag = false
			_moved = 99.0      # alzando le dita non si mette un segnaposto
	elif e is InputEventScreenDrag and _pinch.has(e.index):
		if _pinch.size() == 2:
			var keys := _pinch.keys()
			var a: Vector2 = _pinch[keys[0]]
			var b: Vector2 = _pinch[keys[1]]
			_pinch[e.index] = e.position
			var a2: Vector2 = _pinch[keys[0]]
			var b2: Vector2 = _pinch[keys[1]]
			_pan += (a2 + b2 - a - b) * 0.5
			zoom_by(a2.distance_to(b2) / maxf(a.distance_to(b), 1.0), (a2 + b2) * 0.5 - global_position)
			get_viewport().set_input_as_handled()
		else:
			_pinch[e.index] = e.position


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
				if _moved < (16.0 if UI.touch() else 8.0) and _pinch.size() < 2:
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
	_zoom = clampf(_zoom * f, 1.0, clampf(client.world.radius / (1500.0 * client.world.view), 6.0, 32.0))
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
		var tex := paint(w)
		if tex:
			draw_texture_rect(tex, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1, 1, 1, 0.9))
		else:
			draw_circle(c, r, Color(Color(Catalog.biomes[w.main_biome].mid), 0.6))
		draw_arc(c, r, 0, TAU, 96, Color(UI.ACCENT, 0.5), 2.0, true)
		if _stones == null:
			_flora = _discs(w.thickets, func(t: Dictionary) -> Color: return Color(Color(Catalog.biomes[t.biome].flora[0]), 0.55))
			_stones = _discs(w.rocks, func(x: Dictionary) -> Color: return Color(Color(Catalog.biomes[w.biome_at(x.pos)].rock).darkened(0.35), 0.9))
		draw_set_transform(c, 0.0, Vector2(k, k))
		draw_multimesh(_flora, null)
		draw_multimesh(_stones, null)
		draw_set_transform(Vector2.ZERO)
		var font := UI.font("bold")
		# Ogni ambiente ha almeno un nome, poi gli altri dove c'è posto: ingrandendo se ne leggono di più.
		var first := []
		var rest := []
		for s in w.sites:
			(rest if first.any(func(o: Dictionary) -> bool: return o.biome == s.biome) else first).append(s)
		var taken: Array[Rect2] = []
		for s in first + rest:
			var text := tr("BIOME_" + str(s.biome).to_upper())
			var fs := UI.text_size("small")
			var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var p := _at(s.pos * 0.93) - Vector2(tw * 0.5, 0)
			var box := Rect2(p.x - 6.0, p.y - fs - 3.0, tw + 12.0, fs + 12.0)
			if taken.any(func(o: Rect2) -> bool: return o.intersects(box)):
				continue
			taken.append(box)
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
		var tex := paint(w)
		if tex:
			draw_colored_polygon(pts, Color(1, 1, 1, 0.8), uvs, tex)
	# Nella minimappa bastano le camere più vicine: in mare sono molte e affollerebbero il bordo.
	if full:
		var many := w.chambers.size() > (40 if not UI.touch() else 12) and _zoom < (3.0 if not UI.touch() else 1.9)
		for p in w.chambers:
			if many:
				draw_circle(_at(p), 2.6, Color(UI.ACCENT, 0.9))
			else:
				_dot(p, half, "chamber", UI.ACCENT, 20.0)
	else:
		_docks_in -= get_process_delta_time()
		if _docks_in <= 0.0:
			_docks_in = 0.5
			var near := range(w.chambers.size())
			near.sort_custom(func(i: int, j: int) -> bool: return w.chambers[i].distance_squared_to(client.render_pos) < w.chambers[j].distance_squared_to(client.render_pos))
			_docks = PackedInt32Array(near.slice(0, 5))
		for i in _docks:
			if i < w.chambers.size():
				_dot(w.chambers[i], half, "chamber", UI.ACCENT, 17.0)
	var heard := client.heard_of()
	if not full:
		# Sul bordo della minimappa basta la sfida più vicina: le altre si cercano sulla mappa grande.
		var next := WorldPanels.nearest_game(client)
		heard = heard.filter(func(e: Dictionary) -> bool: return client.around_me(e) or Vector2(e.x, e.y) == next)
	for e: Dictionary in heard:
		var p := Vector2(e.x, e.y)
		var asleep: bool = e.get("zz", false)
		if full and not asleep:
			draw_arc(_at(p), float(e.r) * k, 0, TAU, 40, Color(UI.WARN, 0.75), 1.6, true)
		_dot(p, half, GameHud.GAME_ICONS.get(str(e.type), "star"), Color(UI.WARN if e.type != "predator" else UI.bad(), 0.85 if asleep and not full else 1.0), 26.0 if full else 18.0)
	if not full and layer:
		for id: int in layer.bodies:
			var b: CreatureLayer.Body = layer.bodies[id]
			var d := b.entity.pos.distance_to(client.render_pos)
			if id != client.my_id and not b.entity.mate and d < span * client.world.view:
				draw_circle(_at(b.entity.pos), 2.6 if b.mass < client.my_mass * 1.6 else 4.0, Color(UI.bad() if b.mass > client.my_mass * 1.6 else UI.TEXT, 0.85))
	# Gioco ad anelli: il percorso intero sulla mappa estesa, il prossimo anello sempre.
	for id: int in client.events:
		var e: Dictionary = client.events[id]
		if e.get("pts") is Array:
			var done := int(e.game.get("s", 0)) if e.get("game") is Dictionary else 0
			for i in (e.pts as Array).size():
				if e.pts[i] is Array and e.pts[i].size() == 2 and (full or i == done):
					_dot(Vector2(e.pts[i][0], e.pts[i][1]), half, "", UI.WARN if i == done else Color(1, 1, 1, 0.5 if i > done else 0.2), 10.0 if i == done else 6.0)
	_humans(half)
	if overlay:
		for g in overlay.pings():
			_dot(g.p, half, WorldOverlay.ping_icon(g.k), WorldOverlay.ping_color(g.k), 18.0)
	if waypoint != Vector2.INF:
		_dot(waypoint, half, "flag", UI.WARN, 20.0)
	var me := _at(client.render_pos)
	var f := Vector2.from_angle(client.render_angle)
	draw_colored_polygon(PackedVector2Array([me + f * 9.0, me + f.rotated(2.5) * 7.0, me - f * 2.5, me + f.rotated(-2.5) * 7.0]), Color.WHITE)


## Giocatori veri del mio stadio, ovunque siano: pallino blu, sul bordo se sono lontani. Sulla mappa estesa anche il nome.
func _humans(half: float) -> void:
	var mates := {}
	for m: Dictionary in client.party:
		if int(m.id) != client.my_id and int(m.get("st", 0)) == client.stage and m.s != "dead":
			mates[int(m.id)] = m
	for r: Dictionary in client.people():
		if int(r.i) == client.my_id or int(r.get("st", client.stage)) != client.stage or not r.has("x") or not r.has("y") or not r.get("up", true):
			continue
		var e: GameClient.Entity = client.entities.get(int(r.i))
		_human(e.pos if e and e.version >= 0 else Vector2(float(r.x), float(r.y)), str(r.n), mates.has(int(r.i)), half)
		mates.erase(int(r.i))
	for m: Dictionary in mates.values():
		_human(Vector2(m.x, m.y), str(m.n), true, half)


## Pallino blu con il bordo bianco; i compagni di party hanno in più un anello acquamarina.
func _human(p: Vector2, who: String, mate: bool, half: float) -> void:
	var at := _rim(_at(p), half)
	var s := 6.5 if full else 5.5
	if mate:
		draw_circle(at, s + 4.2, UI.ACCENT, true, -1.0, true)
	draw_circle(at, s + 1.8, Color(1, 1, 1, 0.95), true, -1.0, true)
	draw_circle(at, s, UI.HUMAN, true, -1.0, true)
	if full:
		var font := UI.font("medium")
		who = Blueprint.clean_name(who)
		draw_string_outline(font, at + Vector2(14, 5), who, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.text_size("small"), 4, Color(0, 0.05, 0.08, 0.8))
		draw_string(font, at + Vector2(14, 5), who, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.text_size("small"), UI.ACCENT if mate else UI.TEXT)


func _rim(at: Vector2, half: float) -> Vector2:
	var v := at - size * 0.5
	return at if full or v.length() <= half - 7.0 else size * 0.5 + v.normalized() * (half - 7.0)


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
	if s > 24.0:
		draw_arc(at, s * 0.62, 0, TAU, 28, Color(color, 0.8), 1.4, true)
	draw_texture_rect(UI.icon_texture(icon_name), Rect2(at - Vector2(s, s) * 0.5, Vector2(s, s)), false, color)
