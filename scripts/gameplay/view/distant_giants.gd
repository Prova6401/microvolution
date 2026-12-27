class_name DistantGiants
extends CanvasGroup
## Chi vive negli stadi successivi, visto da qui: sagome enormi che passano sul fondo, molto più lontane di tutto il resto.
## Sono solo sfondo: non mordono e non si mordono. Se in partita c'è qualcuno più avanti, la sagoma è proprio la sua.

const PARALLAX := 0.45
const HAZE := 0.34                         ## quanto si distinguono dal fondo: il gruppo è trasparente tutto insieme, non pezzo per pezzo

class Giant:
	var view: CreatureView
	var name := ""
	var stage := 0
	var share := 1.0                    ## lunghezza rispetto alla larghezza dello schermo
	var pos := Vector2.INF
	var angle := 0.0
	var turn := 0.0
	var pace := 0.05

var client: GameClient
var list: Array[Giant] = []
var _key := "-"
var _due := []                          ## aspetti ancora da costruire, uno per volta


func _init() -> void:
	self_modulate.a = HAZE
	fit_margin = 60.0
	use_mipmaps = true
	var m := ShaderMaterial.new()
	m.shader = preload("res://assets/shaders/far_haze.gdshader")
	material = m


func _wanted() -> Array:
	var last := Catalog.stages.size() - 1
	if client.stage >= last:
		return []      # nell'ultimo mare non c'è nessuno di più grande
	var out := []
	for a: Dictionary in client.above:
		if int(a.st) > client.stage:
			out.append(a)
	var n := 1 if float(SettingsManager.read("q_creatures")) < 0.3 else 2
	var kinds := ["hunter", "drifter", "grazer", "tank"]
	for i in range(out.size(), n):
		var st := mini(client.stage + 1 + i % 2, last)
		out.append({"n": "", "st": st, "b": CreatureGenerator.random(client.world.seed_value * 31 + client.stage * 7 + i, 18, kinds[i % kinds.size()], {}, st)})
	return out


func _refresh() -> void:
	var key := "%d|%d|" % [client.stage, client.world.seed_value]
	for a: Dictionary in client.above:
		key += "%s%d," % [a.n, a.st]
	if key == _key:
		return
	_key = key
	for g in list:
		g.view.queue_free()
	list.clear()
	_due = _wanted()


func update(delta: float, cam: Vector2, half: Vector2) -> void:
	_refresh()
	var here := cam * PARALLAX
	if not _due.is_empty():
		var d: Dictionary = _due.pop_front()
		var g := Giant.new()
		g.name = d.n
		g.stage = d.st
		g.view = CreatureView.new()
		g.view.detail = 0.5
		g.view.set_quality(0.0)
		g.view.set_blueprint(d.b)
		g.share = randf_range(0.27, 0.36) if g.stage == client.stage + 1 else randf_range(0.42, 0.56)
		g.pace = randf_range(0.035, 0.07)
		add_child(g.view)
		move_child(g.view, 0 if g.share > 0.4 else -1)      # i più grandi, più lontani ancora
		list.append(g)
	var reach := half.length()
	for g in list:
		var length := g.share * half.x * 2.0
		if g.pos == Vector2.INF or g.pos.distance_to(here) > reach * 1.35 + length:
			# Rientra da un lato qualunque, diretto grosso modo verso il centro dello schermo.
			var from := Vector2.from_angle(randf() * TAU) * (reach * (randf_range(0.2, 1.0) if g.pos == Vector2.INF else 1.1) + length * (0.0 if g.pos == Vector2.INF else 0.6))
			g.pos = here + from
			g.angle = (here + Vector2(randfn(0.0, 0.4), randfn(0.0, 0.4)) * reach - g.pos).angle()
			g.turn = randf_range(-0.05, 0.05)
		g.angle += g.turn * delta
		g.pos += Vector2.from_angle(g.angle) * g.pace * half.x * delta
		var s := length / maxf(g.view.shape.length, 1.0)
		g.view.position = g.pos
		g.view.scale = Vector2(s, s)
		g.view.visible = g.pos.distance_to(here) < reach + length
		if g.view.visible:
			g.view.animate(delta, g.angle, 0.35, UI.reduced_motion())
