class_name PartInstance
extends RefCounted
## Copia concreta di una parte dopo l'espansione della simmetria.

var def: PartDef
var index := 0          ## indice nella lista "parts" del blueprint
var t := 0.0
var s := 0.0
var flip := 1.0         ## -1 per le copie specchiate
var rot := 0.0
var scale := 1.0
var len := 1.0
var wid := 1.0
var curve := 0.0
var variant := 0
var color := Color.TRANSPARENT   ## alpha 0 = usa il colore di categoria
var alpha := 1.0
var glow := 0.0
var depth := 0
var phase := 0.0
var power := 1.0        ## peso statistico di questa copia
