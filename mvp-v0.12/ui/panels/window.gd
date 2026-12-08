extends PanelContainer
## Ventana modal base: barra de título con ícono, título y botón de cierre.
## Los paneles concretos heredan y llenan `body` en `build()`.

const UI = preload("res://ui/ui.gd")
const U = preload("res://shared/util.gd")

signal closed

var game: Node
var body: VBoxContainer
var header: HBoxContainer
var title_label: Label
var args: Dictionary = {}
var desired_size: Vector2 = Vector2(1000, 600)
var _refresh_accum: float = 0.0
var live_refresh: float = 0.0   # >0: reconstruye cada N s mientras está abierta


func open(game_node: Node, p_args: Dictionary = {}) -> void:
	game = game_node
	args = p_args
	theme_type_variation = "GameWindow"
	var root := UI.vbox(12)
	add_child(root)
	# Banda de título: icono en placa, título técnico (Orbitron) y cierre.
	var band := UI.panel("WindowHeader")
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(band)
	header = UI.hbox(12)
	band.add_child(header)
	var icon_name: String = window_icon()
	if not icon_name.is_empty():
		var plate := PanelContainer.new()
		var ps := UI.sb(Color(UI.CYAN, 0.1), Color(UI.CYAN, 0.45), UI.CUT_S, 1, 4)
		plate.add_theme_stylebox_override("panel", ps)
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		plate.add_child(UI.icon(icon_name, 28, UI.CYAN))
		header.add_child(plate)
	title_label = UI.label(window_title(), 21, UI.TEXT, "title")
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.clip_text = true
	header.add_child(title_label)
	extra_header(header)
	var close := UI.icon_button("ui_close", 44, "GhostButton")
	close.pressed.connect(close_window)
	header.add_child(close)
	body = UI.vbox(10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	GameClient.player_updated.connect(_on_player_updated)
	build()


## Detalles técnicos de la ventana, dibujados una sola vez (sin nodos extra):
## dos marcas en las esquinas cortadas y una línea de luz sobre el título.
func _draw() -> void:
	var s: Vector2 = size
	var c: Color = Color(UI.CYAN, 0.85)
	var cut: float = 14.0
	# Esquina superior izquierda: el corte diagonal resaltado.
	draw_line(Vector2(0, cut + 10), Vector2(0, cut), c, 2.0)
	draw_line(Vector2(0, cut), Vector2(cut, 0), c, 2.0)
	draw_line(Vector2(cut, 0), Vector2(cut + 64, 0), c, 2.0)
	draw_line(Vector2(cut + 72, 0), Vector2(s.x * 0.38, 0), Color(UI.CYAN, 0.18), 1.0)
	# Carril tÃ©cnico lateral: sugiere una consola, sin textura ni shader global.
	draw_line(Vector2(8, 58), Vector2(8, s.y - 54), Color(UI.CYAN, 0.12), 1.0)
	for y: float in [82.0, 96.0, 110.0]:
		draw_line(Vector2(8, y), Vector2(14, y), Color(UI.CYAN, 0.48), 1.0)
	# Esquina inferior derecha.
	var b := Color(UI.CYAN, 0.5)
	draw_line(Vector2(s.x, s.y - cut - 10), Vector2(s.x, s.y - cut), b, 2.0)
	draw_line(Vector2(s.x, s.y - cut), Vector2(s.x - cut, s.y), b, 2.0)
	draw_line(Vector2(s.x - cut, s.y), Vector2(s.x - cut - 40, s.y), b, 2.0)
	draw_line(Vector2(s.x - cut - 48, s.y), Vector2(s.x * 0.68, s.y), Color(UI.CYAN, 0.14), 1.0)
	# Microindicadores de estado visuales; no dependen del color para informar.
	for i: int in range(4):
		var x: float = s.x - 74.0 - i * 12.0
		draw_rect(Rect2(x, 12, 7, 2), Color(UI.CYAN, 0.72 - i * 0.12))


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func window_title() -> String:
	return ""


func window_icon() -> String:
	return ""


func extra_header(_h: HBoxContainer) -> void:
	pass


func build() -> void:
	pass


func rebuild() -> void:
	for c: Node in body.get_children():
		body.remove_child(c)
		c.queue_free()
	build()


## Se llama cuando llega un estado nuevo del jugador. Por defecto no reconstruye
## (evita parpadeos); los paneles que lo necesiten lo sobreescriben.
func on_player_updated() -> void:
	pass


func _on_player_updated() -> void:
	if is_inside_tree():
		on_player_updated()


func _process(delta: float) -> void:
	if live_refresh > 0.0:
		_refresh_accum += delta
		if _refresh_accum >= live_refresh:
			_refresh_accum = 0.0
			tick()


func tick() -> void:
	pass


func close_window() -> void:
	closed.emit()


func scroll_body(content: Control) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(content)
	return sc


func send(action: String, params: Dictionary = {}, on_ok: Callable = Callable()) -> void:
	GameClient.intent(action, params, func(ok: bool, payload: Dictionary) -> void:
		if not ok:
			game.toast(str(payload.get("message", U.t("Acción rechazada"))), "error")
		elif on_ok.is_valid():
			on_ok.call(payload))
