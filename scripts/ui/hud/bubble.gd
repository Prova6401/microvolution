class_name HudBubble
extends BaseButton
## Bolla d'acqua della schermata di gioco: comandi, ricariche, potenziamenti, ritratto, cornice della mappa.
## Il liquido dentro è un'informazione (energia rimasta, ricarica, tempo): si legge con la coda dell'occhio.

const EDGE := 1.36
const COLORS := {"attack": Color("ff6f5c"), "sprint": Color("3fa9ff"), "wheel": Color("8fb7c9"), "jet": Color("4fd6ff"), "fortify": Color("ffb84d"), "surge": Color("e6e04a"),
	"grab": Color("ff7fc6"), "shock": Color("a987ff"), "cloud": Color("63d982"), "heal": Color("4df0b0"), "glass": Color("7fe9e0")}

static var _shader: Shader = preload("res://assets/shaders/bubble.gdshader")

var radius := 40.0: set = set_radius
var tint := UI.ACCENT
var level := 1.0
var icon := ""
var icon_size := 1.05                  ## lato dell'icona rispetto al raggio
var icon_alpha := 1.0
var icon_tint := Color.WHITE
var number := ""                       ## al posto dell'icona, grande: secondi che mancano
var glow := 0.0
var ring := -1.0
var ring_tint := UI.WARN
var hollow := 0.0
var strength := 1.0
var down := false                      ## premuta dal comando a dita (che non passa dai pulsanti)
var bursts := true                     ## onda quando torna piena

var _sent := {}
var _mat := ShaderMaterial.new()
var _skin := ColorRect.new()
var _face := Control.new()
var _level := 1.0
var _press := 0.0
var _pulse := 0.0
var _drawn := []


func _init(p_radius: float = 40.0, p_tint: Color = UI.ACCENT, p_icon: String = "") -> void:
	tint = p_tint
	icon = p_icon
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat.shader = _shader
	_mat.set_shader_parameter("edge", EDGE)
	_mat.set_shader_parameter("seed", randf() * 6.0)
	_skin.material = _mat
	for c: Control in [_skin, _face]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
	_face.draw.connect(_draw_face)
	set_radius(p_radius)


## Bolla che si tocca da sola, come un pulsante.
static func button(p_radius: float, p_icon: String, tip: String, action: Callable, p_tint: Color = COLORS.glass) -> HudBubble:
	var b := HudBubble.new(p_radius, p_tint, p_icon)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.tooltip_text = tip
	b.accessibility_name = tip
	b.level = 0.0
	b._level = 0.0
	b.pressed.connect(func() -> void: AudioManager.ui("click"))
	b.pressed.connect(action)
	return b


func set_radius(r: float) -> void:
	radius = r
	var s := Vector2(r, r) * 2.0
	custom_minimum_size = s
	size = s
	_skin.size = s * EDGE
	_skin.position = s * (1.0 - EDGE) * 0.5
	_face.size = s
	_face.pivot_offset = s * 0.5


func put(at: Vector2) -> void:
	position = at - size * 0.5


func _has_point(p: Vector2) -> bool:
	return p.distance_to(size * 0.5) < radius + 6.0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var calm := UI.reduced_motion()
	if bursts and level >= 0.999 and _level < 0.96 and not calm:
		_pulse = 1.0
		_level = 1.0
	_level = level if calm or absf(level - _level) > 0.6 else lerpf(_level, level, 1.0 - exp(-14.0 * delta))
	_press = lerpf(_press, 1.0 if down or is_pressed() else 0.0, 1.0 - exp(-26.0 * delta))
	_pulse = maxf(_pulse - delta * 2.4, 0.0)
	_param("tint", tint)
	_param("ring_tint", ring_tint)
	_param("level", _level)
	_param("press", _press)
	_param("pulse", _pulse)
	_param("glow", glow + _press * 0.5)
	_param("ring", ring)
	_param("hollow", hollow)
	_param("strength", strength)
	_param("calm", 1.0 if calm else 0.0)
	_face.scale = Vector2.ONE * (1.0 - _press * 0.08 + _pulse * 0.12)
	var now := [icon, icon_size, icon_alpha, icon_tint, number, strength, radius]
	if now != _drawn:
		_drawn = now
		_face.queue_redraw()


## Solo ciò che cambia arriva alla scheda grafica.
func _param(key: StringName, v: Variant) -> void:
	if _sent.get(key) != v:
		_sent[key] = v
		_mat.set_shader_parameter(key, v)


func _draw_face() -> void:
	var c := size * 0.5
	if icon != "":
		var s := Vector2(radius, radius) * icon_size
		var tex := UI.icon_texture(icon)
		var a := icon_alpha * strength * (0.3 if number != "" else 1.0)
		_face.draw_texture_rect(tex, Rect2(c - s * 0.5 + Vector2(0, radius * 0.05), s), false, Color(0, 0.05, 0.09, 0.45 * a))
		_face.draw_texture_rect(tex, Rect2(c - s * 0.5, s), false, Color(icon_tint, a))
	if number != "":
		var font := UI.font("bold")
		var fs := roundi(radius * 0.8)
		var w := font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_face.draw_string_outline(font, c + Vector2(-w * 0.5, fs * 0.36), number, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0, 0.05, 0.09, 0.6 * strength))
		_face.draw_string(font, c + Vector2(-w * 0.5, fs * 0.36), number, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, strength))
