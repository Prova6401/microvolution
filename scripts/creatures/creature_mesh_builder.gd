class_name CreatureMeshBuilder
extends RefCounted
## Costruisce un'unica ArrayMesh per corpo e parti: una creatura = un draw call.
## Tutta l'animazione avviene in creature.gdshader grazie agli attributi custom:
##   CUSTOM0 = (tipo, t di ancoraggio, fase, ampiezza flessione)
##   CUSTOM1 = corpo: (offset laterale, n.x, n.y, largh. locale) | parti: (ancora.x, ancora.y, angolo, extra)
## extra = stile + 10 * variante + 0.9 * luminosità (per MANDIBLE: verso di rotazione)

enum Kind { AURA, BODY, TUBE, FIN, SPIKE, EYE, PLATE, MANDIBLE, BULB, MOUTH, GEL, CILIA, SPOT, RING, BUMP, GLAND, HIDE, BELT, JELLY, PINCER }

const COLUMNS: PackedFloat32Array = [-1.0, -0.86, -0.6, -0.25, 0.25, 0.6, 0.86, 1.0]
const VARIANT_LEN: PackedFloat32Array = [1.0, 1.28, 0.78, 1.0]
const VARIANT_WID: PackedFloat32Array = [1.0, 0.78, 1.35, 1.1]
const VARIANT_CURVE: PackedFloat32Array = [0.0, 0.0, 0.0, 0.8]

var _pos := PackedVector2Array()
var _uv := PackedVector2Array()
var _col := PackedColorArray()
var _c0 := PackedFloat32Array()
var _c1 := PackedFloat32Array()
var _idx := PackedInt32Array()
var _shape: BodyShape
var _colors := {}
var _detail := 1.0

# Stato della parte corrente.
var _o := Vector2.ZERO
var _d := Vector2.RIGHT
var _e := Vector2.DOWN
var _t := 0.0
var _ang := 0.0
var _extra := 0.0


## genes: caratteri genetici attivi; aggiungono segni propri senza toccare il progetto.
static func build(d: Dictionary, shape: BodyShape, detail: float = 1.0, genes: PackedStringArray = []) -> ArrayMesh:
	var b := CreatureMeshBuilder.new()
	return b._run(d, shape, detail, genes)


func _run(d: Dictionary, shape: BodyShape, detail: float, genes: PackedStringArray) -> ArrayMesh:
	_shape = shape
	_detail = detail
	for key: String in d.colors:
		_colors[key] = Color(d.colors[key])
	var parts := Blueprint.expand(d)
	# under: carapaci e gusci stanno sul corpo ma sotto occhi e bocca. A parità resta l'ordine del progetto.
	var rank := func(p: PartInstance) -> float: return p.def.layer * 10 + p.depth * 11 - p.def.p("under") + p.index * 0.01
	parts.sort_custom(func(a: PartInstance, b: PartInstance) -> bool: return rank.call(a) < rank.call(b))
	_aura()
	GeneLooks.draw(self, genes, true)
	var body_done := false
	for inst in parts:
		if not body_done and inst.def.layer * 10 + inst.depth * 11 > 0:
			_body()
			GeneLooks.draw(self, genes, false)
			body_done = true
		_part(inst)
	if not body_done:
		_body()
		GeneLooks.draw(self, genes, false)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _pos
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_COLOR] = _col
	arrays[Mesh.ARRAY_CUSTOM0] = _c0
	arrays[Mesh.ARRAY_CUSTOM1] = _c1
	arrays[Mesh.ARRAY_INDEX] = _idx
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | Mesh.ARRAY_FLAG_USE_2D_VERTICES
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	return mesh


# --- primitive ----------------------------------------------------------------

func _vert(p: Vector2, uv: Vector2, c: Color, kind: Kind, t: float, phase: float, flex: float, x1: float, y1: float, z1: float, w1: float) -> int:
	_pos.append(p)
	_uv.append(uv)
	_col.append(c)
	_c0.append_array([float(kind), t, phase, flex])
	_c1.append_array([x1, y1, z1, w1])
	return _pos.size() - 1


func _pv(p: Vector2, uv: Vector2, c: Color, kind: Kind, phase: float = 0.0, flex: float = 0.0) -> int:
	return _vert(p, uv, c, kind, _t, phase, flex, _o.x, _o.y, _ang, _extra)


func _grid(first: int, rows: int, cols: int) -> void:
	for r in rows - 1:
		for c in cols - 1:
			var a := first + r * cols + c
			_idx.append_array([a, a + 1, a + cols, a + 1, a + cols + 1, a + cols])


func _aura() -> void:
	var o := _shape.outline()
	var pts: PackedVector2Array = o[0]
	var nrm: PackedVector2Array = o[1]
	var ts: PackedFloat32Array = o[2]
	var first := _pos.size()
	var c: Color = _colors.glow
	var grow := 10.0 + _shape.max_width * 0.35
	for i in pts.size() + 1:
		var k := i % pts.size()
		_vert(pts[k] - nrm[k] * 2.0, Vector2(0, 0), c, Kind.AURA, ts[k], 0, 0, pts[k].x, pts[k].y, 0, 0)
		_vert(pts[k] + nrm[k] * grow, Vector2(0, 1), c, Kind.AURA, ts[k], 0, 0, pts[k].x, pts[k].y, 0, 0)
	_grid(first, pts.size() + 1, 2)


func _body() -> void:
	var first := _pos.size()
	var n := _shape.row_center.size()
	for i in n:
		var c := _shape.row_center[i]
		var f := _shape.row_fwd[i]
		var side := Vector2(-f.y, f.x)
		var cap := _shape.row_cap[i]
		var k := sqrt(maxf(1.0 - cap * cap, 0.0))
		for s in COLUMNS:
			var w := _shape.row_wr[i] if s > 0.0 else _shape.row_wl[i]
			_vert(c + side * s * w, Vector2(_shape.row_t[i], s), Color.WHITE, Kind.BODY, _shape.row_t[i], 0, 0, s * w, cap, s * k, w)
	_grid(first, n, COLUMNS.size())


func _part(inst: PartInstance) -> void:
	var def := inst.def
	_t = inst.t
	var out := _shape.dir_at(inst.t, inst.s)
	_d = out.rotated(inst.rot)
	_ang = _d.angle()
	_e = Vector2(-_d.y, _d.x) * inst.flip
	_o = _shape.point_at(inst.t, inst.s)
	if def.layer < 0:
		_o -= out * minf(4.0, _shape.max_width * 0.2)
	var v := inst.variant
	var sl := inst.scale * inst.len * VARIANT_LEN[v]
	var sw := inst.scale * inst.wid * VARIANT_WID[v]
	var curve := inst.curve * 1.6 + def.p("curve") + VARIANT_CURVE[v]
	_extra = 10.0 * v + inst.glow * 0.9 + def.p("style")
	var c := _part_color(inst)
	if Anatomy.draws(def.shape):
		Anatomy.draw(self, inst, def, sl, sw, curve, c)
		return
	match def.shape:
		"flagellum", "tentacle":
			var tentacle := def.shape == "tentacle"
			var n := int(def.p("n", 1))
			_extra += 1.0 if def.p("suckers") > 0.0 else 0.0
			for k in n:
				var a := (k - (n - 1) * 0.5) * def.p("spread")
				_tube(a, def.p("len") * sl, def.p("w0") * sw, def.p("w1") * sw, curve, def.p("waves", 0.8), def.p("amp", 7.0) * sl, c, inst.phase + k * 1.7, 12 if tentacle else 20)
		"cilia":
			_cilia(inst, def, sl, sw, c)
		"fin", "tailfin":
			_fin(def, sl, sw, c, inst.phase, def.shape == "tailfin")
		"frill":
			_frill(inst, def, sl, sw, c)
		"spike":
			var n := int(def.p("n", 1))
			for k in n:
				var a := (k - (n - 1) * 0.5) * (def.p("spread") / maxf(n - 1, 1))
				_spike(_o, _d.rotated(a), def.p("len") * sl, def.p("w") * sw, curve * inst.flip, c, Kind.SPIKE)
		"plate", "shell":
			_extra += 1.0 if def.shape == "shell" else 0.0
			_disc(_o, _axis(), def.p("a") * sl, def.p("b") * sw, c, Kind.PLATE)
		"plates":
			var n := int(def.p("n", 4))
			var step := def.p("a") * sl * 1.15 / _shape.length
			var rows := int(def.p("rows", 1))
			if rows > 1:
				# Squame vere: file sfalsate che seguono il fianco, del colore del corpo appena schiarito.
				step *= 0.8
				for k in n:
					for row in rows:
						var u := (row - (rows - 1) * 0.5) / (rows * 0.5)
						var tt := inst.t + (n * 0.5 - k - (0.5 if row % 2 == 0 else 0.0)) * step
						if tt < 0.2 or tt > 0.93:
							continue      # muso e attacco della coda restano liberi
						_anchor(tt, clampf(inst.s + u * 0.8, -0.8, 0.8))
						var tone := c if inst.color.a > 0.0 else (_colors.p as Color).lerp(_colors.s, 0.35 if row % 2 == 0 else 0.6).lightened(0.12)
						tone.a = c.a
						_disc(_o, _axis(), def.p("a") * sl, def.p("b") * sw, tone, Kind.PLATE)
				n = 0
			for k in n:
				var tt := clampf(inst.t + (n * 0.5 - k - 0.5) * step, 0.03, 0.97)
				_anchor(tt, inst.s)
				_disc(_o, _axis(), def.p("a") * sl, def.p("b") * sw, c, Kind.PLATE)
		"eye":
			var bulge := int(def.p("style")) == 2
			if bulge:
				_disc(_o, Vector2.RIGHT, def.p("r") * sl * 1.25, def.p("r") * sw * 1.25, _colors.p, Kind.BUMP)
			_disc(_o, Vector2.RIGHT, def.p("r") * sl, def.p("r") * sw, c, Kind.EYE)
		"eye_cluster":
			var n := int(def.p("n", 5))
			for k in n:
				var a := TAU * k / (n - 1)
				var off := Vector2.ZERO if k == 0 else Vector2.from_angle(a) * def.p("r") * 1.9 * inst.scale
				_disc(_o + off, Vector2.RIGHT, def.p("r") * sl * (1.25 if k == 0 else 0.9), def.p("r") * sw * (1.25 if k == 0 else 0.9), c, Kind.EYE)
		"mouth":
			_mouth(def, sl, sw, c)
		"mandible", "beak":
			_jaws(def, sl, sw, c, curve)
		"proboscis":
			_tube(0.0, def.p("len") * sl, def.p("w") * sw, def.p("w") * sw * 0.55, curve, 0.5, 4.0, c, 0.0, 10, 0.25)
		"jet":
			_tube(0.0, def.p("len") * sl, def.p("w") * sw * 0.7, def.p("w") * sw, curve, 0.1, 0.0, c, 0.0, 6)
			_disc(_o + _d * def.p("len") * sl, _d, 4.0 * sl, def.p("w") * sw * 0.8, _colors.glow, Kind.GLAND)
		"paddle":
			_tube(0.0, def.p("len") * sl, def.p("w") * sw * 0.7, def.p("w") * sw * 1.9, curve + 0.5, 0.25, 9.0, c, inst.phase, 8)
		"gel":
			_gel(def, sw, c)
		"antenna":
			_antenna(inst, def, sl, sw, c, curve)
		"bulb":
			var n := int(def.p("n", 1))
			var line := def.p("line") > 0.0
			for k in n:
				var off := Vector2.ZERO
				if n > 1:
					off = _axis() * (k - (n - 1) * 0.5) * def.p("spread") * inst.scale if line else Vector2.from_angle(TAU * k / n) * def.p("spread") * 0.6 * inst.scale
				var r := def.p("r")
				_disc(_o + off, Vector2.RIGHT, r * sl, r * sw, c, Kind.BULB, inst.phase + k * 0.9)
		"gland":
			_disc(_o, _axis(), def.p("r") * sl * 1.2, def.p("r") * sw, c, Kind.GLAND, inst.phase)
		"ring":
			_disc(_o, _axis(), def.p("r") * sl, def.p("r") * sw, c, Kind.RING, inst.phase)
		"spots", "nodules":
			var rng := RandomNumberGenerator.new()
			rng.seed = inst.index * 7919 + v * 31 + 5
			for k in int(def.p("n", 5)):
				var off := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * def.p("spread") * inst.scale
				off.y *= inst.flip
				var pr := _shape.project(_shape.point_at(inst.t, inst.s) + off)
				var p := _shape.point_at(clampf(pr.x, 0.04, 0.96), clampf(pr.y, -0.86, 0.86))
				var r := def.p("r") * rng.randf_range(0.6, 1.25)
				_disc(p, _axis(), r * sl, r * sw, c, Kind.SPOT if def.shape == "spots" else Kind.BUMP)
		"stripe":
			_stripe(inst, def, sl, c)
		"gills":
			_gills(inst, def, sl, sw, c)
		"cord":
			_cord(def, sw, c)


func _part_color(inst: PartInstance) -> Color:
	var c: Color
	if inst.color.a > 0.0:
		c = inst.color
	elif inst.def.params.has("tone"):
		c = _colors[inst.def.params.tone]
	else:
		match inst.def.shape:
			"eye", "eye_cluster": c = _colors.eye
			"fin", "tailfin", "frill", "gel": c = _colors.mem
			"bulb", "gland", "ring": c = _colors.glow
			"mouth": c = _colors.app
			"plate", "plates", "shell": c = (_colors.s as Color).lerp(_colors.app, 0.45)
			"spots", "stripe": c = _colors.t
			"gills": c = (_colors.s as Color).darkened(0.35).lerp(Color("7a1f2a"), 0.35)
			"cord": c = (_colors.p as Color).lightened(0.35)
			_: c = _colors.app
	c.a = inst.alpha
	return c


func _anchor(t: float, s: float) -> void:
	_t = t
	_o = _shape.point_at(t, s)


## Asse longitudinale del corpo nel punto di ancoraggio, ruotato quanto la parte.
func _axis() -> Vector2:
	var f: Vector2 = _shape.frame_at(_t)[1]
	return f.rotated(_ang - _shape.dir_at(_t, 0.0).angle()) if absf(_o.y) < 0.5 else f


func _tube(angle: float, length: float, w0: float, w1: float, curve: float, waves: float, amp: float, c: Color, phase: float, rows: int, flex_power: float = 1.25, kind: Kind = Kind.TUBE) -> Vector2:
	rows = maxi(int(rows * _detail), 4)
	var first := _pos.size()
	var dir := _d.rotated(angle * signf(_e.dot(Vector2(-_d.y, _d.x))))
	var turn := signf(_e.dot(Vector2(-_d.y, _d.x))) * curve
	var p := _o
	var old_ang := _ang
	_ang = dir.angle()
	for r in rows:
		var v := float(r) / (rows - 1)
		var side := Vector2(-dir.y, dir.x)
		var w := lerpf(w0, w1, v) * 0.5 + 0.6
		var flex := amp * pow(v, flex_power)
		var ph := phase - v * waves * TAU
		_pv(p - side * w, Vector2(-1, v), c, kind, ph, flex)
		_pv(p + side * w, Vector2(1, v), c, kind, ph, flex)
		p += dir * length / (rows - 1)
		dir = dir.rotated(turn / (rows - 1))
	_grid(first, rows, 2)
	_ang = old_ang
	return p


func _cilia(inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var n := int(def.p("n") * lerpf(0.6, 1.0, _detail) * clampf(inst.wid, 0.7, 1.6))
	var span := def.p("span") * clampf(inst.wid, 0.6, 1.8)
	for k in n:
		var tt := inst.t + (float(k) / maxf(n - 1, 1) - 0.5) * span
		if tt < 0.0 or tt > 1.0:
			continue
		var side := inst.s if absf(inst.s) > 0.1 else 1.0
		_anchor(tt, side)
		_d = _shape.dir_at(tt, side).rotated(inst.rot)
		_ang = _d.angle()
		_e = Vector2(-_d.y, _d.x) * inst.flip
		_o -= _d * 1.5
		_tube(0.0, def.p("len") * sl, def.p("w") * sw * 1.3, def.p("w") * sw * 0.5, 0.35 + inst.curve, 0.12, def.p("len") * sl * 0.42, c, inst.phase + k * 0.75, 4, 1.0, Kind.CILIA)


func _fin(def: PartDef, sl: float, sw: float, c: Color, phase: float, tail: bool) -> void:
	var cols := 9
	var rows := 5
	var first := _pos.size()
	var length := def.p("len") * sl
	var width := def.p("w") * sw
	var back := Vector2.LEFT - _d * Vector2.LEFT.dot(_d)
	for r in rows:
		var v := float(r) / (rows - 1)
		for k in cols:
			var u := float(k) / (cols - 1) * 2.0 - 1.0
			var p: Vector2
			if tail:
				var l := length * (1.0 - def.p("fork") * pow(1.0 - absf(u), 1.4)) * (1.0 - 0.12 * u * u)
				p = _o + _d.rotated(u * 0.95 * sw) * l * v + _e * u * 3.0
			else:
				var prof := sqrt(maxf(1.0 - pow(absf(u), 2.4) * 0.92, 0.0))
				p = _o + _e * u * width * 0.5 * (1.0 - 0.3 * v) + _d * length * v * prof + back * def.p("sweep") * length * v * v
			_pv(p, Vector2(u, v), c, Kind.FIN, phase - v * 0.9 - (absf(u) * 0.5 if tail else 0.0), (length * 0.16 if tail else length * 0.12) * v)
	_grid(first, rows, cols)


func _frill(inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var cols := 3
	var rows := int(16 * maxf(_detail, 0.6))
	var first := _pos.size()
	var span := def.p("span") * clampf(sw, 0.5, 1.7)
	var side := signf(inst.s) if absf(inst.s) > 0.1 else 1.0
	for r in rows:
		var u := float(r) / (rows - 1)
		var tt := clampf(inst.t + (u - 0.5) * span, 0.02, 0.98)
		_anchor(tt, side)
		var out := _shape.dir_at(tt, side)
		_ang = out.angle() + PI * 0.5
		_o -= out * 3.0
		var h := def.p("h") * sl * sin(clampf(u, 0.04, 0.96) * PI) * (0.82 + 0.18 * sin(u * 31.0))
		for k in cols:
			var v := float(k) / (cols - 1)
			_pv(_o + (out + Vector2.LEFT * 0.35 * v) * h * v, Vector2(u * 2.0 - 1.0, v), c, Kind.FIN, inst.phase - u * def.p("waves") * TAU, h * 0.3 * v)
	_grid(first, rows, cols)


func _spike(origin: Vector2, dir: Vector2, length: float, width: float, curve: float, c: Color, kind: Kind) -> void:
	var rows := 6
	var first := _pos.size()
	var p := origin
	for r in rows:
		var v := float(r) / (rows - 1)
		var side := Vector2(-dir.y, dir.x)
		var w := width * 0.5 * (1.0 - pow(v, 1.3)) + 0.3
		_pv(p - side * w, Vector2(-1, v), c, kind)
		_pv(p + side * w, Vector2(1, v), c, kind)
		p += dir * length / (rows - 1)
		dir = dir.rotated(curve / (rows - 1))
	_grid(first, rows, 2)


func _disc(center: Vector2, axis: Vector2, a: float, b: float, c: Color, kind: Kind, phase: float = 0.0, flex: float = 0.0) -> void:
	var seg := 18 if maxf(a, b) > 7.0 and _detail > 0.7 else 10
	var perp := Vector2(-axis.y, axis.x)
	var center_i := _pv(center, Vector2.ZERO, c, kind, phase, flex)
	for k in seg:
		var dir := Vector2.from_angle(TAU * k / seg) * 1.06
		_pv(center + axis * dir.x * a + perp * dir.y * b, dir, c, kind, phase, flex)
		_idx.append_array([center_i, center_i + 1 + k, center_i + 1 + (k + 1) % seg])


func _mouth(def: PartDef, sl: float, sw: float, c: Color) -> void:
	var r := def.p("r")
	var fringe := int(def.p("fringe"))
	for k in fringe:
		var a := (float(k) / maxf(fringe - 1, 1) - 0.5) * 2.2
		var keep := _o
		_o += _d.rotated(a) * r * sl * 0.8
		_tube(a, r * sl * 0.95, 2.4, 0.9, 0.0, 0.2, 3.2, c, k * 0.8, 4, 1.0, Kind.CILIA)
		_o = keep
	_disc(_o, _d, r * sl, r * sw * 0.92, c, Kind.MOUTH)


func _jaws(def: PartDef, sl: float, sw: float, c: Color, curve: float) -> void:
	var beak := def.shape == "beak"
	var gap := def.p("w") * sw * (0.22 if beak else 0.75)
	_disc(_o, _d, gap * 0.9 + 3.0, gap + 3.0, c, Kind.MOUTH)
	var base := _o
	for side: float in [-1.0, 1.0]:
		_o = base + _e * side * gap - _d * 2.0
		_extra = side * signf(_e.dot(Vector2(-_d.y, _d.x)))
		var inward: float = -_extra
		var bend := 0.75 if beak else curve
		var start := _d.rotated(-inward * (0.2 if beak else 0.55))
		_spike(_o, start, def.p("len") * sl, def.p("w") * sw * (1.0 if beak else 1.05), inward * bend * 1.3, c, Kind.MANDIBLE)
	_o = base


func _antenna(inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color, curve: float) -> void:
	var length := def.p("len") * sl
	var tip := _tube(0.0, length, def.p("w") * sw * 1.4, def.p("w") * sw * 0.8, curve + 0.35, 0.4, 6.0 * sl, c, inst.phase, 8)
	# Il bulbo eredita flessione e fase della punta, così resta attaccato durante l'oscillazione.
	var bulb: Color = inst.color if inst.color.a > 0.0 else _colors.glow
	bulb.a = 1.0
	_extra = inst.glow * 0.9 + (0.9 if def.p("glow") > 0.0 else 0.0) * (1.0 - inst.glow)
	_disc(tip, _d, def.p("bulb") * sw, def.p("bulb") * sw, bulb, Kind.BULB, inst.phase - 0.4 * TAU, 6.0 * sl)


func _gel(def: PartDef, sw: float, c: Color) -> void:
	var o := _shape.outline()
	var pts: PackedVector2Array = o[0]
	var nrm: PackedVector2Array = o[1]
	var ts: PackedFloat32Array = o[2]
	var first := _pos.size()
	_extra = floorf(_extra / 10.0) * 10.0 + def.p("soft") + fmod(_extra, 1.0)
	for i in pts.size() + 1:
		var k := i % pts.size()
		_t = ts[k]
		_o = pts[k]
		_ang = 0.0
		var grow := def.p("grow") * sw * (1.0 + 0.14 * sin(nrm[k].angle() * 5.0 + 0.7))
		_pv(pts[k] - nrm[k] * 3.0, Vector2(k, 0), c, Kind.GEL)
		_pv(pts[k] + nrm[k] * grow, Vector2(k, 1), c, Kind.GEL)
	_grid(first, pts.size() + 1, 2)


func _stripe(inst: PartInstance, def: PartDef, sl: float, c: Color) -> void:
	var first := _pos.size()
	_extra = floorf(_extra / 10.0) * 10.0 + 5.0 + fmod(_extra, 1.0)
	var half := def.p("w") * sl * 0.5 / _shape.length
	for r in 2:
		var tt := clampf(inst.t + (half if r == 1 else -half), 0.02, 0.98)
		for s in COLUMNS:
			_anchor(tt, s * 0.985)
			_pv(_o, Vector2(r * 2.0 - 1.0, s), c, Kind.SPOT)
	_grid(first, 2, COLUMNS.size())


## Fessure branchiali (n tagli paralleli) oppure un solo opercolo ad arco.
func _gills(inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var n := int(def.p("n", 3))
	var arc := def.p("arc") > 0.0
	var room := _shape.length
	_extra = floorf(_extra / 10.0) * 10.0 + 5.0 + fmod(_extra, 1.0)
	for k in n:
		var t0 := inst.t + (k - (n - 1) * 0.5) * def.p("step") * sl / room
		var half := def.p("a") * sw / maxf(_shape.max_width, 1.0)
		var first := _pos.size()
		var rows := 7
		for r in rows:
			var v := float(r) / (rows - 1) * 2.0 - 1.0
			var bow := (def.p("a") * 0.55 if arc else def.p("a") * 0.22) * sl / room * (1.0 - v * v)
			var thick := def.p("b") * sl / room * (1.0 - v * v * 0.85)
			for side: float in [-1.0, 1.0]:
				_anchor(clampf(t0 + bow + side * thick, 0.03, 0.97), clampf(inst.s + v * half, -0.95, 0.95))
				_pv(_o, Vector2(side, v), c, Kind.SPOT)
		_grid(first, rows, 2)


## Corda dorsale: una linea chiara sotto la pelle, dal capo alla coda.
func _cord(def: PartDef, sw: float, c: Color) -> void:
	var first := _pos.size()
	var beads := def.p("beads")            # vertebre: una fila di grani invece di una linea continua
	var rows := 14 if beads <= 0.0 else int(beads) * 4 + 1
	_extra = floorf(_extra / 10.0) * 10.0 + 5.0 + fmod(_extra, 1.0)
	c.a *= 0.75
	for r in rows:
		var v := float(r) / (rows - 1)
		var tt := lerpf(0.16, 0.95, v)
		var w := def.p("w") * sw * (1.0 - 0.7 * v) / maxf(_shape.max_width, 1.0)
		if beads > 0.0:
			w *= 0.3 + 0.7 * absf(sin(v * beads * PI))
		for side: float in [-1.0, 1.0]:
			_anchor(tt, side * w)
			_pv(_o, Vector2(side, v), c, Kind.SPOT)
	_grid(first, rows, 2)
