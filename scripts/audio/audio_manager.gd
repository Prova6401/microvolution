extends Node
## Bus audio, musica a strati, ambienti per bioma ed effetti. Tutti i suoni sono generati da tools/gen_audio.py.

const BUSES := ["Music", "Ambience", "SFX", "UI"]
const DIR := "res://assets/audio/"

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _pool2d: Array[AudioStreamPlayer2D] = []
var _music: AudioStreamPlayer
var _layer: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _next := 0
var _next2d := 0
var _last := {}
var _danger := 0.0
var _track := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus: String in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for i in 16:
		var p := AudioStreamPlayer2D.new()
		p.bus = "SFX"
		p.max_distance = 1700.0
		p.attenuation = 1.4
		add_child(p)
		_pool2d.append(p)
	_music = _player("Music")
	_layer = _player("Music")
	_ambience = _player("Ambience")
	SettingsManager.changed.connect(func(key: String) -> void:
		if key.begins_with("vol_"):
			_volumes())
	_volumes()


func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _volumes() -> void:
	for pair: Array in [["Master", "vol_master"], ["Music", "vol_music"], ["Ambience", "vol_ambience"], ["SFX", "vol_sfx"], ["UI", "vol_ui"]]:
		var v := float(SettingsManager.read(pair[1]))
		var i := AudioServer.get_bus_index(pair[0])
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v * v, 0.00001)))
		AudioServer.set_bus_mute(i, v <= 0.001)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and SettingsManager.read("mute_unfocused"):
		AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_volumes()


func _stream(id: String) -> AudioStream:
	if not _streams.has(id):
		var path := DIR + id + ".ogg"
		_streams[id] = load(path) if ResourceLoader.exists(path) else null
	return _streams[id]


func ui(id: String) -> void:
	_play("ui_" + id, "UI", 0.0, randf_range(0.97, 1.04))


func sfx(id: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	_play(id, "SFX", volume_db, pitch * randf_range(0.94, 1.07))


func _play(id: String, bus: String, volume_db: float, pitch: float) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_last.get(id, -1000)) < 45:
		return
	_last[id] = now
	var s := _stream(id)
	if s == null:
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = s
	p.bus = bus
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


## Effetto posizionato nel mondo: attenuazione e panorama dipendono dalla camera attiva.
func at(id: String, pos: Vector2, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := _stream(id)
	if s == null:
		return
	var p := _pool2d[_next2d]
	_next2d = (_next2d + 1) % _pool2d.size()
	p.stream = s
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.92, 1.09)
	p.play()


func music(track: String) -> void:
	if track == _track:
		return
	_track = track
	_swap(_music, "music_" + track, 0.0)
	_layer.stream = _stream("music_danger")
	_layer.volume_db = -60.0
	if track == "explore" and _layer.stream:
		_layer.play()
	else:
		_layer.stop()


func ambience(biome: String) -> void:
	_swap(_ambience, "" if biome == "" else "amb_" + biome, -2.0)


## Nel browser un suono lungo si decodifica tutto al primo ascolto e ferma il gioco per qualche decimo: qui lo si fa
## mentre c'è la schermata di caricamento.
func warm(world: WorldDef) -> void:
	if not OS.has_feature("web"):
		return
	for site: Dictionary in world.sites:
		var s := _stream("amb_" + str(Catalog.biomes[site.biome].ambient)) as AudioStreamOggVorbis
		if s and not AudioServer.is_stream_registered_as_sample(s):
			s.loop = true
			AudioServer.register_stream_as_sample(s)


## 0 = quiete, 1 = combattimento: alza lo strato di tensione sincronizzato.
func set_danger(v: float) -> void:
	_danger = v


func _process(delta: float) -> void:
	if _layer.playing:
		_layer.volume_db = lerpf(_layer.volume_db, lerpf(-46.0, -3.0, sqrt(clampf(_danger, 0.0, 1.0))), 1.0 - exp(-1.4 * delta))


func _swap(p: AudioStreamPlayer, id: String, volume_db: float) -> void:
	var s := _stream(id) if id != "" else null
	if p.stream == s and p.playing:
		return
	var tw := create_tween()
	if p.playing:
		tw.tween_property(p, "volume_db", -50.0, 0.9)
	tw.tween_callback(func() -> void:
		p.stop()
		p.stream = s
		if s:
			if s is AudioStreamOggVorbis:
				s.loop = true
			p.play())
	tw.tween_property(p, "volume_db", volume_db, 1.6).from(-40.0)
