extends Node
## Tempi di fotogramma misurati nel gioco reale (offline: client e server nello stesso processo), vsync spento.
## Argomenti: profili di qualità da misurare (predefinito tutti), secs=, mass=, biome=, stage=

var rows := []


func _ready() -> void:
	LocalAccount.testing_path = "user://test_perf_profile.json"
	AccountManager.session_path = "user://test_perf_session.cfg"
	SettingsManager.persist = false
	SettingsManager.write("vsync", false)
	SettingsManager.write("fps_cap", 0)
	var secs := 8.0
	var mass := 90.0
	var biome := "forest"
	var profiles := []
	var stage := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("secs="): secs = float(a.substr(5))
		elif a.begins_with("mass="): mass = float(a.substr(5))
		elif a.begins_with("biome="): biome = a.substr(6)
		elif a.begins_with("stage="): stage = int(a.substr(6))
		elif not a.contains("/"): profiles.append(a)
	if profiles.is_empty():
		profiles = ["low", "medium", "high", "ultra"]
	AccountManager.create_local("Perf")
	AccountManager.choose_path("omni")
	AccountManager.save_creature(Blueprint.default_creature("Perf"), true)
	if stage > 0:
		print("corpo: ", await TestKit.veteran(stage))
	SettingsManager.write("quality", profiles[0])
	SceneManager.go("world", {"offline": {"biome": biome, "seed": 4242, "bots": 10, "stage": stage}})
	var end := Time.get_ticks_msec() + 25000
	while (SceneManager.current_id != "world" or SceneManager.current.client == null or SceneManager.current._loading) and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	var w: WorldScreen = SceneManager.current
	var me: SimCreature = NetworkManager.server.sessions.values()[0].creature
	me.mass = mass
	for q: String in profiles:
		SettingsManager.write("quality", q)
		await get_tree().create_timer(1.5).timeout
		var times := PackedFloat32Array()
		var cpu := 0.0
		var t := 0.0
		var draw := 0
		while t < secs:
			me.health = me.stats.max_health(me.mass)
			w.controls.enabled = false
			w.client.input_dir = Vector2.from_angle(Time.get_ticks_msec() * 0.0004)
			await get_tree().process_frame
			var d := get_process_delta_time()
			t += d
			times.append(d * 1000.0)
			cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			draw = maxi(draw, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		times.sort()
		var n := times.size()
		var m := NetworkManager.server.metrics()
		rows.append({"q": q, "fps": snappedf(n / t, 0.1), "median": snappedf(times[n / 2], 0.01), "p95": snappedf(times[int(n * 0.95)], 0.01), "p99": snappedf(times[int(n * 0.99)], 0.01), "cpu": snappedf(cpu / n, 0.01),
			"draw": draw, "vram_mb": roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0), "ram_mb": roundi(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0), "tick_ms": m.tick_ms, "tick_max": m.tick_max_ms, "creatures": w.client.entities.size()})
		print("PERF ", JSON.stringify(rows[-1]))
	await NetworkManager.stop()
	print("PERF OK ", RenderingServer.get_video_adapter_name())
	get_tree().quit()
