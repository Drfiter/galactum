extends RefCounted
## Kit de UI de Galactum: paleta, tema, fuentes y constructores de controles.
## Toda la interfaz se construye por código con estas piezas (consistencia visual).

const U = preload("res://shared/util.gd")
const Sfx = preload("res://ui/audio.gd")

const Motion = preload("res://ui/motion.gd")

# ---- Tokens del sistema de diseño (docs/UI_SISTEMA_DISENO.md). Cada color
# tiene un significado fijo: cian = interactivo, dorado = mejora/recompensa,
# verde = positivo, rojo = peligro, violeta = excepcional.
const BG := Color("060b14")
const PANEL := Color("0b1424")
const PANEL_2 := Color("111d31")
const GLASS := Color("081321")
const GLASS_HI := Color("10283a")
const LINE := Color("1e3049")
const BORDER := Color("2c4566")
const CYAN := Color("55dcff")
const CYAN_HI := Color("b9f6ff")
const CYAN_DIM := Color("2c6f8f")
const ELECTRIC := Color("2f80ff")
const GOLD := Color("ffc04d")
const AMBER := Color("ff9e3d")
const RED := Color("ff5c72")
const GREEN := Color("4fe3a1")
const PURPLE := Color("a884ff")
const TEXT := Color("eaf3ff")
const TEXT_DIM := Color("a3b7d0")
const TEXT_MUTED := Color("7186a3")
const REL_COLORS: Dictionary = {"own": Color("55dcff"), "ally": Color("4fe3a1"), "enemy": Color("ff5c72"), "neutral": Color("ffb347")}

const CUT: int = 10        # chaflán de ventanas y tarjetas
const CUT_S: int = 5       # chaflán de botones y chips
const SP_XS: int = 4
const SP_S: int = 8
const SP_M: int = 12
const SP_L: int = 16
const SP_XL: int = 24
const MIN_FONT: int = 13   # ningún texto por debajo (legible en teléfono)

static var _tex_cache: Dictionary = {}
static var _fonts: Dictionary = {}


# ---------------------------------------------------------------- recursos gráficos

static func tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	_tex_cache[path] = t
	return t


static func icon_tex(name: String) -> Texture2D:
	return tex("res://assets/icons/%s.svg" % name)


static func res_icon_name(id: String) -> String:
	if Catalog.materials_by_id.has(id):
		return "ui_material"
	if Catalog.items_by_id.has(id):
		var ic: String = str(Catalog.item(id).get("icon", "gift"))
		if ResourceLoader.exists("res://assets/icons/ui_%s.svg" % ic):
			return "ui_" + ic
		if ResourceLoader.exists("res://assets/icons/res_%s.svg" % ic):
			return "res_" + ic
		return "ui_gift"
	if ResourceLoader.exists("res://assets/icons/res_%s.svg" % id):
		return "res_" + id
	return "ui_star"


static func troop_icon_name(key: String) -> String:
	return "troop_" + str(Catalog.split_troop_key(key)[0])


static func portrait_tex(avatar: String) -> Texture2D:
	var info: Dictionary = Catalog.portraits.get(avatar, Catalog.portraits.get("p01", {}))
	return tex("res://assets/art/retratos/" + str(info.get("file", "p01_comandante_kael_g3.png")))


static func xeno_tex(species: String, level: int) -> Texture2D:
	var sp: Dictionary = Catalog.species_by_id.get(species, {})
	return tex("res://assets/art/xenoformas/%s_%s_n%d.png" % [species, sp.get("slug", ""), clampi(level, 1, 5)])


static func room_tex(room_id: String) -> Texture2D:
	var r: Dictionary = Catalog.room(room_id)
	if r.is_empty():
		for l: Dictionary in Catalog.rooms_data.get("locked", []):
			if l["id"] == room_id:
				r = l
	return tex("res://assets/art/salas/%s.png" % r.get("art", "s01_puente_de_mando"))


static func font(kind: String) -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var f: Font
	match kind:
		"title":
			var fv := FontVariation.new()
			var orb: FontFile = load("res://assets/fonts/Orbitron.ttf")
			orb.fallbacks = [load("res://assets/fonts/Exo2.ttf")]
			fv.base_font = orb
			fv.variation_opentype = {"wght": 650}
			f = fv
		"game":
			f = font("semibold")
		"bold":
			var fb := FontVariation.new()
			fb.base_font = load("res://assets/fonts/Exo2.ttf")
			fb.variation_opentype = {"wght": 700}
			f = fb
		"semibold":
			var fs := FontVariation.new()
			fs.base_font = load("res://assets/fonts/Exo2.ttf")
			fs.variation_opentype = {"wght": 600}
			f = fs
		_:
			var fr := FontVariation.new()
			fr.base_font = load("res://assets/fonts/Exo2.ttf")
			fr.variation_opentype = {"wght": 500}
			f = fr
	_fonts[kind] = f
	return f


# ---------------------------------------------------------------- tema

## StyleBox de Galactum: esquinas superior-izquierda e inferior-derecha
## cortadas en diagonal (chaflán) según `radius`; las otras dos casi rectas.
static func sb(bg: Color, border: Color = Color.TRANSPARENT, radius: int = 12, bw: int = 0, margin: float = 10.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	chamfer(s, clampi(radius, 0, 14))
	s.content_margin_left = margin + 2
	s.content_margin_right = margin + 2
	s.content_margin_top = margin
	s.content_margin_bottom = margin
	s.anti_aliasing = true
	return s


static func chamfer(s: StyleBoxFlat, cut: int) -> StyleBoxFlat:
	s.corner_detail = 1
	var small: int = mini(cut, 2)
	s.corner_radius_top_left = cut
	s.corner_radius_bottom_right = cut
	s.corner_radius_top_right = small
	s.corner_radius_bottom_left = small
	return s


## Tarjeta con acento en el borde superior (estado o significado).
static func accent_sb(bg: Color, border: Color, accent: Color, cut: int = CUT, margin: float = 10.0) -> StyleBoxFlat:
	# StyleBoxFlat tiene un solo color de borde: el acento se mezcla en todo el
	# borde y el superior es más grueso, así se lee como una línea luminosa.
	var s := sb(bg, border.lerp(accent, 0.55), cut, 1, margin)
	s.border_width_top = 2
	return s


static var _theme_applied: bool = false


## Aplica el tema de Galactum a TODA la interfaz (incluidos los CanvasLayer),
## fusionándolo con el tema por defecto del motor.
static func apply_global_theme() -> void:
	if _theme_applied:
		return
	_theme_applied = true
	Motion.load_settings()
	var th: Theme = build_theme()
	ThemeDB.get_default_theme().merge_with(th)
	ThemeDB.get_default_theme().default_font = th.default_font
	ThemeDB.get_default_theme().default_font_size = th.default_font_size


static func build_theme() -> Theme:
	var th := Theme.new()
	th.default_font = font("regular")
	th.default_font_size = 18
	th.set_color("font_color", "Label", TEXT)
	th.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.6))

	# Superficies. Máximo dos niveles de caja (ventana > tarjeta).
	var panel_sb := sb(Color(GLASS, 0.96), Color(BORDER, 0.85), CUT, 1, 16)
	panel_sb.border_width_top = 2
	panel_sb.border_color = BORDER.lerp(CYAN, 0.18)
	panel_sb.shadow_color = Color(CYAN, 0.10)
	panel_sb.shadow_size = 18
	th.set_stylebox("panel", "PanelContainer", panel_sb)
	th.set_stylebox("panel", "Panel", panel_sb)
	var win := sb(Color(Color("07111f"), 0.985), Color(CYAN, 0.5), 14, 1, 18)
	win.border_width_top = 3
	win.border_width_left = 2
	win.border_color = BORDER.lerp(CYAN, 0.58)
	win.shadow_color = Color(CYAN, 0.16)
	win.shadow_size = 28
	win.content_margin_top = 16
	_variation(th, "GameWindow", "PanelContainer", win)
	var wh := sb(Color(Color("091a2b"), 0.92), Color.TRANSPARENT, 8, 0, 8)
	wh.border_width_bottom = 2
	wh.border_width_left = 3
	wh.border_color = Color(CYAN, 0.52)
	wh.content_margin_left = 12
	wh.content_margin_top = 6
	wh.content_margin_bottom = 6
	_variation(th, "WindowHeader", "PanelContainer", wh)
	_variation(th, "Card", "PanelContainer", accent_sb(Color(GLASS_HI, 0.82), LINE, Color(BORDER, 0.7)))
	_variation(th, "CardHi", "PanelContainer", accent_sb(Color(Color("0b2638"), 0.92), LINE, CYAN))
	_variation(th, "CardGold", "PanelContainer", accent_sb(Color("221a0f"), Color("4a3a22"), GOLD))
	_variation(th, "CardRed", "PanelContainer", accent_sb(Color("2a0f18"), Color("5a2232"), RED))
	_variation(th, "CardViolet", "PanelContainer", accent_sb(Color("1a1430"), Color("3a2e5e"), PURPLE))
	_variation(th, "Chip", "PanelContainer", sb(Color(GLASS, 0.92), Color(CYAN, 0.24), CUT_S, 1, 5))
	var hud_card := sb(Color(Color("050d18"), 0.88), Color(CYAN, 0.24), CUT, 1, 9)
	hud_card.border_width_left = 3
	hud_card.border_width_top = 2
	hud_card.border_color = LINE.lerp(CYAN, 0.42)
	hud_card.shadow_color = Color(CYAN, 0.10)
	hud_card.shadow_size = 12
	_variation(th, "HudCard", "PanelContainer", hud_card)
	# Módulos del puente de mando. Cada superficie tiene una función visual
	# distinta para evitar que el HUD se lea como una fila de cajas genéricas.
	var identity_deck := sb(Color(Color("07111f"), 0.97), Color(CYAN, 0.48), CUT, 1, 8)
	identity_deck.border_width_left = 3
	identity_deck.border_width_bottom = 2
	identity_deck.shadow_color = Color(CYAN, 0.14)
	identity_deck.shadow_size = 12
	_variation(th, "IdentityDeck", "PanelContainer", identity_deck)
	var telemetry_deck := sb(Color(Color("050c16"), 0.90), Color(CYAN, 0.20), CUT_S, 1, 5)
	telemetry_deck.border_width_top = 2
	telemetry_deck.border_color = Color(CYAN, 0.30)
	_variation(th, "TelemetryDeck", "PanelContainer", telemetry_deck)
	var currency_deck := sb(Color(Color("0b1020"), 0.96), Color(PURPLE, 0.30), CUT, 1, 6)
	currency_deck.border_width_right = 3
	currency_deck.border_width_bottom = 2
	currency_deck.shadow_color = Color(PURPLE, 0.12)
	currency_deck.shadow_size = 10
	_variation(th, "CurrencyDeck", "PanelContainer", currency_deck)
	var objective_deck := sb(Color(Color("050d18"), 0.94), Color(CYAN, 0.34), CUT, 1, 10)
	objective_deck.border_width_left = 4
	objective_deck.border_width_top = 2
	objective_deck.shadow_color = Color(CYAN, 0.13)
	objective_deck.shadow_size = 16
	_variation(th, "ObjectiveDeck", "PanelContainer", objective_deck)
	var dock_group := sb(Color(Color("07111e"), 0.96), Color(CYAN, 0.20), CUT_S, 1, 4)
	dock_group.border_width_top = 2
	dock_group.content_margin_left = 4
	dock_group.content_margin_right = 4
	_variation(th, "DockGroup", "PanelContainer", dock_group)
	var bar := sb(Color(Color("040a13"), 0.94), Color.TRANSPARENT, 0, 0, 7)
	bar.border_width_bottom = 2
	bar.border_color = Color(CYAN, 0.34)
	bar.set_corner_radius_all(0)
	_variation(th, "TopBar", "PanelContainer", bar)
	var dock := sb(Color(Color("050d19"), 0.94), Color(CYAN, 0.38), CUT, 1, 5)
	dock.border_width_top = 2
	dock.border_width_left = 2
	dock.content_margin_left = 6
	dock.content_margin_right = 6
	dock.shadow_color = Color(CYAN, 0.16)
	dock.shadow_size = 18
	_variation(th, "Dock", "PanelContainer", dock)
	_variation(th, "Clear", "PanelContainer", StyleBoxEmpty.new())
	_variation(th, "Dim", "PanelContainer", sb(Color(0.0, 0.01, 0.04, 0.74), Color.TRANSPARENT, 0, 0, 0))

	# Botones: rellenos = acción dominante (cian navega/confirma, dorado gasta,
	# mejora o reclama); tonales = secundarias o peligrosas.
	_button_style(th, "Button", Color(Color("10243a"), 0.94), Color(CYAN, 0.34), TEXT)
	_button_style(th, "PrimaryButton", Color("123f55"), CYAN_HI, CYAN_HI, ELECTRIC)
	_button_style(th, "GoldButton", Color("4b3512"), Color("ffe1a1"), Color("ffe7ae"), AMBER)
	_button_style(th, "DangerButton", Color("2c111a"), Color("7a2b3c"), RED)
	_button_style(th, "GreenButton", Color("0e2a22"), Color("2c6b52"), GREEN)
	_button_style(th, "GhostButton", Color(GLASS, 0.62), Color(CYAN, 0.20), TEXT_DIM)
	_button_style(th, "TabButton", Color(Color("071522"), 0.92), Color(CYAN, 0.28), TEXT_DIM)
	_button_style(th, "CommandButton", Color(Color("091726"), 0.96), Color(CYAN, 0.22), TEXT_DIM)
	_button_style(th, "FeatureButton", Color(Color("07111d"), 0.93), Color(CYAN, 0.18), TEXT)
	_nav_button_style(th)
	_tab_active_style(th)
	for v: String in ["PrimaryButton", "GoldButton", "DangerButton", "GreenButton", "GhostButton", "TabButton", "CommandButton", "FeatureButton", "TabActive", "NavButton"]:
		th.set_type_variation(v, "Button")
	th.set_font("font", "Button", font("game"))
	th.set_font_size("font_size", "Button", 19)
	th.set_constant("h_separation", "Button", 8)
	th.set_constant("icon_max_width", "Button", 30)

	# Entradas
	th.set_stylebox("normal", "LineEdit", sb(Color("070f1c"), BORDER, CUT_S, 2, 10))
	th.set_stylebox("focus", "LineEdit", sb(Color("070f1c"), CYAN, CUT_S, 2, 10))
	th.set_color("font_color", "LineEdit", TEXT)
	th.set_color("font_placeholder_color", "LineEdit", TEXT_MUTED)
	th.set_color("caret_color", "LineEdit", CYAN)
	th.set_color("selection_color", "LineEdit", Color(ELECTRIC, 0.45))
	th.set_font_size("font_size", "LineEdit", 20)
	th.set_stylebox("normal", "TextEdit", sb(Color("070f1c"), BORDER, CUT_S, 1, 8))
	th.set_stylebox("focus", "TextEdit", sb(Color("070f1c"), CYAN, CUT_S, 1, 8))

	# Barras de progreso: fondo hundido y relleno con chaflán.
	th.set_stylebox("background", "ProgressBar", sb(Color("060c17"), LINE, 3, 1, 0))
	th.set_stylebox("fill", "ProgressBar", sb(CYAN, Color.TRANSPARENT, 3, 0, 0))
	th.set_color("font_color", "ProgressBar", Color.WHITE)
	th.set_font_size("font_size", "ProgressBar", 13)

	# Slider táctil
	var slider_bg := sb(Color("060c17"), LINE, 3, 1, 0)
	slider_bg.content_margin_top = 5
	slider_bg.content_margin_bottom = 5
	th.set_stylebox("slider", "HSlider", slider_bg)
	th.set_stylebox("grabber_area", "HSlider", sb(CYAN_DIM, Color.TRANSPARENT, 3, 0, 0))
	th.set_stylebox("grabber_area_highlight", "HSlider", sb(CYAN, Color.TRANSPARENT, 3, 0, 0))
	th.set_icon("grabber", "HSlider", _circle_tex(26, Color.WHITE, CYAN))
	th.set_icon("grabber_highlight", "HSlider", _circle_tex(28, Color.WHITE, CYAN))

	# Scroll fino
	var sbar := sb(Color(1, 1, 1, 0.04), Color.TRANSPARENT, 2, 0, 0)
	var sgrab := sb(Color(CYAN, 0.35), Color.TRANSPARENT, 2, 0, 0)
	for t: String in ["VScrollBar", "HScrollBar"]:
		th.set_stylebox("scroll", t, sbar)
		th.set_stylebox("grabber", t, sgrab)
		th.set_stylebox("grabber_highlight", t, sb(Color(CYAN, 0.6), Color.TRANSPARENT, 2, 0, 0))
		th.set_stylebox("grabber_pressed", t, sb(CYAN, Color.TRANSPARENT, 2, 0, 0))

	var tip := sb(Color("08101e"), Color(CYAN, 0.45), CUT_S, 1, 8)
	th.set_stylebox("panel", "TooltipPanel", tip)
	th.set_color("font_color", "TooltipLabel", TEXT)
	th.set_font_size("font_size", "TooltipLabel", 15)
	th.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	th.set_color("default_color", "RichTextLabel", TEXT)
	return th


static func _variation(th: Theme, name: String, base: String, style: StyleBox) -> void:
	th.set_type_variation(name, base)
	th.set_stylebox("panel", name, style)


## Estilos de un botón. `press` es el color del estado presionado en los
## botones rellenos (si no se da, se oscurece el fondo). Presionado: el
## contenido baja 2 px (sensación física) sin mover el botón.
static func _button_style(th: Theme, type: String, bg: Color, border: Color, fg: Color, press: Color = Color.TRANSPARENT) -> void:
	var filled: bool = type in ["PrimaryButton", "GoldButton"]
	var normal := sb(bg, border, CUT_S, 1, 8)
	normal.border_width_left = 2
	normal.border_width_bottom = 3
	normal.border_color = border
	normal.shadow_color = Color(border, 0.10)
	normal.shadow_size = 6
	var hover: StyleBoxFlat
	var pressed: StyleBoxFlat
	if filled:
		hover = sb(bg.lightened(0.14), border.lightened(0.2), CUT_S, 1, 8)
		hover.border_width_bottom = 2
		hover.border_width_left = 2
		hover.shadow_color = Color(border, 0.32)
		hover.shadow_size = 12
		var pc: Color = press if press.a > 0.0 else bg.darkened(0.2)
		pressed = sb(bg.lerp(pc, 0.45), border, CUT_S, 1, 8)
	else:
		var accent: Color = fg if fg != TEXT and fg != TEXT_DIM else CYAN
		hover = sb(bg.lerp(accent, 0.1), border.lerp(accent, 0.6), CUT_S, 1, 8)
		hover.border_width_bottom = 2
		hover.border_width_left = 2
		pressed = sb(bg.lerp(accent, 0.2), accent, CUT_S, 1, 8)
	pressed.border_width_left = 2
	pressed.border_width_bottom = 3
	pressed.content_margin_top += 2
	pressed.content_margin_bottom -= 2
	th.set_stylebox("normal", type, normal)
	th.set_stylebox("hover", type, hover)
	th.set_stylebox("pressed", type, pressed)
	th.set_stylebox("hover_pressed", type, pressed)
	var dis := sb(Color("0a111d"), Color("1a2638"), CUT_S, 1, 8)
	th.set_stylebox("disabled", type, dis)
	th.set_stylebox("focus", type, sb(Color.TRANSPARENT, CYAN, CUT_S, 2, 0))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		th.set_color(state, type, fg)
	th.set_color("font_disabled_color", type, TEXT_MUTED)
	th.set_constant("outline_size", type, 0)
	for state: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		th.set_color(state, type, fg)
	th.set_color("icon_disabled_color", type, TEXT_MUTED)


## Pestaña o elemento seleccionado: placa azul con borde y base cian. No es
## un botón de acción (no usa relleno), así no compite con el botón principal
## y el texto de las fichas con varias líneas sigue siendo legible.
static func _tab_active_style(th: Theme) -> void:
	var t: String = "TabActive"
	var n := sb(Color("0b2b42"), CYAN, CUT_S, 1, 8)
	n.border_width_bottom = 3
	n.border_width_left = 2
	n.shadow_color = Color(CYAN, 0.18)
	n.shadow_size = 10
	var h := sb(Color("133657"), CYAN, CUT_S, 1, 8)
	h.border_width_bottom = 3
	var p := sb(Color("0c2238"), CYAN, CUT_S, 1, 8)
	p.border_width_bottom = 3
	p.content_margin_top += 2
	p.content_margin_bottom -= 2
	th.set_stylebox("normal", t, n)
	th.set_stylebox("hover", t, h)
	th.set_stylebox("pressed", t, p)
	th.set_stylebox("hover_pressed", t, p)
	th.set_stylebox("disabled", t, n)
	th.set_stylebox("focus", t, StyleBoxEmpty.new())
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		th.set_color(state, t, TEXT)
	for state: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		th.set_color(state, t, CYAN)


## Botón de la barra de navegación y de los accesos: sin caja en reposo (la
## barra ya es la caja), resaltado cian al pasar y al pulsar.
static func _nav_button_style(th: Theme) -> void:
	var t: String = "NavButton"
	var normal := StyleBoxEmpty.new()
	normal.content_margin_left = 6
	normal.content_margin_right = 6
	var hover := sb(Color(CYAN, 0.10), Color.TRANSPARENT, CUT_S, 0, 6)
	hover.border_width_bottom = 3
	hover.border_color = Color(CYAN, 0.7)
	hover.shadow_color = Color(CYAN, 0.16)
	hover.shadow_size = 10
	var pressed := sb(Color(CYAN, 0.20), Color.TRANSPARENT, CUT_S, 0, 6)
	pressed.border_width_bottom = 3
	pressed.border_color = CYAN
	th.set_stylebox("normal", t, normal)
	th.set_stylebox("hover", t, hover)
	th.set_stylebox("pressed", t, pressed)
	th.set_stylebox("hover_pressed", t, pressed)
	th.set_stylebox("disabled", t, normal)
	th.set_stylebox("focus", t, StyleBoxEmpty.new())
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		th.set_color(state, t, TEXT_DIM)


static func _circle_tex(size: int, fill: Color, ring: Color) -> Texture2D:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size / 2.0, size / 2.0)
	for y: int in range(size):
		for x: int in range(size):
			var d: float = Vector2(x + 0.5, y + 0.5).distance_to(c)
			var r: float = size / 2.0 - 1.0
			if d <= r - 3.0:
				img.set_pixel(x, y, fill)
			elif d <= r:
				img.set_pixel(x, y, ring)
			elif d <= r + 1.0:
				img.set_pixel(x, y, Color(ring, r + 1.0 - d))
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- constructores

static func label(text: String, size: int = 18, color: Color = TEXT, kind: String = "regular") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", maxi(size, MIN_FONT))
	l.add_theme_color_override("font_color", color)
	if kind != "regular":
		l.add_theme_font_override("font", font(kind))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func title(text: String, size: int = 24, color: Color = TEXT) -> Label:
	var l := label(text, size + 2, color, "game")
	return l


static func wrap(l: Label, min_width: float = 0.0) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if min_width > 0.0:
		l.custom_minimum_size.x = min_width
	return l


static func outline(l: Label, size: int = 4) -> Label:
	l.add_theme_constant_override("outline_size", size)
	l.add_theme_color_override("font_outline_color", Color(0.01, 0.02, 0.06, 0.9))
	return l


static func icon(name: String, size: float = 24.0, tint: Color = Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = icon_tex(name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(size, size)
	t.modulate = tint
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func image(texture: Texture2D, size: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = texture
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func button(text: String, variation: String = "", icon_name: String = "", min_size: Vector2 = Vector2(0, 52)) -> Button:
	var b := Button.new()
	b.text = text
	if not variation.is_empty():
		b.theme_type_variation = variation
	if not icon_name.is_empty():
		b.icon = icon_tex(icon_name)
		b.expand_icon = false
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.pressed.connect(_click_sound)
	Motion.press(b)
	return b


## Da el sonido y la respuesta de pulsación a un botón creado a mano (Button.new()).
static func click(b: BaseButton) -> void:
	b.pressed.connect(_click_sound)
	Motion.press(b)


static func icon_button(icon_name: String, size: float = 52.0, variation: String = "GhostButton") -> Button:
	var b := Button.new()
	b.theme_type_variation = variation
	b.icon = icon_tex(icon_name)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.expand_icon = true
	b.custom_minimum_size = Vector2(size, size)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_constant_override("icon_max_width", int(size * 0.55))
	b.pressed.connect(_click_sound)
	Motion.press(b)
	return b


static func _click_sound() -> void:
	Sfx.play("click")


static func hbox(sep: int = 8, align: int = BoxContainer.ALIGNMENT_BEGIN) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.alignment = align
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


static func vbox(sep: int = 8, align: int = BoxContainer.ALIGNMENT_BEGIN) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.alignment = align
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


static func flow(hsep: int = 10, vsep: int = 6) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", hsep)
	f.add_theme_constant_override("v_separation", vsep)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return f


static func panel(variation: String = "", child: Control = null) -> PanelContainer:
	var p := PanelContainer.new()
	if not variation.is_empty():
		p.theme_type_variation = variation
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	if child != null:
		p.add_child(child)
	return p


static func spacer(expand: bool = true, min_size: Vector2 = Vector2.ZERO) -> Control:
	var c := Control.new()
	c.custom_minimum_size = min_size
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func expand(c: Control, h: bool = true, v: bool = false) -> Control:
	if h:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if v:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func progress(value: float, max_value: float, color: Color = CYAN, height: float = 12.0, show_pct: bool = false) -> ProgressBar:
	var p := ProgressBar.new()
	p.max_value = max_value
	p.value = value
	p.show_percentage = show_pct
	p.custom_minimum_size = Vector2(0, height)
	p.add_theme_stylebox_override("fill", sb(color, Color.TRANSPARENT, 3, 0, 0))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func amount_chip(res_id: String, amount: int, size: int = 18, color: Color = TEXT) -> HBoxContainer:
	var h := hbox(4)
	h.add_child(icon(res_icon_name(res_id), size + 6))
	h.add_child(label(U.fmt_num(amount), size, color, "semibold"))
	return h


## Fila de costo; resalta en rojo lo que falta.
static func cost_row(cost: Dictionary, factor: float = 1.0, size: int = 17) -> HFlowContainer:
	var f := flow(14, 6)
	for k: String in cost:
		var need: int = int(ceil(float(cost[k]) * factor))
		var have: int = GameClient.res(k)
		var col: Color = TEXT if have >= need else RED
		f.add_child(amount_chip(k, need, size, col))
	return f


static func reward_row(reward: Dictionary, size: int = 17) -> HFlowContainer:
	var f := flow(14, 6)
	for k: String in reward:
		var h := hbox(4)
		h.add_child(icon(res_icon_name(k), size + 8))
		var counted: bool = Catalog.items_by_id.has(k) or Catalog.materials_by_id.has(k)
		var txt: String = ("×%d" % int(reward[k])) if counted else "+" + U.fmt_num(int(reward[k]))
		var lbl := label(txt, size, GREEN if not counted else GOLD, "semibold")
		if Catalog.materials_by_id.has(k):
			h.tooltip_text = Catalog.res_name(k)
		h.add_child(lbl)
		f.add_child(h)
	return f


static func troop_chip(key: String, qty: int, size: int = 30, color: Color = TEXT) -> HBoxContainer:
	var h := hbox(4)
	h.add_child(icon(troop_icon_name(key), size))
	var v := vbox(0)
	v.add_child(label(U.fmt_int(qty), 16, color, "bold"))
	v.add_child(label(Catalog.troop_name(key), 12, TEXT_DIM))
	h.add_child(v)
	return h


static func separator(color: Color = LINE) -> ColorRect:
	var c := ColorRect.new()
	c.color = color
	c.custom_minimum_size = Vector2(0, 1)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func full_rect(c: Control) -> Control:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_left = 0
	c.offset_top = 0
	c.offset_right = 0
	c.offset_bottom = 0
	return c


static func badge(text: String, color: Color = RED) -> PanelContainer:
	var p := PanelContainer.new()
	var s := sb(color, Color("060b14"), 3, 2, 1)
	s.content_margin_left = 6
	s.content_margin_right = 6
	p.add_theme_stylebox_override("panel", s)
	var l := label(text, 13, Color.WHITE, "bold")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func clear(c: Node) -> void:
	for ch: Node in c.get_children():
		ch.queue_free()
