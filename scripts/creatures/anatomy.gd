class_name Anatomy
extends RefCounted
## Parti che riproducono l'anatomia di animali veri: zampe articolate, chele, braccia con ventose, carapaci, gusci,
## ali da razza, campane, aculei. Usa le primitive di CreatureMeshBuilder: stessa mesh, stesso shader, stesso draw call.
## Un angolo positivo moltiplicato per inst.flip piega sempre verso la coda, su entrambi i fianchi.

const SHAPES: PackedStringArray = ["legs", "claw", "club", "arms", "fringe", "belts", "uropod", "stalk", "hammer", "bell", "polar", "cone", "flipper", "fluke",
	"wings", "snout", "urchin", "cerata", "rayfan", "branch", "fronds", "saw", "corona", "blowhole", "keel"]
## Stili della pelle (Kind.HIDE), vedi creature.gdshader.
enum Hide { PLAIN, PATTERN, JOINTS, RINGS, REPTILE, BANDED, SOFT, DARK_TIP, SUCKERS, LIGHT_TIP }


static func draws(shape: String) -> bool:
	return SHAPES.has(shape)


static func draw(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, curve: float, c: Color) -> void:
	match def.shape:
		"legs": _legs(b, inst, def, sl, sw, curve, c)
		"claw": _claw(b, inst, def, sl, sw, curve, c)
		"club": _club(b, inst, def, sl, sw, c)
		"arms": _arms(b, inst, def, sl, sw, curve, c)
		"fringe": _fringe(b, inst, def, sl, sw, c)
		"belts": _belts(b, inst, def, sl, sw, c)
		"uropod": _uropod(b, inst, def, sl, sw, c)
		"stalk": _stalk(b, inst, def, sl, sw, c)
		"hammer": _hammer(b, inst, def, sl, sw, c)
		"bell", "polar": _polar(b, inst, def, sl, sw, c)
		"cone": _cone(b, inst, def, sl, sw, curve, c)
		"flipper": _flipper(b, inst, def, sl, sw, curve, c)
		"fluke": _fluke(b, inst, def, sl, sw, c)
		"wings": _wings(b, inst, def, sl, sw, c)
		"snout": _snout(b, inst, def, sl, sw, curve, c)
		"urchin": _urchin(b, inst, def, sl, sw, c)
		"cerata": _cerata(b, inst, def, sl, sw, c)
		"rayfan": _rayfan(b, inst, def, sl, sw, c)
		"branch": _branch(b, inst, def, sl, sw, curve, c)
		"fronds": _fronds(b, inst, def, sl, sw, c)
		"saw": _saw(b, inst, def, sl, sw, c)
		"corona": _corona(b, inst, def, sl, sw, c)
		"keel": _keel(b, inst, def, sl, sw, curve, c)
		"blowhole":
			b._disc(b._o, b._axis(), def.p("r") * sl * 0.55, def.p("r") * sw, c.darkened(0.55), b.Kind.BUMP)
			b._disc(b._o, b._axis(), def.p("r") * sl * 0.25, def.p("r") * sw * 0.6, Color("0a0f14"), b.Kind.BUMP)


# --- primitive -----------------------------------------------------------------------

static func _style(b: CreatureMeshBuilder, skin: int, inst: PartInstance) -> void:
	b._extra = 10.0 * inst.variant + inst.glow * 0.9 + skin


## Nastro lungo una linea di punti, con una larghezza (mezza) per punto. amp: quanto oscilla la punta.
static func _ribbon(b: CreatureMeshBuilder, pts: PackedVector2Array, half: PackedFloat32Array, c: Color, kind: int, phase: float = 0.0, amp: float = 0.0, power: float = 1.3) -> void:
	var first := b._pos.size()
	var n := pts.size()
	for i in n:
		var v := float(i) / (n - 1)
		var dir := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var side := Vector2(-dir.y, dir.x) * maxf(half[i], 0.35)
		var flex := amp * pow(v, power)
		b._pv(pts[i] - side, Vector2(-1, v), c, kind, phase, flex)
		b._pv(pts[i], Vector2(0, v), c, kind, phase, flex)
		b._pv(pts[i] + side, Vector2(1, v), c, kind, phase, flex)
	b._grid(first, n, 3)


## Linea che curva: bow è la piega totale, curl il ricciolo finale.
static func _path(from: Vector2, angle: float, length: float, bow: float, curl: float, n: int) -> PackedVector2Array:
	var out := PackedVector2Array([from])
	var p := from
	var a := angle
	for i in range(1, n):
		var v := float(i) / (n - 1)
		p += Vector2.from_angle(a) * length / (n - 1)
		a += (bow + curl * 3.0 * v * v) / (n - 1)
		out.append(p)
	return out


static func _taper(n: int, w0: float, w1: float, power: float = 0.8) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in n:
		out.append(lerpf(w0, w1, pow(float(i) / (n - 1), power)) * 0.5)
	return out


## Foglia: sottile alla base, piena a metà, chiusa in punta. full: dove è più larga.
static func _leaf(n: int, w: float, full: float = 0.5, root: float = 0.3) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in n:
		var v := float(i) / (n - 1)
		var k := lerpf(root, 1.0, sin(minf(v / full, 1.0) * PI * 0.5)) if v < full else sqrt(maxf(1.0 - pow((v - full) / (1.0 - full), 2.0), 0.0))
		out.append(w * 0.5 * k)
	return out


static func _rows(b: CreatureMeshBuilder, n: int) -> int:
	return maxi(int(n * b._detail), 6)


static func _middle(inst: PartInstance) -> bool:
	return absf(inst.s) < 0.04 or inst.t < 0.015 or inst.t > 0.985


# --- arti ----------------------------------------------------------------------------

## Zampe articolate: escono di lato, poi il ginocchio le piega verso la coda. Si muovono alternate, come camminando.
static func _legs(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, curve: float, c: Color) -> void:
	var n := int(def.p("n", 4))
	var side := signf(inst.s) if absf(inst.s) > 0.02 else 1.0
	var span := def.p("span", 0.4)
	var knee := def.p("knee", 0.9) + curve * 0.5
	var claw := def.p("nail") > 0.0
	for k in n:
		var u := float(k) / maxf(n - 1, 1) - 0.5
		var tt := clampf(inst.t + u * span, 0.04, 0.96)
		b._anchor(tt, side)
		var out := Vector2(0.0, side)
		b._o -= out * 4.0
		var length := def.p("len") * sl * (1.0 - def.p("fall", 0.12) * absf(u - 0.05) * 2.0)
		var a0 := out.angle() + (u * def.p("fan", 1.5) - knee * 0.45) * side + inst.rot
		b._ang = a0
		_style(b, Hide.JOINTS if def.p("soft") <= 0.0 else Hide.PLAIN, inst)
		var pts := PackedVector2Array([b._o])
		var half := PackedFloat32Array([def.p("w") * sw * 0.5])
		var p := b._o
		var a := a0
		var w := def.p("w") * sw * 0.5
		for seg: Array in [[0.40, 0.0, 1.0, 0.82], [0.33, knee, 0.86, 0.62], [0.27, knee * 0.75, 0.6, 0.12 if def.p("soft") <= 0.0 else 0.75]]:
			a += float(seg[1]) * side
			for i in range(1, 4):
				p += Vector2.from_angle(a) * length * float(seg[0]) / 3.0
				pts.append(p)
				half.append(w * lerpf(seg[2], seg[3], i / 3.0))
		var phase := inst.phase + k * PI * 0.85 + (PI if side < 0.0 else 0.0)
		var amp := def.p("amp", 5.0) * sl
		_ribbon(b, pts, half, c, b.Kind.HIDE, phase, amp)
		if claw:
			for j in 3:
				_style(b, Hide.DARK_TIP, inst)
				_ribbon(b, _path(p, a + (j - 1) * 0.5, length * 0.24, 0.0, 0.0, 4), _taper(4, w * 0.5, 0.4), c.darkened(0.45), b.Kind.HIDE, phase, 0.0)
				for q in range(b._c0.size() - 12 * 4, b._c0.size(), 4):
					b._c0[q + 3] = amp


## Chela: braccio piegato in avanti, palmo, un dito fisso e uno mobile che si apre insieme alla bocca.
static func _claw(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, curve: float, c: Color) -> void:
	var side := inst.flip if absf(inst.s) < 0.02 or inst.t < 0.015 else signf(inst.s)
	var length := def.p("len") * sl
	var palm := def.p("palm") * sl
	var wide := def.p("w") * sw
	b._o -= b._d * 4.0
	var a := b._ang - 0.35 * side
	b._ang = a
	var phase := inst.phase
	var amp := 3.0 * sl
	var elbow := def.p("elbow", 1.0) + curve * 0.4
	_style(b, Hide.JOINTS, inst)
	var pts := PackedVector2Array([b._o])
	var half := PackedFloat32Array([wide * 0.17])
	var p := b._o
	for i in range(1, 9):
		p += Vector2.from_angle(a) * length / 8.0
		if i in [4, 5]:
			a -= elbow * 0.5 * side
		pts.append(p)
		half.append(wide * lerpf(0.17, 0.24, i / 8.0))
	_ribbon(b, pts, half, c, b.Kind.HIDE, phase, amp, 1.0)
	# Palmo e dita: tutto attaccato alla punta del braccio, quindi oscilla quanto lei.
	var fw := Vector2.from_angle(a - 0.12 * side)
	var lat := Vector2(-fw.y, fw.x) * side           # verso l'esterno
	var flat := func(points: PackedVector2Array, widths: PackedFloat32Array, col: Color, kind: int) -> void:
		var from := b._c0.size()
		_ribbon(b, points, widths, col, kind, phase, 0.0)
		for q in range(from, b._c0.size(), 4):
			b._c0[q + 3] = amp
	_style(b, Hide.PATTERN if def.p("spots") > 0.0 else Hide.PLAIN, inst)
	flat.call(_path(p - fw * palm * 0.12, fw.angle(), palm, 0.0, 0.0, 9), _leaf(9, wide, 0.55, 0.35), c, b.Kind.HIDE)
	var tip := p + fw * palm * 0.62
	var finger := def.p("finger") * sl
	_style(b, Hide.DARK_TIP, inst)
	flat.call(_path(tip + lat * wide * 0.25, fw.angle() + 0.16 * side, finger, -0.75 * side, 0.0, 8), _taper(8, wide * 0.42, 1.0, 1.1), c, b.Kind.HIDE)
	var hinge := tip - lat * wide * 0.24
	var keep := b._o
	var keep_extra := b._extra
	b._o = hinge
	b._extra = -side
	flat.call(_path(hinge - fw * 2.0, fw.angle() - 0.26 * side, finger * 0.92, 0.8 * side, 0.0, 8), _taper(8, wide * 0.36, 1.0, 1.1), c.lightened(0.08), b.Kind.PINCER)
	b._o = keep
	b._extra = keep_extra


## Mazza della canocchia: braccio ripiegato sotto il capo, con il martello in punta.
static func _club(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var side := signf(inst.s) if absf(inst.s) > 0.02 else 1.0
	var a := b._ang - 0.8 * side
	var w := def.p("w") * sw
	var length := def.p("len") * sl
	b._o -= b._d * 3.0
	b._ang = a
	_style(b, Hide.JOINTS, inst)
	var one := _path(b._o, a, length * 0.55, -0.4 * side, 0.0, 6)
	var two := _path(one[-1], a - 1.1 * side, length * 0.5, -0.3 * side, 0.0, 6)
	_ribbon(b, one, _taper(6, w * 0.6, w * 0.8), c, b.Kind.HIDE)
	_ribbon(b, two, _taper(6, w * 0.8, w * 0.55), c, b.Kind.HIDE)
	var axis := (two[-1] - two[-2]).normalized()
	b._disc(two[-1] + axis * w * 0.3, axis, w * 0.95, w * 0.72, (b._colors.t as Color).lerp(c, 0.25), b.Kind.BUMP)


## Braccia carnose con ventose: a ventaglio, con la punta arricciata. Al centro del corpo si dispongono su entrambi i lati.
static func _arms(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, curve: float, c: Color) -> void:
	var n := int(def.p("n", 1))
	var middle := _middle(inst)
	var base := def.p("base", 0.0) * inst.scale
	var o := b._o - b._d * def.p("sink", 5.0)
	var main := b._ang
	var perp := Vector2(-b._d.y, b._d.x)
	var long := int(def.p("clubs"))
	for k in n + long:
		var extra := k >= n
		var u := (float(k) / maxf(n - 1, 1) - 0.5) * 2.0 if not extra else (-0.3 if k == n else 0.3)
		if n == 1 and not extra:
			u = 0.0
		var way := (signf(u) if absf(u) > 0.01 else 1.0) if middle and n > 1 else inst.flip
		var a := main + u * def.p("spread") * 0.5 * (1.0 if middle else inst.flip)
		var length := def.p("len") * sl * (1.0 - 0.14 * absf(u) + 0.10 * sin(k * 2.4)) * (1.85 if extra else 1.0)
		var w0 := def.p("w0") * sw * (0.55 if extra else 1.0)
		b._o = o + perp * u * base * (1.0 if middle else inst.flip)
		b._ang = a
		var rows := _rows(b, 16)
		var pts := _path(b._o, a, length, (def.p("bow") + curve) * way * (1.0 if n > 1 or not middle else inst.flip), def.p("curl") * way * (0.3 if extra else 1.0), rows)
		_style(b, int(def.p("skin", Hide.SUCKERS)), inst)
		var phase := inst.phase + k * 1.3
		var amp := def.p("amp", 8.0) * sl
		var half := _taper(rows, w0, def.p("w1") * sw, def.p("taper", 0.85))
		if def.p("blob") > 0.0:      # lobo dalla punta tonda (ameba)
			half = _leaf(rows, w0, 0.5, 0.85)
		if extra:      # la clava dei tentacoli lunghi
			for i in rows:
				var v := float(i) / (rows - 1)
				half[i] = maxf(half[i], w0 * 0.95 * exp(-pow((v - 0.9) / 0.09, 2.0)))
		_ribbon(b, pts, half, c, b.Kind.HIDE, phase, amp, 1.4)


## Frangia di filamenti sottili che partono dal bordo posteriore e restano indietro nella corrente.
static func _fringe(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var n := int(def.p("n", 12) * lerpf(0.6, 1.0, b._detail))
	var wide := def.p("wide", 40.0) * sw
	var o := b._o
	var perp := Vector2(-b._d.y, b._d.x)
	var main := b._ang
	for k in n:
		var u := float(k) / maxf(n - 1, 1) * 2.0 - 1.0
		b._o = o + perp * u * wide + b._d * absf(u) * def.p("arc", 0.0)
		b._ang = main + u * 0.18
		_style(b, Hide.SOFT, inst)
		var length := def.p("len") * sl * (0.72 + 0.28 * sin(k * 5.3 + 1.0)) * (1.0 - 0.2 * absf(u))
		_ribbon(b, _path(b._o, b._ang, length, 0.25 * sin(k * 3.1), 0.0, 9), _taper(9, def.p("w") * sw, def.p("w") * sw * 0.3), c, b.Kind.HIDE, inst.phase + k * 0.9, def.p("amp", 9.0) * sl, 1.1)


# --- corazze -------------------------------------------------------------------------

## Segmenti dell'esoscheletro: fasce che abbracciano il corpo e si coprono una con l'altra.
static func _belts(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var n := int(def.p("n", 6))
	var span := def.p("span", 0.5) * sl
	var grow := def.p("grow", 1.1) * lerpf(1.0, sw, 0.5)
	var pleura := def.p("pleura") * inst.scale
	var cols: PackedFloat32Array = [-1.0, -0.8, -0.4, 0.0, 0.4, 0.8, 1.0]
	_style(b, int(def.p("skin", 0)), inst)
	for k in range(n - 1, -1, -1):
		var first := b._pos.size()
		for r in 3:
			var v := r / 2.0
			var tt := clampf(inst.t + ((k + v * 1.16) / n - 0.5) * span, 0.03, 0.97)
			for s in cols:
				b._anchor(tt, s)
				var f := b._shape.frame_at(tt)
				var p: Vector2 = f[0] + (b._o - (f[0] as Vector2)) * lerpf(1.0, grow, v)
				p -= (f[1] as Vector2) * pleura * absf(s) * absf(s) * absf(s) * v
				b._pv(p, Vector2(s, v), c, b.Kind.BELT, k * 1.7)
		b._grid(first, 3, cols.size())


## Ventaglio caudale dei crostacei: lamine separate, quella di mezzo più corta.
static func _uropod(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var n := int(def.p("n", 5))
	var o := b._o - b._d * 5.0
	var main := b._ang
	var order := range(n)
	order.sort_custom(func(x: int, y: int) -> bool: return absf(x - (n - 1) * 0.5) > absf(y - (n - 1) * 0.5))
	for k: int in order:
		var u := (float(k) / (n - 1) - 0.5) * 2.0
		b._o = o
		b._ang = main + u * def.p("spread", 1.0)
		_style(b, Hide.LIGHT_TIP if def.p("fringe", 1.0) > 0.0 else Hide.PLAIN, inst)
		_ribbon(b, _path(o, b._ang, def.p("len") * sl * (0.86 + 0.14 * absf(u)), u * 0.25, 0.0, 9), _leaf(9, def.p("w") * sw, 0.66, 0.4), c.darkened(0.1 * absf(u)), b.Kind.HIDE, inst.phase, 5.0 * sl)


## Conchiglia allungata a spire, portata sul dorso o trascinata.
static func _cone(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, curve: float, c: Color) -> void:
	var length := def.p("len") * sl
	var w := def.p("w") * sw
	var back := b._axis() * -1.0 if _middle(inst) else b._d
	b._ang = back.angle()
	var pts := _path(b._o - back * length * 0.22, back.angle(), length, 0.35 * inst.flip + curve, 0.0, 14)
	var half := PackedFloat32Array()
	for i in 14:
		var v := i / 13.0
		half.append(w * 0.5 * (sqrt(minf(v / 0.16, 1.0)) * (1.0 - v * 0.94)) * (1.0 + 0.05 * sin(v * 34.0)) + 0.6)
	_style(b, Hide.RINGS, inst)
	_ribbon(b, pts, half, c, b.Kind.HIDE)


## Contorni chiusi visti dall'alto. th: 0 davanti, cresce verso il fianco destro. Restituisce il raggio in frazione di (a, b).
static func _outline(name: String, th: float, n: float) -> float:
	var x := cos(th)
	var y := sin(th)
	var away := absf(wrapf(th, -PI, PI))            # 0 davanti, PI dietro
	match name:
		"crab":      # largo, fronte piatta, denti sul bordo davanti, stretto dietro
			var r := 1.0 / pow(pow(absf(x), 2.6) + pow(absf(y), 2.3), 1.0 / 2.45)
			r *= 1.0 - 0.17 * smoothstep(1.7, 2.7, away)
			if away > 0.35 and away < 1.55:
				r += 0.055 * (1.0 - fposmod(away * 5.4, 1.0) * 1.6)
			return r
		"pear":      # granseola: punta davanti, tonda dietro, spine tutto attorno
			return (0.74 + 0.26 * smoothstep(0.3, 1.7, away)) * (1.0 + 0.1 * pow(absf(sin(th * 9.0)), 6.0)) + 0.16 * exp(-pow(away / 0.16, 2.0))
		"horseshoe": # limulo: mezzaluna davanti, due corna indietro
			return 1.0 + 0.32 * exp(-pow((away - 2.35) / 0.22, 2.0)) - 0.42 * smoothstep(2.5, 3.0, away)
		"turtle":
			return (1.0 - 0.1 * smoothstep(1.9, 3.1, away)) * (1.0 + 0.018 * sin(th * 22.0)) + 0.05 * exp(-pow((PI - away) / 0.2, 2.0))
		"leather":   # liuto: a lira, appuntita dietro
			return (1.0 - 0.2 * smoothstep(1.5, 2.6, away)) + 0.34 * exp(-pow((PI - away) / 0.34, 2.0))
		"star":
			return 0.30 + 0.70 * pow(absf(cos(th * n * 0.5)), 1.7)
		"spiral":    # cresce girando: l'apertura è davanti
			return 0.66 + 0.40 * fposmod(th + 0.35, TAU) / TAU
		"dome":      # cupola: tonda davanti, bordo a festoni dietro
			var flat := 0.52 / maxf(-x, 0.001) if x < 0.0 else 9.0
			return minf(1.0, flat * (1.0 + 0.055 * sin(y * n * 3.2)))
		"box":
			var flat := 0.72 / maxf(-x, 0.001) if x < 0.0 else 9.0
			return minf(1.0 / pow(pow(absf(x), 5.0) + pow(absf(y), 5.0), 0.2), flat)
		"disc":
			return 1.0 + 0.03 * sin(th * n)
		"fan":       # conchiglia di pettine
			return (1.0 + 0.035 * cos(th * 16.0)) * (1.0 - 0.3 * smoothstep(2.0, 3.0, away))
	return 1.0


## Superficie con contorno proprio: carapaci, gusci, stelle, campane. UV è la posizione in frazione del bordo.
static func _polar(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var name := str(def.params.get("outline", ""))
	var n := def.p("n", 5.0)
	var seg := int((84 if name in ["star", "pear", "crab", "dome"] else 44) * (0.7 if b._detail < 0.7 else 1.0))
	var kind: int = b.Kind.JELLY if def.shape == "bell" else b.Kind.PLATE
	b._extra = 10.0 * inst.variant + inst.glow * 0.9 + def.p("skin")
	var axis := b._axis()
	var perp := Vector2(-axis.y, axis.x) * inst.flip
	var a := def.p("a") * sl
	var w := def.p("b") * sw
	var o := b._o + axis * def.p("ahead") * sl
	var mid := b._pv(o, Vector2.ZERO, c, kind, inst.phase)
	for k in seg:
		var th := TAU * k / seg
		var r := _outline(name, th, n)
		var dir := Vector2.from_angle(th)
		b._pv(o + axis * dir.x * a * r + perp * dir.y * w * r, dir * 1.03, c, kind, inst.phase + (dir.y * 1.5 if name == "star" else 0.0), def.p("amp") * sl)
		b._idx.append_array([mid, mid + 1 + k, mid + 1 + (k + 1) % seg])


## Riccio: aculei lungo tutto il contorno e sul dorso, di lunghezze diverse.
static func _urchin(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var o := b._shape.outline()
	var pts: PackedVector2Array = o[0]
	var nrm: PackedVector2Array = o[1]
	var ts: PackedFloat32Array = o[2]
	var n := int(def.p("n", 34) * lerpf(0.7, 1.0, b._detail))
	_style(b, 0, inst)
	for k in n:
		var i := int(float(k) / n * pts.size())
		b._t = ts[i]
		b._o = pts[i] - nrm[i] * 5.0
		var dir := nrm[i].rotated(sin(k * 7.7) * 0.22)
		b._ang = dir.angle()
		b._spike(b._o, dir, def.p("len") * sl * (0.68 + 0.32 * sin(k * 4.1 + 0.6)), def.p("w") * sw, 0.0, c.lightened(0.12 * sin(k * 2.9)), b.Kind.SPIKE)


# --- pinne e ali -----------------------------------------------------------------------

## Pinna carnosa: braccio di tartaruga, di balena o di foca.
static func _flipper(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, curve: float, c: Color) -> void:
	var side := inst.flip
	b._o -= b._d * 6.0
	b._ang += def.p("lean", 0.1) * side
	_style(b, int(def.p("skin", 0)), inst)
	var pts := _path(b._o, b._ang, def.p("len") * sl, (def.p("sweep", 0.9) + curve) * side, 0.0, 13)
	_ribbon(b, pts, _leaf(13, def.p("w") * sw, def.p("full", 0.38), 0.5), c, b.Kind.HIDE, inst.phase, def.p("amp", 9.0) * sl)


## Pinna dorsale di squali e delfini vista dall'alto: una lama sulla schiena, con la punta piegata all'indietro e da un lato.
static func _keel(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, curve: float, c: Color) -> void:
	var back := (b._axis() as Vector2).angle() + PI
	var length := def.p("len") * sl
	var from := b._o - Vector2.from_angle(back) * length * 0.42
	_style(b, Hide.PLAIN, inst)
	for shade: bool in [true, false]:      # prima l'ombra sulla schiena, poi la lama
		var bow := def.p("lean", 0.5) + curve
		var pts := _path(from + (Vector2.from_angle(back + PI * 0.5) * 5.0 * sw if shade else Vector2.ZERO), back - bow * 0.35, length * (0.96 if shade else 1.0), bow, 0.0, 14)
		_ribbon(b, pts, _leaf(14, def.p("w") * sw, 0.42, 0.0), Color(c.darkened(0.75), 0.28) if shade else c.darkened(0.12), b.Kind.HIDE)


## Coda dei cetacei: due lobi orizzontali con l'incavo in mezzo.
static func _fluke(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var o := b._o - b._d * 7.0
	var main := b._ang
	_style(b, Hide.PLAIN, inst)
	b._o = o
	for side: float in [-1.0, 1.0]:
		b._ang = PI * 0.5      # il battito accorcia e allunga la coda: dall'alto si vede così
		var pts := _path(o, main + side * def.p("open", 0.85), def.p("len") * sl, side * -def.p("sweep", 0.5), 0.0, 12)
		_ribbon(b, pts, _leaf(12, def.p("w") * sw, 0.3, 0.75), c, b.Kind.HIDE, inst.phase, 5.0 * sl, 1.0)


## Ali lungo il fianco: razze, mante, pinne del calamaro. Prendono il motivo del corpo.
static func _wings(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var rows := _rows(b, 18)
	var cols := 5
	var side := signf(inst.s) if absf(inst.s) > 0.02 else 1.0
	var span := def.p("span", 0.6) * sw
	var t0 := clampf(inst.t - span * 0.5, 0.03, 0.9)
	var t1 := clampf(inst.t + span * 0.5, 0.1, 0.97)
	var peak := def.p("peak", 0.5)
	_style(b, int(def.p("skin", Hide.PATTERN)), inst)
	var first := b._pos.size()
	for r in rows:
		var u := float(r) / (rows - 1)
		b._anchor(lerpf(t0, t1, u), side * 0.7)
		var out := Vector2(0.0, side)
		b._ang = out.angle() + PI * 0.5
		var prof := pow(u / peak, def.p("fore", 1.0)) if u < peak else pow((1.0 - u) / (1.0 - peak), def.p("aft", 1.0))
		var h := def.p("h") * sl * prof
		for k in cols:
			var v := float(k) / (cols - 1)
			b._pv(b._o + (out + Vector2.LEFT * def.p("sweep") * v) * h * v, Vector2(u * 2.0 - 1.0, v), c, b.Kind.HIDE, inst.phase * 0.0 - u * 1.4, def.p("amp", 0.09) * h * v)
	b._grid(first, rows, cols)


## Pesce scorpione e simili: raggi lunghi e liberi, uniti solo alla base da una membrana.
static func _rayfan(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var n := int(def.p("n", 9))
	var o := b._o - b._d * 4.0
	var main := b._ang
	var spread := def.p("spread", 1.9) * lerpf(1.0, sw, 0.5)
	b._o = o
	b._extra = 10.0 * inst.variant + inst.glow * 0.9
	var first := b._pos.size()
	for r in 4:
		for k in n:
			var u := float(k) / (n - 1) * 2.0 - 1.0
			var dir := Vector2.from_angle(main + u * spread * 0.5 * inst.flip)
			b._pv(o + dir * def.p("len") * sl * 0.62 * (1.0 - 0.22 * u * u) * r / 3.0, Vector2(u * 0.94, r / 3.0 * 0.96), c, b.Kind.FIN, inst.phase - r * 0.3, 3.0 * r)
	b._grid(first, 4, n)
	for k in n:
		var u := float(k) / (n - 1) * 2.0 - 1.0
		b._ang = main + u * spread * 0.5 * inst.flip
		_style(b, Hide.BANDED, inst)
		_ribbon(b, _path(o, b._ang, def.p("len") * sl * (1.0 - 0.22 * u * u), 0.3 * u * inst.flip, 0.0, 9), _taper(9, def.p("w") * sw, 0.8), (b._colors.p as Color) if inst.color.a <= 0.0 else c, b.Kind.HIDE, inst.phase - 0.6, 9.0 * sl)


# --- testa -----------------------------------------------------------------------------

## Occhio su un peduncolo.
static func _stalk(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var a := b._ang - def.p("lean", 0.5) * inst.flip
	b._ang = a
	var pts := _path(b._o - Vector2.from_angle(a) * 4.0, a, def.p("len") * sl, 0.0, 0.0, 6)
	_style(b, Hide.PLAIN, inst)
	var amp := 1.6
	_ribbon(b, pts, _taper(6, def.p("w") * sw, def.p("w") * sw * 0.8), (b._colors.p as Color).lerp(b._colors.s, 0.25), b.Kind.HIDE, inst.phase, amp, 1.0)
	b._extra = 10.0 * inst.variant + inst.glow * 0.9 + def.p("style")
	b._disc(pts[-1], Vector2.RIGHT, def.p("r") * inst.scale, def.p("r") * inst.scale, c, b.Kind.EYE, inst.phase, amp)


## Testa a martello: una traversa con un occhio a ogni capo.
static func _hammer(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var reach := def.p("len") * sw
	var w := def.p("w") * sl
	var o := b._shape.point_at(clampf(inst.t, 0.02, 0.2), 0.0)
	b._o = o
	b._ang = 0.0
	var pts := PackedVector2Array()
	var half := PackedFloat32Array()
	for i in 15:
		var u := i / 7.0 - 1.0
		pts.append(o + Vector2(-0.30 * w * u * u + 0.06 * w * cos(u * 9.0), u * reach))
		half.append(w * 0.5 * (1.0 - 0.34 * absf(u)) * sqrt(maxf(1.0 - pow(absf(u), 14.0), 0.02)))
	_style(b, Hide.PATTERN, inst)
	_ribbon(b, pts, half, b._colors.p, b.Kind.HIDE)
	b._extra = 10.0 * inst.variant + inst.glow * 0.9 + def.p("style")
	for side: float in [-1.0, 1.0]:
		b._disc(o + Vector2(-0.16 * w, side * reach * 0.95), Vector2.RIGHT, def.p("r") * inst.scale, def.p("r") * inst.scale, c, b.Kind.EYE)


## Muso a tubo o a becco, con la bocca in cima.
static func _snout(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, curve: float, c: Color) -> void:
	var w := def.p("w") * sw
	var pts := _path(b._o - b._d * 7.0, b._ang, def.p("len") * sl + 7.0, curve, 0.0, 9)
	var half := PackedFloat32Array()
	for i in 9:
		var v := i / 8.0
		half.append(w * 0.5 * (lerpf(def.p("root", 1.7), 1.0, smoothstep(0.0, 0.55, v)) if def.p("round") <= 0.0 else lerpf(def.p("root", 1.7), 1.0, smoothstep(0.0, 0.7, v)) * sqrt(maxf(1.0 - pow(v, 8.0), 0.04))))
	_style(b, Hide.PLAIN, inst)
	_ribbon(b, pts, half, b._colors.p if inst.color.a <= 0.0 else c, b.Kind.HIDE)
	var tip := pts[-1]
	if def.p("round") > 0.0:      # becco: la linea della bocca lungo i lati
		for side: float in [-1.0, 1.0]:
			_style(b, Hide.PLAIN, inst)
			_ribbon(b, _path(pts[2] + Vector2(0, side * w * 0.34), b._ang, def.p("len") * sl * 0.66, 0.0, 0.0, 4), _taper(4, 1.6, 0.8), (b._colors.s as Color).darkened(0.5), b.Kind.HIDE)
		return
	b._extra = 10.0 * inst.variant + inst.glow * 0.9 + def.p("style")
	b._disc(tip, b._d, def.p("r") * sl, def.p("r") * sw, b._colors.app, b.Kind.MOUTH)


## Rostro del pesce sega.
static func _saw(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var length := def.p("len") * sl
	var w := def.p("w") * sw
	var lat := Vector2(-b._d.y, b._d.x)
	_style(b, 0, inst)
	var n := int(def.p("n", 11))
	for k in n:
		for side: float in [-1.0, 1.0]:
			var v := (k + 0.8) / (n + 0.4)
			b._spike(b._o + b._d * length * v + lat * side * w * 0.36 * (1.0 - v * 0.35), (lat * side + b._d * 0.25).normalized(), w * 0.62, 4.4 * sw, 0.0, Color("f1ecd8"), b.Kind.SPIKE)
	_style(b, Hide.PLAIN, inst)
	var half := PackedFloat32Array()
	for i in 9:
		half.append(w * 0.5 * (1.0 - 0.35 * i / 8.0) * (1.0 if i < 8 else 0.45))
	_ribbon(b, _path(b._o - b._d * 8.0, b._ang, length + 8.0, 0.0, 0.0, 9), half, c, b.Kind.HIDE)


# --- organi minuti ------------------------------------------------------------------------

## Papille colorate sul dorso dei nudibranchi.
static func _cerata(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var n := int(def.p("n", 7))
	for k in n:
		var tt := clampf(inst.t + (float(k) / (n - 1) - 0.5) * def.p("span", 0.6), 0.08, 0.94)
		for side: float in [-1.0, 1.0]:
			for lane in 2:
				b._anchor(tt, side * (0.86 - lane * 0.42))
				b._ang = Vector2(-0.55 - 0.2 * lane, side).angle()
				_style(b, Hide.LIGHT_TIP, inst)
				_ribbon(b, _path(b._o, b._ang, def.p("len") * sl * (1.0 - 0.28 * lane) * (0.8 + 0.2 * sin(k * 3.7)), 0.4 * side, 0.0, 6), _leaf(6, def.p("w") * sw, 0.55, 0.6), c, b.Kind.HIDE, inst.phase + k * 0.8, 3.5 * sl)


## Antenna ramificata con le setole: dafnie, copepodi, gigli di mare.
static func _branch(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, curve: float, c: Color) -> void:
	var n := int(def.p("n", 1))
	var main := b._ang
	for j in n:
		b._ang = main + (j - (n - 1) * 0.5) * def.p("spread", 0.6)
		var length := def.p("len") * sl
		var pts := _path(b._o - b._d * 3.0, b._ang, length, (def.p("bow", 0.6) + curve) * inst.flip, 0.0, 10)
		var amp := def.p("amp", 10.0) * sl
		var phase := inst.phase * 0.2
		_style(b, Hide.PLAIN, inst)
		_ribbon(b, pts, _taper(10, def.p("w") * sw, 1.0), c, b.Kind.HIDE, phase, amp, 1.0)
		for i in range(3, 10):
			var dir := (pts[i] - pts[i - 1]).normalized()
			for side: float in [-1.0, 1.0]:
				var from := b._c0.size()
				_ribbon(b, _path(pts[i], dir.angle() + side * 0.75, def.p("hair", 0.3) * length * (1.0 - 0.05 * i), -side * 0.35, 0.0, 3), _taper(3, 1.7 * sw, 0.7), c, b.Kind.HIDE, phase, 0.0)
				for q in range(from, b._c0.size(), 4):
					b._c0[q + 3] = amp * i / 9.0


## Fronde a foglia: il travestimento del drago marino.
static func _fronds(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var length := def.p("len") * sl
	var stem := _path(b._o, b._ang, length, 0.5 * inst.flip, 0.0, 8)
	var amp := 7.0 * sl
	_style(b, Hide.PLAIN, inst)
	_ribbon(b, stem, _taper(8, 3.4 * sw, 1.6), (b._colors.p as Color).lerp(c, 0.5), b.Kind.HIDE, inst.phase, amp, 1.0)
	for i: int in [3, 5, 7]:
		for side: float in ([-1.0, 1.0] if i < 7 else [0.0]):
			var from := b._c0.size()
			var a := (stem[i] - stem[i - 1]).angle() + side * 0.85
			_style(b, Hide.LIGHT_TIP, inst)
			_ribbon(b, _path(stem[i], a, length * 0.42, side * 0.4, 0.0, 6), _leaf(6, def.p("w") * sw, 0.5, 0.25), c, b.Kind.HIDE, inst.phase, 0.0)
			for q in range(from, b._c0.size(), 4):
				b._c0[q + 3] = amp * i / 7.0


## Corona di ciglia attorno alla bocca: rotiferi e vorticelle.
static func _corona(b: CreatureMeshBuilder, inst: PartInstance, def: PartDef, sl: float, sw: float, c: Color) -> void:
	var n := int(def.p("n", 16))
	var r := def.p("r") * sw
	var o := b._o - b._d * 2.0
	var main := b._ang
	for wheel: float in ([-1.0, 1.0] if def.p("wheels", 2.0) > 1.0 else [0.0]):
		var hub := o + Vector2(-b._d.y, b._d.x) * wheel * r * 0.92
		for k in n:
			var a := main + (float(k) / (n - 1) - 0.5) * 4.6
			b._o = hub + Vector2.from_angle(a) * r * 0.8
			b._ang = a
			b._d = Vector2.from_angle(a)
			b._e = Vector2(-b._d.y, b._d.x)
			b._tube(0.0, def.p("len") * sl, 2.6, 1.0, 0.7, 0.1, def.p("len") * sl * 0.4, c, k * 0.8, 4, 1.0, b.Kind.CILIA)
		b._o = hub
		b._ang = main
		b._d = Vector2.from_angle(main)
		b._disc(hub, b._d, r * 0.78, r * 0.86, (b._colors.p as Color).lightened(0.2), b.Kind.RING, k_phase(wheel))


static func k_phase(wheel: float) -> float:
	return 1.4 * wheel
