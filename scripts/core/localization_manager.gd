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
	var digits := str(absi(roundi(value)))
	var out := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += "." if TranslationServer.get_locale().begins_with("it") else ","
		out += digits[i]
	return ("-" if value <= -0.5 else "") + out


static func duration(seconds: float) -> String:
	var s := int(seconds)
	if s >= 86400:
		return "%d g %d h" % [s / 86400, s % 86400 / 3600] if TranslationServer.get_locale().begins_with("it") else "%d d %d h" % [s / 86400, s % 86400 / 3600]
	if s >= 3600:
		return "%d h %d min" % [s / 3600, s % 3600 / 60]
	return "%d:%02d" % [s / 60, s % 60]
