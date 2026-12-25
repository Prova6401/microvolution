class_name AbilityBar
extends Control
## Attacco e abilità con ricarica circolare e tasto associato. Solo mouse/tastiera e controller.

signal used(index: int)        ## -1 = attacco

var client: GameClient
var pad := false
const R := 31.0
const STEP := 78.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = Vector2(STEP * 5, 92)


func _slots() -> Array:
	var out := [["attack", "ab_bite", 0.0, "AB_BITE"]]
	if client and client.my_stats:
		out[0][2] = client.my_cooldowns[0] / Catalog.num("combat/bite_cooldown")
		for i in client.my_stats.abilities.size():
			var id: String = client.my_stats.abilities[i]
			out.append(["ability_%d" % (i + 1), UI.ability_icon(id), client.my_cooldowns[i + 1] / float(Catalog.abilities[id].cooldown), "AB_" + id.to_upper()])
	out.append(["sprint", "propulsion", 0.0, "SET_ACT_SPRINT"])
	return out


func _center(i: int, n: int) -> Vector2:
	return Vector2(size.x * 0.5 + (i - (n - 1) * 0.5) * STEP, 36.0)


func _process(_d: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _get_tooltip(at: Vector2) -> String:
	var s := _slots()
	for i in s.size():
		if at.distance_to(_center(i, s.size())) < R:
			return tr(s[i][3]) + ("\n" + tr(s[i][3] + "_D") if str(s[i][3]).begins_with("AB_") else "")
	return ""


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var s := _slots()
		for i in s.size() - 1:
			if e.position.distance_to(_center(i, s.size())) < R:
				used.emit(i - 1)
				accept_event()


func _draw() -> void:
	var s := _slots()
	var font := UI.font("medium")
	for i in s.size():
		var c := _center(i, s.size())
		var cd := clampf(s[i][2], 0.0, 1.0)
		var active: bool = s[i][0] == "sprint" and client and client.input_sprint and client.my_energy > 3.0
		var weak: bool = client != null and s[i][0].begins_with("ability") and client.my_energy < float(Catalog.abilities[client.my_stats.abilities[i - 1]].energy)
		draw_circle(c + Vector2(0, 2), R + 1.0, Color(0, 0.03, 0.05, 0.4))
		draw_circle(c, R, Color(0.05, 0.36, 0.4, 0.86) if active else Color(0.015, 0.1, 0.145, 0.8))
		draw_arc(c, R - 1.0, 0, TAU, 48, Color(UI.ACCENT, 0.28 if cd > 0.0 else 0.75), 2.0, true)
		draw_arc(c, R - 4.5, -2.5, -0.9, 20, Color(1, 1, 1, 0.22), 1.6, true)
		if cd > 0.0:
			draw_arc(c, R - 1.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - cd), 48, UI.ACCENT, 3.0, true)
		draw_texture_rect(UI.icon_texture(s[i][1]), Rect2(c - Vector2(15, 15), Vector2(30, 30)), false, Color(UI.bad() if weak else UI.TEXT, 0.38 if cd > 0.0 else 0.95))
		var key: String = SettingsManager.key_label(s[i][0], pad)
		if pad and s[i][0] == "attack":
			key = "RT"
		elif pad and s[i][0] == "sprint":
			key = "LT"
		var fs := UI.text_size("caption")
		var w := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_style_box(UI.box(Color(0.01, 0.07, 0.1, 0.85), 6.0, Color(UI.ACCENT, 0.25), 1), Rect2(c.x - w * 0.5 - 7, 70, w + 14, 20))
		draw_string(font, Vector2(c.x - w * 0.5, 85), key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.muted())
