class_name FxLayer
extends Node2D
## Particelle leggere (un solo MultiMesh), onde circolari e nubi temporanee.

const MAX := 420
enum { GLOW, BUBBLE, SMOKE }

var budget := 1.0
var _p: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _mm := MultiMesh.new()
var _node := MultiMeshInstance2D.new()
var _shown := 0
var _marks: Array[Dictionary] = []         ## colpi in corso, disegnati attorno a chi li dà

const STRIKES := {"bite": Color("ffffff"), "peck": Color("ffe9a8"), "crush": Color("ffb27a"), "drain": Color("ff8fc4"), "impale": Color("e8f4ff"),
	"slash": Color("9ff5ff"), "whip": Color("d9b3ff"), "volt": Color("8fd8ff"), "venom": Color("a6f25c")}


func _init() -> void:
	_mm.transform_format = MultiMesh.TRANSFORM_2D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = WorldDecor.quad()
	_mm.instance_count = MAX
	_mm.visible_instance_count = 0
	_node.multimesh = _mm
	_node.material = ShaderMaterial.new()
	_node.material.shader = preload("res://assets/shaders/particle.gdshader")
	add_child(_node)


func _ready() -> void:
	budget = clampf(float(SettingsManager.read("q_particles")), 0.0, 1.6) * (0.35 if SettingsManager.read("reduced_particles") else 1.0)


func burst(p: Vector2, count: int, color: Color, speed: float, size: float, life: float, kind: int = GLOW, dir: Vector2 = Vector2.ZERO) -> void:
	for i in ceili(count * budget):
		if _p.size() >= MAX:
			return
		var v := Vector2.from_angle(randf() * TAU) * speed * randf_range(0.25, 1.0) + dir * randf_range(0.4, 1.0)
		_p.append({"p": p, "v": v, "s": size * randf_range(0.5, 1.25), "l": life * randf_range(0.6, 1.1), "a": 0.0, "c": color, "k": kind, "t": null})


## Il cibo mangiato viene risucchiato verso la bocca di chi lo ha preso.
func swallow(p: Vector2, color: Color, size: float, target: Callable, life: float = 0.22) -> void:
	if _p.size() < MAX:
		_p.append({"p": p, "v": Vector2.ZERO, "s": size, "l": life, "a": 0.0, "c": color, "k": GLOW, "t": target})


func ring(p: Vector2, r0: float, r1: float, color: Color, life: float = 0.5, width: float = 4.0) -> void:
	_rings.append({"p": p, "r0": r0, "r1": r1, "c": color, "l": life, "a": 0.0, "w": width})


## Un colpo: ogni tipo di attacco ha il suo segno, così si capisce da lontano come colpisce chi si ha davanti.
func strike(b: CreatureLayer.Body, kind: String, heavy: bool) -> void:
	if _marks.size() < 40:
		_marks.append({"b": b, "k": kind, "h": 1.35 if heavy else 1.0, "a": 0.0, "l": 0.34 if heavy else 0.24, "s": 1.0 if randf() < 0.5 else -1.0})


func _draw_mark(m: Dictionary) -> void:
	var b: CreatureLayer.Body = m.b
	var u: float = clampf(m.a / m.l, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - u, 2.0)
	var r: float = b.radius * m.h
	var c := Color(STRIKES[m.k], (1.0 - u * u) * 0.9)
	var w := maxf(b.radius * 0.11 * m.h, 1.5)
	var dir := b.entity.angle
	var f := Vector2.from_angle(dir)
	var n := f.orthogonal()
	var p := b.entity.pos
	match str(m.k):
		"bite", "crush":      # due archi che si chiudono come mascelle; quello che schiaccia ha i denti
			var at := p + f * r * 1.35
			var gap := (1.0 - e) * 0.9 + 0.08
			for side: float in [-1.0, 1.0]:
				draw_arc(at + n * side * r * gap * 0.55, r * 0.62, dir + side * 0.35, dir + side * 2.5, 14, c, w * (1.0 if m.k == "bite" else 1.7), true)
				if m.k == "crush":
					for i in 3:
						var q := at + f * r * (0.42 - 0.36 * i) + n * side * r * (gap * 0.55 + 0.42)
						draw_line(q, q - n * side * r * 0.32, c, w * 1.1, true)
		"peck", "impale":     # stoccata: una punta che parte in avanti
			var far := r * (2.3 if m.k == "peck" else 3.1) * (0.45 + 0.55 * e)
			var half := r * (0.2 if m.k == "peck" else 0.27) * (1.0 - 0.6 * u)
			draw_colored_polygon(PackedVector2Array([p + f * far, p + f * r * 0.9 + n * half, p + f * r * 0.9 - n * half]), Color(c, c.a * 0.8))
			for side: float in [-1.0, 1.0]:
				draw_line(p + f * r * 0.8 + n * side * half * 2.4, p + f * far * 0.72 + n * side * half * 1.5, Color(c, c.a * 0.5), w * 0.5, true)
		"drain", "venom":     # gocce: verso la bocca se risucchia, via dalla bocca se avvelena
			for i in 6:
				var t := fmod(e + i / 6.0, 1.0)
				var out := t if m.k == "venom" else 1.0 - t
				var q := p + f.rotated((i - 2.5) * 0.16 * out) * r * (1.0 + 1.35 * out)
				draw_circle(q, w * (1.35 - 0.7 * out), c, true, -1.0, true)
		"slash":              # tre artigliate che attraversano il fronte
			for i in 3:
				var a0: float = dir - m.s * 1.35
				draw_arc(p, r * (1.35 + 0.27 * i), a0 + m.s * maxf(e * 2.7 - 1.1, 0.0), a0 + m.s * e * 2.7, 18, Color(c, c.a * (1.0 - 0.22 * i)), w, true)
		"whip":               # frustata tutto attorno
			var a1: float = dir + m.s * e * TAU
			draw_arc(p, r * (1.5 + 0.35 * e), a1 - m.s * 2.4 * (1.0 - 0.5 * u), a1, 26, c, w * 1.3, true)
			draw_circle(p + Vector2.from_angle(a1) * r * (1.5 + 0.35 * e), w * 1.6, c, true, -1.0, true)
		"volt":               # saette in ogni direzione
			for i in 7:
				var v := Vector2.from_angle(TAU * i / 7.0 + m.s)
				var q := p + v * r * 0.9
				for j in 4:
					var next := p + v * r * (0.9 + (j + 1) * 0.36 * (0.5 + 0.5 * e)) + v.orthogonal() * r * 0.2 * (1.0 if (i + j) % 2 == 0 else -1.0)
					draw_line(q, next, c, w * 0.7, true)
					q = next


func cloud(p: Vector2, r: float, life: float, color: Color) -> void:
	var m := WorldDecor.patch(preload("res://assets/shaders/zone.gdshader"), p, r * 0.4)
	m.material.set_shader_parameter("mode", 2)
	m.material.set_shader_parameter("col", color)
	add_child(m)
	var tw := m.create_tween()
	tw.tween_property(m, "scale", Vector2(r, r), 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_interval(maxf(life - 1.3, 0.1))
	tw.tween_method(func(x: float) -> void: m.material.set_shader_parameter("strength", x), 1.0, 0.0, 0.8)
	tw.tween_callback(m.queue_free)


func _process(delta: float) -> void:
	for i in range(_p.size() - 1, -1, -1):
		var q := _p[i]
		q.a += delta
		if q.a >= q.l:
			_p[i] = _p[-1]
			_p.pop_back()
			continue
		if q.t != null:
			q.p = (q.p as Vector2).lerp(q.t.call(), clampf(q.a / q.l, 0.0, 1.0) * 0.6)
		else:
			q.v *= exp(-2.6 * delta)
			q.p += q.v * delta
			if q.k == BUBBLE:
				q.p += Vector2(sin(q.a * 7.0 + q.s) * 9.0, -26.0) * delta
	var n := mini(_p.size(), MAX)
	for i in n:
		var q := _p[i]
		var u: float = q.a / q.l
		var s: float = q.s * (1.0 - u * 0.55 if q.k == GLOW else 0.7 + u * 0.6)
		_mm.set_instance_transform_2d(i, Transform2D(0.0, Vector2(s, s), 0.0, q.p))
		_mm.set_instance_color(i, Color(q.c, q.c.a * (1.0 - u * u)))
		_mm.set_instance_custom_data(i, Color(q.k, 0, 0, 0))
	_mm.visible_instance_count = n
	for i in range(_marks.size() - 1, -1, -1):
		_marks[i].a += delta
		if _marks[i].a >= _marks[i].l or not is_instance_valid(_marks[i].b.view):
			_marks.remove_at(i)
	if not _rings.is_empty() or not _marks.is_empty() or _shown > 0:
		for i in range(_rings.size() - 1, -1, -1):
			_rings[i].a += delta
			if _rings[i].a >= _rings[i].l:
				_rings.remove_at(i)
		_shown = _rings.size() + _marks.size()
		queue_redraw()


func _draw() -> void:
	for m in _marks:
		_draw_mark(m)
	for g in _rings:
		var u: float = g.a / g.l
		var e := 1.0 - pow(1.0 - u, 3.0)
		draw_arc(g.p, lerpf(g.r0, g.r1, e), 0, TAU, 56, Color(g.c, g.c.a * (1.0 - u)), g.w * (1.0 - u * 0.6), true)
