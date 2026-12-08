extends Control
## Minimapa del sistema: Portal, gigantes gaseosos, tu nave, tus flotas y la vista.

const U = preload("res://shared/util.gd")
const UI = preload("res://ui/ui.gd")

signal jump_to(tile: Vector2)

var view_center: Vector2 = Vector2(300, 300)
var view_extent: Vector2 = Vector2(40, 22)
var _sweep: float = -PI * 0.5


func _ready() -> void:
	custom_minimum_size = Vector2(170, 170)
	mouse_filter = Control.MOUSE_FILTER_STOP


## El minimapa cambia despacio: redibujar 5 veces por segundo basta y ahorra batería.
const REDRAW_EVERY: float = 0.2
var _acc: float = 0.0


func _process(d: float) -> void:
	if not is_visible_in_tree():
		return
	if UI.Motion.enabled():
		_sweep = fmod(_sweep + d * 0.72, TAU)
	_acc += d
	if _acc >= REDRAW_EVERY:
		_acc = 0.0
		queue_redraw()


func _to_local(tile: Vector2) -> Vector2:
	return tile / float(GameClient.map_size) * size


## Igual que _to_local, pero sin salirse del disco (las esquinas del mapa quedan en el borde).
func _to_disc(tile: Vector2) -> Vector2:
	var c: Vector2 = size / 2.0
	var r: float = minf(size.x, size.y) / 2.0 - 4.0
	var off: Vector2 = _to_local(tile) - c
	return c + off.limit_length(r)


func _draw() -> void:
	var c: Vector2 = size / 2.0
	var r: float = minf(size.x, size.y) / 2.0
	draw_circle(c, r, Color(Color("030b14"), 0.97))
	draw_circle(c, r * 0.92, Color(UI.CYAN, 0.018))
	draw_arc(c, r - 1.0, 0, TAU, 96, Color(UI.CYAN, 0.72), 2.0, true)
	draw_arc(c, r - 5.0, -2.85, -1.72, 32, UI.CYAN, 3.0, true)
	draw_arc(c, r - 5.0, 0.28, 1.08, 24, Color(UI.PURPLE, 0.78), 2.0, true)
	for ring: float in [0.30, 0.57, 0.82]:
		draw_arc(c, r * ring, 0, TAU, 48, Color(UI.CYAN, 0.19), 1.0, true)
	for i: int in range(36):
		var dir := Vector2.from_angle(float(i) / 36.0 * TAU)
		var tick: float = 8.0 if i % 9 == 0 else 4.0
		draw_line(c + dir * (r - tick), c + dir * (r - 2.0), Color(UI.CYAN, 0.42), 1.0, true)
	for dir: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
		draw_line(c - dir * (r - 12.0), c + dir * (r - 12.0), Color(UI.CYAN, 0.13))
	# Barrido hologrÃ¡fico: se detiene con Animaciones reducidas.
	var sweep_dir := Vector2.from_angle(_sweep)
	draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(_sweep - 0.22) * (r - 8.0), c + sweep_dir * (r - 8.0)]), Color(UI.CYAN, 0.055))
	draw_line(c, c + sweep_dir * (r - 8.0), Color(UI.CYAN, 0.48), 1.5, true)
	draw_circle(c, 3.0, UI.CYAN)
	for t: Dictionary in GameClient.terrain:
		var p: Vector2 = _to_local(U.v2(t["pos"]))
		var rr: float = maxf(2.0, float(t["radius"]) / GameClient.map_size * size.x)
		var col: Color = Color("b388ff") if t["kind"] == "portal" else Color(str(t.get("color", "#8888ff")))
		draw_circle(p, rr, Color(col, 0.8))
	for id: String in GameClient.entities:
		var e: Dictionary = GameClient.entities[id]
		if e.get("kind", "") == "fleet" and str(e.get("owner", "")) == GameClient.player_id:
			draw_circle(_to_disc(GameClient.entity_position(e)), 2.5, UI.CYAN)
		elif e.get("kind", "") == "fleet" and str(e.get("target_kind", "")) == "base" and str(e.get("mission", "")) == "attack":
			draw_circle(_to_disc(GameClient.entity_position(e)), 3.0, UI.RED)
	var own: Vector2 = _to_disc(GameClient.base_pos())
	draw_circle(own, 8.0, Color(UI.CYAN, 0.16))
	draw_arc(own, 7.0, 0, TAU, 18, UI.CYAN, 1.5, true)
	draw_circle(own, 3.0, UI.CYAN_HI)
	var vr := Rect2(_to_local(view_center - view_extent), _to_local(view_extent * 2.0))
	draw_rect(vr, Color(UI.CYAN, 0.14))
	draw_rect(vr, UI.CYAN, false, 1.0)


func _gui_input(event: InputEvent) -> void:
	var pos: Vector2 = Vector2(-1, -1)
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pos = (event as InputEventMouseButton).position
	elif event is InputEventMouseMotion and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		pos = (event as InputEventMouseMotion).position
	if pos.x >= 0:
		jump_to.emit(pos / size * float(GameClient.map_size))
		accept_event()
