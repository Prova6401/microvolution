extends Node
## Tutto in un colpo, senza aspettare fotogrammi: una pagina del browser in secondo piano non ne disegna.
## Impronte dei mondi: la stessa scena gira su piattaforme diverse e deve dare gli stessi numeri (vedi tests/worlds.py).

func _ready() -> void:
	for n in 5:
		for stage in Catalog.stages.size():
			var st := Catalog.stage(stage)
			var w := WorldDef.generate(1000 + n * 7717 + stage, str(st.main), float(st.radius), stage)
			print("MONDO %d %d %d rocce %d" % [n, stage, w.signature, w.rocks.size()])
	print("MONDI: fine su %s" % OS.get_name())
	if not OS.has_feature("web"):
		get_tree().quit()
