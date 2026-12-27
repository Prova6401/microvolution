class_name RingCourse
extends Node2D
## Percorso di anelli: quello da raggiungere pulsa in oro, i passati restano accennati.

var event: Dictionary
var points := PackedVector2Array()
var _trail := Node2D.new()
static var _white: ImageTexture


func _init(e: Dictionary) -> void:
	event = e
	for p: Variant in e.get("pts", []):
		if p is Array and p.size() == 2:
			points.append(Vector2(float(p[0]), float(p[1])))


## Quanti anelli ho già attraversato.
func passed() -> int:
	var g: Variant = event.get("game")
	return clampi(int(g.get("s", 0)), 0, points.size()) if g is Dictionary else 0


func next() -> Vector2:
	var n := passed()
	return points[n] if n < points.size() else Vector2.INF


func _ready() -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://assets/shaders/ring.gdshader")
	material = m
	if _white == null:
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(img)
	_trail.show_behind_parent = true
	_trail.draw.connect(_draw_trail)
	add_child(_trail)


func _process(_delta: float) -> void:
	queue_redraw()
	_trail.queue_redraw()


## Bollicine che indicano la strada da un anello all'altro.
func _draw_trail() -> void:
	var r := float(event.r) * 0.8
	var n := passed()
	var t := Time.get_ticks_msec() * 0.001
	for i in range(maxi(n, 1), points.size()):
		var from := points[i - 1]
		var way := points[i] - from
		var count := maxi(int(way.length() / (r * 0.55)), 2)
		for k in count:
			var u := (k + fmod(t * 0.8, 1.0)) / count
			var fade := smoothstep(0.0, 0.2, u) * smoothstep(1.0, 0.8, u)
			_trail.draw_circle(from + way * u, r * (0.05 if i == n else 0.032), Color(UI.WARN.lightened(0.3), (0.75 if i == n else 0.3) * fade), true, -1.0, true)


func _draw() -> void:
	var r := float(event.r) * 0.8
	var n := passed()
	var t := Time.get_ticks_msec() * 0.001
	for i in points.size():
		var now := i == n
		var c := Color(UI.good(), 0.35) if i < n else (Color(UI.WARN, 1.0) if now else Color(0.8, 0.95, 1.0, 0.5))
		var half := r / 0.72 * (1.0 + (0.05 * sin(t * 5.0) if now else 0.0))
		draw_texture_rect(_white, Rect2(points[i] - Vector2(half, half), Vector2(half, half) * 2.0), false, c)
		if now and not UI.reduced_motion():
			var u := fmod(t * 0.7, 1.0)
			var wide := half * (1.0 + 0.55 * u)
			draw_texture_rect(_white, Rect2(points[i] - Vector2(wide, wide), Vector2(wide, wide) * 2.0), false, Color(c, 0.6 * (1.0 - u)))
