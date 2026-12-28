class_name EditorCanvas
extends Control
## Area di modifica: creatura viva al centro, maniglie per corpo e parti, zoom e panoramica.
## Mouse, tocco (pizzico per lo zoom), tastiera e controller.

static var HANDLE := 11.0              ## raggio delle maniglie: più grandi per le dita

var model: EditorModel
var body_mode := false
var insets := Vector4.ZERO            ## spazio coperto dai pannelli (sinistra, alto, destra, basso)
var view := CreatureView.new()
var zoom := 1.0
var pan := Vector2.ZERO

var _overlay := Control.new()
var _base := 4.0
var _insts: Array[PartInstance] = []
var _drag := ""                        ## part, node, width_l, width_r, rotate, scale, pan
var _drag_i := -1
var _drag_from := Vector2.ZERO
var _grab := Vector2.ZERO
var _start := {}
var _fingers := {}
var _pinch := 0.0
var _hover := -1
var _ghost := ""
var _ghost_pos := Vector2.ZERO
var _t := 0.0


func _init(m: EditorModel) -> void:
	model = m
	HANDLE = 15.0 if UI.touch() else 11.0
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	view.preview = true
	add_child(view)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(_overlay)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	model.shape_changed.connect(_rebuild)
	model.look_changed.connect(func() -> void: view.refresh_look(model.bp))
	model.selection_changed.connect(_overlay.queue_redraw)
	resized.connect(_fit)


func _rebuild() -> void:
	view.genes = AccountManager.traits_of(model.bp)
	view.set_blueprint(model.bp, model.shape)
	_insts = Blueprint.expand(model.bp)
	if _drag == "":
		_fit()


func _fit() -> void:
	if model.shape == null or size.x < 10.0:
		return
	var free := size - Vector2(insets.x + insets.z, insets.y + insets.w)
	var air := 130.0 if not UI.touch() else 90.0
	_base = clampf(minf(free.x / (model.shape.length + air), free.y / (model.shape.max_width * 2.0 + air)), 1.2, 7.0)


func reset_view() -> void:
	zoom = 1.0
	pan = Vector2.ZERO
	_fit()


func center() -> Vector2:
	return Vector2(insets.x + (size.x - insets.x - insets.z) * 0.5, insets.y + (size.y - insets.y - insets.w) * 0.5) + pan


func scale_now() -> float:
	return view.scale.x


func to_screen(p: Vector2) -> Vector2:
	return center() + p * scale_now()


func to_body(p: Vector2) -> Vector2:
	return (p - center()) / scale_now()


func zoom_by(f: float, at: Vector2 = Vector2.INF) -> void:
	if at == Vector2.INF:
		at = center()
	var before := (at - center()) / (_base * zoom)
	zoom = clampf(zoom * f, 0.5, 4.0)
	pan += at - center() - before * _base * zoom
	pan = pan.limit_length(size.length() * 0.5 * zoom)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	view.scale = view.scale.lerp(Vector2.ONE * _base * zoom, 1.0 - exp(-14.0 * delta))
	view.position = center()
	view.look_target = get_global_mouse_position()
	view.animate(delta, 0.0, 0.12, true)
	if has_focus():
		_controller(delta)
	_overlay.queue_redraw()


## Levetta sinistra: sposta la parte. Destra: ruota e ridimensiona. LB/RB gestiti dalle azioni rimappabili.
func _controller(delta: float) -> void:
	var l := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	var r := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	var dead := float(SettingsManager.read("deadzone"))
	if model.selection.is_empty():
		if l.length() > dead:
			pan -= l * 420.0 * delta
		return
	var p := model.primary()
	if l.length() > dead:
		var was := model.snap
		model.snap = false
		model.move_part(model.selection[-1], clampf(p.t - l.x * delta * 0.5, 0, 1), clampf(p.s + l.y * delta * 1.1, -1, 1))
		model.snap = was
	if absf(r.x) > dead:
		model.set_prop("rot", wrapf(p.rot + r.x * 120.0 * delta, -180, 180))
	if absf(r.y) > dead:
		model.set_prop("sc", clampf(p.sc - r.y * delta, 0.5, 2.0))


# --- individuazione ------------------------------------------------------------------

## Lunghezza e larghezza approssimate di una parte in unità corpo.
static func extent(inst: PartInstance) -> Vector2:
	var d := inst.def
	var l := maxf(d.p("len"), maxf(d.p("r") * 1.6, d.p("h"))) * inst.scale * inst.len
	var w := maxf(d.p("w") * 0.5, maxf(d.p("r"), maxf(d.p("spread") * 0.35, 5.0))) * inst.scale * inst.wid
	return Vector2(maxf(l, 8.0), minf(w, 24.0))


func _segment(inst: PartInstance) -> Array:
	var a := model.shape.point_at(inst.t, inst.s)
	if inst.def.layer > 0 or inst.def.shape == "gel":
		return [a, a]
	return [a, a + model.shape.dir_at(inst.t, inst.s).rotated(inst.rot) * extent(inst).x * 0.85]


func pick(p: Vector2) -> int:
	var best := INF
	var found := -1
	for inst in _insts:
		var seg := _segment(inst)
		var d := Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1]).distance_to(p) / (extent(inst).y + 9.0 / scale_now() * 2.0)
		if inst.def.shape == "gel":
			d = 0.98 if model.shape.contains(p) else INF
		if d < 1.0 and d - (0.15 if inst.def.layer > 0 else 0.0) < best:
			best = d
			found = inst.index
	return found


func _main_instance(i: int) -> PartInstance:
	for inst in _insts:
		if inst.index == i:
			return inst
	return null


func _gizmo() -> Dictionary:
	if model.selection.is_empty() or body_mode:
		return {}
	var inst := _main_instance(model.selection[-1])
	if inst == null:
		return {}
	var a := to_screen(model.shape.point_at(inst.t, inst.s))
	var r := clampf(extent(inst).x * scale_now(), 46.0, 170.0) + 16.0
	var dir := model.shape.dir_at(inst.t, inst.s).rotated(inst.rot)
	if UI.touch():
		r = clampf(r, 74.0, 120.0)      # le due maniglie devono restare lontane dal dito che sposta la parte
	return {"c": a, "r": r, "rot": a + dir * r, "scale": a + dir.rotated(PI * 0.5 * inst.flip) * r, "inst": inst}


# --- puntatore -------------------------------------------------------------------------

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			zoom_by(1.12, e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			zoom_by(1.0 / 1.12, e.position)
		elif e.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			_drag = "pan" if e.pressed else ""
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				grab_focus()
				_press(e.position, e.shift_pressed or e.ctrl_pressed)
			else:
				_release()
		accept_event()
	elif e is InputEventMouseMotion:
		if _drag != "":
			_move(e.position, e.relative)
		else:
			_hover = pick(to_body(e.position)) if not body_mode else -1
	elif e is InputEventMagnifyGesture:
		zoom_by(e.factor, e.position)
	elif e is InputEventPanGesture:
		pan -= e.delta * 8.0


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed and _free_area().has_point(e.position):
			_fingers[e.index] = e.position
		else:
			_fingers.erase(e.index)
		_pinch = 0.0
		if _fingers.size() == 2:
			_release()
			_drag = "pinch"
		elif _drag == "pinch" and _fingers.is_empty():
			_drag = ""
	elif e is InputEventScreenDrag and _fingers.has(e.index):
		_fingers[e.index] = e.position
		if _fingers.size() == 2:
			var pts: Array = _fingers.values()
			var d: float = pts[0].distance_to(pts[1])
			if _pinch > 0.0:
				zoom_by(d / _pinch, (pts[0] + pts[1]) * 0.5 - global_position)
			_pinch = d
			pan += e.relative * 0.5


## Parte dello schermo non coperta dai pannelli.
func _free_area() -> Rect2:
	return Rect2(Vector2(insets.x, insets.y) * 0.9, size - Vector2(insets.x + insets.z, insets.y + insets.w) * 0.9)


func _press(p: Vector2, additive: bool) -> void:
	_drag_from = p
	var reach := HANDLE * (1.9 if UI.touch() else 1.5)
	if body_mode:
		var best := reach
		for i in model.shape.node_pos.size():
			for h: Array in _node_handles(i):
				if h[0] != "node" and not _wide(i):
					continue
				var d := p.distance_to(h[1])
				if d < best:
					best = d
					_drag = h[0]
					_drag_i = i
		if _drag != "":
			model.select_node(_drag_i)
			_start = model.bp.body.nodes[_drag_i].duplicate()
			return
		_drag = "pan"
		return
	var g := _gizmo()
	if not g.is_empty():
		for h: String in ["rot", "scale"]:
			if p.distance_to(g[h]) < reach + 6.0:
				_drag = "rotate" if h == "rot" else "scale"
				_start = model.primary().duplicate()
				_grab = p - g.c
				return
	var hit := pick(to_body(p))
	if hit >= 0:
		if additive or not model.selection.has(hit):
			model.select(hit, additive)
		_drag = "part"
		_drag_i = hit
		AudioManager.ui("snap")
	else:
		if not additive:
			model.select(-1)
		_drag = "pan"


func _move(p: Vector2, rel: Vector2) -> void:
	match _drag:
		"pan":
			pan += rel
		"part":
			if p.distance_to(_drag_from) < 5.0 and not _start.has("moved"):
				return
			_start["moved"] = true
			var ts := model.shape.project(to_body(p))
			var bp_part: Dictionary = model.bp.parts[_drag_i]
			var inst := _main_instance(_drag_i)
			if bp_part.sym != Blueprint.SYM_NONE and inst and signf(ts.y) != signf(bp_part.s) and absf(ts.y) > 0.1 and absf(bp_part.s) > 0.1:
				ts.y = -ts.y      # trascinare la copia specchiata muove l'originale
			# Vicino a testa e coda la proiezione usa la posizione longitudinale oltre il corpo.
			var b := to_body(p)
			if b.x > model.shape.row_center[0].x:
				ts = Vector2(0.0, ts.y)
			elif b.x < model.shape.row_center[-1].x:
				ts = Vector2(1.0, ts.y)
			model.move_part(_drag_i, ts.x, ts.y)
		"rotate":
			var g := _gizmo()
			var flip: float = g.inst.flip
			var a := rad_to_deg(_grab.angle_to(p - g.c)) * flip
			var v := wrapf(_start.rot + a, -180.0, 180.0)
			model.set_prop("rot", snappedf(v, 15.0) if model.snap else v)
		"scale":
			var g := _gizmo()
			model.set_prop("sc", clampf(_start.sc * (p - g.c).length() / maxf(_grab.length(), 10.0), 0.5, 2.0))
		"node":
			var d := (p - _drag_from) / scale_now()
			model.set_node(_drag_i, "y", _start.y + d.y)
			if _drag_i > 0:
				model.set_node(_drag_i, "g", _start.g - d.x)
		"width_l", "width_r":
			var c := to_screen(model.shape.node_pos[_drag_i])
			var w := (p - c).length() / scale_now()
			if Input.is_key_pressed(KEY_ALT):
				var half := float(_start.w)
				model.set_node(_drag_i, "a", clampf((w - half) / half * (1.0 if _drag == "width_r" else -1.0), -0.45, 0.45))
			else:
				model.set_node(_drag_i, "w", w)


func _release() -> void:
	if _drag in ["node", "width_l", "width_r"]:
		_drag = ""
		_fit()
	_drag = ""
	_start = {}
	model.end_group()


## Con le dita le maniglie della larghezza compaiono solo sul segmento scelto: meno affollamento, meno errori.
func _wide(i: int) -> bool:
	return not UI.touch() or model.node == i


func _node_handles(i: int) -> Array:
	var n: Dictionary = model.bp.body.nodes[i]
	var c := model.shape.node_pos[i]
	var t := model.shape.project(c).x
	var f := model.shape.frame_at(t)
	var side := Vector2(-f[1].y, f[1].x)
	return [["node", to_screen(c)], ["width_r", to_screen(c + side * float(n.w) * (1.0 + float(n.a)))], ["width_l", to_screen(c - side * float(n.w) * (1.0 - float(n.a)))]]


# --- trascinamento dall'inventario --------------------------------------------------------

func _can_drop_data(at: Vector2, data: Variant) -> bool:
	if data is not Dictionary or not data.has("part"):
		return false
	_ghost = data.part
	_ghost_pos = at
	return true


func _drop_data(at: Vector2, data: Variant) -> void:
	_ghost = ""
	var ts := model.shape.project(to_body(at))
	model.add_part(data.part, ts.x, ts.y)
	AudioManager.ui("snap")


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END or what == NOTIFICATION_MOUSE_EXIT:
		_ghost = ""
		_hover = -1


# --- disegno ---------------------------------------------------------------------------------

func _draw_overlay() -> void:
	if model.shape == null:
		return
	var o := _overlay
	var s := scale_now()
	var line := Color(UI.ACCENT, 0.16)
	o.draw_dashed_line(to_screen(Vector2(model.shape.length * 0.5 + 40.0, 0)), to_screen(Vector2(-model.shape.length * 0.5 - 40.0, 0)), line, 1.5, 9.0)
	if body_mode:
		var prev := Vector2.INF
		var near := HANDLE
		for i in range(1, model.shape.node_pos.size()):      # segmenti fitti: maniglie più piccole, mai accavallate
			near = minf(near, model.shape.node_pos[i].distance_to(model.shape.node_pos[i - 1]) * s * 0.44)
		near = maxf(near, 6.0)
		for i in model.shape.node_pos.size():
			var hs := _node_handles(i)
			var on := model.node == i
			if _wide(i):
				o.draw_line(hs[1][1], hs[2][1], Color(UI.ACCENT, 0.6 if on else 0.28), 2.0, true)
			if prev != Vector2.INF:
				o.draw_line(prev, hs[0][1], Color(UI.TEXT, 0.35), 2.0, true)
			prev = hs[0][1]
			for k in (3 if _wide(i) else 1):
				_knob(o, hs[k][1], near if k == 0 else HANDLE * 0.78, UI.ACCENT if on else UI.TEXT, k == 0)
		return
	for inst in _insts:
		if model.flagged(inst.index) and inst.index != _hover and not model.selection.has(inst.index):
			# Organo che questo stadio non ammette: cerchio che respira finché non lo si cambia.
			var seg := _segment(inst)
			var p := to_screen((seg[0] + seg[1]) * 0.5)
			var r := clampf(extent(inst).y * s + 9.0, 15.0, 44.0) * (1.0 + 0.06 * sin(_t * 4.0))
			o.draw_arc(p, r, 0, TAU, 32, Color(0, 0.06, 0.08, 0.5), 5.0, true)
			o.draw_arc(p, r, 0, TAU, 32, Color(UI.WARN, 0.9), 2.4, true)
	for inst in _insts:
		var chosen := model.selection.has(inst.index)
		if not chosen and inst.index != _hover:
			continue
		var seg := _segment(inst)
		var a := to_screen(seg[0])
		var b := to_screen(seg[1])
		var w := extent(inst).y * s + 7.0
		var c := Color(UI.ACCENT, 0.95 if chosen else 0.45)
		var dir := (b - a).normalized() if a.distance_to(b) > 1.0 else Vector2.RIGHT
		var pts := PackedVector2Array()
		for k in 13:
			pts.append(b + dir.rotated(-PI * 0.5 + PI * k / 12.0) * w)
		for k in 13:
			pts.append(a + dir.rotated(PI * 0.5 + PI * k / 12.0) * w)
		pts.append(pts[0])
		o.draw_polyline(pts, Color(0, 0.06, 0.08, 0.5 * c.a), 4.5, true)
		o.draw_polyline(pts, c, 2.0, true)
	var g := _gizmo()
	if not g.is_empty():
		o.draw_arc(g.c, g.r, 0, TAU, 64, Color(UI.ACCENT, 0.3), 1.5, true)
		o.draw_line(g.c, g.rot, Color(UI.ACCENT, 0.5), 1.5, true)
		_knob(o, g.rot, HANDLE, UI.ACCENT, false)
		o.draw_arc(g.rot, 5.0, -2.2, 2.2, 12, UI.INK, 2.0, true)
		_knob(o, g.scale, HANDLE, UI.ACCENT_2, false)
		o.draw_line(g.scale + Vector2(-4, 4), g.scale + Vector2(4, -4), UI.INK, 2.0, true)
	if _ghost != "":
		var ts := model.shape.project(to_body(_ghost_pos))
		var def := Catalog.part(_ghost)
		var spot := Blueprint.place(def, ts.x, ts.y)
		var q := to_screen(model.shape.point_at(spot.x, spot.y))
		o.draw_line(_ghost_pos, q, Color(UI.ACCENT, 0.6), 2.0, true)
		o.draw_circle(q, 12.0 + 2.0 * sin(_t * 6.0), Color(UI.ACCENT, 0.4), true, -1.0, true)


func _knob(o: Control, p: Vector2, r: float, c: Color, dot: bool) -> void:
	o.draw_circle(p, r + 2.0, Color(0, 0.05, 0.08, 0.55), true, -1.0, true)
	o.draw_circle(p, r, c, true, -1.0, true)
	if dot:
		o.draw_circle(p, r * 0.4, UI.INK, true, -1.0, true)
