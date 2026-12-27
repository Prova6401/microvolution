class_name AskCard
extends Control
## Richiesta di amicizia o di party arrivata da un altro giocatore: si risponde qui, senza fermare la partita.

signal answered(ask: Dictionary, yes: bool)

const WAIT := 30.0

var _list: Array[Dictionary] = []
var _panel: PanelContainer
var _text: Label
var _icon: HudBubble                   ## il liquido è il tempo per rispondere
var _left := 0.0
var _hint: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.inset(self)


func _ready() -> void:
	var touch := UI.touch()
	_panel = PanelContainer.new()
	var skin := UI.box(Color(0.0, 0.085, 0.125, 0.93), 36, Color(1, 1, 1, 0.16), 1)
	skin.content_margin_left = 10
	skin.content_margin_top = 8
	skin.content_margin_bottom = 8
	skin.content_margin_right = 9
	skin.shadow_color = Color(0, 0.03, 0.05, 0.4)
	skin.shadow_size = 12
	_panel.add_theme_stylebox_override("panel", skin)
	_icon = HudBubble.new(24.0, UI.HUMAN, "friends")
	_icon.bursts = false
	_text = UI.label("", "body", UI.TEXT, true)
	_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_text.custom_minimum_size.x = 120
	var no := HudBubble.button(27.0, "close", tr("REJECT"), reply.bind(false), HudBubble.COLORS.attack)
	no.name = "No"
	no.level = 1.0
	var yes := HudBubble.button(27.0, "check", tr("ACCEPT"), reply.bind(true), HudBubble.COLORS.heal)
	yes.name = "Yes"
	yes.level = 1.0
	_hint = UI.label("", "caption", UI.FAINT)
	_hint.visible = not touch
	var texts := UI.vbox(2, [_text, _hint])
	UI.expand(texts)
	for c: Control in [_icon, texts, no, yes]:
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_panel.add_child(UI.hbox(UI.S3, [_icon, texts, no, yes]))
	_panel.visible = false
	add_child(_panel)
	resized.connect(_place)


## Con le dita sta fra il ritratto e i tasti in alto a destra, lontano dai pollici.
func _place() -> void:
	var from := 256.0 if UI.touch() else 0.0
	var to := size.x - (186.0 if UI.touch() else 0.0)
	var w := minf(to - from, 410.0 if UI.touch() else 460.0)
	_panel.custom_minimum_size.x = w
	_panel.reset_size()
	_panel.position = Vector2((from + to - w) * 0.5, 10.0 if UI.touch() else 92.0)


func open() -> bool:
	return _panel != null and _panel.visible


func covers(p: Vector2) -> bool:
	return open() and _panel.get_global_rect().grow(8.0).has_point(p)


func push(ask: Dictionary) -> void:
	_list = _list.filter(func(a: Dictionary) -> bool: return a.n != ask.n or a.k != ask.k)
	_list.append(ask)
	if not _panel.visible:
		_next()


func _next() -> void:
	_panel.visible = not _list.is_empty()
	if _list.is_empty():
		return
	var ask: Dictionary = _list[0]
	_left = WAIT
	_icon.icon = "user_plus" if ask.k == "friend" else "party"
	_text.text = tr("ASK_FRIEND_IN" if ask.k == "friend" else "ASK_PARTY_IN") % ask.n
	_hint.text = tr("ASK_KEYS") % [SettingsManager.key_label("accept"), SettingsManager.key_label("decline")]
	AudioManager.ui("open")
	AudioManager.sfx("ping", -4.0)
	_place()
	UI.appear(_panel)


func reply(yes: bool) -> void:
	if _list.is_empty():
		return
	var ask: Dictionary = _list.pop_front()
	AudioManager.ui("confirm" if yes else "back")
	answered.emit(ask, yes)
	_next()


func _process(delta: float) -> void:
	if _list.is_empty():
		return
	_left -= delta
	_icon.level = _left / WAIT
	if _left <= 0.0:      # nessuna risposta: chi ha chiesto non riceve nulla e può riprovare
		_list.pop_front()
		_next()
