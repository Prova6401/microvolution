extends Node
## Lingua attiva. I testi stanno in locale/strings.csv; l'interfaccia usa solo chiavi.

signal language_changed

const LANGUAGES := {"it": "Italiano", "en": "English"}


func _ready() -> void:
	_load_csv()
	apply(str(SettingsManager.read("language")))


## Il CSV viene letto così com'è (importer "keep"): nessun passaggio di importazione dopo una modifica.
func _load_csv() -> void:
	var f := FileAccess.open("res://locale/strings.csv", FileAccess.READ)
	if f == null:
		push_error("Traduzioni non trovate")
		return
	var head := f.get_csv_line()
	var out: Array[Translation] = []
	for i in range(1, head.size()):
		var t := Translation.new()
		t.locale = head[i]
		out.append(t)
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() == head.size():
			for i in out.size():
				out[i].add_message(row[0], row[i + 1])
	for t in out:
		TranslationServer.add_translation(t)


func current() -> String:
	return TranslationServer.get_locale().left(2)


func chosen() -> bool:
	return LANGUAGES.has(SettingsManager.read("language"))


func apply(code: String) -> void:
	if not LANGUAGES.has(code):
		code = OS.get_locale_language()
		if not LANGUAGES.has(code):
			code = "en"
	TranslationServer.set_locale(code)
	language_changed.emit()


func choose(code: String) -> void:
	SettingsManager.write("language", code)
	apply(code)


## Numero con separatore delle migliaia secondo la lingua.
static func number(value: float) -> String:
	if absf(value) >= 1e8:      # oltre i cento milioni si abbrevia: 128,4 mln, 3,21 mld
		return short(value)
	var digits := str(absi(roundi(value)))
	var out := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += "." if TranslationServer.get_locale().begins_with("it") else ","
		out += digits[i]
	return ("-" if value <= -0.5 else "") + out


## Forma breve, senza limite: la crescita non si ferma e i numeri nemmeno.
static func short(value: float) -> String:
	var it := TranslationServer.get_locale().begins_with("it")
	var names: Array = ["mln", "mld", "bln", "bld", "trl"] if it else ["M", "B", "T", "Qa", "Qi"]
	var v := absf(value) / 1e6
	var i := 0
	while v >= 1000.0 and i < names.size() - 1:
		v /= 1000.0
		i += 1
	var text := ("%.2f" if v < 10.0 else ("%.1f" if v < 100.0 else "%.0f")) % (floorf(v * 100.0) / 100.0)
	if it:
		text = text.replace(".", ",")
	return ("-" if value < 0.0 else "") + text + (" " if it else "") + str(names[i])


static func duration(seconds: float) -> String:
	var s := int(seconds)
	if s >= 86400:
		return "%d g %d h" % [s / 86400, s % 86400 / 3600] if TranslationServer.get_locale().begins_with("it") else "%d d %d h" % [s / 86400, s % 86400 / 3600]
	if s >= 3600:
		return "%d h %d min" % [s / 3600, s % 3600 / 60]
	return "%d:%02d" % [s / 60, s % 60]
