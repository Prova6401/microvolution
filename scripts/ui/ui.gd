class_name UI
extends RefCounted
## Design token e fabbriche di controlli "Aquatic Glass". Nessuna schermata definisce colori o misure proprie.

# Colori.
const TEXT := Color("eafcff")
const MUTED := Color("9cc6d2")
const FAINT := Color("6f9dac")
const ACCENT := Color("5ff2dc")
const ACCENT_2 := Color("6cb8ff")
const DNA := Color("8df5a6")
const WARN := Color("ffc56b")
const DANGER := Color("ff7f8a")
const INK := Color("04202b")
const KIN := Color("ff9fd6")        ## i propri simili
const HUMAN := Color("2f8bff")      ## giocatori veri: stesso blu su mappa e classifica
const DEEP := Color("04141f")

# Spaziature e raggi.
const S1 := 4
const S2 := 8
const S3 := 12
const S4 := 16
const S5 := 24
const S6 := 32
const S7 := 48
const R_SMALL := 12.0
const R_MEDIUM := 18.0
const R_LARGE := 26.0
const CAPSULE := 999.0
static var TOUCH := 48.0            ## lato minimo di un'area toccabile; più grande dove si usano le dita
static var safe := Vector4.ZERO     ## bordi da lasciare liberi (tacca, angoli tondi): sinistra, sopra, destra, sotto

const SIZES := {"display": 54, "title": 32, "heading": 22, "body": 17, "small": 15, "caption": 13}

enum Glass { CLEAR, DEEP, ACTIVE, SOLID }

static var _fonts := {}
static var _icons := {}
static var theme: Theme


static func font(weight: String = "regular") -> Font:
	if _fonts.is_empty():
		for spec: Array in [["regular", 0.0, 0], ["medium", 0.35, 0], ["bold", 0.8, 0], ["wide", 0.7, 3]]:
			var f := FontVariation.new()
			f.base_font = ThemeDB.fallback_font
			f.variation_embolden = spec[1]
			f.spacing_glyph = spec[2]
			_fonts[spec[0]] = f
	return _fonts[weight]


static func text_size(kind: String) -> int:
	return roundi(SIZES[kind] * float(SettingsManager.read("text_scale")))


static func muted() -> Color:
	return TEXT if SettingsManager.read("high_contrast") else MUTED


## Interfaccia da dita: elementi grandi, liste che si trascinano, niente che dipenda dal passaggio del puntatore.
static func touch() -> bool:
	return SettingsManager.uses_touch()


static func reduced_motion() -> bool:
	return SettingsManager.read("reduced_motion")


## Colori funzionali con alternative per chi distingue male rosso e verde.
static func good() -> Color:
	return Color("6cb8ff") if SettingsManager.read("color_mode") != "default" else DNA


static func bad() -> Color:
	return Color("ffab40") if SettingsManager.read("color_mode") != "default" else DANGER


static func build_theme() -> Theme:
	theme = Theme.new()
	theme.default_font = font()
	theme.default_font_size = text_size("body")
	theme.set_color("font_color", "Label", TEXT)
	var field := box(Color(0.0, 0.08, 0.12, 0.72), R_SMALL, Color(0.5, 0.9, 1.0, 0.28), 1)
	field.set_content_margin_all(12)
	field.content_margin_left = 16
	var field_focus := field.duplicate()
	field_focus.border_color = ACCENT
	field_focus.set_border_width_all(2)
	theme.set_stylebox("normal", "LineEdit", field)
	theme.set_stylebox("focus", "LineEdit", field_focus)
	theme.set_stylebox("read_only", "LineEdit", field)
	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", FAINT)
	theme.set_color("caret_color", "LineEdit", ACCENT)
	theme.set_color("selection_color", "LineEdit", Color(ACCENT, 0.35))
	var tip := box(Color(0.01, 0.09, 0.14, 0.96), R_SMALL, Color(0.5, 0.95, 1.0, 0.35), 1)
	tip.set_content_margin_all(10)
	theme.set_stylebox("panel", "TooltipPanel", tip)
	theme.set_color("font_color", "TooltipLabel", TEXT)
	theme.set_font_size("font_size", "TooltipLabel", text_size("small"))
	for bar: String in ["VScrollBar", "HScrollBar"]:
		var track := StyleBoxEmpty.new()
		track.set_content_margin_all(3)
		theme.set_stylebox("scroll", bar, track)
		for state: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
			theme.set_stylebox(state, bar, box(Color(0.6, 0.95, 1.0, 0.28 if state == "grabber" else 0.55), 4.0))
	return theme


static func box(color: Color, radius: float = R_SMALL, border: Color = Color.TRANSPARENT, width: int = 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(int(radius))
	b.corner_detail = 10
	b.border_color = border
	b.set_border_width_all(width)
	return b


# --- vetro ------------------------------------------------------------------------

static func glass_material(kind: Glass, radius: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	style_glass(m, kind)
	m.set_shader_parameter("radius", radius)
	return m


static func style_glass(m: ShaderMaterial, kind: Glass) -> void:
	var full: bool = int(SettingsManager.read("q_glass")) >= 2 and not SettingsManager.read("high_contrast")
	m.shader = preload("res://assets/shaders/glass.gdshader") if full and kind != Glass.SOLID else preload("res://assets/shaders/glass_lite.gdshader")
	var tints := {Glass.CLEAR: Color(0.05, 0.2, 0.27, 0.34), Glass.DEEP: Color(0.012, 0.075, 0.115, 0.7), Glass.ACTIVE: Color(0.07, 0.42, 0.46, 0.5), Glass.SOLID: Color(0.012, 0.07, 0.105, 0.95)}
	var t: Color = tints[kind]
	if SettingsManager.read("high_contrast"):
		t = Color(0.0, 0.04, 0.06, 0.97) if kind != Glass.ACTIVE else Color(0.0, 0.32, 0.34, 1.0)
	m.set_shader_parameter("tint", t)
	m.set_shader_parameter("accent", ACCENT)
	m.set_shader_parameter("blur", 3.4 if kind == Glass.DEEP else 2.2)
	m.set_shader_parameter("shadow", 0.42 if kind in [Glass.DEEP, Glass.SOLID] else 0.24)
	m.set_shader_parameter("active_mix", 1.0 if kind == Glass.ACTIVE else 0.0)


## Il riquadro disegnato è più grande del controllo per lasciare spazio a ombra e anello di focus.
static func glass_box(padding: Vector4) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = Color.WHITE
	b.anti_aliasing = false
	b.set_expand_margin_all(24)
	b.content_margin_left = padding.x
	b.content_margin_top = padding.y
	b.content_margin_right = padding.z
	b.content_margin_bottom = padding.w
	return b


static func panel(kind: Glass = Glass.DEEP, padding: float = S5, radius: float = R_LARGE) -> GlassPanel:
	return GlassPanel.new(kind, padding, radius)


# --- fabbriche --------------------------------------------------------------------

static func label(text: String, kind: String = "body", color: Color = TEXT, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", text_size(kind))
	l.add_theme_font_override("font", font({"display": "bold", "title": "bold", "heading": "bold", "caption": "medium"}.get(kind, "regular")))
	l.add_theme_color_override("font_color", color if not (color == MUTED or color == FAINT) else (muted() if color == MUTED else (FAINT if not SettingsManager.read("high_contrast") else TEXT)))
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func hbox(gap: int = S3, children: Array = []) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", gap)
	for c: Control in children:
		b.add_child(c)
	return b


static func vbox(gap: int = S3, children: Array = []) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", gap)
	for c: Control in children:
		b.add_child(c)
	return b


static func flow(gap: int = S3, children: Array = []) -> HFlowContainer:
	var b := HFlowContainer.new()
	b.add_theme_constant_override("h_separation", gap)
	b.add_theme_constant_override("v_separation", gap)
	for c: Control in children:
		b.add_child(c)
	return b


static func grid(columns: int, gap: int = S3) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", gap)
	g.add_theme_constant_override("v_separation", gap)
	return g


static func pad(child: Control, l: int, t: int = -1, r: int = -1, b: int = -1) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_top", t if t >= 0 else l)
	m.add_theme_constant_override("margin_right", r if r >= 0 else l)
	m.add_theme_constant_override("margin_bottom", b if b >= 0 else (t if t >= 0 else l))
	m.add_child(child)
	return m


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func gap(size: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(size, size)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func expand(c: Control, vertical: bool = false) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if vertical:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func full(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


## A tutto schermo, ma dentro la parte sempre visibile. Si aggiorna da solo se il telefono viene girato.
static func inset(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.add_to_group("safe_area")
	fit_safe(c)
	return c


static func fit_safe(c: Control) -> void:
	c.offset_left = safe.x
	c.offset_top = safe.y
	c.offset_right = -safe.z
	c.offset_bottom = -safe.w


## Fila che scorre di lato: schede e filtri che su un telefono non starebbero in larghezza.
static func strip(child: Control) -> ScrollContainer:
	var s := TouchScroll.new()
	s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.follow_focus = true
	s.add_child(child)
	return s


static func scroll(child: Control) -> ScrollContainer:
	var s := TouchScroll.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.follow_focus = true
	s.scroll_deadzone = 12
	var m := pad(child, 4, 4, 14, 4)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.add_child(m)
	return s


static func icon_texture(name: String) -> Texture2D:
	if not _icons.has(name):
		var path := "res://assets/icons/ui/%s.svg" % name
		_icons[name] = load(path) if ResourceLoader.exists(path) else null
		if _icons[name] == null:
			push_warning("Icona mancante: " + name)
	return _icons[name]


static func icon(name: String, size: float = 24.0, color: Color = TEXT) -> TextureRect:
	var t := TextureRect.new()
	t.texture = icon_texture(name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.custom_minimum_size = Vector2(size, size)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.modulate = color
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## kind: "primary", "normal", "ghost", "danger"
static func button(text: String, icon_name: String = "", kind: String = "normal", action: Callable = Callable()) -> GlassButton:
	var b := GlassButton.new()
	b.setup(text, icon_name, kind)
	if action.is_valid():
		b.pressed.connect(action)
	return b


static func icon_button(icon_name: String, tip: String, action: Callable = Callable(), size: float = TOUCH) -> GlassButton:
	var b := GlassButton.new()
	b.setup("", icon_name, "normal")
	b.custom_minimum_size = Vector2(size, size)
	if touch():
		b.min_size(maxf(size, TOUCH), maxf(size, TOUCH))
	b.tooltip_text = tip
	b.accessibility_name = tip
	if action.is_valid():
		b.pressed.connect(action)
	return b


static func chip(text: String, icon_name: String = "", color: Color = ACCENT) -> GlassPanel:
	var p := GlassPanel.new(Glass.CLEAR, 0, CAPSULE)
	p.set_padding(Vector4(12, 5, 14, 5))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := hbox(6)
	if icon_name != "":
		row.add_child(icon(icon_name, 18, color))
	row.add_child(label(text, "small", TEXT))
	p.add_child(row)
	return p


static func field(placeholder: String, secret: bool = false) -> LineEdit:
	var f := LineEdit.new()
	f.placeholder_text = placeholder
	f.secret = secret
	f.custom_minimum_size = Vector2(0, TOUCH)
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.context_menu_enabled = false
	WebText.attach(f)
	return f


static func separator() -> ColorRect:
	var c := ColorRect.new()
	c.color = Color(0.6, 0.95, 1.0, 0.13)
	c.custom_minimum_size = Vector2(1, 1)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func empty_state(icon_name: String, text: String) -> Control:
	var v := vbox(S3, [icon(icon_name, 54, FAINT), label(text, "body", MUTED, true)])
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	(v.get_child(1) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	expand(v, true)
	return v


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


## Ingresso morbido, disattivato con "riduci movimento".
static func appear(c: Control, delay: float = 0.0, rise: float = 14.0) -> void:
	if reduced_motion() or not c.is_inside_tree():
		return
	c.modulate.a = 0.0
	var tw := c.create_tween().set_parallel()
	tw.tween_property(c, "modulate:a", 1.0, 0.28).set_delay(delay).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if c.get_parent() is not Container:
		var y := c.position.y
		c.position.y = y + rise
		tw.tween_property(c, "position:y", y, 0.34).set_delay(delay).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


static func stat_name(stat: String) -> String:
	return "STAT_" + stat.to_upper()


static func ability_icon(id: String) -> String:
	return "ab_" + id
