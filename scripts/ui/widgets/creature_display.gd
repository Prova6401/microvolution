class_name CreatureDisplay
extends Control
## Mostra una creatura viva dentro l'interfaccia, adattata allo spazio disponibile.

var view := CreatureView.new()
var facing := 0.0
var swim := 0.35                  ## intensità del nuoto a riposo
var fill := 0.78                  ## frazione del riquadro occupata
var interactive := false          ## trascina per ruotare
var live := true
var _has := false
var _aabb := AABB()
var _scale := 1.0
var _t := randf() * 10.0
var _drag := false


static func make(bp: Dictionary, min_size: Vector2 = Vector2(80, 60), p_live: bool = true) -> CreatureDisplay:
	var d := CreatureDisplay.new()
	d.custom_minimum_size = min_size
	d.live = p_live
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not bp.is_empty():
		d.set_blueprint(bp)
	return d


func _init() -> void:
	view.preview = true
	add_child(view)
	resized.connect(_fit)


## genes: caratteri da mostrare; senza, quelli che l'essere ha se appartiene all'account.
func set_blueprint(bp: Dictionary, genes: PackedStringArray = []) -> void:
	view.genes = genes if not genes.is_empty() else AccountManager.traits_of(bp)
	view.set_blueprint(bp)
	_has = true
	_aabb = view._mesh.mesh.get_aabb()
	_fit(true)
	view.animate(0.016, facing, swim)


func _fit(snap: bool = false) -> void:
	if not _has or size.x < 2.0:
		return
	var ext := Vector2(_aabb.size.x, _aabb.size.y).rotated(facing).abs().max(Vector2(_aabb.size.y, _aabb.size.x) * absf(sin(facing)))
	_scale = minf(size.x * fill / maxf(ext.x, 1.0), size.y * fill / maxf(ext.y, 1.0))
	if snap or not live:
		view.scale = Vector2.ONE * _scale
	_place()


func _place() -> void:
	var c := Vector2(_aabb.position.x + _aabb.size.x * 0.5, _aabb.position.y + _aabb.size.y * 0.5)
	view.position = size * 0.5 - (c * _scale).rotated(facing)


func _process(delta: float) -> void:
	if not _has or not live or not is_visible_in_tree():
		return
	_t += delta
	view.scale = view.scale.lerp(Vector2.ONE * _scale, 1.0 - exp(-9.0 * delta))
	var calm := UI.reduced_motion()
	var a := facing + (0.0 if calm else sin(_t * 0.5) * 0.06)
	view.animate(delta, a, swim + 0.12 * sin(_t * 0.37), calm)
	_place()
	if not calm:
		view.position += Vector2(sin(_t * 0.6), cos(_t * 0.83)) * minf(size.x, size.y) * 0.012


func _gui_input(e: InputEvent) -> void:
	if not interactive:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_drag = e.pressed
	elif e is InputEventMouseMotion and _drag:
		var c := size * 0.5
		facing += (e.position - e.relative - c).angle_to(e.position - c)
		_fit()
