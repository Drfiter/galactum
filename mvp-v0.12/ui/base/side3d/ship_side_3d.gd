extends Node3D
## Interior de la Astronave en corte lateral 3D: la nave se ve de costado,
## abierta como una maqueta, con 4 cubiertas de 6 salas unidas por un ascensor.
## Salas, casco, luces y tripulantes son modelos 3D hechos con primitivas y
## shaders propios (sin recursos externos). Es solo presentación: el estado sale
## de GameClient y del catálogo.
##
## Expone la misma interfaz que la cubierta 3D (ship_deck_3d.gd): activate,
## fit_to, building_screen_pos, pop_bubble, labels_screen_rect y las señales.

const P = preload("res://ui/base/side3d/props_3d.gd")
const Room3D = preload("res://ui/base/side3d/room_3d.gd")
const Crew3D = preload("res://ui/base/side3d/crew_3d.gd")
const ShipDeck3D = preload("res://ui/base/ship_deck_3d.gd")
const UI = preload("res://ui/ui.gd")
const STARS = preload("res://assets/shaders/starfield.gdshader")

signal room_tapped(room_id: String)
signal bubble_tapped(room_id: String)
signal locked_tapped(info: Dictionary)

const ORIGIN := Vector3(-4000, 0, 0)  # lejos del mapa y de la cubierta 3D
const RW: float = 6.0       # ancho de una sala
const RH: float = 3.6       # alto
const RD: float = 3.2       # fondo
const SLAB: float = 0.4     # losa entre cubiertas
const ELEV_W: float = 2.2   # hueco del ascensor (a la izquierda)
const ELEV_X: float = -1.1  # centro del ascensor
const COLS: int = 6
const ROWS: int = 4
const FOV: float = 30.0
const PITCH_DEG: float = -4.0
const TAP_SLOP: float = 16.0
const MAX_ZOOM: float = 2.6

## Cubiertas de arriba abajo; a la izquierda las salas de la Fase 1, a la derecha
## las que se construyen después (los pasillos quedan siempre conectados).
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
var camera := Camera3D.new()
var rooms: Dictionary = {}        # room_id -> Room3D
var _walkers: Dictionary = {}     # walker_id -> Crew3D
var _cols: int = COLS
var _bounds: Rect2                # en el plano XY de la nave
var _flames: Array = []
var _t: float = 0.0
var _acc: float = 0.0
var _press_pos: Vector2 = Vector2.ZERO
var _pressing: bool = false
var _fit_area: Rect2 = Rect2()
var _fit_ppu: float = 1.0
var _fit_dist: float = 30.0
var _zoom: float = 1.0
var _pan: Vector2 = Vector2.ZERO        # desplazamiento de la vista (unidades de la nave)
var _touches: Dictionary = {}
var _pinch0: float = 0.0
var _zoom0: float = 1.0
var _dragged: float = 0.0


func _ready() -> void:
	position = ORIGIN
	var used: Dictionary = {}
	for row: int in range(ROWS):
		for col: int in range(COLS):
			var id: String = str(LAYOUT[row][col])
			if Catalog.room(id).is_empty():
				continue
			_add_room(id, col, row)
			used[id] = true
	var extra_col: int = COLS
	for id2: String in Catalog.room_order:
		if not used.has(id2):
			_add_room(id2, extra_col, ROWS - 1)
			extra_col += 1
	_cols = maxi(COLS, extra_col)
	_build_hull()
	_build_environment()
	camera.fov = FOV
	camera.near = 0.5
	camera.far = 120.0
	camera.rotation_degrees = Vector3(PITCH_DEG, 0, 0)
	add_child(camera)
	GameClient.player_updated.connect(_on_player)
	visible = false
	set_process(false)


func _add_room(id: String, col: int, row: int) -> void:
	var r: Room3D = Room3D.new()
	r.room_id = id
	r.col = col
	r.row = row
	r.w = RW
	r.h = RH
	r.d = RD
	r.category = str(Catalog.room(id).get("category", "core"))
	r.color = CAT_COLORS.get(r.category, Color("2f6fd0"))
	r.short_name = ShipDeck3D._short_name(id)
	r.position = Vector3(col * RW, -row * (RH + SLAB), 0)
	add_child(r)
	r.build()
	rooms[id] = r


func activate(on: bool) -> void:
	active = on
	visible = on
	set_process(on)
	if on:
		camera.make_current()
		_on_player()


# ---------------------------------------------------------------- casco y escenario

func _build_hull() -> void:
	var gw: float = _cols * RW
	var top: float = RH + 0.3
	var bottom: float = -(ROWS - 1) * (RH + SLAB) - 0.3
	var gh: float = top - bottom
	var left: float = -ELEV_W - 0.3
	var right: float = gw + 0.3
	var steel := Color("1f2a4d")
	var hull_mat: Material = P.panel(steel, Vector2(_cols * 3, 10))
	var edge: Material = P.glow(Color("3fd0ff"), 1.5)
	# Placa trasera del casco (detrás de las salas).
	P.add(self, P.box(Vector3(right - left + 0.6, gh + 0.6, 0.3)), P.panel(Color("141c36"), Vector2(_cols * 2, 6)), Vector3((left + right) / 2.0, (top + bottom) / 2.0, -RD - 0.2))
	# Marco del corte: techo, quilla y laterales con borde luminoso.
	for y: float in [top + 0.25, bottom - 0.25]:
		P.add(self, P.box(Vector3(right - left + 0.8, 0.5, RD + 0.6)), hull_mat, Vector3((left + right) / 2.0, y, -RD / 2.0))
		P.add(self, P.box(Vector3(right - left + 0.8, 0.06, 0.06)), edge, Vector3((left + right) / 2.0, y + (0.25 if y > 0 else -0.25), 0.32))
	for x: float in [left - 0.25, right + 0.25]:
		P.add(self, P.box(Vector3(0.5, gh + 1.0, RD + 0.6)), hull_mat, Vector3(x, (top + bottom) / 2.0, -RD / 2.0))
	# Losas entre cubiertas con tira de luz.
	for row: int in range(ROWS - 1):
		var y2: float = -row * (RH + SLAB) - SLAB / 2.0
		P.add(self, P.box(Vector3(right - left, SLAB, RD + 0.2)), P.panel(Color("2c3966"), Vector2(_cols * 3, 1)), Vector3((left + right) / 2.0, y2, -RD / 2.0))
		P.add(self, P.box(Vector3(right - left, 0.04, 0.04)), P.glow(Color("3fd0ff"), 0.9), Vector3((left + right) / 2.0, y2 - SLAB / 2.0 + 0.03, 0.12))
	# Ascensor: hueco, rieles y rótulos de cubierta.
	P.add(self, P.quad(Vector2(ELEV_W, gh)), P.panel(Color("0e1430"), Vector2(2, 12)), Vector3(-ELEV_W / 2.0, (top + bottom) / 2.0, -RD + 0.02))
	for x2: float in [-ELEV_W + 0.15, -0.15]:
		P.add(self, P.box(Vector3(0.08, gh, 0.08)), P.glow(Color("3fd0ff"), 0.8), Vector3(x2, (top + bottom) / 2.0, -RD * 0.5))
	for row2: int in range(ROWS):
		var lab: Label3D = Room3D.label("C%d" % (row2 + 1), 72, Color("3fd0ff"))
		lab.position = Vector3(-ELEV_W / 2.0, -row2 * (RH + SLAB) + RH - 0.45, 0.05)
		add_child(lab)
	# Motores con llamas (izquierda).
	for k: int in range(3):
		var cy: float = top - gh * (0.2 + 0.3 * k)
		P.add(self, P.cyl(0.9, 1.2, 1.6, 20), P.panel(Color("2a355e"), Vector2(6, 1)), Vector3(left - 1.2, cy, -RD / 2.0), Vector3(0, 0, 90))
		P.add(self, P.torus(0.95, 1.15), edge, Vector3(left - 2.0, cy, -RD / 2.0), Vector3(0, 0, 90))
		var flame := P.add(self, P.cyl(0.0, 0.8, 2.6, 16), P.glow(Color("6fd6ff"), 2.4), Vector3(left - 3.3, cy, -RD / 2.0), Vector3(0, 0, -90))
		var inner := P.add(self, P.cyl(0.0, 0.45, 1.8, 12), P.glow(Color("eafaff"), 3.0), Vector3(left - 2.9, cy, -RD / 2.0), Vector3(0, 0, -90))
		_flames.append([flame, inner, k])
	# Proa (derecha) con cabina de vidrio.
	var nose := P.add(self, P.cyl(0.0, gh * 0.5 + 0.5, 5.0, 4), hull_mat, Vector3(right + 2.7, (top + bottom) / 2.0, -RD / 2.0), Vector3(45, 0, -90))
	nose.scale = Vector3(1.0, 1.0, (RD + 0.6) / (gh + 1.0) * 1.4)
	P.add(self, P.sphere(1.1, 16), P.glass(Color("6fd6ff"), 0.45), Vector3(right + 1.6, (top + bottom) / 2.0 + 0.8, -RD / 2.0 + 0.4))
	# Aletas.
	for sgn: float in [1.0, -1.0]:
		var fy: float = top + 1.0 if sgn > 0 else bottom - 1.0
		P.add(self, P.box(Vector3(6.0, 1.4, 0.4)), hull_mat, Vector3(left + 3.5, fy, -RD / 2.0), Vector3(0, 0, 14.0 * sgn))
		P.add(self, P.box(Vector3(5.6, 0.06, 0.06)), edge, Vector3(left + 3.5, fy + 0.7 * sgn, -RD / 2.0 + 0.22), Vector3(0, 0, 14.0 * sgn))
	# Encuadre: las cubiertas (motores y proa pueden quedar bajo los paneles).
	_bounds = Rect2(Vector2(left - 0.6, bottom - 0.5), Vector2(right - left + 1.2, gh + 1.0))


func _build_environment() -> void:
	# Fondo de estrellas detrás de la nave.
	var bg := MeshInstance3D.new()
	bg.mesh = P.quad(Vector2(260, 140))
	var sm := ShaderMaterial.new()
	sm.shader = STARS
	bg.material_override = sm
	bg.position = Vector3(_cols * RW / 2.0, -6, -45)
	add_child(bg)
	# Ambiente: penumbra azulada; cada sala aporta su propia luz.
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("03050f")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("5a6aa8")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	camera.environment = env
	# Luz de relleno frontal suave (resalta casco y personajes).
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 20, 0)
	key.light_energy = 0.45
	key.light_color = Color("cfe0ff")
	key.shadow_enabled = false
	add_child(key)


# ---------------------------------------------------------------- geometría

func deck_floor_y(row: int) -> float:
	return -row * (RH + SLAB)


## Hasta dónde se puede caminar en una cubierta: salas abiertas seguidas desde el ascensor.
func deck_reach_x(row: int) -> float:
	var reach: float = 0.0
	for col: int in range(_cols):
		var found: Room3D = null
		for id: String in rooms:
			var rv: Room3D = rooms[id]
			if rv.row == row and rv.col == col:
				found = rv
				break
		if found == null or not found.walkable():
			break
		reach = (col + 1) * RW
	return reach


## Encuadra la nave en el rectángulo de pantalla dado (zona libre entre paneles).
func fit_to(area: Rect2) -> void:
	if area.size.x <= 0.0 or area.size.y <= 0.0:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	_fit_area = area
	_fit_ppu = minf(area.size.x / _bounds.size.x, area.size.y / _bounds.size.y)
	_fit_dist = vp.y / (2.0 * tan(deg_to_rad(FOV) / 2.0) * _fit_ppu)
	_apply_camera()


## Coloca la cámara según el encuadre, el zoom y el desplazamiento del jugador.
func _apply_camera() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var ppu: float = _fit_ppu * _zoom
	var dist: float = _fit_dist / _zoom
	# Con zoom, se puede recorrer la nave sin salirse de ella.
	var half_view: Vector2 = _fit_area.size / (2.0 * ppu)
	var lim: Vector2 = (_bounds.size / 2.0 - half_view).max(Vector2.ZERO)
	_pan = _pan.clamp(-lim, lim)
	var c: Vector2 = _bounds.get_center() + _pan
	camera.position = Vector3(c.x, c.y - dist * tan(deg_to_rad(PITCH_DEG)), dist)
	var off: Vector2 = (_fit_area.get_center() - vp / 2.0) / ppu
	camera.h_offset = -off.x
	camera.v_offset = off.y


func _set_zoom(z: float, focus: Vector2) -> void:
	var nz: float = clampf(z, 1.0, MAX_ZOOM)
	if is_equal_approx(nz, _zoom):
		return
	# Mantiene bajo el dedo el punto que se amplía.
	var rel: Vector2 = (focus - _fit_area.get_center())
	_pan += Vector2(rel.x, -rel.y) * (1.0 / (_fit_ppu * _zoom) - 1.0 / (_fit_ppu * nz))
	_zoom = nz
	_apply_camera()


func _screen(local: Vector3) -> Vector2:
	return camera.unproject_position(to_global(local))


func _room_screen_rect(rv: Room3D) -> Rect2:
	var a: Vector2 = _screen(rv.position + Vector3(0, 0, 0))
	var b: Vector2 = _screen(rv.position + Vector3(RW, RH, 0))
	return Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (a - b).abs())


func building_screen_pos(room_id: String) -> Vector2:
	var rv: Room3D = rooms.get(room_id)
	if rv == null:
		return get_viewport().get_visible_rect().size / 2.0
	return _screen(rv.position + Vector3(RW * 0.5, RH * 0.6, 0))


func labels_screen_rect() -> Rect2:
	var out := Rect2()
	var first: bool = true
	for id: String in rooms:
		var rv: Room3D = rooms[id]
		var a: Vector2 = _screen(rv.position + Vector3(0.15, RH - 0.1, 0.06))
		var b: Vector2 = _screen(rv.position + Vector3(RW - 0.15, RH - 0.6, 0.06))
		var r := Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (a - b).abs())
		out = r if first else out.merge(r)
		first = false
	return out


func pop_bubble(room_id: String) -> void:
	var rv: Room3D = rooms.get(room_id)
	if rv != null:
		rv.pop_bubble()


# ---------------------------------------------------------------- estado

func _on_player() -> void:
	if GameClient.me.is_empty() or not active:
		return
	for id: String in rooms:
		(rooms[id] as Room3D).sync_state()
	_sync_walkers()


func _sync_walkers() -> void:
	var me: Dictionary = GameClient.me
	var wanted: Dictionary = {"commander": {"portrait": str(me.get("avatar", "p01")), "color": UI.CYAN}}
	var rar_colors: Dictionary = {}
	for r: Dictionary in Catalog.crew.get("rarities", []):
		rar_colors[str(r.get("id", ""))] = Color(str(r.get("color", "#9aa6c8")))
	var cat_crew: Dictionary = {}
	for c: Dictionary in Catalog.crew.get("crew", []):
		cat_crew[str(c.get("id", ""))] = c
	for cid: Variant in me.get("crew", {}).get("active", []):
		var info: Dictionary = cat_crew.get(str(cid), {})
		wanted[str(cid)] = {"portrait": str(cid), "color": rar_colors.get(str(info.get("rarity", "common")), UI.TEXT_DIM)}
	for wid: String in _walkers.keys():
		if not wanted.has(wid):
			(_walkers[wid] as Node).queue_free()
			_walkers.erase(wid)
	var i: int = 0
	for wid2: String in wanted:
		if not _walkers.has(wid2):
			var w: Crew3D = Crew3D.new()
			w.view = self
			w.walker_id = wid2
			add_child(w)
			w.setup(str(wanted[wid2]["portrait"]), wanted[wid2]["color"], i, RD * (0.3 + 0.08 * (i % 4)))
			_walkers[wid2] = w
		i += 1


func _process(delta: float) -> void:
	_t += delta
	_acc += delta
	if _acc >= 0.25:
		_acc = 0.0
		for id: String in rooms:
			(rooms[id] as Room3D).tick_state()
	for id2: String in rooms:
		(rooms[id2] as Room3D).animate(delta)
	for f: Array in _flames:
		var k: int = int(f[2])
		var s: float = 1.0 + 0.12 * sin(_t * 23.0 + k * 1.7) + 0.08 * sin(_t * 37.0 + k)
		(f[0] as Node3D).scale = Vector3(1.0, s, 1.0)
		(f[1] as Node3D).scale = Vector3(1.0, s * 0.95, 1.0)


# ---------------------------------------------------------------- toques

func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	# Rueda del ratón: zoom.
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_zoom(_zoom * 1.12, mb.position)
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_zoom(_zoom / 1.12, mb.position)
			return
	# Dos dedos: pellizco para hacer zoom.
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
		if _touches.size() == 2:
			var pts: Array = _touches.values()
			_pinch0 = (pts[0] as Vector2).distance_to(pts[1])
			_zoom0 = _zoom
			_pressing = false
			return
	if event is InputEventScreenDrag and _touches.size() == 2:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		var pts2: Array = _touches.values()
		var dnow: float = (pts2[0] as Vector2).distance_to(pts2[1])
		if _pinch0 > 1.0:
			_set_zoom(_zoom0 * dnow / _pinch0, ((pts2[0] as Vector2) + (pts2[1] as Vector2)) / 2.0)
		return
	# Un dedo o el ratón: arrastrar para recorrer; tocar sin arrastrar para elegir.
	var pos: Vector2
	var pressed: bool
	var motion: Vector2 = Vector2.ZERO
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pos = (event as InputEventMouseButton).position
		pressed = (event as InputEventMouseButton).pressed
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).index == 0:
		pos = (event as InputEventScreenTouch).position
		pressed = (event as InputEventScreenTouch).pressed
	elif event is InputEventMouseMotion and _pressing and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		motion = (event as InputEventMouseMotion).relative
	elif event is InputEventScreenDrag and _pressing and (event as InputEventScreenDrag).index == 0:
		motion = (event as InputEventScreenDrag).relative
	else:
		return
	if motion != Vector2.ZERO:
		_dragged += motion.length()
		if _zoom > 1.01:
			_pan += Vector2(-motion.x, motion.y) / (_fit_ppu * _zoom)
			_apply_camera()
		return
	if pressed:
		_pressing = true
		_press_pos = pos
		_dragged = 0.0
		return
	if _pressing and pos.distance_to(_press_pos) <= TAP_SLOP and _dragged <= TAP_SLOP * 1.5:
		_tap(pos)
	_pressing = false


func _tap(screen: Vector2) -> void:
	# Las burbujas de producción tienen prioridad.
	for id: String in rooms:
		var rv: Room3D = rooms[id]
		if rv.bubble_visible():
			var bp: Vector2 = camera.unproject_position(rv.bubble_global())
			var edge: Vector2 = camera.unproject_position(rv.bubble_global() + Vector3(0.6, 0, 0))
			if screen.distance_to(bp) <= maxf(28.0, bp.distance_to(edge)):
				bubble_tapped.emit(id)
				get_viewport().set_input_as_handled()
				return
	for id2: String in rooms:
		var rv2: Room3D = rooms[id2]
		if _room_screen_rect(rv2).has_point(screen):
			UI.Sfx.play("click")
			rv2.press()
			room_tapped.emit(id2)
			get_viewport().set_input_as_handled()
			return
