extends Control
## Interior de la Astronave en corte lateral: la nave se ve de costado, abierta
## como una maqueta, con 4 cubiertas de 6 salas unidas por un ascensor.
## Cada sala muestra su estado: en funcionamiento, en mejora (andamio, barra y
## tiempo), cerrada con persiana (por construir) o bloqueada por nivel del Puente.
## Los tripulantes activos y el Comandante caminan por las cubiertas y usan el
## ascensor. Es solo presentación: todo sale de GameClient y del catálogo.
##
## Expone la misma interfaz que la cubierta 3D (ship_deck_3d.gd) para que la
## partida pueda usar cualquiera de las dos.

const UI = preload("res://ui/ui.gd")
const U = preload("res://shared/util.gd")
const ShipDeck3D = preload("res://ui/base/ship_deck_3d.gd")

signal room_tapped(room_id: String)
signal bubble_tapped(room_id: String)
signal locked_tapped(info: Dictionary)

# ---------------------------------------------------------------- medidas (espacio de la nave)

const RW: float = 220.0        # ancho de una sala
const RH: float = 150.0        # alto de una sala
const SLAB: float = 14.0       # losa entre cubiertas
const FLOOR_H: float = 16.0    # suelo dentro de la sala
const ELEV_W: float = 84.0     # hueco del ascensor (a la izquierda)
const COLS: int = 6
const ROWS: int = 4
const TAP_SLOP: float = 16.0
const WALK_SPEED: float = 62.0
const RIDE_SPEED: float = 150.0

## Cubiertas de arriba abajo; a la izquierda las salas de la Fase 1, a la derecha
## las que se construyen después (así los pasillos quedan siempre conectados).
const LAYOUT: Array = [
	["bridge", "sensors", "fleet_hq", "perimeter", "cloak", "airlock"],
	["factory", "platform", "bank", "vault", "workshop", "foundry"],
	["hangar", "lab", "cantina", "crew", "armory", "containment"],
	["medbay", "cryo", "dock", "cargo_bay", "trade_port", "incubator"],
]

const CAT_COLORS: Dictionary = {
	"core": Color("2f6fd0"), "production": Color("d08a1f"), "military": Color("c0394f"),
	"defense": Color("1f9a92"), "crew": Color("8a52d6"), "economy": Color("3f9f52"),
}

var active: bool = false
var rooms: Dictionary = {}       # room_id -> RoomView
var _ship := Node2D.new()
var _hull: HullView
var _walkers_root := Node2D.new()
var _walkers: Dictionary = {}    # walker_id -> Walker
var _bounds: Rect2
var _t: float = 0.0
var _acc: float = 0.0
var _press_pos: Vector2 = Vector2.ZERO
var _pressing: bool = false
var _stars: PackedVector3Array = PackedVector3Array()


func _ready() -> void:
	UI.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i: int in range(140):
		_stars.append(Vector3(rng.randf(), rng.randf(), rng.randf_range(0.3, 1.0)))
	add_child(_ship)
	_hull = HullView.new()
	_hull.view = self
	_ship.add_child(_hull)
	var used: Dictionary = {}
	for row: int in range(ROWS):
		for col: int in range(COLS):
			var id: String = str(LAYOUT[row][col])
			if Catalog.room(id).is_empty():
				continue
			_add_room(id, col, row)
			used[id] = true
	# Salas nuevas del catálogo que no estén en el plano: al final de la última cubierta.
	var extra_col: int = COLS
	for id2: String in Catalog.room_order:
		if not used.has(id2):
			_add_room(id2, extra_col, ROWS - 1)
			extra_col += 1
	_ship.add_child(_walkers_root)
	_bounds = _hull.bounds()
	GameClient.player_updated.connect(_on_player)
	set_process(false)
	visible = false


func _add_room(id: String, col: int, row: int) -> void:
	var r := RoomView.new()
	r.view = self
	r.room_id = id
	r.col = col
	r.row = row
	r.position = room_origin(col, row)
	r.category = str(Catalog.room(id).get("category", "core"))
	r.short_name = ShipDeck3D._short_name(id)
	_ship.add_child(r)
	rooms[id] = r


func activate(on: bool) -> void:
	active = on
	visible = on
	set_process(on)
	if on:
		_on_player()


# ---------------------------------------------------------------- geometría

static func room_origin(col: int, row: int) -> Vector2:
	return Vector2(col * RW, row * (RH + SLAB))


static func deck_floor_y(row: int) -> float:
	return room_origin(0, row).y + RH - FLOOR_H


func _cols_used() -> int:
	var n: int = COLS
	for id: String in rooms:
		n = maxi(n, (rooms[id] as RoomView).col + 1)
	return n


## Hasta dónde se puede caminar en una cubierta: salas abiertas seguidas desde el ascensor.
func deck_reach_x(row: int) -> float:
	var reach: float = 0.0
	for col: int in range(_cols_used()):
		var found: RoomView = null
		for id: String in rooms:
			var rv: RoomView = rooms[id]
			if rv.row == row and rv.col == col:
				found = rv
				break
		if found == null or not found.walkable():
			break
		reach = (col + 1) * RW
	return reach


func fit_to(area: Rect2) -> void:
	if area.size.x <= 0.0 or area.size.y <= 0.0:
		return
	var s: float = minf(area.size.x / _bounds.size.x, area.size.y / _bounds.size.y)
	_ship.scale = Vector2.ONE * s
	var drawn: Vector2 = _bounds.size * s
	_ship.position = area.position + (area.size - drawn) / 2.0 - _bounds.position * s


func ship_to_screen(p: Vector2) -> Vector2:
	return _ship.transform * p


func building_screen_pos(room_id: String) -> Vector2:
	var rv: RoomView = rooms.get(room_id)
	if rv == null:
		return size / 2.0
	return ship_to_screen(rv.position + Vector2(RW * 0.5, RH * 0.35))


func labels_screen_rect() -> Rect2:
	var out: Rect2 = Rect2()
	var first: bool = true
	for id: String in rooms:
		var rv: RoomView = rooms[id]
		var r := Rect2(ship_to_screen(rv.position + Vector2(8, 6)), Vector2(RW - 16, 30) * _ship.scale.x)
		out = r if first else out.merge(r)
		first = false
	return out


func pop_bubble(room_id: String) -> void:
	var rv: RoomView = rooms.get(room_id)
	if rv != null:
		rv.bubble_pop = 1.0


# ---------------------------------------------------------------- estado

func _on_player() -> void:
	if GameClient.me.is_empty() or not active:
		return
	for id: String in rooms:
		(rooms[id] as RoomView).sync_state()
	_sync_walkers()


func _sync_walkers() -> void:
	var wanted: Dictionary = {}
	var me: Dictionary = GameClient.me
	wanted["commander"] = {"portrait": str(me.get("avatar", "p01")), "color": UI.CYAN}
	var crew: Dictionary = me.get("crew", {})
	var rar_colors: Dictionary = {}
	for r: Dictionary in Catalog.crew.get("rarities", []):
		rar_colors[str(r.get("id", ""))] = Color(str(r.get("color", "#9aa6c8")))
	var cat_crew: Dictionary = {}
	for c: Dictionary in Catalog.crew.get("crew", []):
		cat_crew[str(c.get("id", ""))] = c
	for cid: Variant in crew.get("active", []):
		var info: Dictionary = cat_crew.get(str(cid), {})
		wanted[str(cid)] = {"portrait": str(cid), "color": rar_colors.get(str(info.get("rarity", "common")), UI.TEXT_DIM)}
	for wid: String in _walkers.keys():
		if not wanted.has(wid):
			(_walkers[wid] as Node).queue_free()
			_walkers.erase(wid)
	var i: int = 0
	for wid2: String in wanted:
		if not _walkers.has(wid2):
			var w := Walker.new()
			w.view = self
			w.walker_id = wid2
			w.setup(str(wanted[wid2]["portrait"]), wanted[wid2]["color"], i)
			_walkers_root.add_child(w)
			_walkers[wid2] = w
		i += 1


func _process(delta: float) -> void:
	_t += delta
	_acc += delta
	queue_redraw()  # cielo estrellado
	_hull.queue_redraw()
	if _acc >= 0.1:
		_acc = 0.0
		for id: String in rooms:
			var rv: RoomView = rooms[id]
			rv.tick_state()
			rv.queue_redraw()
	for id2: String in rooms:
		(rooms[id2] as RoomView).animate(delta)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("050816"))
	# Estrellas que pasan: la nave avanza.
	for s: Vector3 in _stars:
		var x: float = fposmod(s.x * size.x - _t * 18.0 * s.z, size.x)
		var y: float = s.y * size.y
		draw_rect(Rect2(x, y, 1.5 + s.z, 1.5 + s.z), Color(0.7, 0.8, 1.0, 0.25 + 0.6 * s.z * (0.75 + 0.25 * sin(_t * 2.0 + s.x * 40.0))))


# ---------------------------------------------------------------- toques

func _gui_input(event: InputEvent) -> void:
	var pos: Vector2
	var pressed: bool
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pos = (event as InputEventMouseButton).position
		pressed = (event as InputEventMouseButton).pressed
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).index == 0:
		pos = (event as InputEventScreenTouch).position
		pressed = (event as InputEventScreenTouch).pressed
	else:
		return
	if pressed:
		_pressing = true
		_press_pos = pos
		return
	if _pressing and pos.distance_to(_press_pos) <= TAP_SLOP:
		_tap(pos)
	_pressing = false
	accept_event()


func _tap(screen: Vector2) -> void:
	var p: Vector2 = _ship.transform.affine_inverse() * screen
	# Las burbujas de producción tienen prioridad.
	for id: String in rooms:
		var rv: RoomView = rooms[id]
		if rv.bubble_visible() and p.distance_to(rv.position + rv.bubble_pos()) < 46.0:
			bubble_tapped.emit(id)
			return
	for id2: String in rooms:
		var rv2: RoomView = rooms[id2]
		if Rect2(rv2.position, Vector2(RW, RH)).has_point(p):
			UI.Sfx.play("click")
			rv2.press = 1.0
			room_tapped.emit(id2)
			return


# ================================================================ casco

class HullView extends Node2D:
	var view  # la vista lateral (sin tipo: se llama a sus métodos propios)

	func bounds() -> Rect2:
		var hr: Rect2 = hull_rect()
		return Rect2(hr.position + Vector2(-110, -40), hr.size + Vector2(110 + 150, 80))

	func hull_rect() -> Rect2:
		var w: float = view._cols_used() * RW
		var h: float = ROWS * RH + (ROWS - 1) * SLAB
		return Rect2(-ELEV_W - 26, -26, w + ELEV_W + 52, h + 52)

	func _draw() -> void:
		var t: float = view._t
		var hr: Rect2 = hull_rect()
		var steel := Color("1a2342")
		var edge := Color("3fd0ff")
		# Motores (izquierda) con llama.
		for k: int in range(3):
			var cy: float = hr.position.y + hr.size.y * (0.22 + 0.28 * k)
			var noz := PackedVector2Array([Vector2(hr.position.x + 4, cy - 34), Vector2(hr.position.x - 46, cy - 26), Vector2(hr.position.x - 46, cy + 26), Vector2(hr.position.x + 4, cy + 34)])
			draw_colored_polygon(noz, Color("2a355e"))
			draw_polyline(noz, Color(edge, 0.5), 2.0)
			var fl: float = 44.0 + sin(t * 23.0 + k * 1.7) * 8.0 + sin(t * 37.0 + k) * 5.0
			draw_colored_polygon(PackedVector2Array([Vector2(hr.position.x - 46, cy - 20), Vector2(hr.position.x - 46 - fl, cy), Vector2(hr.position.x - 46, cy + 20)]), Color(0.35, 0.8, 1.0, 0.55))
			draw_colored_polygon(PackedVector2Array([Vector2(hr.position.x - 46, cy - 10), Vector2(hr.position.x - 46 - fl * 0.55, cy), Vector2(hr.position.x - 46, cy + 10)]), Color(0.9, 0.97, 1.0, 0.85))
		# Proa (derecha) con cabina.
		var nose := PackedVector2Array([Vector2(hr.end.x - 2, hr.position.y + 6), Vector2(hr.end.x + 70, hr.position.y + hr.size.y * 0.22), Vector2(hr.end.x + 140, hr.position.y + hr.size.y * 0.5), Vector2(hr.end.x + 70, hr.end.y - hr.size.y * 0.22), Vector2(hr.end.x - 2, hr.end.y - 6)])
		draw_colored_polygon(nose, steel)
		draw_polyline(nose, Color(edge, 0.7), 3.0)
		draw_colored_polygon(PackedVector2Array([Vector2(hr.end.x + 40, hr.position.y + hr.size.y * 0.36), Vector2(hr.end.x + 104, hr.position.y + hr.size.y * 0.47), Vector2(hr.end.x + 40, hr.position.y + hr.size.y * 0.47)]), Color(0.35, 0.85, 1.0, 0.55))
		# Aletas.
		draw_colored_polygon(PackedVector2Array([Vector2(hr.position.x + 40, hr.position.y), Vector2(hr.position.x + 110, hr.position.y - 34), Vector2(hr.position.x + 250, hr.position.y - 34), Vector2(hr.position.x + 300, hr.position.y)]), Color("222d52"))
		draw_colored_polygon(PackedVector2Array([Vector2(hr.position.x + 40, hr.end.y), Vector2(hr.position.x + 110, hr.end.y + 34), Vector2(hr.position.x + 250, hr.end.y + 34), Vector2(hr.position.x + 300, hr.end.y)]), Color("222d52"))
		# Casco principal.
		draw_rect(hr, steel)
		draw_rect(hr, Color(edge, 0.8), false, 3.0)
		draw_rect(hr.grow(-8), Color(edge, 0.18), false, 1.5)
		# Remaches del casco.
		var x: float = hr.position.x + 20
		while x < hr.end.x - 10:
			draw_circle(Vector2(x, hr.position.y + 13), 2.2, Color(edge, 0.35))
			draw_circle(Vector2(x, hr.end.y - 13), 2.2, Color(edge, 0.35))
			x += 40.0
		# Hueco del ascensor.
		var h: float = ROWS * RH + (ROWS - 1) * SLAB
		var shaft := Rect2(-ELEV_W, 0, ELEV_W, h)
		draw_rect(shaft, Color("0b1024"))
		for i: int in range(1, 4):
			draw_line(Vector2(shaft.position.x + shaft.size.x * i / 4.0, 0), Vector2(shaft.position.x + shaft.size.x * i / 4.0, h), Color(1, 1, 1, 0.05), 2.0)
		draw_line(Vector2(shaft.position.x + 6, 0), Vector2(shaft.position.x + 6, h), Color(edge, 0.4), 3.0)
		draw_line(Vector2(-6, 0), Vector2(-6, h), Color(edge, 0.4), 3.0)
		# Losas entre cubiertas.
		var w: float = view._cols_used() * RW
		for row: int in range(ROWS - 1):
			var y: float = (row + 1) * RH + row * SLAB
			draw_rect(Rect2(-ELEV_W, y, w + ELEV_W, SLAB), Color("2c3966"))
			draw_line(Vector2(-ELEV_W, y), Vector2(w, y), Color(edge, 0.25), 1.5)
		# Rótulos de cubierta en el ascensor.
		var f: Font = UI.font("game")
		for row2: int in range(ROWS):
			var y2: float = row2 * (RH + SLAB) + 30.0
			draw_string_outline(f, Vector2(-ELEV_W + 12, y2), "C%d" % (row2 + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color("060a1a"))
			draw_string(f, Vector2(-ELEV_W + 12, y2), "C%d" % (row2 + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(edge, 0.85))


# ================================================================ sala

class RoomView extends Node2D:
	var view  # la vista lateral (sin tipo: se llama a sus métodos propios)
	var room_id: String = ""
	var col: int = 0
	var row: int = 0
	var category: String = "core"
	var short_name: String = ""
	var level: int = 0
	var built: bool = false
	var need_bridge: int = 0
	var upgrading: bool = false
	var progress: float = 0.0
	var remaining: float = 0.0
	var open_amt: float = 1.0     # 0 = persiana bajada, 1 = abierta
	var flash: float = 0.0
	var press: float = 0.0
	var bubble_pop: float = 0.0
	var pend_key: String = ""
	var pend_amount: float = 0.0
	var _known: bool = false
	var _t: float = 0.0

	func walkable() -> bool:
		return built and open_amt > 0.6

	func sync_state() -> void:
		var r: Dictionary = Catalog.room(room_id)
		var lvl: int = GameClient.room_level(room_id)
		var now_built: bool = not r.has("unlock") or lvl > 0
		need_bridge = int(r.get("unlock", {}).get("bridge", 0))
		if _known and now_built and not built:
			open_amt = 0.0  # se acaba de construir: sube la persiana
			UI.Sfx.play("upgrade")
		elif _known and now_built and lvl > level:
			flash = 1.0
			UI.Sfx.play("upgrade")
		if not _known:
			open_amt = 1.0 if now_built else 0.0
		built = now_built
		level = lvl
		_known = true
		tick_state()

	func tick_state() -> void:
		var build: Dictionary = GameClient.queue("build")
		upgrading = not build.is_empty() and str(build.get("room", "")) == room_id
		if upgrading:
			remaining = maxf(0.0, float(int(build["end"]) - GameClient.server_now()) / 1000.0)
			progress = clampf(1.0 - remaining * 1000.0 / maxf(1.0, float(build.get("total", 1))), 0.0, 1.0)
		pend_key = ""
		pend_amount = 0.0
		if built and not Catalog.room(room_id).get("produces", {}).is_empty():
			var pend: Dictionary = GameClient.pending_amount(room_id)
			var total: float = 0.0
			for k: String in pend:
				total += float(pend[k])
				if float(pend[k]) > pend_amount:
					pend_amount = float(pend[k])
					pend_key = k
			if total < 10.0:
				pend_key = ""

	func animate(delta: float) -> void:
		_t += delta
		var target_open: float = 1.0 if built else 0.0
		if not is_equal_approx(open_amt, target_open):
			open_amt = move_toward(open_amt, target_open, delta * 0.8)
			queue_redraw()
		if flash > 0.0 or press > 0.0 or bubble_pop > 0.0:
			flash = maxf(0.0, flash - delta * 1.2)
			press = maxf(0.0, press - delta * 5.0)
			bubble_pop = maxf(0.0, bubble_pop - delta * 3.5)
			queue_redraw()
		elif bubble_visible():
			queue_redraw()

	func bubble_visible() -> bool:
		return not pend_key.is_empty() and bubble_pop <= 0.0

	func bubble_pos() -> Vector2:
		# A la derecha, a media altura: no tapa el nombre ni el nivel de la sala.
		return Vector2(RW - 38.0, RH * 0.5 + sin(_t * 3.0 + col) * 5.0)

	func _draw() -> void:
		var w: float = RW
		var h: float = RH
		var base_col: Color = CAT_COLORS.get(category, Color("2f6fd0"))
		var inner := Rect2(4, 4, w - 8, h - 8)
		# Pared del fondo con paneles.
		draw_rect(inner, base_col.darkened(0.72))
		draw_rect(Rect2(inner.position, Vector2(inner.size.x, inner.size.y * 0.45)), base_col.darkened(0.62))
		for i: int in range(1, 5):
			var px: float = inner.position.x + inner.size.x * i / 5.0
			draw_line(Vector2(px, inner.position.y), Vector2(px, inner.end.y - FLOOR_H), Color(1, 1, 1, 0.04), 2.0)
		# Suelo.
		var floor_y: float = h - FLOOR_H - 4
		draw_rect(Rect2(4, floor_y, w - 8, FLOOR_H), Color("2b3560"))
		draw_line(Vector2(4, floor_y), Vector2(w - 4, floor_y), Color(base_col, 0.7), 2.0)
		if built or open_amt > 0.0:
			_draw_props(inner, floor_y, base_col)
		# Puerta abierta hacia la sala vecina (tabique con hueco abajo).
		draw_rect(Rect2(w - 6, 4, 8, floor_y - 70), Color("2c3966"))
		# Persiana: baja si la sala no está construida.
		if open_amt < 1.0:
			_draw_shutter(inner, floor_y)
		if upgrading:
			_draw_upgrade(inner, floor_y)
		# Marco.
		var frame_col: Color = Color(base_col.lightened(0.2), 0.9) if built else Color("4a5680")
		draw_rect(Rect2(2, 2, w - 4, h - 4), frame_col, false, 3.0)
		# Nombre y nivel.
		var f: Font = UI.font("game")
		var fs: int = 22
		while fs > 15 and f.get_string_size(short_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w - (78 if built else 22):
			fs -= 1
		var name_col: Color = UI.TEXT if built else UI.TEXT_DIM
		draw_string_outline(f, Vector2(11, 30), short_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color("060a1a"))
		draw_string(f, Vector2(11, 30), short_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, name_col)
		if built:
			var lv: String = U.t("Nv %d") % level
			var lw: float = f.get_string_size(lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 16
			var pill := Rect2(w - lw - 10, 10, lw, 26)
			draw_style_box(UI.sb(Color("3a2a08"), UI.GOLD, 13, 2, 0), pill)
			draw_string(f, pill.position + Vector2(8, 20), lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UI.GOLD)
		# Destello al subir de nivel o al tocar.
		if flash > 0.0:
			draw_rect(inner, Color(1, 0.95, 0.6, flash * 0.5))
			var txt: String = U.t("¡Nv %d!") % level
			var ty: float = h * 0.55 - (1.0 - flash) * 30.0
			draw_string_outline(f, Vector2(0, ty), txt, HORIZONTAL_ALIGNMENT_CENTER, w, 34, 9, Color(0.1, 0.05, 0.0, flash))
			draw_string(f, Vector2(0, ty), txt, HORIZONTAL_ALIGNMENT_CENTER, w, 34, Color(UI.GOLD, flash))
		if press > 0.0:
			draw_rect(Rect2(2, 2, w - 4, h - 4), Color(1, 1, 1, press * 0.35), false, 6.0)
		# Burbuja de producción.
		if not pend_key.is_empty():
			var a: float = 1.0 - bubble_pop
			var bp: Vector2 = bubble_pos()
			var r: float = 30.0 * (1.0 + bubble_pop * 0.5)
			draw_circle(bp + Vector2(0, 3), r, Color(0, 0, 0, 0.35 * a))
			draw_circle(bp, r, Color(UI.GREEN.darkened(0.25), a))
			draw_arc(bp, r, 0, TAU, 32, Color(1, 1, 1, 0.8 * a), 3.0, true)
			var ic: Texture2D = UI.icon_tex("res_" + pend_key)
			if ic != null:
				draw_texture_rect(ic, Rect2(bp - Vector2(16, 22), Vector2(32, 32)), false, Color(1, 1, 1, a))
			var amt: String = "+" + U.fmt_num(pend_amount)
			draw_string_outline(f, bp + Vector2(-40, 24), amt, HORIZONTAL_ALIGNMENT_CENTER, 80, 18, 6, Color(0.02, 0.1, 0.05, a))
			draw_string(f, bp + Vector2(-40, 24), amt, HORIZONTAL_ALIGNMENT_CENTER, 80, 18, Color(1, 1, 1, a))

	## Mobiliario según el tipo de sala, con luces que parpadean.
	func _draw_props(inner: Rect2, floor_y: float, c: Color) -> void:
		var x0: float = inner.position.x
		var w: float = inner.size.x
		var blink: bool = int(_t * 2.0 + col * 0.7 + row) % 2 == 0
		var light: Color = c.lightened(0.45)
		# Pantalla de la pared con el emblema de la sala.
		var scr := Rect2(x0 + w * 0.36, inner.position.y + 38, w * 0.3, 52)
		draw_rect(scr.grow(3), Color("0a0f22"))
		draw_rect(scr, c.darkened(0.45))
		var art: Texture2D = UI.room_tex(room_id)
		if art != null:
			var asz: Vector2 = art.get_size()
			var side: float = asz.x * 0.5
			draw_texture_rect_region(art, Rect2(scr.position.x + (scr.size.x - scr.size.y) / 2.0, scr.position.y, scr.size.y, scr.size.y), Rect2(asz.x * 0.25, asz.y * 0.22, side, side), Color(1, 1, 1, 0.95))
		draw_rect(scr, Color(light, 0.7), false, 2.0)
		match category:
			"production", "economy":
				# Máquinas con indicador y cinta transportadora animada.
				for k: int in range(2):
					var m := Rect2(x0 + 10 + k * (w - 62), floor_y - 52, 42, 52)
					draw_rect(m, c.darkened(0.3))
					draw_rect(m, Color(light, 0.6), false, 2.0)
					draw_circle(m.get_center() + Vector2(0, -8), 9, Color("0a0f22"))
					draw_line(m.get_center() + Vector2(0, -8), m.get_center() + Vector2(cos(_t * 2.0 + k) * 7, -8 + sin(_t * 2.0 + k) * 7), light, 2.0)
					draw_circle(m.position + Vector2(8, 44), 3, light if blink != (k == 0) else Color(light, 0.2))
				var belt := Rect2(x0 + 56, floor_y - 12, w - 112, 10)
				draw_rect(belt, Color("1b2140"))
				var off: float = fposmod(_t * 30.0, 16.0)
				var bx: float = belt.position.x + off
				while bx < belt.end.x:
					draw_line(Vector2(bx, belt.position.y), Vector2(bx, belt.end.y), Color(1, 1, 1, 0.15), 2.0)
					bx += 16.0
				draw_rect(Rect2(belt.position.x + fposmod(_t * 30.0, belt.size.x - 14), belt.position.y - 12, 14, 12), UI.GOLD.darkened(0.2))
			"military":
				# Estantes de equipo y cajas con franjas.
				for k: int in range(2):
					var rk := Rect2(x0 + 10 + k * (w - 52), floor_y - 64, 32, 64)
					draw_rect(rk, Color("222a4a"))
					for j: int in range(4):
						draw_rect(Rect2(rk.position.x + 4, rk.position.y + 6 + j * 15, 24, 8), c.darkened(0.1) if (j + k) % 2 == 0 else c.lightened(0.15))
				for k2: int in range(3):
					var bx2: Rect2 = Rect2(x0 + w * 0.36 + k2 * 26, floor_y - 22 - (12 if k2 == 1 else 0), 24, 22 + (12 if k2 == 1 else 0))
					draw_rect(bx2, Color("3a4570"))
					draw_line(bx2.position, bx2.end, Color(UI.GOLD, 0.5), 2.0)
				draw_circle(Vector2(x0 + w - 18, inner.position.y + 46), 4, UI.RED if blink else Color(UI.RED, 0.25))
			"defense":
				# Cápsulas de vidrio con líquido que burbujea.
				for k: int in range(2):
					var pod := Rect2(x0 + 12 + k * (w - 58), floor_y - 70, 34, 70)
					draw_style_box(UI.sb(Color(light, 0.22), Color(light, 0.8), 14, 2, 0), pod)
					var lvl_h: float = 40.0 + sin(_t * 1.5 + k) * 4.0
					draw_rect(Rect2(pod.position.x + 5, pod.end.y - lvl_h - 4, pod.size.x - 10, lvl_h), Color(light, 0.35))
					var bub_y: float = pod.end.y - fposmod(_t * 22.0 + k * 20.0, lvl_h)
					draw_circle(Vector2(pod.get_center().x, bub_y), 3, Color(1, 1, 1, 0.5))
				draw_rect(Rect2(x0 + w * 0.4, floor_y - 26, w * 0.22, 26), Color("2a3358"))
				draw_circle(Vector2(x0 + w * 0.51, floor_y - 13), 5, light if blink else Color(light, 0.25))
			"crew":
				# Mesas con taburetes y una planta.
				for k: int in range(2):
					var tx: float = x0 + 26 + k * (w * 0.5)
					draw_rect(Rect2(tx, floor_y - 30, 52, 6), Color("4a5687"))
					draw_rect(Rect2(tx + 22, floor_y - 24, 8, 24), Color("37416b"))
					draw_rect(Rect2(tx - 12, floor_y - 16, 10, 16), c.darkened(0.2))
					draw_rect(Rect2(tx + 54, floor_y - 16, 10, 16), c.darkened(0.2))
					draw_circle(Vector2(tx + 14, floor_y - 34), 4, light if blink == (k == 0) else Color(light, 0.3))
				draw_rect(Rect2(x0 + w - 26, floor_y - 18, 16, 18), Color("5a3b2a"))
				draw_circle(Vector2(x0 + w - 18, floor_y - 28), 12, Color("3fa36a"))
			_:
				# Consolas de mando con pantallas que titilan.
				for k: int in range(3):
					var cx: float = x0 + 14 + k * (w - 60) / 2.0
					var desk := PackedVector2Array([Vector2(cx, floor_y), Vector2(cx + 6, floor_y - 30), Vector2(cx + 40, floor_y - 30), Vector2(cx + 46, floor_y)])
					draw_colored_polygon(desk, Color("2a3560"))
					draw_rect(Rect2(cx + 8, floor_y - 48, 30, 18), Color(light, 0.55 if (int(_t * 3.0) + k) % 3 != 0 else 0.85))
		# Luz de techo.
		draw_rect(Rect2(x0 + w * 0.2, inner.position.y + 1, w * 0.6, 4), Color(light, 0.5))

	func _draw_shutter(inner: Rect2, floor_y: float) -> void:
		var hh: float = (floor_y - inner.position.y) * (1.0 - open_amt)
		if hh <= 1.0:
			return
		var sh := Rect2(inner.position, Vector2(inner.size.x, hh))
		draw_rect(sh, Color("2b3250"))
		var y: float = sh.position.y + 4
		var k: int = 0
		while y < sh.end.y - 2:
			draw_rect(Rect2(sh.position.x, y, sh.size.x, 9), Color("3a4268") if k % 2 == 0 else Color("323a5e"))
			draw_line(Vector2(sh.position.x, y + 9), Vector2(sh.end.x, y + 9), Color(0, 0, 0, 0.35), 1.5)
			y += 12.0
			k += 1
		draw_rect(Rect2(sh.position.x, sh.end.y - 10, sh.size.x, 10), Color("4a5280"))
		# Franjas de advertencia abajo.
		var sx: float = sh.position.x
		while sx < sh.end.x:
			draw_colored_polygon(PackedVector2Array([Vector2(sx, sh.end.y), Vector2(sx + 10, sh.end.y - 10), Vector2(sx + 20, sh.end.y - 10), Vector2(sx + 10, sh.end.y)]), Color(UI.GOLD, 0.65))
			sx += 20.0
		if open_amt > 0.05:
			return
		# Placa central: «Construir» o el nivel del Puente que hace falta.
		var f: Font = UI.font("game")
		var can_build: bool = GameClient.room_level("bridge") >= need_bridge
		var txt: String = U.t("Construir") if can_build else U.t("Puente Nv %d") % need_bridge
		var tw: float = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 34
		var plate := Rect2(inner.get_center().x - tw / 2.0, inner.position.y + inner.size.y * 0.5 - 6, tw, 34)
		draw_style_box(UI.sb(Color("3a2a08") if can_build else Color("1a1f38"), UI.GOLD if can_build else Color("5b6d94"), 8, 2, 0), plate)
		if not can_build:
			var lc: Vector2 = plate.position + Vector2(15, 17)
			draw_rect(Rect2(lc + Vector2(-6, -2), Vector2(12, 10)), UI.TEXT_DIM)
			draw_arc(lc + Vector2(0, -3), 5, PI, TAU, 10, UI.TEXT_DIM, 2.0)
		draw_string(f, plate.position + Vector2(26 if not can_build else 17, 24), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UI.GOLD if can_build else UI.TEXT_DIM)

	func _draw_upgrade(inner: Rect2, floor_y: float) -> void:
		# Andamio delante de la sala.
		var gold := Color(UI.GOLD, 0.75)
		for k: int in range(3):
			var x: float = inner.position.x + 18 + k * (inner.size.x - 36) / 2.0
			draw_line(Vector2(x, inner.position.y + 44), Vector2(x, floor_y), gold, 3.0)
		for j: int in range(2):
			var y: float = inner.position.y + 60 + j * 34
			draw_line(Vector2(inner.position.x + 18, y), Vector2(inner.end.x - 18, y), gold, 3.0)
		draw_line(Vector2(inner.position.x + 18, floor_y), Vector2(inner.get_center().x, inner.position.y + 60), Color(gold, 0.5), 2.0)
		# Chispas de soldadura.
		var sp: Vector2 = Vector2(inner.position.x + inner.size.x * (0.3 + 0.4 * (0.5 + 0.5 * sin(_t * 0.9))), inner.position.y + 60)
		for i: int in range(6):
			var a: float = _t * 9.0 + i * 1.05
			var len: float = 6.0 + 8.0 * fposmod(_t * 3.0 + i * 0.37, 1.0)
			draw_line(sp, sp + Vector2(cos(a), absf(sin(a))) * len, Color(1, 0.85, 0.4, 0.9), 2.0)
		# Barra de progreso y tiempo.
		var bar := Rect2(inner.position.x + 14, floor_y - 26, inner.size.x - 28, 14)
		draw_rect(bar, Color("0a0f22"))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * progress, bar.size.y)), UI.CYAN)
		draw_rect(bar, Color(1, 1, 1, 0.5), false, 1.5)
		var f: Font = UI.font("game")
		var tt: String = U.fmt_time(remaining)
		draw_string_outline(f, Vector2(0, floor_y - 34), tt, HORIZONTAL_ALIGNMENT_CENTER, RW, 20, 6, Color("060a1a"))
		draw_string(f, Vector2(0, floor_y - 34), tt, HORIZONTAL_ALIGNMENT_CENTER, RW, 20, UI.CYAN)


# ================================================================ tripulante

class Walker extends Node2D:
	var view  # la vista lateral (sin tipo: se llama a sus métodos propios)
	var walker_id: String = ""
	var color: Color = Color.WHITE
	var head: Texture2D
	var deck_row: int = 0
	var state: String = "idle"
	var target_x: float = 0.0
	var target_row: int = 0
	var wait: float = 0.0
	var facing: float = 1.0
	var phase: float = 0.0
	var rng := RandomNumberGenerator.new()

	static var _heads: Dictionary = {}

	func setup(portrait: String, col: Color, index: int) -> void:
		color = col
		head = _head_tex(portrait)
		rng.seed = hash(walker_id)
		deck_row = 0 if walker_id == "commander" else index % ROWS
		var reach: float = maxf(60.0, view.deck_reach_x(deck_row))
		position = Vector2(rng.randf_range(20.0, reach - 20.0), view.deck_floor_y(deck_row))
		wait = rng.randf_range(0.2, 2.0)

	## Retrato del tripulante (se carga una vez por retrato).
	static func _head_tex(portrait: String) -> Texture2D:
		if not _heads.has(portrait):
			_heads[portrait] = UI.portrait_tex(portrait)
		return _heads[portrait]

	## Cara recortada en círculo: un polígono con UV sobre la zona de la cara del retrato.
	func _draw_head(center: Vector2, r: float) -> void:
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		var uv_c := Vector2(262.0, 224.0) / 512.0
		var uv_r: float = 112.0 / 512.0
		for i: int in range(24):
			var a: float = TAU * i / 24.0
			var dir := Vector2(cos(a), sin(a))
			pts.append(center + dir * r)
			uvs.append(uv_c + dir * uv_r)
		draw_polygon(pts, PackedColorArray([Color.WHITE]), uvs, head)
		draw_arc(center, r, 0, TAU, 24, color.lightened(0.3), 2.5, true)

	func _process(delta: float) -> void:
		if not view.active:
			return
		var floor_y: float = view.deck_floor_y(deck_row)
		match state:
			"idle":
				wait -= delta
				phase = 0.0
				if wait <= 0.0:
					_choose_next()
			"walk", "to_elev":
				var dx: float = target_x - position.x
				if absf(dx) < 2.0:
					position.x = target_x
					if state == "to_elev":
						state = "ride"
					else:
						state = "idle"
						wait = rng.randf_range(1.0, 4.0)
				else:
					facing = signf(dx)
					position.x += facing * minf(absf(dx), WALK_SPEED * delta)
					phase += delta * 9.0
				position.y = floor_y
			"ride":
				var ty: float = view.deck_floor_y(target_row)
				var dy: float = ty - position.y
				phase = 0.0
				if absf(dy) < 2.0:
					position.y = ty
					deck_row = target_row
					var reach: float = view.deck_reach_x(deck_row)
					target_x = rng.randf_range(20.0, maxf(30.0, reach - 20.0))
					state = "walk"
				else:
					position.y += signf(dy) * minf(absf(dy), RIDE_SPEED * delta)
		# Si su tramo de cubierta se cerró, vuelve hacia el ascensor.
		if state != "ride":
			var reach2: float = view.deck_reach_x(deck_row)
			if position.x > reach2 - 10.0 and reach2 > 0.0:
				target_x = minf(target_x, reach2 - 20.0)
		queue_redraw()

	func _choose_next() -> void:
		var reach: float = view.deck_reach_x(deck_row)
		# A veces cambia de cubierta por el ascensor (el Comandante se queda en el Puente más a menudo).
		var p_ride: float = 0.12 if walker_id == "commander" else 0.3
		if rng.randf() < p_ride:
			var other: Array = []
			for r: int in range(ROWS):
				if r != deck_row and view.deck_reach_x(r) > 0.0:
					other.append(r)
			if not other.is_empty():
				target_row = int(other[rng.randi() % other.size()])
				target_x = -ELEV_W * 0.5
				state = "to_elev"
				return
		target_x = rng.randf_range(20.0, maxf(30.0, reach - 20.0))
		state = "walk"

	func _draw() -> void:
		var step: float = sin(phase)
		var bob: float = absf(step) * 2.5
		var dark: Color = color.darkened(0.45)
		# Plataforma del ascensor mientras viaja.
		if state == "ride" or (state == "to_elev" and position.x < 0.0):
			draw_rect(Rect2(-ELEV_W * 0.5 + 6, -2, ELEV_W - 12, 6), Color("5b6d94"))
		# Sombra.
		draw_circle(Vector2(0, 0), 10, Color(0, 0, 0, 0.25))
		# Piernas.
		draw_line(Vector2(-4, -16 - bob), Vector2(-4 + step * 5.0 * facing, 0), dark, 5.0)
		draw_line(Vector2(4, -16 - bob), Vector2(4 - step * 5.0 * facing, 0), dark, 5.0)
		# Cuerpo con traje del color de su rareza.
		draw_style_box(UI.sb(color.darkened(0.15), color.lightened(0.25), 7, 2, 0), Rect2(-11, -40 - bob, 22, 26))
		draw_line(Vector2(-11, -34 - bob), Vector2(-15, -22 - bob + step * 3.0), dark, 4.0)
		draw_line(Vector2(11, -34 - bob), Vector2(15, -22 - bob - step * 3.0), dark, 4.0)
		# Cabeza: su retrato.
		if head != null:
			_draw_head(Vector2(0, -58 - bob), 19.0)
		else:
			draw_circle(Vector2(0, -57 - bob), 17, color.lightened(0.3))
