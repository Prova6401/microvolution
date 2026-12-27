class_name PassageChip
extends HBoxContainer
## Quanto manca al mondo successivo: una bolla che si riempie. Toccandola si apre l'elenco di ciò che serve.

const ICONS := {"mass": "mass", "b": "map", "z": "search", "g": "trophy"}

var client: GameClient
var bubble: HudBubble
var _title: Label
var _next: Label
var _glow := 0.0


func _init(radius: float, open: Callable, words: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 10)
	bubble = HudBubble.button(radius, "globe", TranslationServer.translate("PASS_OPEN"), open, UI.ACCENT_2)
	bubble.bursts = false
	bubble.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(bubble)
	_title = UI.label("", "small")
	_next = UI.label("", "caption", UI.TEXT)
	for l: Label in [_title, _next]:
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		GameHud.outline(l, 5)
	_title.add_theme_font_override("font", UI.font("bold"))
	var v := UI.vbox(0, [_title, _next])
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.visible = words
	add_child(v)


## Un passo avanti: la bolla si accende per un istante.
func flash() -> void:
	_glow = 1.0


func refresh() -> void:
	var steps := Passage.progress(client.world, client.path, client.shown_mass()) if client.world else {}
	visible = not steps.is_empty() and client.mode != "sandbox"
	if not visible:
		return
	var share := Passage.share(steps)
	bubble.level = share
	_title.text = "%s  %d%%" % [tr("STAGE_" + str(Catalog.stage(client.world.stage + 1).id).to_upper()), floori(share * 100.0)]
	var least := 2.0
	for k: String in steps:      # si suggerisce la cosa più indietro
		var part := float(steps[k][0]) / maxf(float(steps[k][1]), 1.0)
		if part < least:
			least = part
			_next.text = "%s  %s" % [tr("PASS_" + k.to_upper()), count_text(steps[k])]


static func count_text(p: Array) -> String:
	return "%s / %s" % [LocalizationManager.number(minf(floorf(float(p[0])), float(p[1]))), LocalizationManager.number(float(p[1]))]


func _process(delta: float) -> void:
	_glow = maxf(_glow - delta * 0.7, 0.0)
	bubble.glow = _glow
