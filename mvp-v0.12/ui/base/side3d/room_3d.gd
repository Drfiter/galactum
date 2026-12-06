extends Node3D
## Una sala de la vista lateral 3D: caja abierta por delante con paredes de
## paneles, luz propia, mobiliario según su tipo y estados visibles:
## funcionando, mejorando (andamio, chispas, barra y tiempo), cerrada con
## persiana (por construir o bloqueada por el Puente) y abriéndose.

const P = preload("res://ui/base/side3d/props_3d.gd")
const UI = preload("res://ui/ui.gd")
const U = preload("res://shared/util.gd")
const BAR = preload("res://assets/shaders/billboard_bar.gdshader")

var room_id: String = ""
var col: int = 0
var row: int = 0
var category: String = "core"
var short_name: String = ""
var w: float = 6.0
var h: float = 3.6
var d: float = 3.2
var color: Color = Color("2f6fd0")

var level: int = 0
var built: bool = false
var need_bridge: int = 0
var upgrading: bool = false
var progress: float = 0.0
var remaining: float = 0.0
var open_amt: float = 1.0
var pend_key: String = ""
var pend_amount: float = 0.0
var bubble_pop: float = 0.0

var name_label: Label3D
var _level_label: Label3D
var _level_back: MeshInstance3D
var _light: OmniLight3D
var _furniture: Node3D
var _anim: Array = []
var _shutter: Node3D
var _plate: Label3D
var _scaffold: Node3D
var _sparks: CPUParticles3D
var _bar_fill: MeshInstance3D
var _timer: Label3D
var _flash: Label3D
var _bubble: Node3D
var _bubble_label: Label3D
var _bubble_icon: Sprite3D
var _known: bool = false
var _t: float = 0.0


static func label(text: String, size: int, col: Color, outline: int = 12) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = UI.font("game")
	l.font_size = size
	l.outline_size = outline
	l.modulate = col
	l.outline_modulate = Color(0.02, 0.03, 0.09, 1.0)
	l.pixel_size = 0.0085
	l.double_sided = false
	l.render_priority = 4
	l.outline_render_priority = 3
	return l


func build() -> void:
	# Acero gris con apenas un matiz de la categoría: la sala se reconoce por su
	# franja de color y su pantalla, no por paredes pintadas de colores.
	var steel: Color = Color("465660").lerp(color, 0.18)
	# Pared del fondo, suelo, techo y tabiques.
	P.add(self, P.quad(Vector2(w, h)), P.panel(steel, Vector2(5, 3), 0.0, color.lightened(0.3), 0.08, "wall"), Vector3(w / 2.0, h / 2.0, -d))
	P.add(self, P.quad(Vector2(w, d)), P.panel(Color("566773"), Vector2(6, 3), 0.0, Color.BLACK, 0.0, "floor"), Vector3(w / 2.0, 0.0, -d / 2.0), Vector3(-90, 0, 0))
	P.add(self, P.quad(Vector2(w, d)), P.panel(Color("3e4c54"), Vector2(6, 3), 0.0, Color.BLACK, 0.0, "grate"), Vector3(w / 2.0, h, -d / 2.0), Vector3(90, 0, 0))
	P.add(self, P.box(Vector3(0.12, h - 1.3, d)), P.panel(Color("4b5b62"), Vector2(2, 2), 0.0, Color.BLACK, 0.0, "hull"), Vector3(w - 0.06, h - (h - 1.3) / 2.0, -d / 2.0))
	# Franja de color de la categoría y lámpara de techo.
	P.add(self, P.box(Vector3(w, 0.05, 0.05)), P.glow(color.lightened(0.3), 1.1), Vector3(w / 2.0, 0.03, -d + 0.05))
	P.add(self, P.box(Vector3(w * 0.5, 0.06, 0.25)), P.glow(Color("9cdad9"), 1.15), Vector3(w / 2.0, h - 0.04, -d * 0.45))
	# Pantalla con el emblema de la sala.
	P.add(self, P.box(Vector3(1.5, 1.0, 0.08)), P.mat(Color("0a0f22"), 0.6, 0.3), Vector3(w * 0.5, h * 0.62, -d + 0.05))
	P.add(self, P.quad(Vector2(1.36, 0.86)), P.screen(UI.room_tex(room_id), Color(1, 1, 1)), Vector3(w * 0.5, h * 0.62, -d + 0.1))
	# Luz de la sala.
	_light = OmniLight3D.new()
	_light.position = Vector3(w / 2.0, h - 0.5, -d * 0.25)
	_light.omni_range = 6.5
	_light.light_energy = 1.35
	_light.light_specular = 0.6
	_light.omni_attenuation = 1.4
	# Luz de trabajo blanca y cálida, con un toque del color de la sala.
	_light.light_color = Color("fff1dc").lerp(color.lightened(0.4), 0.15)
	_light.shadow_enabled = false
	add_child(_light)
	_furniture = Node3D.new()
	add_child(_furniture)
	_anim = P.furnish(_furniture, category, w, h, d, color)
	# Rótulos: nombre y nivel.
	name_label = label(short_name, 64, UI.TEXT)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_label.position = Vector3(0.2, h - 0.38, 0.16)
	name_label.offset = Vector2(0, 0)
	add_child(name_label)
	_fit_name()
	_level_back = P.add(self, P.box(Vector3(1.3, 0.5, 0.04)), P.mat(Color("122932"), 0.3, 0.5), Vector3(w - 0.8, h - 0.38, 0.03))
	_level_label = label("", 56, UI.CYAN, 8)
	_level_label.position = Vector3(w - 0.8, h - 0.38, 0.07)
	add_child(_level_label)
	_build_shutter()
	_build_upgrade()
	_build_bubble()
	_flash = label("", 120, UI.GOLD, 20)
	_flash.position = Vector3(w / 2.0, h * 0.5, 0.3)
	_flash.visible = false
	add_child(_flash)


func _fit_name() -> void:
	var fs: int = 64
	var f: Font = UI.font("game")
	while fs > 36 and f.get_string_size(short_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * name_label.pixel_size > w - 1.75:
		fs -= 2
	name_label.font_size = fs


func _build_shutter() -> void:
	_shutter = Node3D.new()
	_shutter.position = Vector3(w / 2.0, h, 0.02)
	add_child(_shutter)
	var slats := P.add(_shutter, P.box(Vector3(w - 0.04, h, 0.1)), P.panel(Color("26343f"), Vector2(1, 1), 14.0), Vector3(0, -h / 2.0, 0))
	slats.name = "Slats"
	var hz := P.add(_shutter, P.box(Vector3(w - 0.04, 0.16, 0.14)), P.panel(Color("ffc24a").darkened(0.15), Vector2(12, 1)), Vector3(0, -h + 0.08, 0.01))
	hz.name = "Hazard"
	_plate = label("", 72, UI.GOLD, 14)
	_plate.position = Vector3(0, -h * 0.5, 0.1)
	_shutter.add_child(_plate)


func _build_upgrade() -> void:
	_scaffold = Node3D.new()
	add_child(_scaffold)
	var gold: Material = P.mat(Color("ffc24a"), 0.4, 0.4)
	for k: int in range(3):
		P.add(_scaffold, P.box(Vector3(0.08, h - 0.6, 0.08)), gold, Vector3(0.5 + k * (w - 1.0) / 2.0, (h - 0.6) / 2.0, -0.35))
	for j: int in range(2):
		P.add(_scaffold, P.box(Vector3(w - 0.9, 0.08, 0.08)), gold, Vector3(w / 2.0, 1.0 + j * 1.1, -0.35))
		P.add(_scaffold, P.box(Vector3(w - 0.9, 0.06, 0.5)), P.mat(Color("6a4a35"), 0.0, 0.8), Vector3(w / 2.0, 1.0 + j * 1.1, -0.6))
	_sparks = CPUParticles3D.new()
	_sparks.amount = 24
	_sparks.lifetime = 0.5
	_sparks.direction = Vector3(0, 1, 0.4)
	_sparks.spread = 70.0
	_sparks.initial_velocity_min = 1.5
	_sparks.initial_velocity_max = 3.0
	_sparks.gravity = Vector3(0, -6, 0)
	_sparks.scale_amount_min = 0.03
	_sparks.scale_amount_max = 0.06
	var sm := P.sphere(1.0, 4)
	_sparks.mesh = sm
	_sparks.material_override = P.glow(Color("ffd36a"), 3.0)
	_sparks.position = Vector3(w * 0.5, 2.1, -0.5)
	_scaffold.add_child(_sparks)
	P.add(_scaffold, P.box(Vector3(w - 1.0, 0.22, 0.05)), P.mat(Color("0a0f22"), 0.2, 0.6), Vector3(w / 2.0, 0.42, 0.05))
	_bar_fill = P.add(_scaffold, P.box(Vector3(w - 1.06, 0.16, 0.06)), P.glow(Color("3fd0ff"), 1.6), Vector3(w / 2.0, 0.42, 0.07))
	_timer = label("", 60, Color("3fd0ff"), 12)
	_timer.position = Vector3(w / 2.0, 0.78, 0.1)
	_scaffold.add_child(_timer)
	_scaffold.visible = false


func _build_bubble() -> void:
	_bubble = Node3D.new()
	_bubble.position = Vector3(w - 0.75, h * 0.48, 0.35)
	add_child(_bubble)
	P.add(_bubble, P.sphere(0.42, 16), P.glow(Color("2fb37a"), 0.9), Vector3.ZERO)
	P.add(_bubble, P.torus(0.4, 0.46), P.glow(Color("eafff4"), 1.5), Vector3.ZERO, Vector3(90, 0, 0))
	_bubble_icon = Sprite3D.new()
	_bubble_icon.pixel_size = 0.0045
	_bubble_icon.position = Vector3(0, 0.05, 0.44)
	_bubble_icon.render_priority = 5
	_bubble.add_child(_bubble_icon)
	_bubble_label = label("", 48, Color.WHITE, 10)
	_bubble_label.position = Vector3(0, -0.28, 0.46)
	_bubble.add_child(_bubble_label)
	_bubble.visible = false


# ---------------------------------------------------------------- estado

func walkable() -> bool:
	return built and open_amt > 0.6


func sync_state() -> void:
	var r: Dictionary = Catalog.room(room_id)
	var lvl: int = GameClient.room_level(room_id)
	var now_built: bool = not r.has("unlock") or lvl > 0
	need_bridge = int(r.get("unlock", {}).get("bridge", 0))
	if _known and now_built and not built:
		UI.Sfx.play("upgrade")
	elif _known and now_built and lvl > level:
		_celebrate(lvl)
	if not _known:
		open_amt = 1.0 if now_built else 0.0
	built = now_built
	level = lvl
	_known = true
	_level_label.text = U.t("Nv %d") % level
	_level_label.visible = built
	_level_back.visible = built
	name_label.modulate = UI.TEXT if built else UI.TEXT_DIM
	var can_build: bool = GameClient.room_level("bridge") >= need_bridge
	_plate.text = U.t("Construir") if can_build else U.t("Puente Nv %d") % need_bridge
	_plate.modulate = UI.GOLD if can_build else UI.TEXT_DIM
	tick_state()


func tick_state() -> void:
	var build_q: Dictionary = GameClient.queue("build")
	upgrading = not build_q.is_empty() and str(build_q.get("room", "")) == room_id
	if upgrading:
		remaining = maxf(0.0, float(int(build_q["end"]) - GameClient.server_now()) / 1000.0)
		progress = clampf(1.0 - remaining * 1000.0 / maxf(1.0, float(build_q.get("total", 1))), 0.0, 1.0)
		_timer.text = U.fmt_time(remaining)
		_bar_fill.scale.x = maxf(0.001, progress)
		_bar_fill.position.x = 0.53 + (w - 1.06) * progress / 2.0
	_scaffold.visible = upgrading
	_sparks.emitting = upgrading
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
	var show_b: bool = not pend_key.is_empty() and bubble_pop <= 0.0
	if show_b and not _bubble.visible:
		_bubble.scale = Vector3.ONE * 0.01
		create_tween().tween_property(_bubble, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_bubble.visible = show_b
	if show_b:
		_bubble_icon.texture = UI.icon_tex("res_" + pend_key)
		_bubble_label.text = "+" + U.fmt_num(pend_amount)


func bubble_visible() -> bool:
	return _bubble.visible


func bubble_global() -> Vector3:
	return _bubble.global_position


func pop_bubble() -> void:
	bubble_pop = 1.0
	var tw := create_tween()
	tw.tween_property(_bubble, "scale", Vector3.ONE * 1.4, 0.08)
	tw.tween_property(_bubble, "scale", Vector3.ONE * 0.01, 0.16)
	tw.tween_callback(func() -> void:
		_bubble.visible = false
		_bubble.scale = Vector3.ONE)


func press() -> void:
	var tw := create_tween()
	tw.tween_property(_light, "light_energy", 3.0, 0.06)
	tw.tween_property(_light, "light_energy", 1.25, 0.25)


func _celebrate(lvl: int) -> void:
	UI.Sfx.play("upgrade")
	_flash.text = U.t("¡Nv %d!") % lvl
	_flash.visible = true
	_flash.modulate.a = 1.0
	_flash.position.y = h * 0.45
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_flash, "position:y", h * 0.75, 1.4).set_ease(Tween.EASE_OUT)
	tw.tween_property(_flash, "modulate:a", 0.0, 0.5).set_delay(0.9)
	tw.tween_property(_light, "light_energy", 4.0, 0.12)
	tw.chain().tween_property(_light, "light_energy", 1.25, 0.8)
	tw.chain().tween_callback(func() -> void: _flash.visible = false)


func animate(delta: float) -> void:
	_t += delta
	var target_open: float = 1.0 if built else 0.0
	if not is_equal_approx(open_amt, target_open):
		open_amt = move_toward(open_amt, target_open, delta * 0.7)
	# Persiana: se recoge hacia el techo.
	var closed: float = 1.0 - open_amt
	_shutter.visible = closed > 0.01
	_shutter.scale.y = maxf(0.01, closed)
	_plate.visible = closed > 0.95
	_light.visible = open_amt > 0.05
	_light.light_energy = _light.light_energy if open_amt >= 1.0 else 1.25 * open_amt
	_furniture.visible = open_amt > 0.02
	if _furniture.visible:
		P.animate(_anim, _t, delta)
	if bubble_pop > 0.0:
		bubble_pop = maxf(0.0, bubble_pop - delta * 3.0)
	if _bubble.visible:
		_bubble.position.y = h * 0.48 + sin(_t * 3.0 + col) * 0.08
		_bubble.rotation.y = sin(_t * 1.5) * 0.25
	if upgrading:
		_sparks.position.x = w * (0.3 + 0.4 * (0.5 + 0.5 * sin(_t * 0.8)))
