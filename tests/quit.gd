extends Node
## Chiusura del gioco con un mondo aperto: il processo deve uscire con codice 0. Args: stadio, secondi in partita, 1 = apre anche la mappa
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	LocalAccount.testing_path = "user://test_quit_%s.json" % OS.get_process_id()
	AccountManager.session_path = "user://test_quit_%s.cfg" % OS.get_process_id()
	SettingsManager.persist = false
	AccountManager.create_local("Quit")
	AccountManager.choose_path("omni")
	var stage := int(a[0])
	await TestKit.veteran(stage)
	SceneManager.go("world", {"offline": {"seed": 4242, "bots": 10, "stage": stage}})
	while SceneManager.current_id != "world" or SceneManager.current.client == null or SceneManager.current._loading:
		await get_tree().process_frame
	await get_tree().create_timer(float(a[1])).timeout
	if a.size() > 2:
		SceneManager.current._toggle_map()
		await get_tree().process_frame
	await NetworkManager.stop()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(LocalAccount.testing_path))
	print("QUIT OK")
	get_tree().quit()
