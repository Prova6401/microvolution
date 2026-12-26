class_name WorldDecor
extends Node2D
## Fondale del mondo: rocce, rifugi vegetali, piante sparse, Camere Evolutive, sorgenti termiche.
## Tutto deriva da WorldDef, quindi è identico per ogni client connesso allo stesso server.

## Si costruisce a settori attorno alla camera: la dimensione della mappa non pesa.

const SECTOR := 1900.0
const PARALLAX := 0.72
## Specie vegetali per bioma (vedi flora.gdshader). Dal 5 in poi sono piante di mare.
const SPECIES := {"surface": [0, 0, 1], "forest": [1, 1, 0], "reef": [2, 2, 0], "sediment": [3, 3, 0], "volcanic": [3, 4], "abyss": [4, 4, 3],
	"meadow": [5, 5, 5, 9], "kelpwood": [6, 6, 6, 9], "lagoon": [5, 8, 9], "gorgonia": [7, 7, 8, 9], "openblue": [6, 9], "dropoff": [8, 7, 4], "mangrove": [4, 5, 9, 4],
	"estuary": [5, 3, 9], "cliffs": [5, 6, 8, 9], "coralgarden": [7, 8, 7, 9, 2], "sargasso": [6, 6, 9], "seamount": [8, 7, 9], "coldsea": [9, 8]}
const BED_COLORS := [Color("e8734a"), Color("f0d9b0"), Color("b06a8c"), Color("d9a441"), Color("7f9a8c"), Color("e9b7a0")]

var front := Node2D.new()              ## strato davanti alle creature
var far := Node2D.new()                ## sagome lontane, con parallasse
var chambers := {}                     ## indice -> MeshInstance2D, solo quelle vicine
var _vents := {}
var _scan_at := Vector2.INF             ## centro e ampiezza dell'ultima ricerca di camere e sorgenti
var _scan_half := 0.0

var _flora_back := ShaderMaterial.new()
var _flora_front := ShaderMaterial.new()
var _flora_far := ShaderMaterial.new()
var _rock_mat := ShaderMaterial.new()
var _bed_mat := ShaderMaterial.new()
var world: WorldDef
var _sea := false
var _density := 1.0
var _rocks := {}                       ## settore -> indici in world.rocks
var _thickets := {}
var _near := {}                        ## settore -> nodi costruiti
var _distant := {}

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
				v.append(Vector2((x * 2 - 1) * 0.7, -i / 12.0))      # larghezza vera decisa dallo shader: qui conta solo l'ingombro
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


func build(p_world: WorldDef) -> void:
	world = p_world
	_sea = world.stage > 0
	_rock_mat.shader = preload("res://assets/shaders/rock.gdshader")
	_rock_mat.set_shader_parameter("quality", int(SettingsManager.read("q_water")))
	_bed_mat.shader = preload("res://assets/shaders/seabed.gdshader")
	for m in [_flora_back, _flora_front, _flora_far]:
		m.shader = preload("res://assets/shaders/flora.gdshader")
		m.set_shader_parameter("sway", 0.25 if UI.reduced_motion() else 1.0)
	_flora_far.set_shader_parameter("opacity", 0.2 if not _sea else 0.11)
	_flora_front.set_shader_parameter("opacity", 0.5)      # davanti alle creature: si deve vedere chi ci sta dietro
	_density = float(SettingsManager.read("q_flora"))
	for i in world.rocks.size():
		_index(_rocks, world.rocks[i].pos, i)
	for i in world.thickets.size():
		_index(_thickets, world.thickets[i].pos, i)


func _index(store: Dictionary, p: Vector2, i: int) -> void:
	var key := _key(p)
	if not store.has(key):
		store[key] = PackedInt32Array()
	store[key].append(i)


static func _key(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / SECTOR), floori(p.y / SECTOR))


## Tiene costruiti solo i settori attorno alla visuale. all: subito tutti, altrimenti uno per fotogramma.
func stream(cam: Vector2, half: Vector2, all: bool = false) -> void:
	_landmarks(cam, half.x)
	if _stream(_near, cam, half + Vector2(420, 420), _make_near, all) and not all:
		return
	_stream(_distant, cam * PARALLAX, half + Vector2(520, 520), _make_far, all)


## Camere Evolutive e sorgenti: esistono solo quelle a portata di sguardo, in mare sono centinaia.
func _landmarks(cam: Vector2, half: float) -> void:
	if cam.distance_to(_scan_at) < 240.0 and absf(half - _scan_half) < 200.0:
		return
	_scan_at = cam
	_scan_half = half
	var reach := half * 1.2 + world.chamber_r * 1.3 + 500.0
	for set: Array in [[chambers, world.chambers], [_vents, world.vents]]:
		var live: Dictionary = set[0]
		var points: PackedVector2Array = set[1]
		for i: int in live.keys():
			if points[i].distance_to(cam) > reach * 1.2:
				live[i].queue_free()
				live.erase(i)
		for i in points.size():
			if live.has(i) or points[i].distance_to(cam) > reach:
				continue
			var m: MeshInstance2D
			if set[0] == chambers:
				m = patch(preload("res://assets/shaders/chamber.gdshader"), points[i], world.chamber_r * 1.25)
			else:
				m = patch(preload("res://assets/shaders/zone.gdshader"), points[i], 260.0)
				m.material.set_shader_parameter("mode", 1)
				m.material.set_shader_parameter("col", Color(fmod(i * 0.377, 1.0), 0.4, 0.2))
			live[i] = m
			add_child(m)
			move_child(m, 0)


func _stream(done: Dictionary, center: Vector2, half: Vector2, make: Callable, all: bool) -> bool:
	var a := _key(center - half)
	var b := _key(center + half)
	var todo: Array[Vector2i] = []
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			if not done.has(Vector2i(x, y)):
				todo.append(Vector2i(x, y))
	for key: Vector2i in done.keys():
		if key.x < a.x - 1 or key.x > b.x + 1 or key.y < a.y - 1 or key.y > b.y + 1:
			for n: Node in done[key]:
				n.queue_free()
			done.erase(key)
	if todo.is_empty():
		return false
	var mid := center / SECTOR - Vector2(0.5, 0.5)
	todo.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return Vector2(p).distance_squared_to(mid) < Vector2(q).distance_squared_to(mid))
	for key in (todo if all else todo.slice(0, 1)):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([world.seed_value, key.x, key.y, make.get_method()])
		done[key] = make.call(key, rng)
	return true


func _spot(key: Vector2i, rng: RandomNumberGenerator) -> Vector2:
	return (Vector2(key) + Vector2(rng.randf(), rng.randf())) * SECTOR


func _make_near(key: Vector2i, rng: RandomNumberGenerator) -> Array[Node]:
	var back := []
	var ahead := []
	var bed := []
	var out: Array[Node] = []
	for i: int in _thickets.get(key, PackedInt32Array()):
		var t := world.thickets[i]
		var r := float(t.r)
		var n := int((14.0 + r * (0.16 if not _sea else 0.13)) * _density)
		for k in n:
			var p: Vector2 = t.pos + Vector2.from_angle(rng.randf() * TAU) * pow(rng.randf(), 0.75) * r * 0.66
			_plant(ahead if k % 5 < 2 else back, p, t.biome, rng, rng.randf_range(0.5, 1.0) * r * 0.95, p - (t.pos as Vector2))
	# Piante sparse: in mare sono più rare ma molto più grandi, come viste da più lontano.
	for i in int((22.0 if not _sea else 26.0) * _density):
		var p := _spot(key, rng)
		if p.length() > world.radius * 0.98 or world.chamber_at(p) >= 0:
			continue
		var id := world.biome_at(p)
		if rng.randf() < 0.35 + float(Catalog.biomes[id].plants) * 0.3 and (not _sea or rng.randf() < float(Catalog.biomes[id].plants)):
			for k in rng.randi_range(2, 5):
				_plant(back, p + Vector2(rng.randfn(), rng.randfn()) * (16.0 if not _sea else 30.0), id, rng, rng.randf_range(34, 96) if not _sea else rng.randf_range(90, 230))
	if _sea:
		for i in int(34.0 * _density):
			var p := _spot(key, rng)
			var b: Dictionary = Catalog.biomes[world.biome_at(p)]
			if p.length() > world.radius * 0.98 or rng.randf() > float(b.floor_amt) * 1.5:
				continue
			var s := rng.randf_range(15, 34)
			var c: Color = BED_COLORS[rng.randi() % BED_COLORS.size()]
			bed.append([Transform2D(rng.randf() * TAU, Vector2(s, s), 0.0, p), c.lerp(Color(b.mid), 0.25), Color(rng.randi() % 5, rng.randf(), 0.0, 0.0)])
	var rocks := []
	for i: int in _rocks.get(key, PackedInt32Array()):
		var r := world.rocks[i]
		var b: Dictionary = Catalog.biomes[world.biome_at(r.pos)]
		var s: float = float(r.r) * 1.32
		rocks.append([Transform2D(0.0, Vector2(s, s), 0.0, r.pos), Color(b.rock).lightened(0.05 + 0.08 * fmod(r.seed * 0.37, 1.0)), Color(fmod(float(r.seed) * 0.137, 1.0), clampf(float(r.r) / 70.0, 0.6, 1.7), 0.55 * minf(float(b.plants), 1.0), 0.0)])
	for set: Array in [[bed, quad(), _bed_mat, self], [back, strip(), _flora_back, self], [rocks, quad(), _rock_mat, self], [ahead, strip(), _flora_front, front]]:
		if not set[0].is_empty():
			var node := _multi(set[1], set[0], set[2])
			set[3].add_child(node)
			out.append(node)
	return out


## Sagome lontane: vivono nello spazio della parallasse.
func _make_far(key: Vector2i, rng: RandomNumberGenerator) -> Array[Node]:
	var items := []
	for i in int(15.0 * _density):
		var p := _spot(key, rng)
		if p.length() > world.radius * 0.8:
			continue
		var id := world.biome_at(p / PARALLAX)
		if _sea and rng.randf() > float(Catalog.biomes[id].plants):
			continue
		var lean := rng.randf() * TAU
		for k in rng.randi_range(3, 6):
			_plant(items, p + Vector2(rng.randfn(), rng.randfn()) * 40.0, id, rng, rng.randf_range(220, 460) * (1.0 if not _sea else 1.5), Vector2.from_angle(lean + rng.randfn() * 0.4))
	if items.is_empty():
		return []
	var node := _multi(strip(), items, _flora_far)
	far.add_child(node)
	return [node]


## Una pianta: singola fronda, oppure ciuffo di nastri per la posidonia.
func _plant(store: Array, p: Vector2, biome: String, rng: RandomNumberGenerator, length: float, outward: Vector2 = Vector2.ZERO) -> void:
	var b: Dictionary = Catalog.biomes[biome]
	var list: Array = SPECIES[biome]
	var kind: int = list[rng.randi() % list.size()]
	var c := Color(b.flora[rng.randi() % b.flora.size()]).darkened(rng.randf() * 0.32)
	var a := rng.randf() * TAU if outward == Vector2.ZERO else outward.angle() + PI * 0.5 + rng.randfn() * 0.55
	var glow := 1.0 if float(b.light_level) < 0.3 else 0.15
	if kind >= 7 and kind <= 8:
		length *= 0.62      # ventagli e spugne sono più larghi che alti
	var blades := 5 if kind == 5 else 1
	for i in blades:
		var l := length * (1.0 if blades == 1 else rng.randf_range(0.6, 1.0))
		var turn := a + (0.0 if blades == 1 else (i - 2.0) * 0.2 + rng.randfn() * 0.08)
		store.append([Transform2D(turn, Vector2(l, l), 0.0, p + (Vector2.ZERO if blades == 1 else Vector2(rng.randfn(), rng.randfn()) * 7.0)), Color(c.darkened(rng.randf() * 0.14), 0.93), Color(rng.randf(), kind, rng.randf_range(-0.9, 0.9) * (1.0 if kind < 7 else 0.35), glow)])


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
	for i: int in chambers:
		chambers[i].material.set_shader_parameter("near", near if i == index else 0.0)
		chambers[i].material.set_shader_parameter("progress", progress if i == index else 0.0)
