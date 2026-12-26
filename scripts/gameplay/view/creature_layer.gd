class_name CreatureLayer
extends Node2D
## Traduce le entità di rete in creature animate. Nessuna regola di gioco: solo aspetto.

class Body:
	var id := 0
	var view: CreatureView
	var entity: GameClient.Entity
	var version := -1
	var mass := 10.0
	var radius := 17.0
	var fade := 0.0
	var hurt_at := -10.0
	var on_screen := false

var client: GameClient
var bodies := {}
var swell := 1.0                      ## gonfiore della propria creatura durante la metamorfosi
var _gulped: Array[Array] = []        ## [Body preda, Body predatore, tempo]
var light := 1.0                      ## luce ambientale del bioma
var _leaving: Array[Body] = []
var _dead := {}                       ## id -> istante della morte
var _sort_in := 0.0
var _quality := 1.0


func setup(c: GameClient) -> void:
	client = c
	client.creature_known.connect(_known)
	client.creature_gone.connect(_gone)
	SettingsManager.changed.connect(func(k: String) -> void:
		if k == "quality" or k == "q_creatures":
			_quality = float(SettingsManager.read("q_creatures"))
			for b: Body in bodies.values():
				b.view.set_quality(_quality))
	_quality = float(SettingsManager.read("q_creatures"))


func body(id: int) -> Body:
	return bodies.get(id)


func _known(id: int) -> void:
	var e: GameClient.Entity = client.entities[id]
	var b: Body = bodies.get(id)
	if b == null:
		b = Body.new()
		b.id = id
		b.view = CreatureView.new()
		b.mass = e.mass
		b.view.set_quality(_quality)
		b.view.detail = 1.0 if id == client.my_id or _quality > 0.8 else (0.75 if _quality > 0.3 else 0.5)
		add_child(b.view)
		bodies[id] = b
	b.entity = e
	b.version = e.version
	b.view.set_blueprint(e.blueprint)


func _gone(id: int) -> void:
	var b: Body = bodies.get(id)
	if b == null:
		return
	bodies.erase(id)
	if _dead.has(id):
		_dead.erase(id)
	_leaving.append(b)


func die(id: int) -> void:
	_dead[id] = true
	var b: Body = bodies.get(id)
	if b:
		b.view.dissolve()


## La preda resta visibile per un attimo mentre viene risucchiata nella bocca.
func gulp(id: int, by: Body) -> void:
	var b: Body = bodies.get(id)
	if b:
		bodies.erase(id)
		_gulped.append([b, by, 0.0])


func reset() -> void:
	for b: Body in bodies.values() + _leaving:
		b.view.queue_free()
	for g in _gulped:
		g[0].view.queue_free()
	_gulped.clear()
	bodies.clear()
	_leaving.clear()
	_dead.clear()


func update(delta: float, view_rect: Rect2, time: float) -> void:
	var calm := UI.reduced_motion()
	for id: int in bodies:
		var b: Body = bodies[id]
		var e := b.entity
		b.mass = lerpf(b.mass, e.mass, 1.0 - exp(-7.0 * delta))
		b.radius = e.stats.radius(b.mass)
		var target := 1.0
		if e.flags & SimCreature.Flag.HIDDEN:
			target = 0.42 if id == client.my_id or e.mate else 0.14
		elif e.flags & SimCreature.Flag.PROTECTED:
			target = 0.72 + 0.2 * sin(time * 9.0)
		b.fade = lerpf(b.fade, target, 1.0 - exp(-8.0 * delta))
		b.on_screen = view_rect.grow(b.radius * 3.5).has_point(e.pos)
		b.view.visible = b.on_screen
		if not b.on_screen:
			continue
		var s := e.stats.body_scale(b.mass) * (swell if id == client.my_id else 1.0)
		b.view.position = e.pos
		b.view.scale = Vector2(s, s)
		b.view.set_fade(b.fade)
		b.view.ambient = light
		b.view.look_target = to_global(_interest(b))
		b.view.animate(delta, e.angle, e.speed / maxf(e.stats.max_speed(b.mass), 1.0), calm)
	for i in range(_leaving.size() - 1, -1, -1):
		var b := _leaving[i]
		b.fade -= delta * 2.2
		if b.view._dissolving:
			b.fade = 1.0
			b.view.animate(delta, b.entity.angle, 0.0, calm)
		b.view.set_fade(maxf(b.fade, 0.0))
		b.view.animate(0.0, b.entity.angle, 0.0, calm)
		if b.fade <= 0.0 or b.view.is_dissolved():
			b.view.queue_free()
			_leaving.remove_at(i)
	for i in range(_gulped.size() - 1, -1, -1):
		var prey: Body = _gulped[i][0]
		var by: Body = _gulped[i][1]
		_gulped[i][2] += delta / 0.2
		var u := minf(_gulped[i][2], 1.0)
		if u >= 1.0 or not is_instance_valid(by.view):
			prey.view.queue_free()
			_gulped.remove_at(i)
			continue
		var mouth := by.entity.pos + Vector2.from_angle(by.entity.angle) * by.radius * lerpf(1.1, 0.55, u)
		prey.view.position = prey.view.position.lerp(mouth, u)
		var s := prey.entity.stats.body_scale(prey.mass) * (1.0 - 0.75 * u)
		prey.view.scale = Vector2(s, s)
		prey.view.animate(delta, lerp_angle(prey.entity.angle, (mouth - prey.view.position).angle() if u < 0.5 else by.entity.angle, u), 1.0, calm)
	_sort_in -= delta
	if _sort_in <= 0.0:
		_sort_in = 0.5
		_sort()


## I più grandi stanno dietro: i piccoli restano sempre visibili.
func _sort() -> void:
	var list := bodies.values()
	list.sort_custom(func(a: Body, b: Body) -> bool: return a.mass > b.mass)
	for i in list.size():
		if i < get_child_count() and list[i].view.get_index() != i:
			move_child(list[i].view, i)


## Gli occhi seguono la creatura vicina più rilevante.
func _interest(b: Body) -> Vector2:
	var best := 420.0 * 420.0
	var out := Vector2.INF
	for id: int in bodies:
		if id == b.id:
			continue
		var o: Body = bodies[id]
		var d := o.entity.pos.distance_squared_to(b.entity.pos)
		if d < best and not o.entity.flags & SimCreature.Flag.HIDDEN:
			best = d
			out = o.entity.pos
	return out if out != Vector2.INF else b.entity.pos + Vector2.from_angle(b.entity.angle) * 300.0
