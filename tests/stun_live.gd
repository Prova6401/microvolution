extends SceneTree
## Prova manuale con Internet: con quale indirizzo ci vedono i server STUN configurati.
## Stampa solo l'esito, mai l'indirizzo.  python tools/gd.py --limit 20 -- -s res://tests/stun_live.gd

func _initialize() -> void:
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rooms.json"))
	var port := NatProbe.free_port(int(cfg.port))
	var t := Time.get_ticks_msec()
	var r := await NatProbe.discover(self, port, cfg.stun)
	print("STUN: risposta=%s simmetrico=%s stessa_porta=%s indirizzi_locali=%d ms=%d" % [r.pub != "", r.sym, r.pub.ends_with(":%d" % port), r.lan.size(), Time.get_ticks_msec() - t])
	quit(0 if r.pub != "" else 1)
