class_name WebText
extends RefCounted
## Scrittura dal browser di un telefono o tablet: lì la tastiera si apre solo su un vero campo della pagina e coprirebbe
## quelli del gioco. Al tocco la pagina (site/play/index.html, funzione mvScrivi) ne mostra uno in alto e ci restituisce il testo.

static var _page: JavaScriptObject
static var _answer: JavaScriptObject       ## va tenuto vivo finché la pagina può richiamarlo
static var _field: LineEdit


static func attach(f: LineEdit) -> void:
	if not OS.has_feature("web") or not DisplayServer.is_touchscreen_available():
		return
	f.virtual_keyboard_enabled = false
	f.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and e.device == InputEvent.DEVICE_ID_EMULATION:
			_open(f))


static func _open(f: LineEdit) -> void:
	if _answer == null:
		_page = JavaScriptBridge.get_interface("window")
		_answer = JavaScriptBridge.create_callback(_done)
	_field = f
	_page.mvScrivi(f.text, f.placeholder_text, f.secret, f.max_length, _answer)


## args: [testo, confermato]. Se la pagina del gioco si è ricreata nel frattempo vale il campo che ha preso il suo posto.
static func _done(args: Array) -> void:
	var f := _field
	if not is_instance_valid(f) or not f.is_inside_tree():
		f = (Engine.get_main_loop() as SceneTree).root.gui_get_focus_owner() as LineEdit
	_field = null
	if f == null:
		return
	f.text = str(args[0])
	f.caret_column = f.text.length()
	f.text_changed.emit(f.text)
	if args[1] and is_instance_valid(f) and f.is_inside_tree():
		f.text_submitted.emit(f.text)
