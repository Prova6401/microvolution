class_name AbilityBar
extends Control
## Morso, abilità e scatto con mouse, tastiera o controller: le stesse bolle dei comandi a dita, con il tasto scritto sotto.

signal used(index: int)        ## -1 = attacco

const R := 29.0
const STEP := 76.0

var client: GameClient
var pad := false
var _bubbles := {}
var _keys := Control.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(STEP * 5, 96)
	_keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(_keys)
	_keys.draw.connect(_draw_keys)
	add_child(_keys)


func _slots() -> Array[String]:
	var out: Array[String] = ["attack"]
	if client and client.my_stats:
		for i in client.my_stats.abilities.size():
			out.append("ability_%d" % (i + 1))
	out.append("sprint")
	return out


func _center(i: int, n: int) -> Vector2:
	return Vector2(size.x * 0.5 + (i - (n - 1) * 0.5) * STEP, 36.0)


func _process(_d: float) -> void:
	if client == null or not is_visible_in_tree():
		return
	var s := _slots()
	for id: String in _bubbles:
		_bubbles[id].visible = s.has(id)
	for i in s.size():
		var id := s[i]
		if not _bubbles.has(id):
			var b := HudBubble.new(R)
			b.icon_size = 1.05
			b.mouse_filter = Control.MOUSE_FILTER_STOP
			b.pressed.connect(func() -> void:
				if id != "sprint":
					used.emit(-1 if id == "attack" else int(id.right(1)) - 1))
			_bubbles[id] = b
			add_child(b)
		var b: HudBubble = _bubbles[id]
		b.radius = R + (4.0 if id == "attack" else 0.0)
		b.put(_center(i, s.size()))
		var key := dress(b, id, client)
		b.down = id == "sprint" and client.input_sprint
		b.tooltip_text = tr(key) + ("\n" + tr(key + "_D") if key.begins_with("AB_") else "")
	_keys.queue_redraw()


## Colore, icona e liquido di un comando, uguali con le dita e con il mouse. Restituisce la chiave del nome.
static func dress(b: HudBubble, id: String, c: GameClient) -> String:
	b.icon_alpha = 1.0
	b.number = ""
	b.level = 1.0
	b.glow = 0.0
	if id == "attack":
		var style: String = c.my_stats.styles[0] if c.my_stats else "bite"
		b.icon = "jaws" if style == "bite" else "at_" + style
		b.icon_tint = Color.WHITE
		b.tint = HudBubble.COLORS.attack
		b.bursts = false
		b.level = 1.0 - c.attack_rest()
		var load := c.charge() if c.my_stats and c.my_energy >= Strikes.cost(c.my_stats, true) else 0.0      # anello: quanto è carico il colpo potente
		b.ring = load if load > 0.12 else -1.0
		b.glow = 0.22 + 0.7 * load
		if c.my_stats and c.my_energy < Strikes.cost(c.my_stats, false):
			b.icon_alpha = 0.4
		return "AB_BITE"
	var energy := c.my_energy / maxf(c.my_stats.max_energy(), 1.0) if c.my_stats else 1.0
	if id == "sprint":
		b.icon = "dash"
		b.bursts = false
		b.level = clampf(energy, 0.0, 1.0)
		b.tint = HudBubble.COLORS.sprint if energy > 0.2 else UI.bad()
		b.glow = 0.35 if c.input_sprint else 0.0
		return "SET_ACT_SPRINT"
	var slot := int(id.right(1)) - 1
	if c.my_stats == null or slot >= c.my_stats.abilities.size():
		return ""
	var ab: String = c.my_stats.abilities[slot]
	var def: Dictionary = Catalog.abilities[ab]
	var left := float(c.my_cooldowns[slot + 1])
	b.icon = "b_" + ab
	b.tint = HudBubble.COLORS.get(ab, UI.ACCENT)
	b.level = 1.0 - clampf(left / float(def.cooldown), 0.0, 1.0)
	b.number = str(ceili(left)) if left > 0.35 else ""
	if left <= 0.0 and c.my_energy < float(def.energy):      # manca l'energia: si riempie con lei
		b.icon_alpha = 0.4
		b.level = clampf(c.my_energy / float(def.energy), 0.0, 0.92)
	return "AB_" + ab.to_upper()


func _draw_keys() -> void:
	var s := _slots()
	var font := UI.font("medium")
	var fs := UI.text_size("caption")
	for i in s.size():
		var c := _center(i, s.size())
		var key: String = SettingsManager.key_label(s[i], pad)
		if pad and s[i] == "attack":
			key = "RT"
		elif pad and s[i] == "sprint":
			key = "LT"
		var w := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_keys.draw_style_box(UI.box(Color(0.0, 0.05, 0.08, 0.6), 9.0), Rect2(c.x - w * 0.5 - 8, 74, w + 16, 19))
		_keys.draw_string(font, Vector2(c.x - w * 0.5, 88), key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.TEXT)
