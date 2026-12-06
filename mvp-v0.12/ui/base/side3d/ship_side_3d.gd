extends Node3D
## Interior de la Astronave en corte lateral 3D: la nave se ve de costado,
## abierta como una maqueta, con 4 cubiertas de 6 salas unidas por un ascensor.
## El casco exterior es el modelo 3D de la nave equipada (cortado como maqueta);
## salas, luces y tripulantes se arman con primitivas y texturas PBR. Es solo
## presentación: el estado sale de GameClient y del catálogo.
##
## Expone la misma interfaz que la cubierta 3D (ship_deck_3d.gd): activate,
## fit_to, building_screen_pos, pop_bubble, labels_screen_rect y las señales.

const P = preload("res://ui/base/side3d/props_3d.gd")
const Room3D = preload("res://ui/base/side3d/room_3d.gd")
const Crew3D = preload("res://ui/base/side3d/crew_3d.gd")
const ShipDeck3D = preload("res://ui/base/ship_deck_3d.gd")
const UI = preload("res://ui/ui.gd")
const STARS = preload("res://assets/shaders/starfield.gdshader")
const HULL_CUT = preload("res://assets/shaders/hull_cut.gdshader")
const Kit = preload("res://ui/world3d/mesh_kit.gd")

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
const MAX_ZOOM: float = 3.2
const HULL_LEN: float = 1.4   # largo del casco respecto de la estructura de cubiertas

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
var _frame: Rect2                 # cubiertas y estructura, en el plano XY de la nave
var _hull_root: Node3D
var _hull_id: String = ""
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
	camera.far = 260.0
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
	_frame = Rect2(Vector2(left, bottom), Vector2(right - left, gh))
	var frame_mat: Material = P.panel(Color("536a75"), Vector2(_cols * 3, 10), 0.0, Color.BLACK, 0.0, "hull")
	# Mamparo trasero (detrás de las salas).
	P.add(self, P.box(Vector3(right - left + 0.6, gh + 0.6, 0.3)), P.panel(Color("3c4b55"), Vector2(_cols * 2, 6), 0.0, Color.BLACK, 0.0, "wall"), Vector3((left + right) / 2.0, (top + bottom) / 2.0, -RD - 0.2))
	# Estructura del corte: techo, quilla y laterales.
	for y: float in [top + 0.25, bottom - 0.25]:
		P.add(self, P.box(Vector3(right - left + 0.8, 0.5, RD + 0.6)), frame_mat, Vector3((left + right) / 2.0, y, -RD / 2.0))
	for x: float in [left - 0.25, right + 0.25]:
		P.add(self, P.box(Vector3(0.5, gh + 1.0, RD + 0.6)), frame_mat, Vector3(x, (top + bottom) / 2.0, -RD / 2.0))
	# Losas entre cubiertas.
	for row: int in range(ROWS - 1):
		var y2: float = -row * (RH + SLAB) - SLAB / 2.0
		P.add(self, P.box(Vector3(right - left, SLAB, RD + 0.2)), P.panel(Color("42555e"), Vector2(_cols * 3, 1), 0.0, Color.BLACK, 0.0, "hull"), Vector3((left + right) / 2.0, y2, -RD / 2.0))
	# Ascensor: hueco de rejilla, rieles de acero y rótulos de cubierta.
	P.add(self, P.quad(Vector2(ELEV_W, gh)), P.panel(Color("4a4f56"), Vector2(2, 12), 0.0, Color.BLACK, 0.0, "grate"), Vector3(-ELEV_W / 2.0, (top + bottom) / 2.0, -RD + 0.02))
	for x2: float in [-ELEV_W + 0.15, -0.15]:
		P.add(self, P.box(Vector3(0.08, gh, 0.08)), P.mat(Color("9aa0a8"), 0.85, 0.3), Vector3(x2, (top + bottom) / 2.0, -RD * 0.5))
	for row2: int in range(ROWS):
		var lab: Label3D = Room3D.label("C%d" % (row2 + 1), 72, Color("d9dee6"))
		lab.position = Vector3(-ELEV_W / 2.0, -row2 * (RH + SLAB) + RH - 0.45, 0.05)
		add_child(lab)
	# Casco exterior: el modelo 3D de la nave que luce el comandante.
	_hull_root = Node3D.new()
	add_child(_hull_root)
	_sync_hull()
	# Encuadre: las cubiertas y el casco completo (proa y motores) a los lados.
	var side: float = (right - left) * (HULL_LEN - 1.0) / 2.0 + 0.5
	_bounds = Rect2(Vector2(left - side, bottom - 1.2), Vector2(right - left + side * 2.0, gh + 2.4))


## Coloca detrás de las cubiertas el casco equipado, cortado por la mitad como
## una maqueta (hull_cut.gdshader): la proa a la derecha y los motores a la izquierda.
func _sync_hull() -> void:
	var hid: String = Catalog.default_hull()
	if not GameClient.me.is_empty():
		hid = str(GameClient.me.get("shop", {}).get("ship", hid))
	if hid == _hull_id or _hull_root == null:
		return
	_hull_id = hid
	for c: Node in _hull_root.get_children():
		c.queue_free()
	var scene: PackedScene = Kit.hull_scene(hid)[0]
	if scene == null:
		return
	var inst: Node3D = scene.instantiate()
	var box: AABB = _model_aabb(inst)
	if box.size.x <= 0.0:
		inst.free()
		return
	# Largo fijo respecto de las cubiertas: se ven la proa y los motores completos;
	# en los cascos bajos las cubiertas sobresalen un poco, como un corte de maqueta.
	var hull_len: float = _frame.size.x * HULL_LEN
	var s: float = hull_len / box.size.x
	# Los cascos bajos se estiran un poco en altura (máx. 45%) para envolver las
	# cubiertas, como en un corte de maqueta.
	var fy: float = clampf(_frame.size.y * 1.08 / (box.size.y * s), 1.0, 1.45)
	var cut_z: float = -RD - 0.35
	var c: Vector3 = box.get_center()
	inst.scale = Vector3(s, s * fy, s)
	inst.rotation_degrees = Vector3(0, 180, 0)
	var target := Vector3(_frame.get_center().x, _frame.get_center().y, cut_z)
	inst.position = target + Vector3(c.x * s, -c.y * s * fy, c.z * s)
	_hull_root.add_child(inst)
	_cut_materials(inst, (_hull_root.global_transform * Vector3(0, 0, cut_z)).z)


static func _model_aabb(root: Node3D) -> AABB:
	var out := AABB()
	var first: bool = true
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var it: Array = stack.pop_back()
		var n: Node = it[0]
		var xf: Transform3D = it[1]
		for ch: Node in n.get_children():
			if ch is Node3D:
				var cxf: Transform3D = xf * (ch as Node3D).transform
				if ch is MeshInstance3D and (ch as MeshInstance3D).mesh != null:
					var bb: AABB = cxf * (ch as MeshInstance3D).mesh.get_aabb()
					out = bb if first else out.merge(bb)
					first = false
				stack.append([ch, cxf])
	return out


static func _cut_materials(root: Node, cut_z: float) -> void:
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i: int in range(mi.mesh.get_surface_count()):
			var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
			var sm := ShaderMaterial.new()
			sm.shader = HULL_CUT
			sm.set_shader_parameter("cut_z", cut_z)
			if src != null:
				sm.set_shader_parameter("albedo_tex", src.albedo_texture)
				sm.set_shader_parameter("albedo_mul", src.albedo_color)
				if src.normal_enabled and src.normal_texture != null:
					sm.set_shader_parameter("normal_tex", src.normal_texture)
					sm.set_shader_parameter("has_normal", true)
				if src.roughness_texture != null:
					sm.set_shader_parameter("orm_tex", src.roughness_texture)
					sm.set_shader_parameter("has_orm", true)
				if src.emission_enabled and src.emission_texture != null:
					sm.set_shader_parameter("emission_tex", src.emission_texture)
					sm.set_shader_parameter("emission_energy", src.emission_energy_multiplier)
			mi.set_surface_override_material(i, sm)


func _build_environment() -> void:
	# Fondo de estrellas detrás de la nave.
	var bg := MeshInstance3D.new()
	bg.mesh = P.quad(Vector2(320, 170))
	var sm := ShaderMaterial.new()
	sm.shader = STARS
	bg.material_override = sm
	bg.position = Vector3(_cols * RW / 2.0, -6, -60)
	add_child(bg)
	# Cielo tenue solo para la luz ambiente y los reflejos del metal.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("2a3346")
	sky_mat.sky_horizon_color = Color("5a6272")
	sky_mat.ground_horizon_color = Color("3a3f4a")
	sky_mat.ground_bottom_color = Color("0b0d12")
	sky_mat.sun_angle_max = 30.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("020308")
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.2
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.25
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	camera.environment = env
	# Luz principal: blanca y cálida, desde arriba a la izquierda y por delante.
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, -28, 0)
	key.light_energy = 1.15
	key.light_color = Color("fff3e4")
	key.light_specular = 0.8
	key.shadow_enabled = false
	add_child(key)
	# Luz de contorno fría desde atrás: separa el casco del fondo.
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-18, 155, 0)
	rim.light_energy = 0.7
	rim.light_color = Color("84ced7")
	rim.shadow_enabled = false
	add_child(rim)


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
	_sync_hull()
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
