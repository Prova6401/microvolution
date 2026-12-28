class_name Session
extends RefCounted
## Stato di un client connesso, lato server.

enum Phase { NEW, AUTH, PLAYING, DEAD, GRACE }

var peer := 0
var phase := Phase.NEW
var account := ""
var display := ""
var level := 1
var party := ""
var blueprint: Dictionary = {}
var upgrades := {}               ## gradi comprati con il DNA
var genome := {}                 ## caratteri genetici permanenti dell'essere, per passaggio
var lineage := ""                ## stirpe a cui appartiene quel genoma
var creature: SimCreature
var stage := 0               ## mondo in cui si trova: 0 goccia, 1 acque basse, 2 mare
var morph := -1              ## stadio verso cui sta cambiando: attende il nuovo corpo (-1 = nessuno)
var near := []               ## creature che aveva attorno all'inizio della metamorfosi
var token := ""              ## per la riconnessione
var last_recv := 0.0
var grace_until := 0.0

var inputs: Array[Array] = []     ## [seq, dir, flag]
var last_seq := 0
var tokens := 6.0                 ## budget anti-speedhack: un passo di moto per input
var debt := 0
var last_dir := Vector2.ZERO
var last_flags := 0
var input_budget := 60.0
var req_budget := 8.0
var violations := 0
var asked := {}                   ## richieste ricevute: "tipo:account" -> {until, again}
var above := "-"                  ## chi degli stadi successivi gli è già stato mostrato
var reported := {}                ## account già segnalati in questa sessione

var snap_seq := 0
var ack_snap := Protocol.NO_BASE
var history := {}
var known := {}                   ## id creatura -> versione blueprint già inviata
var cells := {}
var commit_serial := 0
var pending_commits: Array[Dictionary] = []
var committing := false
var discoveries: Array[String] = []
var discovered := {}
var paths := []                    ## cammino verso il mondo successivo, uno per stadio (vedi Passage)
var visited := {}                 ## stadio -> luoghi già visitati in questa partita
var peak_mass := 10.0             ## massa di simulazione nello stadio corrente
var rtt := 0.0
var sturdy := false               ## può ospitare bene: computer con rete raggiungibile (dichiarato da chi entra)
var joined := 0.0
var mapped := -1                  ## mondo di cui ha già ricevuto la geometria
var heir := -1                    ## posto nella successione già comunicato, se chi ospita se ne va


## Il client riparte da zero: nessuna entità, cella o istantanea è più valida.
func forget_view() -> void:
	known.clear()
	cells.clear()
	history.clear()
	ack_snap = Protocol.NO_BASE
	inputs.clear()
	debt = 0
