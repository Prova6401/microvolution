class_name PlayerBadge
extends Control
## Chi sei e come stai, in un colpo d'occhio: la tua creatura in una bolla, l'anello d'oro che si riempie fino alla
## prossima taglia, i punti grandi e la vita. Nessun riquadro: sotto si vede il mare.

var points: Label
var tier: Label
var length: Label                      ## grandezza vera: dal decimo di micron ai trenta metri
var life: Label
var force: Label
var _blade: TextureRect
var _style := ""
var health: LifeBar
var energy: LifeBar                    ## solo senza tocco: con le dita l'energia è nella bolla dello scatto
var extra: HBoxContainer
var client: GameClient
var orb: HudBubble
var _face: CreatureDisplay
var _worn := 0                         ## aspetto mostrato
var _count := -1.0                     ## punti mostrati: salgono scorrendo
var _pop := 0.0


func _init(radius: float, width: float, p_energy: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	orb = HudBubble.new(radius, UI.ACCENT)
	orb.level = 0.0
	orb.ring = 0.0
	orb.bursts = false
	orb.position = Vector2(radius, radius) * 0.17
	add_child(orb)
	points = UI.label("", "title")
	points.add_theme_font_size_override("font_size", roundi(radius * 0.86 * float(SettingsManager.read("text_scale"))))
	points.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	tier = UI.label("", "small", UI.WARN)
	tier.add_theme_font_override("font", UI.font("bold"))
	tier.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	length = UI.label("", "small", UI.ACCENT)
	life = UI.label("", "small", UI.TEXT)
	force = UI.label("", "small", UI.WARN)
	for l: Label in [length, life, force]:
		l.add_theme_font_override("font", UI.font("bold"))
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	length.size_flags_vertical = Control.SIZE_SHRINK_END
	_blade = UI.icon("at_bite", 16, UI.WARN)
	for l: Label in [points, tier, length, life, force]:
		GameHud.outline(l)
		l.add_theme_constant_override("line_spacing", 0)
	health = LifeBar.create(UI.good(), 15.0)
	energy = LifeBar.create(HudBubble.COLORS.sprint, 9.0)
	energy.visible = p_energy
	extra = UI.hbox(8)
	extra.visible = p_energy
	extra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var head := UI.hbox(8, [points, length])
	var numbers := UI.hbox(5, [UI.icon("heart", 16, UI.good()), life, UI.gap(5), _blade, force])
	for c: Control in [head, numbers]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var side := UI.vbox(1, [head, tier, UI.gap(3), health, numbers, energy, extra])
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.position = Vector2(radius * 2.0 + 24.0, -4.0)
	side.size = Vector2(width, 0)
	side.custom_minimum_size.x = width
	add_child(side)
	custom_minimum_size = Vector2(radius * 2.0 + 24.0 + width, radius * 2.36)
	side.minimum_size_changed.connect(func() -> void: custom_minimum_size.y = maxf(radius * 2.36, side.get_combined_minimum_size().y))
	points.pivot_offset = Vector2(0, radius * 0.6)


func _process(delta: float) -> void:
	if client == null or not is_visible_in_tree():
		return
	health.value = client.my_health
	var low := client.my_health <= 0.35
	health.color = UI.good() if not low else UI.bad()
	if client.my_stats:
		var top := client.my_stats.max_health(client.my_mass)
		life.text = "%s / %s" % [Progression.short(ceilf(client.my_health * top)), Progression.short(ceilf(top))]
		force.text = Progression.short(client.my_stats.attack_power(client.my_mass))
		if client.my_stats.styles[0] != _style:
			_style = client.my_stats.styles[0]
			_blade.texture = UI.icon_texture("at_" + _style)
		energy.value = client.my_energy / maxf(client.my_stats.max_energy(), 1.0)
	var mass := client.shown_mass()
	if _count < 0.0 or UI.reduced_motion() or absf(mass - _count) < 0.6:
		_count = mass
	else:
		if mass > _count * 1.04 + 1.0:
			_pop = 1.0
		_count = lerpf(_count, mass, 1.0 - exp(-7.0 * delta))
	_pop = maxf(_pop - delta * 3.5, 0.0)
	points.scale = Vector2.ONE * (1.0 + 0.1 * _pop)
	points.text = LocalizationManager.number(floorf(_count + 0.01))
	var t := Progression.tier_of(mass)
	tier.text = Progression.tier_name(t)
	length.text = Progression.size_text(mass)
	orb.ring = clampf(inverse_lerp(Progression.tier_min(t), Progression.tier_min(t + 1), mass), 0.0, 1.0)
	orb.glow = 0.3 * _pop
	orb.tint = UI.ACCENT if not low else UI.bad()
	var me: GameClient.Entity = client.entities.get(client.my_id)
	if me and not me.blueprint.is_empty():
		var key := hash(me.blueprint)
		if key != _worn:
			_worn = key
			if _face:
				_face.queue_free()
			var s := orb.radius * 1.72
			_face = CreatureDisplay.make(me.blueprint, Vector2(s, s), float(SettingsManager.read("q_creatures")) > 0.3)
			_face.facing = -0.6
			_face.fill = 1.45      # un po' più grande della bolla: ne esce, viva
			_face.size = Vector2(s, s)
			_face.position = orb.size * 0.5 - _face.size * 0.5
			orb.add_child(_face)
			_face._fit(true)
