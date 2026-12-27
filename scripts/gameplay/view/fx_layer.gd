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
	if not _rings.is_empty() or _shown > 0:
		for i in range(_rings.size() - 1, -1, -1):
			_rings[i].a += delta
			if _rings[i].a >= _rings[i].l:
				_rings.remove_at(i)
		_shown = _rings.size()
		queue_redraw()


func _draw() -> void:
	for g in _rings:
		var u: float = g.a / g.l
		var e := 1.0 - pow(1.0 - u, 3.0)
		draw_arc(g.p, lerpf(g.r0, g.r1, e), 0, TAU, 56, Color(g.c, g.c.a * (1.0 - u)), g.w * (1.0 - u * 0.6), true)
