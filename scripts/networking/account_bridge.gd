class_name AccountBridge
extends RefCounted
## Confine tra server di gioco e dati persistenti. Tutti i metodi sono asincroni (await).
## Il server non accetta mai blueprint, saldo o livello dichiarati dal client: li chiede qui.


## Restituisce {ok, error, account, name, level, blueprint, party, discovered}.
func authenticate(_hello: Dictionary) -> Dictionary:
	return {"ok": false, "error": "ERR_AUTH"}


## Consolida ricompense e statistiche. id è unico: ripetere la chiamata non raddoppia nulla.
## Restituisce {ok, level, dna, ...}.
func commit(_account: String, _id: String, _payload: Dictionary) -> Dictionary:
	return {"ok": true}


## Restituisce {ok, error, blueprint, level} per una creatura salvata dell'account.
## _msg è la richiesta del client: la usa solo il ponte tra amici, che non ha un archivio comune.
func fetch_creature(_account: String, _creature_id: String, _msg: Dictionary = {}) -> Dictionary:
	return {"ok": false, "error": "ERR_CREATURE"}


## Segnalazione di un giocatore incontrato in partita.
func report(_account: String, _target: String, _reason: String) -> void:
	pass


func notify_leave(_account: String) -> void:
	pass


## Profilo di chi ospita la partita sul proprio dispositivo, "" se non c'è.
func owner() -> String:
	return ""


## true se le ricompense di questo account vanno consegnate al suo client, che le salva da sé.
func relays(_account: String) -> bool:
	return false


## true se le ricompense vengono davvero salvate.
func persistent() -> bool:
	return false
