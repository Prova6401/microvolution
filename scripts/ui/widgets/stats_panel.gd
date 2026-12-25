class_name StatsPanel
extends VBoxContainer
## Statistiche della creatura con confronto tra versione salvata e versione in modifica.

var _rows := {}
var _abilities := UI.flow(6)
var _diet := VBoxContainer.new()


func _init(compact: bool = false) -> void:
	add_theme_constant_override("separation", 5 if compact else 7)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for stat: String in StatsCalculator.summary(CreatureStats.new()):
		var name_label := UI.label(UI.stat_name(stat), "small", UI.MUTED)
		name_label.custom_minimum_size.x = 112.0 * float(SettingsManager.read("text_scale"))
		var meter := Meter.make(0.0, UI.ACCENT, 7)
		var delta := UI.label("", "caption")
		delta.custom_minimum_size.x = 38
		delta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_rows[stat] = [meter, delta]
		add_child(UI.hbox(8, [name_label, meter, delta]))
	add_child(UI.separator())
	_diet.add_theme_constant_override("separation", 4)
	add_child(_diet)
	add_child(_abilities)


func show_stats(now: CreatureStats, base: CreatureStats = null) -> void:
	var a := StatsCalculator.summary(now)
	var b := StatsCalculator.summary(base) if base else {}
	for stat: String in _rows:
		var meter: Meter = _rows[stat][0]
		var delta: Label = _rows[stat][1]
		meter.value = clampf(a[stat], 0.02, 1.0)
		meter.set_compare(clampf(b[stat], 0.02, 1.0) if base else -1.0)
		var diff := roundi((a[stat] - b.get(stat, a[stat])) * 100.0)
		delta.text = "" if diff == 0 else "%+d" % diff
		delta.add_theme_color_override("font_color", UI.good() if diff > 0 else UI.bad())
	UI.clear(_diet)
	for food: String in now.diet:
		var eff: float = now.diet[food]
		var l := UI.label("FOOD_KIND_" + food.to_upper(), "small", UI.MUTED)
		l.custom_minimum_size.x = 112.0 * float(SettingsManager.read("text_scale"))
		_diet.add_child(UI.hbox(8, [l, Meter.make(eff / 2.0, UI.DNA if eff >= 0.6 else UI.WARN, 5), UI.label("%d%%" % roundi(eff * 100.0), "caption", UI.TEXT)]))
	UI.clear(_abilities)
	for id in now.abilities:
		var c := UI.chip("AB_" + id.to_upper(), UI.ability_icon(id))
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		c.tooltip_text = tr("AB_%s_D" % id.to_upper())
		_abilities.add_child(c)
