class_name WorldDecor
extends Node2D
## Fondale del mondo: rocce, rifugi vegetali, piante sparse, Camere Evolutive, sorgenti termiche.
## Tutto deriva da WorldDef, quindi è identico per ogni client connesso allo stesso server.

const SECTOR := 1900.0
const SPECIES := {"surface": [0, 0, 1], "forest": [1, 1, 0], "reef": [2, 2, 0], "sediment": [3, 3, 0], "volcanic": [3, 4], "abyss": [4, 4, 3]}

var front := Node2D.new()              ## strato davanti alle creature
var far := Node2D.new()                ## sagome lontane, con parallasse
var chambers: Array[MeshInstance2D] = []

var _flora_back := ShaderMaterial.new()
var _flora_front := ShaderMaterial.new()
var _flora_far := ShaderMaterial.new()
var _rock_mat := ShaderMaterial.new()

static var _quad: ArrayMesh
static var _strip: ArrayMesh


static func quad() -> ArrayMesh:
	if _quad == null:
		_quad = _mesh(PackedVector2Array([Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]), PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), PackedInt32Array([0, 1, 2, 0, 2, 3]))
	return _quad


static func _mesh(v: PackedVector2Array, uv: PackedVector2Array, idx: PackedInt32Array) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func strip() -> ArrayMesh:
	if _strip == null:
		var v := PackedVector2Array()
		var uv := PackedVector2Array()
		var idx := PackedInt32Array()
		for i in 13:
			for x in 2:
				v.append(Vector2((x * 2 - 1) * 0.35, -i / 12.0))
				uv.append(Vector2(x, i / 12.0))
			if i > 0:
				var b := i * 2
				idx.append_array(PackedInt32Array([b - 2, b - 1, b, b - 1, b + 1, b]))
		_strip = _mesh(v, uv, idx)
	return _strip


## Riquadro con materiale proprio, di semilato r.
static func patch(shader: Shader, p: Vector2, r: float) -> MeshInstance2D:
	var m := MeshInstance2D.new()
	m.mesh = quad()
	m.material = ShaderMaterial.new()
	m.material.shader = shader
	m.position = p
	m.scale = Vector2(r, r)
	return m


func build(world: WorldDef) -> void:
	_rock_mat.shader = preload("res://assets/shaders/rock.gdshader")
	_rock_mat.set_shader_parameter("quality", int(SettingsManager.read("q_water")))
	for m in [_flora_back, _flora_front]:
		m.shader = preload("res://assets/shaders/flora.gdshader")
		m.set_shader_parameter("sway", 0.25 if UI.reduced_motion() else 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = world.seed_value + 77
	for v in world.vents:
		var vent := patch(preload("res://assets/shaders/zone.gdshader"), v, 260.0)
		vent.material.set_shader_parameter("mode", 1)
		vent.material.set_shader_parameter("col", Color(rng.randf(), 0.4, 0.2))
		add_child(vent)
	for c in world.chambers:
		var ch := patch(preload("res://assets/shaders/chamber.gdshader"), c, Catalog.num("chamber/radius") * 1.25)
		chambers.append(ch)
		add_child(ch)
	var density := float(SettingsManager.read("q_flora"))
	var back := {}
	var ahead := {}
	for t in world.thickets:
		var n := int((14.0 + float(t.r) * 0.16) * density)
		for i in n:
			var p: Vector2 = t.pos + Vector2.from_angle(rng.randf() * TAU) * pow(rng.randf(), 0.75) * float(t.r) * 0.66
			_frond(ahead if i % 5 < 2 else back, p, t.biome, rng, rng.randf_range(0.5, 1.0) * float(t.r) * 0.95, p - (t.pos as Vector2))
	for i in int(520 * density * pow(world.radius / 5200.0, 2.0)):
		var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * world.radius * 0.98
		if world.chamber_at(p) >= 0:
			continue
		var id := world.biome_at(p)
		if rng.randf() < 0.35 + float(Catalog.biomes[id].plants) * 0.3:
			for k in rng.randi_range(2, 5):
				_frond(back, p + Vector2(rng.randfn(), rng.randfn()) * 16.0, id, rng, rng.randf_range(34, 96))
	var distant := {}
	for i in int(230 * density * pow(world.radius / 5200.0, 2.0)):
		var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * world.radius * 0.8
		var id := world.biome_at(p / 0.72)
		var lean := rng.randf() * TAU
		for k in rng.randi_range(3, 6):
			_frond(distant, p + Vector2(rng.randfn(), rng.randfn()) * 40.0, id, rng, rng.randf_range(220, 460), Vector2.from_angle(lean + rng.randfn() * 0.4))
	_flora_far.shader = _flora_back.shader
	_flora_far.set_shader_parameter("sway", _flora_back.get_shader_parameter("sway"))
	_flora_far.set_shader_parameter("opacity", 0.2)
	_flush(distant, far, _flora_far)
	_flush(back, self, _flora_back)
	_flush(ahead, front, _flora_front)
	var rocks := {}
	for r in world.rocks:
		var b: Dictionary = Catalog.biomes[world.biome_at(r.pos)]
		var s: float = float(r.r) * 1.32
		_put(rocks, r.pos, Transform2D(0.0, Vector2(s, s), 0.0, r.pos), Color(b.rock).lightened(0.05 + 0.08 * fmod(r.seed * 0.37, 1.0)), Color(fmod(float(r.seed) * 0.137, 1.0), clampf(float(r.r) / 70.0, 0.6, 1.7), 0.55 * minf(float(b.plants), 1.0), 0.0))
	for key: Vector2i in rocks:
		add_child(_multi(quad(), rocks[key], _rock_mat))


func _put(store: Dictionary, p: Vector2, xf: Transform2D, color: Color, data: Color) -> void:
	var key := Vector2i(floori(p.x / SECTOR), floori(p.y / SECTOR))
	if not store.has(key):
		store[key] = []
	store[key].append([xf, color, data])


func _frond(store: Dictionary, p: Vector2, biome: String, rng: RandomNumberGenerator, length: float, outward: Vector2 = Vector2.ZERO) -> void:
	var b: Dictionary = Catalog.biomes[biome]
	var list: Array = SPECIES[biome]
	var kind: int = list[rng.randi() % list.size()]
	var c := Color(b.flora[rng.randi() % b.flora.size()]).darkened(rng.randf() * 0.32)
	var wide := length * (1.0 if kind != 4 else 1.25)
	var a := rng.randf() * TAU if outward == Vector2.ZERO else outward.angle() + PI * 0.5 + rng.randfn() * 0.55
	_put(store, p, Transform2D(a, Vector2(wide * (0.85 if kind != 2 else 1.2), length), 0.0, p), Color(c, 0.93), Color(rng.randf(), kind, rng.randf_range(-0.9, 0.9), 1.0 if float(b.light_level) < 0.3 else 0.15))


func _flush(store: Dictionary, parent: Node2D, mat: ShaderMaterial) -> void:
	for key: Vector2i in store:
		parent.add_child(_multi(strip(), store[key], mat))


func _multi(mesh: Mesh, items: Array, mat: Material) -> MultiMeshInstance2D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform_2d(i, items[i][0])
		mm.set_instance_color(i, items[i][1])
		mm.set_instance_custom_data(i, items[i][2])
	var node := MultiMeshInstance2D.new()
	node.multimesh = mm
	node.material = mat
	return node


func update(view: Vector2, me_screen: Vector2, reach: float) -> void:
	_flora_front.set_shader_parameter("view", view)
	_flora_front.set_shader_parameter("hole", me_screen)
	_flora_front.set_shader_parameter("hole_r", reach)


func set_chamber(index: int, near: float, progress: float) -> void:
	for i in chambers.size():
		chambers[i].material.set_shader_parameter("near", near if i == index else 0.0)
		chambers[i].material.set_shader_parameter("progress", progress if i == index else 0.0)
