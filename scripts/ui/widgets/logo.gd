class_name Logo
extends Control
## Logotipo MICROVOLUTION disegnato a tratti: le "O" sono cellule con nucleo e flagello.

const GLYPHS := {
	"M": [[0, 1, 0, .12, .14, 0, .5, .62, .86, 0, 1, .12, 1, 1]],
	"I": [[.0, 0, .0, 1]],
	"C": "arc",
	"R": [[0, 1, 0, 0, .5, 0, .8, .1, .88, .3, .8, .5, .5, .6, 0, .6], [.48, .6, .92, 1]],
	"V": [[0, 0, .5, 1, 1, 0]],
	"L": [[0, 0, 0, .86, .12, 1, .8, 1]],
	"U": [[0, 0, 0, .6, .1, .86, .32, 1, .62, 1, .84, .86, .94, .6, .94, 0]],
	"T": [[0, 0, 1, 0], [.5, 0, .5, 1]],
	"N": [[0, 1, 0, 0, .94, 1, .94, 0]],
}
const WIDTH := {"M": .92, "I": .02, "C": .84, "R": .72, "O": 1.0, "V": .92, "L": .62, "U": .8, "T": .82, "N": .78}

var height := 60.0
var reveal := 1.0:
	set(v):
		reveal = v
		queue_redraw()
var _time := 0.0


static func make(h: float) -> Logo:
	var l := Logo.new()
	l.height = h
	l.custom_minimum_size = Vector2(l._total(), h * 1.25)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func resize(h: float) -> void:
	height = h
	custom_minimum_size = Vector2(_total(), h * 1.25)
	queue_redraw()


func _total() -> float:
	var x := 0.0
	for ch in "MICROVOLUTION":
		x += (WIDTH[ch] + 0.3) * height
	return x - 0.3 * height


func _process(delta: float) -> void:
	if not UI.reduced_motion() and is_visible_in_tree():
		_time += delta
		queue_redraw()


func _draw() -> void:
	var x := (size.x - _total()) * 0.5
	var y0 := (size.y - height) * 0.5
	var w := height * 0.105
	var i := 0
	for ch in "MICROVOLUTION":
		var k := clampf(reveal * 2.2 - i * 0.09, 0.0, 1.0)
		var y := y0 + sin(_time * 1.1 + i * 0.7) * height * 0.018
		var gw: float = WIDTH[ch] * height
		var c := UI.TEXT.lerp(UI.ACCENT, 0.12 + 0.12 * sin(i * 0.8))
		if k > 0.0:
			if ch == "O":
				_cell(Vector2(x + gw * 0.5, y + height * 0.5), height * 0.5 - w * 0.5, w, c, k, i)
			elif ch == "C":
				var center := Vector2(x + gw * 0.55, y + height * 0.5)
				_stroke(_arc(center, height * 0.5 - w * 0.5, 0.82, TAU - 0.82), w, c, k)
			else:
				for raw: Array in GLYPHS[ch]:
					var pts := PackedVector2Array()
					for j in range(0, raw.size(), 2):
						pts.append(Vector2(x + raw[j] * gw if ch != "I" else x, y + lerpf(w * 0.5, height - w * 0.5, raw[j + 1])))
					_stroke(pts, w, c, k)
		x += gw + 0.3 * height
		i += 1


func _arc(c: Vector2, r: float, a: float, b: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for j in 33:
		pts.append(c + Vector2.from_angle(lerpf(a, b, j / 32.0)) * r)
	return pts


func _stroke(pts: PackedVector2Array, w: float, color: Color, k: float) -> void:
	var c := Color(color, k)
	draw_polyline(pts, Color(UI.ACCENT, 0.10 * k), w * 2.6, true)
	draw_polyline(pts, c, w, true)
	for p in pts:
		draw_circle(p, w * 0.5, c, true, -1.0, true)


func _cell(c: Vector2, r: float, w: float, color: Color, k: float, seed_i: int) -> void:
	var pts := PackedVector2Array()
	for j in 41:
		var a := j / 40.0 * TAU
		pts.append(c + Vector2.from_angle(a) * r * (1.0 + 0.035 * sin(a * 3.0 + _time * 1.6 + seed_i)))
	draw_colored_polygon(pts.slice(0, 40), Color(UI.ACCENT, 0.13 * k))
	_stroke(pts, w, color, k)
	var n := c + Vector2(sin(_time * 0.8 + seed_i), cos(_time * 0.6 + seed_i * 2.0)) * r * 0.12
	draw_circle(n, r * 0.3 * k, Color(UI.ACCENT, 0.9 * k), true, -1.0, true)
	draw_circle(n - Vector2(r, r) * 0.09, r * 0.09, Color(1, 1, 1, 0.8 * k), true, -1.0, true)
