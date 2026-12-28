class_name GeneRow
extends HBoxContainer
## Caratteri che dipendono dal luogo o dal momento: una bolla ciascuno, solo quando ha qualcosa da dire.
## Accesa = funziona adesso; piena a metà = quanto; grigia con il lucchetto = qui non rende. Toccandola si apre il genoma.

signal opened

const REST := 6.0                      ## secondi per cui una bolla spenta resta visibile, poi si toglie di mezzo

var client: GameClient
var side := 40.0
var _bubbles := {}
var _seen := {}                        ## ultimo cambiamento di stato: [acceso, istante]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 7)


func _process(_delta: float) -> void:
	if client == null:
		return
	var now := client.server_time()
	var keep := {}
	for s in GeneView.now(client):
		var key: String = s.key
		var mark := [s.on, s.bad, float(s.level) < 0.0]
		if not _seen.has(key) or _seen[key][0] != mark:
			_seen[key] = [mark, now]
		var waiting: bool = float(s.level) != 0.0 and not s.on      # si sta preparando o ricaricando
		if not s.on and not s.bad and not waiting and now - float(_seen[key][1]) > REST:
			continue
		keep[key] = true
		if not _bubbles.has(key):
			var b := HudBubble.button(side * 0.5, s.icon, "", func() -> void: opened.emit(), s.tint)
			b.bursts = false
			b.icon_size = 1.15
			_bubbles[key] = b
			add_child(b)
			UI.appear(b)
		var bubble: HudBubble = _bubbles[key]
		bubble.tooltip_text = "%s\n%s" % [s.title, s.text]
		bubble.accessibility_name = str(s.title)
		bubble.tint = UI.WARN if s.bad else (s.tint if s.on or waiting else UI.FAINT)
		bubble.level = clampf(absf(float(s.level)), 0.0, 1.0) if float(s.level) >= 0.0 else 1.0 - clampf(-float(s.level), 0.0, 1.0)
		bubble.strength = 1.0 if s.on or s.bad else 0.6
		bubble.glow = 0.5 if s.on and key in ["ambush", "host", "pack"] else 0.0
		bubble.ring = 1.0 if s.on and key in ["ambush", "home"] else -1.0      # un anello, non solo il colore, dice che è pronto
		bubble.ring_tint = s.tint
	for key: String in _bubbles.keys():
		if not keep.has(key):
			_bubbles[key].queue_free()
			_bubbles.erase(key)
	visible = not _bubbles.is_empty()


## Punti da toccare: lì il joystick non nasce.
func bubbles() -> Array:
	return _bubbles.values()
