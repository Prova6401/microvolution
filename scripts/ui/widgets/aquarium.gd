class_name Aquarium
extends Node2D
## Vita di sfondo per menu e filmato: creature procedurali che nuotano, bolle e alghe.

var area := Vector2(1600, 900)
var calm := false
var _fish: Array[Dictionary] = []
var _bubbles := PackedVector3Array()   ## x, y, raggio
var _weeds: Array[Dictionary] = []
var _t := 0.0


func populate(count: int, seed_value: int = 7) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in count:
		var v := CreatureView.new()
		v.preview = true
		var depth := rng.randf_range(0.25, 0.62)
		v.scale = Vector2.ONE * depth * 0.75
		v.modulate = Color(1, 1, 1, 1).lerp(Color(0.1, 0.4, 0.5, 0.75), 1.0 - depth)
		v.set_blueprint(CreatureGenerator.random(rng.randi(), rng.randi_range(1, 14)))
		add_child(v)
		_fish.append({"v": v, "p": Vector2(rng.randf() * area.x, rng.randf() * area.y), "a": rng.randf() * TAU, "s": rng.randf_range(22, 58) * depth * 1.6, "o": rng.randf() * 100.0})
	for i in int(26 * float(SettingsManager.read("q_particles"))):
		_bubbles.append(Vector3(rng.randf() * area.x, rng.randf() * area.y, rng.randf_range(1.5, 7.0)))


func plant_weeds(count: int, seed_value: int = 3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in count:
		_weeds.append({"x": rng.randf(), "h": rng.randf_range(0.14, 0.46), "w": rng.randf_range(5, 15), "c": Color(["1f8a62", "2fae76", "16705c", "3f9f5a"][rng.randi() % 4]).darkened(rng.randf() * 0.45), "o": rng.randf() * TAU})


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var slow := 0.25 if UI.reduced_motion() else 1.0
	_t += delta * slow
	for f in _fish:
		var turn := sin(_t * 0.35 + f.o) * 0.5 + sin(_t * 0.13 + f.o * 2.0) * 0.4
		f.a += turn * delta * slow
		f.p += Vector2.from_angle(f.a) * f.s * delta * slow
		f.p.x = wrapf(f.p.x, -140.0, area.x + 140.0)
		f.p.y = wrapf(f.p.y, -140.0, area.y + 140.0)
		f.v.position = f.p
		f.v.animate(delta, f.a, 0.45, UI.reduced_motion())
	for i in _bubbles.size():
		var b := _bubbles[i]
		b.y -= (14.0 + b.z * 7.0) * delta * slow
		b.x += sin(_t * 1.3 + i) * 7.0 * delta
		if b.y < -20.0:
			b.y = area.y + 20.0
		_bubbles[i] = b
	queue_redraw()


func _draw() -> void:
	for w in _weeds:
		var pts := PackedVector2Array()
		var widths := PackedColorArray()
		for k in 13:
			var u := k / 12.0
			pts.append(Vector2(w.x * area.x + sin(_t * 0.7 + w.o + u * 2.6) * 34.0 * u, area.y + 20.0 - u * w.h * area.y))
			widths.append(Color(w.c, 0.85 - u * 0.35))
		for k in 12:
			draw_line(pts[k], pts[k + 1], widths[k], w.w * (1.0 - k / 14.0), true)
			if k > 1 and k % 2 == 0:
				var side := 1.0 if k % 4 == 0 else -1.0
				draw_circle(pts[k] + Vector2(side * w.w * 0.9, 0), w.w * 0.55 * (1.1 - k / 14.0), widths[k], true, -1.0, true)
	for b in _bubbles:
		draw_circle(Vector2(b.x, b.y), b.z, Color(0.75, 1.0, 1.0, 0.09), true, -1.0, true)
		draw_arc(Vector2(b.x, b.y), b.z, 0, TAU, 20, Color(0.8, 1.0, 1.0, 0.32), 1.0, true)
		draw_circle(Vector2(b.x - b.z * 0.35, b.y - b.z * 0.35), b.z * 0.2, Color(1, 1, 1, 0.6), true, -1.0, true)
