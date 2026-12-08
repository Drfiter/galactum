extends Control

const U = preload("res://shared/util.gd")
## Pantalla de título: identidad del comandante y modo de juego
## (servidor embebido para jugar sin red / SSS dedicado por WebSocket).

const UI = preload("res://ui/ui.gd")
const BG_SHADER = preload("res://assets/shaders/space_bg.gdshader")
const BRIDGE_BG = preload("res://assets/art/title_bridge_2026.png")
const AVATARS: Array = ["p01", "p05", "p03", "p06", "p09", "p13", "p21", "p27", "p44", "p40"]
const SETTINGS_PATH: String = "user://settings.cfg"

var _bg_mat: ShaderMaterial
var _name: LineEdit
var _host: LineEdit
var _port: SpinBox
var _avatar: String = "p01"
var _avatar_btns: Dictionary = {}
var _remote_box: VBoxContainer
var _user: LineEdit
var _pass: LineEdit
var _status: Label
var _t: float = 0.0


func _ready() -> void:
	UI.apply_global_theme()
	UI.Sfx.start_music()
	UI.full_rect(self)
	var bg := ColorRect.new()
	UI.full_rect(bg)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_mat = ShaderMaterial.new()
	_bg_mat.shader = BG_SHADER
	_bg_mat.set_shader_parameter("grid_alpha", 0.0)
	bg.material = _bg_mat
	add_child(bg)
	# Portada 0.12.10: el jugador entra desde un puente de mando real, no desde
	# un fondo espacial abstracto. La imagen no contiene texto ni controles.
	var bridge := TextureRect.new()
	UI.full_rect(bridge)
	bridge.texture = BRIDGE_BG
	bridge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bridge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bridge.modulate = Color(0.72, 0.82, 0.96, 0.78)
	bridge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bridge)
	var veil := ColorRect.new()
	UI.full_rect(veil)
	veil.color = Color(0.01, 0.025, 0.07, 0.38)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	var deco := Control.new()
	UI.full_rect(deco)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deco.draw.connect(func() -> void: _draw_deco(deco))
	add_child(deco)
	deco.resized.connect(deco.queue_redraw)

	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	_avatar = str(cfg.get_value("player", "avatar", "p01"))

	var scroll := ScrollContainer.new()
	UI.full_rect(scroll)
	scroll.offset_left = 24
	scroll.offset_right = -24
	scroll.offset_top = 72
	scroll.offset_bottom = -42
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var root := UI.hbox(36, BoxContainer.ALIGNMENT_CENTER)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(root)

	# Selector de idioma (inglés por defecto)
	var lang := UI.hbox(6)
	lang.anchor_left = 1.0
	lang.anchor_right = 1.0
	lang.offset_left = -330
	lang.offset_right = -16
	lang.offset_top = 14
	lang.alignment = BoxContainer.ALIGNMENT_END
	add_child(lang)
	lang.add_child(UI.icon("ui_language", 30, UI.CYAN))
	for loc: Array in preload("res://shared/i18n.gd").LOCALES:
		var lb := UI.button(str(loc[1]), "PrimaryButton" if preload("res://shared/i18n.gd").current() == loc[0] else "GhostButton", "", Vector2(130, 44))
		var code: String = loc[0]
		lb.pressed.connect(func() -> void:
			preload("res://shared/i18n.gd").set_locale(code)
			Catalog.reload()
			get_tree().reload_current_scene())
		lang.add_child(lb)

	var left := UI.vbox(8, BoxContainer.ALIGNMENT_CENTER)
	left.custom_minimum_size.x = 460
	root.add_child(left)
	left.add_child(UI.image(UI.icon_tex("logo_mark"), Vector2(98, 98)))
	var title := UI.label("GALACTUM", 58, UI.TEXT, "title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(title)
	var sub := UI.label(U.t("ESTRATEGIA ESPACIAL MASIVA"), 18, UI.CYAN, "semibold")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(sub)
	var uplink := UI.panel("Chip")
	uplink.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var uh := UI.hbox(8)
	uh.add_child(UI.icon("ui_sensors", 20, UI.GREEN))
	uh.add_child(UI.label(U.t("ENLACE TÁCTICO // SISTEMA LOCAL"), 13, UI.GREEN, "semibold"))
	uplink.add_child(uh)
	left.add_child(uplink)

	var card := UI.panel("")
	card.custom_minimum_size = Vector2(480, 0)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root.add_child(card)
	var v := UI.vbox(12)
	card.add_child(v)
	var access := UI.hbox(8)
	access.add_child(UI.label(U.t("ACCESO DE MANDO"), 19, UI.CYAN, "title"))
	access.add_child(UI.spacer())
	access.add_child(UI.label("UPLINK // 01", 13, UI.PURPLE, "semibold"))
	v.add_child(access)
	_name = LineEdit.new()
	_name.placeholder_text = U.t("Nombre del comandante")
	_name.max_length = 18
	_name.text = str(cfg.get_value("player", "name", U.t("Mateo")))
	_name.custom_minimum_size.y = 54
	v.add_child(_name)
	v.add_child(UI.label(U.t("Retrato"), 14, UI.TEXT_DIM))
	var av_row := GridContainer.new()
	av_row.columns = 5
	av_row.add_theme_constant_override("h_separation", 8)
	av_row.add_theme_constant_override("v_separation", 8)
	for a: String in AVATARS:
		var b := Button.new()
		UI.click(b)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 57)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_contents = true
		var img := UI.image(UI.portrait_tex(a), Vector2.ZERO)
		UI.full_rect(img)
		b.add_child(img)
		b.pressed.connect(func() -> void: _select_avatar(a))
		av_row.add_child(b)
		_avatar_btns[a] = b
	v.add_child(av_row)
	_select_avatar(_avatar)
	var play := UI.button(U.t("JUGAR"), "PrimaryButton", "ui_ship", Vector2(0, 58))
	play.add_theme_font_size_override("font_size", 24)
	play.pressed.connect(func() -> void: _play(false))
	v.add_child(play)
	var acc_btn := UI.button(U.t("JUGAR CON CUENTA"), "GhostButton", "ui_shield", Vector2(0, 56))
	acc_btn.name = "PlayWithAccount"
	acc_btn.add_theme_font_size_override("font_size", 22)
	acc_btn.pressed.connect(_open_account_demo)
	v.add_child(acc_btn)
	var row := UI.hbox(8)
	var fresh := UI.button(U.t("Nueva partida"), "GhostButton", "ui_plus", Vector2(0, 50))
	fresh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fresh.pressed.connect(_confirm_fresh)
	row.add_child(fresh)
	var online := UI.button(U.t("Servidor dedicado"), "GhostButton", "ui_sensors", Vector2(0, 50))
	online.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	online.pressed.connect(func() -> void: _remote_box.visible = not _remote_box.visible)
	row.add_child(online)
	v.add_child(row)
	_remote_box = UI.vbox(8)
	_remote_box.visible = false
	var rh := UI.hbox(8)
	_host = LineEdit.new()
	_host.text = str(cfg.get_value("net", "host", "127.0.0.1"))
	# Versión web (Docker + nginx): por defecto, el SSS del mismo sitio en /ws.
	if OS.has_feature("web"):
		_host.text = _same_origin_ws()
	_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host.custom_minimum_size.y = 48
	rh.add_child(_host)
	_port = SpinBox.new()
	_port.min_value = 1
	_port.max_value = 65535
	_port.value = int(cfg.get_value("net", "port", 9100))
	_port.custom_minimum_size = Vector2(130, 48)
	rh.add_child(_port)
	_remote_box.add_child(rh)
	var ah := UI.hbox(8)
	_user = LineEdit.new()
	_user.placeholder_text = U.t("Usuario")
	_user.text = str(cfg.get_value("net", "user", ""))
	_user.max_length = 18
	_user.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_user.custom_minimum_size.y = 48
	ah.add_child(_user)
	_pass = LineEdit.new()
	_pass.placeholder_text = U.t("Contraseña")
	_pass.secret = true
	_pass.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pass.custom_minimum_size.y = 48
	ah.add_child(_pass)
	_remote_box.add_child(ah)
	var bh := UI.hbox(8)
	var connect := UI.button(U.t("Entrar"), "Button", "ui_sensors", Vector2(0, 50))
	connect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	connect.pressed.connect(func() -> void: _play_account(false))
	bh.add_child(connect)
	var reg := UI.button(U.t("Crear cuenta"), "GhostButton", "ui_plus", Vector2(0, 50))
	reg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reg.pressed.connect(func() -> void: _play_account(true))
	bh.add_child(reg)
	_remote_box.add_child(bh)
	_remote_box.add_child(UI.wrap(UI.label(U.t("Cuenta obligatoria (JWT). Sin datos se reanuda tu última sesión."), 13, UI.TEXT_MUTED)))
	_remote_box.add_child(UI.wrap(UI.label(U.t("Inicia el servidor con Ejecutar_Servidor_Dedicado.bat (o godot --headless -- --server) y conecta varios clientes al mismo sistema."), 13, UI.TEXT_MUTED)))
	v.add_child(_remote_box)
	_status = UI.label("", 14, UI.GOLD)
	v.add_child(_status)
	var version: String = str(ProjectSettings.get_setting("application/config/version"))
	var foot := UI.label("v%s  ·  COMMAND BRIDGE BUILD  ·  Duoc UC 2026" % version, 13, UI.TEXT_MUTED)
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.offset_left = 24
	foot.offset_top = -30
	add_child(foot)


func _select_avatar(a: String) -> void:
	_avatar = a
	for k: String in _avatar_btns:
		var b: Button = _avatar_btns[k]
		var selected: bool = k == a
		var portrait := b.get_child(0) as TextureRect
		portrait.modulate = Color.WHITE if selected else Color("849aa6")
		portrait.offset_left = 4
		portrait.offset_right = -4
		portrait.offset_top = 4
		portrait.offset_bottom = -4
		b.add_theme_stylebox_override("normal", UI.sb(UI.BG, UI.CYAN if selected else UI.BORDER, 3, 1, 0))


func _process(delta: float) -> void:
	_t += delta
	_bg_mat.set_shader_parameter("cam_pos", Vector2(9600 + _t * 40.0, 9600 + sin(_t * 0.1) * 300.0))
	_bg_mat.set_shader_parameter("zoom", 0.6)
	_bg_mat.set_shader_parameter("screen_size", get_viewport_rect().size)


func _draw_deco(c: Control) -> void:
	var s: Vector2 = c.size
	c.draw_rect(Rect2(Vector2.ZERO, s), Color(UI.BG, 0.50))
	var center := Vector2(s.x * 0.30, s.y * 0.50)
	var radius: float = minf(s.x * 0.21, s.y * 0.39)
	for ratio: float in [0.78, 1.0, 1.24]:
		c.draw_arc(center, radius * ratio, 0, TAU, 128, Color(UI.CYAN, 0.13), 1.0, true)
	# RetÃ­cula central y segmentos de telemetrÃ­a: la marca se lee como un
	# instrumento del puente, no como un logotipo flotando sobre estrellas.
	c.draw_line(center - Vector2(radius * 1.05, 0), center - Vector2(radius * 0.48, 0), Color(UI.CYAN, 0.22), 1.0)
	c.draw_line(center + Vector2(radius * 0.48, 0), center + Vector2(radius * 1.05, 0), Color(UI.CYAN, 0.22), 1.0)
	c.draw_line(center - Vector2(0, radius * 1.05), center - Vector2(0, radius * 0.48), Color(UI.CYAN, 0.18), 1.0)
	c.draw_line(center + Vector2(0, radius * 0.48), center + Vector2(0, radius * 1.05), Color(UI.CYAN, 0.18), 1.0)
	for i: int in range(72):
		var dir := Vector2.from_angle(float(i) / 72.0 * TAU)
		var mark: float = 12.0 if i % 6 == 0 else 4.0
		c.draw_line(center + dir * radius, center + dir * (radius + mark), Color(UI.CYAN, 0.30), 1.0, true)
	c.draw_arc(center, radius * 1.24, -2.7, -1.65, 42, Color(UI.CYAN, 0.48), 2.0, true)
	c.draw_arc(center, radius * 1.24, 0.42, 1.30, 42, Color(UI.CYAN, 0.36), 2.0, true)
	c.draw_arc(center, radius * 1.08, -0.32, 0.28, 28, Color(UI.PURPLE, 0.52), 3.0, true)
	for i: int in range(5):
		var bx: float = 28.0 + i * 14.0
		c.draw_rect(Rect2(bx, 75, 8, 2), Color(UI.CYAN, 0.68 - i * 0.09))
	for y: float in [58.0, s.y - 39.0]:
		c.draw_line(Vector2(24, y), Vector2(s.x - 24, y), Color(UI.BORDER, 0.75))
		c.draw_line(Vector2(24, y), Vector2(116, y), Color(UI.CYAN, 0.64), 2.0)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	# Se carga primero para no borrar otras preferencias (idioma, audio).
	cfg.load(SETTINGS_PATH)
	cfg.set_value("player", "name", _name.text.strip_edges())
	cfg.set_value("player", "avatar", _avatar)
	cfg.set_value("net", "host", _host.text.strip_edges())
	cfg.set_value("net", "port", int(_port.value))
	if _user != null:
		cfg.set_value("net", "user", _user.text.strip_edges())
	cfg.save(SETTINGS_PATH)


## En el navegador, la URL WebSocket del mismo origen (nginx la reenvía al SSS).
func _same_origin_ws() -> String:
	var loc: Variant = JavaScriptBridge.eval("location.protocol + '//' + location.host", true)
	var origin: String = str(loc) if loc != null else "http://localhost:8080"
	return origin.replace("https://", "wss://").replace("http://", "ws://") + "/ws"


func _player_name() -> String:
	var n: String = _name.text.strip_edges()
	return n if not n.is_empty() else U.t("Comandante")


func _play(remote: bool, fresh: bool = false) -> void:
	_save_settings()
	if remote:
		GameClient.start_remote(_host.text.strip_edges(), int(_port.value), _player_name(), _avatar)
	else:
		_status.text = U.t("Generando el Sistema Solar…") if fresh else U.t("Cargando partida…")
		await get_tree().process_frame
		GameClient.start_local(_player_name(), _avatar, fresh)
	get_tree().change_scene_to_file("res://ui/game.tscn")


func _play_account(register: bool) -> void:
	var u: String = _user.text.strip_edges()
	var pw: String = _pass.text
	if register and (u.length() < 3 or pw.length() < 8):
		_status.text = U.t("Para crear la cuenta: usuario de 3 a 18 caracteres y contraseña de al menos 8.")
		return
	_save_settings()
	var acc: Dictionary = {}
	if not u.is_empty() and not pw.is_empty():
		acc = {"username": u, "password": pw, "register": register}
	_pass.text = ""
	GameClient.start_remote(_host.text.strip_edges(), int(_port.value), u if not u.is_empty() else _player_name(), _avatar, acc)
	get_tree().change_scene_to_file("res://ui/game.tscn")


## Demo de cuentas (registro, login y JWT) con el servidor embebido.
func _open_account_demo() -> void:
	_save_settings()
	var d: Control = preload("res://ui/account_demo.gd").new()
	d.avatar = _avatar
	d.default_user = _player_name()
	add_child(d)


func _confirm_fresh() -> void:
	if not FileAccess.file_exists("user://galactum_save.json"):
		_play(false, true)
		return
	_status.text = U.t("Pulsa de nuevo «Nueva partida» para borrar el progreso local.")
	if has_meta("fresh_armed"):
		_play(false, true)
	set_meta("fresh_armed", true)
