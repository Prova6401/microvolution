class_name BodyShape
extends RefCounted
## Geometria del corpo derivata dai nodi di controllo.
## Spazio locale: testa verso +X, origine nel baricentro. t = 0 punta della testa, 1 punta della coda;
## s = -1 fianco sinistro (alto a schermo), +1 fianco destro.

const SEG_STEPS := 6
const CAP_STEPS := 6

var row_center := PackedVector2Array()
var row_fwd := PackedVector2Array()
var row_wl := PackedFloat32Array()
var row_wr := PackedFloat32Array()
var row_t := PackedFloat32Array()
var row_cap := PackedFloat32Array()    ## >0 calotta testa, <0 calotta coda, 0 tronco
var node_pos := PackedVector2Array()   ## nodi di controllo nello spazio centrato
var length := 1.0
var area := 1.0
var max_width := 1.0
var bound := 1.0
var hit_centers := PackedVector2Array()
var hit_radii := PackedFloat32Array()


static func build(nodes: Array) -> BodyShape:
	var shape := BodyShape.new()
	shape._build(nodes)
	return shape


func _build(nodes: Array) -> void:
	var pts := PackedVector2Array()
	var wl := PackedFloat32Array()
	var wr := PackedFloat32Array()
	var x := 0.0
	for i in nodes.size():
		var n: Dictionary = nodes[i]
		if i > 0:
			x -= float(n.g)
		pts.append(Vector2(x, float(n.y)))
		wl.append(float(n.w) * (1.0 + float(n.a)))
		wr.append(float(n.w) * (1.0 - float(n.a)))
	var centers := PackedVector2Array()
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	var last := pts.size() - 1
	for i in last:
		var i0 := maxi(i - 1, 0)
		var i3 := mini(i + 2, last)
		for k in SEG_STEPS:
			var u := float(k) / SEG_STEPS
			centers.append(pts[i].cubic_interpolate(pts[i + 1], pts[i0], pts[i3], u))
			left.append(maxf(cubic_interpolate(wl[i], wl[i + 1], wl[i0], wl[i3], u), 4.0))
			right.append(maxf(cubic_interpolate(wr[i], wr[i + 1], wr[i0], wr[i3], u), 4.0))
	centers.append(pts[last])
	left.append(wl[last])
	right.append(wr[last])

	var count := centers.size()
	var fwd := PackedVector2Array()
	for i in count:
		fwd.append((centers[maxi(i - 1, 0)] - centers[mini(i + 1, count - 1)]).normalized())
	var head_r := (left[0] + right[0]) * 0.5
	var tail_r := (left[count - 1] + right[count - 1]) * 0.5

	for k in CAP_STEPS:
		var a := (float(k) / CAP_STEPS) * PI * 0.5
		_push_row(centers[0] + fwd[0] * head_r * cos(a), fwd[0], left[0] * sin(a), right[0] * sin(a), cos(a))
	for i in count:
		_push_row(centers[i], fwd[i], left[i], right[i], 0.0)
	for k in range(1, CAP_STEPS + 1):
		var a := (1.0 - float(k) / CAP_STEPS) * PI * 0.5
		_push_row(centers[count - 1] - fwd[count - 1] * tail_r * cos(a), fwd[count - 1], left[count - 1] * sin(a), right[count - 1] * sin(a), -cos(a))

	# Lunghezza, area e baricentro.
	var acc := 0.0
	var moment := Vector2.ZERO
	area = 0.0
	row_t.append(0.0)
	for i in range(1, row_center.size()):
		var ds := row_center[i].distance_to(row_center[i - 1])
		acc += ds
		row_t.append(acc)
		var w := (row_wl[i] + row_wr[i] + row_wl[i - 1] + row_wr[i - 1]) * 0.5
		area += w * ds
		moment += (row_center[i] + row_center[i - 1]) * 0.5 * w * ds
	length = maxf(acc, 1.0)
	area = maxf(area, 1.0)
	var centroid := moment / area
	max_width = 0.0
	bound = 0.0
	for i in row_center.size():
		row_t[i] /= length
		row_center[i] -= centroid
		var w := maxf(row_wl[i], row_wr[i])
		max_width = maxf(max_width, w)
		bound = maxf(bound, row_center[i].length() + w * (0.0 if row_cap[i] != 0.0 else 0.6))
	for p in pts:
		node_pos.append(p - centroid)
	_build_hits()


func _push_row(c: Vector2, f: Vector2, l: float, r: float, cap: float) -> void:
	row_center.append(c)
	row_fwd.append(f)
	row_wl.append(l)
	row_wr.append(r)
	row_cap.append(cap)


## Collisione semplificata: da 2 a 5 cerchi lungo la colonna.
func _build_hits() -> void:
	var n := clampi(roundi(length / (max_width * 1.5)), 2, 5)
	for i in n:
		var t := lerpf(0.5 / n, 1.0 - 0.5 / n, float(i) / (n - 1))
		var f := frame_at(t)
		hit_centers.append(f[0])
		hit_radii.append((float(f[2]) + float(f[3])) * 0.5)


func _locate(t: float) -> int:
	var idx := row_t.bsearch(clampf(t, 0.0, 1.0))
	return clampi(idx, 1, row_t.size() - 1)


## Restituisce [centro, avanti, larghezza sinistra, larghezza destra, calotta] per il parametro t.
func frame_at(t: float) -> Array:
	var i := _locate(t)
	var t0 := row_t[i - 1]
	var span := maxf(row_t[i] - t0, 0.00001)
	var u := clampf((t - t0) / span, 0.0, 1.0)
	return [
		row_center[i - 1].lerp(row_center[i], u),
		row_fwd[i - 1].lerp(row_fwd[i], u).normalized(),
		lerpf(row_wl[i - 1], row_wl[i], u),
		lerpf(row_wr[i - 1], row_wr[i], u),
		lerpf(row_cap[i - 1], row_cap[i], u),
	]


func point_at(t: float, s: float) -> Vector2:
	var f := frame_at(t)
	var side := Vector2(-f[1].y, f[1].x)
	return f[0] + side * s * (f[3] if s > 0.0 else f[2])


## Direzione uscente dal corpo nel punto (t, s); per i punti centrali punta verso la coda.
func dir_at(t: float, s: float) -> Vector2:
	var f := frame_at(t)
	var side := Vector2(-f[1].y, f[1].x)
	var cap: float = f[4]
	var d: Vector2 = f[1] * cap + side * s * sqrt(maxf(1.0 - cap * cap, 0.0))
	if d.length() < 0.25:
		return -f[1]
	return d.normalized()


## Proietta un punto locale sul corpo: restituisce Vector2(t, s) con s limitato a [-1, 1].
func project(p: Vector2) -> Vector2:
	var best := INF
	var best_i := 0
	for i in row_center.size():
		var d := row_center[i].distance_squared_to(p)
		if d < best:
			best = d
			best_i = i
	var i0 := maxi(best_i - 1, 0)
	var i1 := mini(best_i + 1, row_center.size() - 1)
	var seg := row_center[i1] - row_center[i0]
	var u := clampf((p - row_center[i0]).dot(seg) / maxf(seg.length_squared(), 0.0001), 0.0, 1.0)
	var t := lerpf(row_t[i0], row_t[i1], u)
	var f := frame_at(t)
	var lateral := (p - (f[0] as Vector2)).dot(Vector2(-f[1].y, f[1].x))
	var w: float = maxf(f[3] if lateral > 0.0 else f[2], 1.0)
	return Vector2(t, clampf(lateral / w, -1.0, 1.0))


func contains(p: Vector2, margin: float = 0.0) -> bool:
	for i in row_center.size():
		var w := maxf(minf(row_wl[i], row_wr[i]), 2.0) + margin
		if row_center[i].distance_squared_to(p) < w * w:
			return true
	return false


## Contorno chiuso del corpo: punti e normali uscenti (per alone, editor e strati esterni).
func outline() -> Array:
	var pts := PackedVector2Array()
	var nrm := PackedVector2Array()
	var ts := PackedFloat32Array()
	var n := row_center.size()
	for i in n:
		pts.append(point_at(row_t[i], 1.0) if i > 0 and i < n - 1 else row_center[i])
		ts.append(row_t[i])
	for i in range(n - 2, 0, -1):
		pts.append(point_at(row_t[i], -1.0))
		ts.append(row_t[i])
	var m := pts.size()
	for i in m:
		var tangent := (pts[(i + 1) % m] - pts[(i - 1 + m) % m]).normalized()
		nrm.append(Vector2(-tangent.y, tangent.x) * -1.0)
	return [pts, nrm, ts]
