extends Control
## Avvio: logo dello studio, ripristino della sessione, poi filmato iniziale oppure menu.

const VIDEO := "res://assets/video/crono_games_intro.ogv"

var _player: VideoStreamPlayer
var _done := false
var _hint: Label


func _ready() -> void:
	UI.full(self)
	theme = get_tree().root.theme
	var black := ColorRect.new()
	black.color = Color.BLACK
	add_child(UI.full(black))
	_player = VideoStreamPlayer.new()
	_player.stream = load(VIDEO)
	_player.expand = true
	_player.volume_db = linear_to_db(maxf(float(SettingsManager.read("vol_master")), 0.0001))
	_player.finished.connect(_finish)
	add_child(_player)
	_hint = UI.label("BOOT_SKIP", "small", Color(1, 1, 1, 0.55))
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.position -= Vector2(28, 22)
	_hint.modulate.a = 0.0
	add_child(_hint)
	resized.connect(_layout)
	_layout()
	_player.play()
	create_tween().tween_property(_hint, "modulate:a", 1.0, 0.6).set_delay(1.2)
	# Se il video non parte (decodifica non disponibile) non si resta bloccati sul nero.
	get_tree().create_timer(3.0).timeout.connect(func() -> void:
		if not _done and not _player.is_playing():
			_finish())


func _layout() -> void:
	var tex := _player.get_video_texture()
	var ratio := 16.0 / 9.0
	if tex and tex.get_size().y > 0:
		ratio = tex.get_size().x / tex.get_size().y
	var s := Vector2(size.x, size.x / ratio)
	if s.y > size.y:
		s = Vector2(size.y * ratio, size.y)
	_player.size = s
	_player.position = (size - s) * 0.5


func _unhandled_input(e: InputEvent) -> void:
	var press: bool = (e is InputEventKey or e is InputEventMouseButton or e is InputEventScreenTouch or e is InputEventJoypadButton) and e.pressed
	if press:
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.35)
	var found := await AccountManager.restore()
	if tw.is_running():
		await tw.finished
	_player.stop()
	if found in ["local", "online"]:
		if AccountManager.profile.creatures.is_empty():
			SceneManager.go("onboarding", {"step": "dna"})
		else:
			SceneManager.go("menu", {})
	else:
		SceneManager.go("onboarding", {"step": "offline" if found == "offline" else ("cinematic" if not SettingsManager.read("intro_seen") else "language")})
	queue_free()
