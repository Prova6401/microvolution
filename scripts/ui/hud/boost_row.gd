class_name BoostRow
extends HBoxContainer
## Potenziamenti attivi: una bolla ciascuno, che si svuota col tempo che resta.

const ICONS := {"magnet": "magnet", "double": "double", "turbo": "turbo", "shield": "defense", "feast": "gift", "wave": "wave"}

var client: GameClient
var side := 40.0
var _full := {}                        ## durata piena vista per ciascuno: serve a dire quanto ne resta
var _bubbles := {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 8)


static func color(kind: String) -> Color:
	return Color(Catalog.foods[kind].color).lightened(0.15) if Catalog.foods.has(kind) else UI.ACCENT


func _process(_delta: float) -> void:
	if client == null:
		return
	var now := client.server_time()
	for k: String in SimCreature.BOOSTS:
		var left := float(client.boosts.get(k, 0.0)) - now
		if left <= 0.0:
			if _bubbles.has(k):
				_bubbles[k].queue_free()
				_bubbles.erase(k)
				_full.erase(k)
			continue
		_full[k] = maxf(float(_full.get(k, 0.0)), left)
		if not _bubbles.has(k):
			var b := HudBubble.new(side * 0.5, color(k), ICONS[k])
			b.bursts = false
			b.icon_size = 1.15
			_bubbles[k] = b
			add_child(b)
			UI.appear(b)
		_bubbles[k].level = clampf(left / maxf(_full[k], 0.1), 0.0, 1.0)
		_bubbles[k].strength = 1.0 if left > 2.5 else 0.62 + 0.38 * sin(now * 14.0)      # sta per finire
	visible = not _bubbles.is_empty()
