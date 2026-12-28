class_name CreatureView
extends Node2D
## Rappresentazione animata di una creatura. Non contiene logica di gioco:
## riceve blueprint e stato di movimento e li traduce in uniform dello shader.

const SHADER := preload("res://assets/shaders/creature.gdshader")
const SOLID := 0.72                ## opacità minima del corpo: anche il materiale più trasparente deve vedersi

var blueprint: Dictionary = {}
var genes := PackedStringArray()   ## caratteri genetici attivi: si leggono sul corpo e nelle statistiche; da dare prima del progetto
var shape: BodyShape
var stats: CreatureStats
var detail := 1.0
var look_target := Vector2.INF     ## punto globale da guardare
var ambient := 1.0
var preview := false               ## in editor/menu: scala libera, non legata alla massa

var _mesh := MeshInstance2D.new()
var _mat := ShaderMaterial.new()
var _clock := randf() * 60.0
var _swim := randf() * TAU
var _flag := randf() * TAU
var _bend := 0.0
var _stretch := 0.0
var _speed := 0.0
var _last_angle := 0.0
var _mouth := 0.0
var _mouth_target := 0.0
var _hurt := 0.0
var _look := Vector2(0.6, 0.0)
var _dissolve := 0.0
var _dissolving := false
var _shimmer := 0.0
var _fade := 1.0
var _supple := 1.0                 ## quanto ondeggia il corpo: poco sotto un guscio o un carapace


func _init() -> void:
	_mat.shader = SHADER
	_mesh.material = _mat
	add_child(_mesh)


func set_blueprint(d: Dictionary, p_shape: BodyShape = null) -> void:
	blueprint = d
	shape = p_shape if p_shape else BodyShape.build(d.body.nodes)
	stats = StatsCalculator.compute(d, shape)
	if not genes.is_empty():
		Genetics.apply(stats, genes, Genetics.STEPS)
	_mesh.mesh = CreatureMeshBuilder.build(d, shape, detail, genes)
	_supple = 1.0
	for p: Dictionary in d.parts:
		_supple = minf(_supple, Catalog.part(p.id).p("supple", 1.0))
	_apply_look()


## Aggiorna solo colori, pattern e materiale senza ricostruire la mesh.
func refresh_look(d: Dictionary) -> void:
	blueprint = d
	_apply_look()


func _apply_look() -> void:
	var c: Dictionary = blueprint.colors
	var p: Dictionary = blueprint.pattern
	var m: Dictionary = blueprint.material
	var mat: Dictionary = Catalog.materials[m.id]
	_u("col_p", Color(c.p))
	_u("col_s", Color(c.s))
	_u("col_t", Color(c.t))
	_u("col_glow", Color(c.glow))
	_u("pattern_id", int(Catalog.patterns[p.id].i))
	_u("pat_a", Vector4(p.scale, p.density, deg_to_rad(p.rot), p.contrast))
	_u("pat_b", Vector4(p.dist, p.intensity, p.seed, p.warp))
	_u("mat_a", Vector4(m.grad, m.amt, maxf(float(mat.alpha) * float(m.alpha), SOLID), clampf(float(mat.iri) + float(m.iri), 0.0, 1.0)))
	_u("mat_b", Vector4(clampf(float(mat.gloss) * 0.5 + float(m.gloss) * 0.6, 0.0, 1.0), m.glow, mat.sss, float(mat.get("look", blueprint.get("era", 0)))))
	_u("body_len", shape.length)
	_u("body_w", shape.max_width)


func set_quality(q: float) -> void:
	_u("quality", q)


func set_fade(f: float) -> void:
	_fade = f


func hurt() -> void:
	_hurt = 1.0


func open_mouth(amount: float = 1.0) -> void:
	_mouth_target = maxf(_mouth_target, amount)


func celebrate() -> void:
	_shimmer = 1.0


## Dissoluzione non cruenta: la creatura si scompone in particelle luminose.
func dissolve() -> void:
	_dissolving = true


func is_dissolved() -> bool:
	return _dissolve >= 1.0


## speed_ratio: 0 fermo, 1 velocità massima, >1 sprint.
func animate(delta: float, angle: float, speed_ratio: float, reduced: bool = false) -> void:
	_clock += delta
	var turn := wrapf(angle - _last_angle, -PI, PI) / maxf(delta, 0.001)
	_last_angle = angle
	var prev := _speed
	_speed = lerpf(_speed, speed_ratio, 1.0 - exp(-7.0 * delta))
	_swim += delta * (1.5 + 7.5 * _speed)
	_flag += delta * (2.4 + 15.0 * _speed)
	_bend = lerpf(_bend, clampf(-turn * 0.16, -0.75, 0.75), 1.0 - exp(-6.0 * delta))
	var accel := clampf((_speed - prev) / maxf(delta, 0.001) * 0.035, -0.08, 0.10)
	_stretch = lerpf(_stretch, accel + 0.02 * _speed, 1.0 - exp(-8.0 * delta))
	_mouth = lerpf(_mouth, _mouth_target, 1.0 - exp(-16.0 * delta))
	_mouth_target = maxf(_mouth_target - delta * 4.0, 0.0)
	_hurt = maxf(_hurt - delta * 3.2, 0.0)
	_shimmer = maxf(_shimmer - delta * 0.6, 0.0)
	var idle_look := Vector2.from_angle(sin(_clock * 0.7) * 0.9 + sin(_clock * 0.23) * 0.6) * 0.75
	var want := idle_look
	if look_target != Vector2.INF:
		var rel := (look_target - global_position).rotated(-angle)
		want = rel.normalized() * clampf(rel.length() / 60.0, 0.0, 1.0)
	_look = _look.lerp(want, 1.0 - exp(-9.0 * delta))
	if _dissolving:
		_dissolve = minf(_dissolve + delta * 1.4, 1.0)
	var motion := 0.35 if reduced else 1.0
	rotation = angle
	_u("clock", _clock)
	_u("swim_phase", _swim)
	_u("swim_amp", shape.max_width * (0.05 + 0.13 * minf(_speed, 1.6)) * motion * _supple)
	_u("flag_phase", _flag)
	_u("flag_amp", (0.55 + 0.6 * minf(_speed, 1.5)) * motion)
	_u("bend", _bend * motion * lerpf(0.25, 1.0, _supple))
	_u("stretch", _stretch * motion)
	_u("mouth_open", _mouth)
	_u("look", _look)
	_u("rot", angle)
	_u("hurt", _hurt)
	_u("fade", _fade)
	_u("ambient", ambient)
	_u("dissolve", _dissolve)
	_u("shimmer", _shimmer)


func _u(key: StringName, value: Variant) -> void:
	_mat.set_shader_parameter(key, value)
