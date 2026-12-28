class_name GeneLooks
extends RefCounted
## Segni che i caratteri genetici lasciano sul corpo: pochi elementi disegnati insieme al resto (stessa mesh, stesso colpo
## di disegno). Non toccano il progetto del giocatore: forma, parti, colori e motivo restano i suoi.

const KIND := CreatureMeshBuilder.Kind

var b: CreatureMeshBuilder
var shape: BodyShape
var w := 20.0                          ## mezza larghezza massima del corpo
var c := Color.WHITE
var n := 0                             ## passaggio del carattere: sposta i segni perché due uguali non si coprano


## under: sotto il corpo (aculei, filamenti, pinne); altrimenti sopra (macchie, placche, organi luminosi).
static func draw(builder: CreatureMeshBuilder, genes: PackedStringArray, under: bool) -> void:
	var g := GeneLooks.new()
	g.b = builder
	g.shape = builder._shape
	g.w = maxf(g.shape.max_width, 6.0)
	for id in genes:
		var def := Genetics.def(id)
		if def.is_empty():
			continue
		g.n = int(def.step)
		g.c = Color(str(def.tint)).lerp(builder._colors.p, 0.22)
		builder._extra = 0.0
		g.call("_" + str(def.look), under)


# --- attrezzi -----------------------------------------------------------------

func _at(t: float, s: float) -> Vector2:
	b._anchor(clampf(t, 0.03, 0.97), s)
	b._d = shape.dir_at(b._t, s if absf(s) > 0.05 else 1.0)
	b._e = Vector2(-b._d.y, b._d.x)
	b._ang = b._d.angle()
	return b._d


## Verso l'esterno e un po' all'indietro (la testa è a destra).
func _back(out: Vector2, much: float) -> Vector2:
	return (out + Vector2.LEFT * much).normalized()


func _dot(t: float, s: float, r: float, color: Color, kind: int, phase: float = 0.0, stretch: float = 1.0) -> void:
	_at(t, s)
	b._disc(b._o, b._axis(), r * stretch, r, color, kind as CreatureMeshBuilder.Kind, phase)


## Fascia di traverso; skew la inclina, from/to la limitano a una parte del dorso.
func _band(t: float, half: float, color: Color, skew: float = 0.0, from: float = -0.98, to: float = 0.98) -> void:
	var first := b._pos.size()
	b._extra = 5.0
	for r in 2:
		for i in 7:
			var s := lerpf(from, to, i / 6.0)
			b._anchor(clampf(t + (half if r == 1 else -half) * (1.0 - 0.5 * absf(s)) + skew * s, 0.03, 0.97), s)
			b._pv(b._o, Vector2(r * 2.0 - 1.0, s), color, KIND.SPOT)
	b._grid(first, 2, 7)
	b._extra = 0.0


func _spine(t: float, s: float, length: float, width: float, sweep: float, curve: float = 0.0) -> void:
	var out := _at(t, s)
	b._o -= out * 1.5
	b._spike(b._o, _back(out, sweep), length, width, curve * signf(s), c, KIND.SPIKE)


## Pinna sottile e appuntita, rivolta all'indietro.
func _vane(t: float, s: float, length: float, width: float, color: Color) -> void:
	var out := _at(t, s)
	b._o -= out * 2.0
	var tip := _back(out, 1.3)
	var first := b._pos.size()
	for r in 4:
		var v := r / 3.0
		for i in 3:
			var u := float(i) - 1.0
			b._pv(b._o + Vector2.LEFT * u * width * 0.5 * (1.0 - 0.75 * v) + tip * length * v, Vector2(u * 0.9, v), color, KIND.FIN, n + s - v, length * 0.1 * v)
	b._grid(first, 4, 3)


func _soft(a: float) -> Color:
	return Color(c, a)


# --- segni --------------------------------------------------------------------

func _stripes(under: bool) -> void:
	if not under:
		for i in 3:
			_band(0.36 + 0.045 * n + i * 0.15, 0.016, _soft(0.6))


func _coils(under: bool) -> void:
	if not under:
		for i in 5:
			_band(0.3 + i * 0.13, 0.014, _soft(0.62), 0.07)


func _warning(under: bool) -> void:
	if under:
		return
	for i in 3:
		for side: float in [-1.0, 1.0]:
			_dot(0.36 + 0.17 * i, side * 0.5, w * 0.2, Color(0.07, 0.06, 0.05, 0.85), KIND.SPOT, 0.0, 1.25)
			_dot(0.36 + 0.17 * i, side * 0.5, w * 0.12, Color(c, 0.95), KIND.SPOT, 0.0, 1.25)


func _mottle(under: bool) -> void:
	if under:
		return
	for i in 9:
		var k := fmod(i * 0.618 + 0.13 * n, 1.0)
		_dot(0.26 + 0.07 * i, (k - 0.5) * 1.5, w * (0.13 + 0.12 * fmod(i * 0.37, 1.0)), _soft(0.42), KIND.SPOT, 0.0, 1.5)


func _warts(under: bool) -> void:
	if under:
		return
	for i in 7:
		var side := 1.0 if i % 2 == 0 else -1.0
		_dot(0.33 + 0.085 * i, side * (0.34 + 0.34 * fmod(i * 0.41 + 0.2 * n, 1.0)), w * (0.09 + 0.05 * (i % 3)), Color(c, 0.95), KIND.BUMP)


func _algae(under: bool) -> void:
	if under:
		return
	for i in 10:
		var k := fmod(i * 0.618 + 0.21 * n, 1.0)
		_dot(0.3 + 0.058 * i, (k - 0.5) * 1.35, w * (0.075 + 0.035 * (i % 3)), Color(c, 0.9), KIND.BULB, i * 0.8, 1.2)


func _plates(under: bool) -> void:
	if under:
		return
	var rows := 5
	for i in rows:
		for side: float in [-1.0, 1.0]:
			_dot(0.78 - i * 0.115 - 0.02 * (n % 2), side * 0.62, w * 0.27, Color(c, 0.96), KIND.PLATE, 0.0, 1.15)


func _lumen(under: bool) -> void:
	if under:
		return
	b._extra = 0.9
	for i in 4:
		for side: float in [-1.0, 1.0]:
			_dot(0.34 + 0.14 * i, side * 0.74, w * 0.17, Color(c.lightened(0.25), 1.0), KIND.BULB, i * 1.3)
	b._extra = 0.0


func _gape(under: bool) -> void:
	if under:      # guance larghe e gola pronta a gonfiarsi
		for side: float in [-1.0, 1.0]:
			_dot(0.12, side * 0.86, w * 0.36, Color(c, 0.95), KIND.BUMP, 0.0, 1.35)
		return
	for i in 3:
		for side: float in [-1.0, 1.0]:
			var first := b._pos.size()
			b._extra = 5.0
			for r in 5:
				for e: float in [-1.0, 1.0]:
					b._anchor(0.2 + 0.055 * r, side * (0.3 + 0.2 * i) + e * 0.03)
					b._pv(b._o, Vector2(e, r / 2.0 - 1.0), _soft(0.5), KIND.SPOT)
			b._grid(first, 5, 2)
			b._extra = 0.0


func _crest(under: bool) -> void:
	if under:
		for i in 4:
			for side: float in [-1.0, 1.0]:
				_spine(0.26 + 0.08 * i, side, w * (0.62 - 0.09 * i), w * 0.24, 0.9, 0.35)


func _spines(under: bool) -> void:
	if under:
		for i in 8:
			for side: float in [-1.0, 1.0]:
				_spine(0.24 + 0.085 * i, side, w * (0.72 if i % 2 == 0 else 0.5), w * 0.13, 0.35)


func _hooks(under: bool) -> void:
	if under:
		for i in 2:
			for side: float in [-1.0, 1.0]:
				_at(0.07 + 0.08 * i, side)
				b._spike(b._o, (Vector2.RIGHT + b._d * (0.7 + 0.5 * i)).normalized(), w * 0.62, w * 0.2, -1.9 * side * signf(shape.dir_at(0.5, 1.0).y), c, KIND.SPIKE)


func _fins(under: bool) -> void:
	if under:
		var t := 0.5 + 0.1 * n
		for side: float in [-1.0, 1.0]:
			_vane(t, side, w * 1.05, w * 0.85, _soft(0.85))


func _filter(under: bool) -> void:
	if not under:
		return
	for i in 4:      # ventaglio di filamenti davanti alla bocca
		for side: float in [-1.0, 1.0]:
			_at(0.04 + 0.022 * i, side * (0.35 + 0.18 * i))
			b._d = (Vector2.RIGHT * (1.25 - 0.28 * i) + b._d * (0.35 + 0.32 * i)).normalized()
			b._e = Vector2(-b._d.y, b._d.x)
			b._ang = b._d.angle()
			b._tube(0.0, w * (0.85 - 0.08 * i), w * 0.09, w * 0.035, 0.0, 0.3, w * 0.12, _soft(0.9), i * 0.7 + n, 5, 1.0, KIND.CILIA)


func _colony(under: bool) -> void:
	if not under:
		return
	for i in 6:      # cellule compagne aggrappate alla parte posteriore
		var side := 1.0 if i % 2 == 0 else -1.0
		var t := 0.52 + 0.075 * i
		_dot(t, side * 1.04, w * (0.32 - 0.025 * i), Color(c, 0.9), KIND.BUMP)
		_dot(t, side * 1.1, w * 0.1, Color(c.darkened(0.45), 0.9), KIND.SPOT)


func _gel(under: bool) -> void:
	if not under:
		return
	var o := shape.outline()
	var pts: PackedVector2Array = o[0]
	var nrm: PackedVector2Array = o[1]
	var ts: PackedFloat32Array = o[2]
	var first := b._pos.size()
	b._extra = 1.0
	for i in pts.size() + 1:
		var k := i % pts.size()
		b._t = ts[k]
		b._o = pts[k]
		b._ang = 0.0
		b._pv(pts[k] - nrm[k] * 3.0, Vector2(k, 0), c, KIND.GEL)
		b._pv(pts[k] + nrm[k] * w * (0.36 + 0.07 * sin(nrm[k].angle() * 6.0 + n)), Vector2(k, 1), c, KIND.GEL)
	b._grid(first, pts.size() + 1, 2)
	b._extra = 0.0
