class_name EvolutionTree
extends Control
## Albero evolutivo organico: nove rami che crescono da una cellula centrale.
## Trascina per spostare, rotella o pizzico per lo zoom, tocco per i dettagli.

signal picked(item: String)

const NODE_R := 27.0

var zoom := 0.55
var pan := Vector2.ZERO
var selected := ""
var query := ""
var filter := "all"
var owned := {}
var level := 1
var dna := 0

var _nodes: Array[Dictionary] = []     ## {item, pos, base, color, icon, info}
var _stems: Array[Dictionary] = []     ## {pts, color, name}
var _drag := false
var _moved := 0.0
var _fingers := {}
var _t := 0.0


func _init() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	UI.expand(self, true)
	for id: String in Catalog.tree:
		var b: Dictionary = Catalog.tree[id]
		var items: Array = b.nodes.duplicate()
		for s: String in b.get("specs", []):
			items.append("spec:" + s)
		var a := deg_to_rad(float(b.angle))
		var pts := PackedVector2Array()
		var reach := 270.0 + items.size() * 52.0
		for k in 41:
			var u := k / 40.0
			pts.append(Vector2.from_angle(a + sin(u * 4.4 + a * 3.0) * 0.055 * u) * (60.0 + reach * u))
		_stems.append({"pts": pts, "color": Color(b.color), "name": "BRANCH_" + id.to_upper()})
		for i in items.size():
			var u := (float(i) + 1.3) / (items.size() + 1.0)
			var k := int(u * 39.0)
			var side := (1.0 if i % 2 == 0 else -1.0) * (46.0 + 12.0 * sin(i * 2.1))
			var dir := (pts[k + 1] - pts[k]).normalized()
			var item: String = items[i]
			_nodes.append({"item": item, "base": pts[maxi(k - 2, 0)], "pos": pts[k] + dir.orthogonal() * side, "color": Color(b.color), "icon": "star" if item.begins_with("spec:") else str(Catalog.part(item).category), "info": Catalog.item_info(item)})


static func title(item: String) -> String:
	return "SPEC_" + item.get_slice(":", 1).to_upper() if item.begins_with("spec:") else Catalog.part(item).title_key()


func sync() -> void:
	owned = AccountManager.owned()
	level = AccountManager.level()
	dna = AccountManager.dna()
	queue_redraw()


func matches(n: Dictionary) -> bool:
	if query != "" and not tr(title(n.item)).to_lower().contains(query):
		return false
	match filter:
		"owned": return owned.has(n.item)
		"afford": return not owned.has(n.item) and int(n.info.level) <= level and int(n.info.cost) <= dna
	return true


func focus_on(item: String) -> void:
	for n in _nodes:
		if n.item == item:
			var goal: Vector2 = -n.pos * zoom
			create_tween().tween_property(self, "pan", goal, 0.01 if UI.reduced_motion() else 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func first_match() -> String:
	for n in _nodes:
		if matches(n):
			return n.item
	return ""


## Inquadra tutto l'albero, etichette dei rami comprese.
func fit() -> void:
	var box := Rect2()
	for n in _nodes:
		box = box.expand(n.pos)
	for s in _stems:
		var end: Vector2 = s.pts[s.pts.size() - 1]
		var half := UI.font("bold").get_string_size(tr(s.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 34) * 0.5
		var at := end + end.normalized() * 50.0
		box = box.expand(at - half).expand(at + half)
	box = box.grow(NODE_R)
	zoom = clampf(minf(size.x / box.size.x, size.y / box.size.y), 0.26, 0.8)
	pan = -box.get_center() * zoom


func _zoom_by(f: float, at: Vector2) -> void:
	var c := size * 0.5 + pan
	var z := clampf(zoom * f, 0.26, 1.7)
	pan += (at - c) * (1.0 - z / zoom)
	zoom = z


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_t += delta * (0.0 if UI.reduced_motion() else 1.0)
		queue_redraw()


func _at(p: Vector2) -> String:
	var w := (p - size * 0.5 - pan) / zoom
	var best := NODE_R + 12.0 / zoom * 0.6
	var found := ""
	for n in _nodes:
		var d: float = w.distance_to(n.pos)
		if d < best:
			best = d
			found = n.item
	return found


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_zoom_by(1.13, e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_zoom_by(1.0 / 1.13, e.position)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			_drag = e.pressed
			if e.pressed:
				_moved = 0.0
				grab_focus()
			elif _moved < 8.0:
				choose(_at(e.position))
		accept_event()
	elif e is InputEventMouseMotion:
		if _drag and _fingers.size() < 2:
			pan += e.relative
			_moved += e.relative.length()
		var over := _at(e.position)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if over != "" else Control.CURSOR_DRAG
	elif e is InputEventMagnifyGesture:
		_zoom_by(e.factor, e.position)
	else:
		for pair: Array in [["ui_left", Vector2.LEFT], ["ui_right", Vector2.RIGHT], ["ui_up", Vector2.UP], ["ui_down", Vector2.DOWN]]:
			if e.is_action_pressed(pair[0], true):
				_step(pair[1])
				accept_event()


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed and get_global_rect().has_point(e.position):
			_fingers[e.index] = e.position
		else:
			_fingers.erase(e.index)
	elif e is InputEventScreenDrag and _fingers.has(e.index):
		if _fingers.size() == 2:
			var before: Array = _fingers.values()
			var d0: float = before[0].distance_to(before[1])
			_fingers[e.index] = e.position
			var now: Array = _fingers.values()
			_zoom_by(now[0].distance_to(now[1]) / maxf(d0, 1.0), (now[0] + now[1]) * 0.5 - global_position)
			_moved = 100.0
		else:
			_fingers[e.index] = e.position


## Navigazione da tastiera e controller: nodo più vicino nella direzione richiesta.
func _step(dir: Vector2) -> void:
	var from := Vector2.ZERO
	for n in _nodes:
		if n.item == selected:
			from = n.pos
	var best := INF
	var found := ""
	for n in _nodes:
		var d: Vector2 = n.pos - from
		if d.length() > 1.0 and d.normalized().dot(dir) > 0.5:
			var cost := d.length() * (2.0 - d.normalized().dot(dir))
			if cost < best:
				best = cost
				found = n.item
	if found != "":
		choose(found)
		focus_on(found)


func choose(item: String) -> void:
	if item == "":
		return
	selected = item
	AudioManager.ui("press")
	picked.emit(item)


func _draw() -> void:
	draw_set_transform(size * 0.5 + pan, 0.0, Vector2.ONE * zoom)
	for s in _stems:
		var pts: PackedVector2Array = s.pts
		for k in pts.size() - 1:
			var u := float(k) / pts.size()
			draw_line(pts[k], pts[k + 1], Color(s.color.darkened(0.45), 0.5), 22.0 * (1.0 - u * 0.75), true)
			draw_line(pts[k], pts[k + 1], Color(s.color, 0.55), 8.0 * (1.0 - u * 0.7), true)
		for k in 5:
			var u := fposmod(_t * 0.07 + k / 5.0, 1.0) * (pts.size() - 2)
			draw_circle(pts[int(u)].lerp(pts[int(u) + 1], fmod(u, 1.0)), 4.0, Color(s.color.lightened(0.5), 0.8), true, -1.0, true)
		var end := pts[pts.size() - 1]
		var text := tr(s.name)
		var fs := 34
		var w := UI.font("bold").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(UI.font("bold"), end + end.normalized() * 50.0 - Vector2(w.x * 0.5, -w.y * 0.3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(s.color.lightened(0.25), 0.95))
	for n in _nodes:
		_draw_node(n)
	for k in 4:
		draw_circle(Vector2.ZERO, 66.0 - k * 13.0 + 2.0 * sin(_t * 1.3 + k), Color(UI.ACCENT, 0.13 + k * 0.09), true, -1.0, true)
	draw_circle(Vector2(-6, 4), 15.0, Color(UI.INK, 0.8), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)


func _draw_node(n: Dictionary) -> void:
	var has := owned.has(n.item)
	var locked: bool = int(n.info.level) > level
	var ok := matches(n)
	var a := 1.0 if ok else 0.16
	var c: Color = n.color
	var p: Vector2 = n.pos + Vector2(sin(_t * 0.9 + n.pos.x), cos(_t * 0.8 + n.pos.y)) * 2.0
	var mid: Vector2 = (n.base + p) * 0.5 + (p - n.base).orthogonal() * 0.16
	var prev: Vector2 = n.base
	for k in range(1, 9):
		var u := k / 8.0
		var q: Vector2 = (n.base as Vector2).lerp(mid, u).lerp(mid.lerp(p, u), u)
		draw_line(prev, q, Color(c, (0.7 if has else 0.28) * a), 5.0 - 2.5 * u, true)
		prev = q
	if has:
		draw_circle(p, NODE_R + 9.0, Color(c, 0.16 * a), true, -1.0, true)
	elif not locked and int(n.info.cost) <= dna:
		draw_arc(p, NODE_R + 6.0 + 2.0 * sin(_t * 2.4), 0, TAU, 40, Color(UI.DNA, 0.55 * a), 2.0, true)
	draw_circle(p, NODE_R, Color(c.darkened(0.55) if has else UI.DEEP, 0.94 * a), true, -1.0, true)
	draw_arc(p, NODE_R, 0, TAU, 48, Color(c if has else c.darkened(0.3 if not locked else 0.6), a), 3.0 if has else 2.0, true)
	draw_arc(p, NODE_R - 5.0, -2.6, -1.0, 14, Color(1, 1, 1, 0.3 * a), 2.0, true)
	if n.item == selected:
		draw_arc(p, NODE_R + 13.0, 0, TAU, 48, Color(UI.TEXT, 0.95), 2.5, true)
	draw_texture_rect(UI.icon_texture("lock" if locked else n.icon), Rect2(p - Vector2(15, 15), Vector2(30, 30)), false, Color(UI.TEXT if has else c.lightened(0.3), (0.45 if locked else 1.0) * a))
	if zoom > 0.52 or n.item == selected:
		var text := tr(title(n.item))
		var f := UI.font("medium")
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		draw_string_outline(f, p + Vector2(-w * 0.5, NODE_R + 22.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 5, Color(UI.DEEP, 0.85 * a))
		draw_string(f, p + Vector2(-w * 0.5, NODE_R + 22.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(UI.TEXT if has else UI.MUTED, a))
