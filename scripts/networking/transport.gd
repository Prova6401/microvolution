class_name Transport
extends RefCounted
## Astrazione di trasporto. La logica di gioco non sa se sotto c'è memoria locale, ENet o WebSocket.
## I pacchetti ricevuti vengono accodati in inbox come [peer, bytes].

var inbox: Array[Array] = []
var joined: Array[int] = []
var left: Array[int] = []
var bytes_out := 0
var bytes_in := 0


func poll() -> void:
	pass


func send(_peer: int, _data: PackedByteArray, _reliable: bool) -> void:
	pass


func kick(_peer: int) -> void:
	pass


func close() -> void:
	pass


## Solo client: 0 in connessione, 1 connesso, 2 chiuso.
func status() -> int:
	return 1
