extends Node3D
## Tripulante 3D de la vista lateral: astronauta con traje EVA de proporciones
## adultas hecho con primitivas (piernas, torso, brazos, mochila y casco con
## visor) y su retrato detrás del visor. Camina por las salas y usa el ascensor.

const P = preload("res://ui/base/side3d/props_3d.gd")
const UI = preload("res://ui/ui.gd")
const FACE = preload("res://assets/shaders/face_disc.gdshader")

const WALK_SPEED: float = 1.55
const RIDE_SPEED: float = 3.2
const TURN_SPEED: float = 9.0

var view                  # la vista lateral (sin tipo: se usan sus constantes y métodos)
var walker_id: String = ""
var deck_row: int = 0
var state: String = "idle"
var target_x: float = 0.0
var target_row: int = 0
var wait: float = 0.0
var phase: float = 0.0
var rng := RandomNumberGenerator.new()

var _body: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _lift: MeshInstance3D
var _yaw: float = 0.0


func setup(portrait: String, suit: Color, index: int, depth: float) -> void:
	rng.seed = hash(walker_id)
	_build(portrait, suit)
	deck_row = 0 if walker_id == "commander" else index % int(view.ROWS)
	var reach: float = maxf(1.5, view.deck_reach_x(deck_row))
	position = Vector3(rng.randf_range(0.6, reach - 0.6), view.deck_floor_y(deck_row), -depth)
	wait = rng.randf_range(0.2, 2.0)


func _build(portrait: String, suit: Color) -> void:
	# Traje EVA de proporciones adultas (≈1,8 m): tela blanca gastada, piezas
	# rígidas grises y el color del tripulante solo en franjas y hombreras.
	var fabric := Color("d9dbd8")
	var hard := Color("8a8f96")
	var boot := Color("3b3e44")
	var accent: Color = P.real_color(suit, 0.75)
	_body = Node3D.new()
	_body.scale = Vector3.ONE * 1.05
	add_child(_body)
	# Piernas (pivote en la cadera para animar el paso).
	for side: int in [-1, 1]:
		var hip := Node3D.new()
		hip.position = Vector3(0.1 * side, 0.86, 0)
		_body.add_child(hip)
		P.add(hip, P.capsule(0.085, 0.5), P.mat(fabric, 0.0, 0.85), Vector3(0, -0.2, 0))
		P.add(hip, P.sphere(0.085, 10), P.mat(hard, 0.5, 0.45), Vector3(0, -0.43, 0.03))
		P.add(hip, P.capsule(0.075, 0.42), P.mat(fabric, 0.0, 0.85), Vector3(0, -0.62, 0))
		P.add(hip, P.box(Vector3(0.15, 0.1, 0.27)), P.mat(boot, 0.3, 0.7), Vector3(0, -0.82, 0.04))
		if side < 0:
			_leg_l = hip
		else:
			_leg_r = hip
	# Torso, cinturón con herramientas y peto rígido.
	P.add(_body, P.capsule(0.17, 0.62), P.mat(fabric, 0.0, 0.85), Vector3(0, 1.17, 0))
	P.add(_body, P.cyl(0.18, 0.18, 0.07), P.mat(hard, 0.6, 0.4), Vector3(0, 0.92, 0))
	P.add(_body, P.box(Vector3(0.26, 0.2, 0.06)), P.mat(hard, 0.6, 0.4), Vector3(0, 1.22, 0.15))
	P.add(_body, P.box(Vector3(0.05, 0.03, 0.02)), P.glow(Color("7cf0b0"), 1.4), Vector3(-0.06, 1.24, 0.185))
	P.add(_body, P.box(Vector3(0.24, 0.04, 0.02)), P.mat(accent, 0.2, 0.6), Vector3(0, 1.36, 0.16))
	# Mochila de soporte vital.
	P.add(_body, P.box(Vector3(0.3, 0.42, 0.16)), P.mat(Color("b9bcbf"), 0.4, 0.5), Vector3(0, 1.2, -0.2))
	P.add(_body, P.cyl(0.035, 0.035, 0.36), P.mat(hard, 0.7, 0.35), Vector3(0.11, 1.22, -0.29))
	# Brazos (pivote en el hombro) con hombreras del color del tripulante.
	for side2: int in [-1, 1]:
		var sh := Node3D.new()
		sh.position = Vector3(0.22 * side2, 1.42, 0)
		_body.add_child(sh)
		P.add(sh, P.sphere(0.09, 10), P.mat(accent, 0.2, 0.6), Vector3(0, 0, 0))
		P.add(sh, P.capsule(0.06, 0.34), P.mat(fabric, 0.0, 0.85), Vector3(0, -0.17, 0))
		P.add(sh, P.capsule(0.055, 0.3), P.mat(fabric, 0.0, 0.85), Vector3(0, -0.45, 0.02))
		P.add(sh, P.sphere(0.065, 8), P.mat(Color("6d7178"), 0.3, 0.6), Vector3(0, -0.63, 0.03))
		if side2 < 0:
			_arm_l = sh
		else:
			_arm_r = sh
	# Cabeza: casco blanco, anillo de cuello y visor polarizado con el retrato detrás.
	var head := Node3D.new()
	head.position = Vector3(0, 1.66, 0)
	_body.add_child(head)
	P.add(head, P.cyl(0.13, 0.15, 0.06), P.mat(hard, 0.7, 0.35), Vector3(0, -0.15, 0))
	P.add(head, P.sphere(0.16, 16), P.mat(Color("e8e9e6"), 0.15, 0.4), Vector3(0, 0, -0.02))
	var face := MeshInstance3D.new()
	face.mesh = P.quad(Vector2(0.25, 0.25))
	var fm := ShaderMaterial.new()
	fm.shader = FACE
	fm.set_shader_parameter("portrait", UI.portrait_tex(portrait))
	fm.set_shader_parameter("ring", Color("2a2d33"))
	face.material_override = fm
	face.position = Vector3(0, 0.0, 0.15)
	head.add_child(face)
	P.add(head, P.sphere(0.135, 14), P.glass(Color("c89a4a"), 0.28), Vector3(0, 0.0, 0.035))
	P.add(head, P.box(Vector3(0.05, 0.03, 0.03)), P.glow(Color("fff2d8"), 2.2), Vector3(0.12, 0.08, 0.1))
	# Plataforma del ascensor (visible mientras viaja).
	_lift = P.add(self, P.box(Vector3(1.6, 0.1, 1.2)), P.panel(Color("7d838c"), Vector2(2, 1), 0.0, Color.BLACK, 0.0, "floor"), Vector3(0, -0.05, 0))
	_lift.visible = false


func _process(delta: float) -> void:
	if not view.active:
		return
	var floor_y: float = view.deck_floor_y(deck_row)
	var walking: bool = false
	match state:
		"idle":
			wait -= delta
			if wait <= 0.0:
				_choose_next()
		"walk", "to_elev":
			var dx: float = target_x - position.x
			if absf(dx) < 0.04:
				position.x = target_x
				if state == "to_elev":
					state = "ride"
				else:
					state = "idle"
					wait = rng.randf_range(1.2, 4.5)
			else:
				position.x += signf(dx) * minf(absf(dx), WALK_SPEED * delta)
				walking = true
				_turn_to(signf(dx) * 0.75, delta)  # de tres cuartos: se le ve la cara
			position.y = floor_y
		"ride":
			var ty: float = view.deck_floor_y(target_row)
			var dy: float = ty - position.y
			if absf(dy) < 0.03:
				position.y = ty
				deck_row = target_row
				target_x = rng.randf_range(0.8, maxf(1.0, view.deck_reach_x(deck_row) - 0.6))
				state = "walk"
			else:
				position.y += signf(dy) * minf(absf(dy), RIDE_SPEED * delta)
	if state == "idle" or state == "ride":
		_turn_to(0.0, delta)  # mira hacia el jugador cuando se detiene
	# Si la sala de delante se cerró, no la atraviesa.
	if state == "walk":
		var reach: float = view.deck_reach_x(deck_row)
		if reach > 0.0:
			target_x = minf(target_x, reach - 0.6)
	_lift.visible = state == "ride" or (state == "to_elev" and position.x < 0.0)
	_animate(walking, delta)


func _turn_to(yaw: float, delta: float) -> void:
	_yaw = lerpf(_yaw, yaw, minf(1.0, delta * TURN_SPEED))
	_body.rotation.y = _yaw


func _animate(walking: bool, delta: float) -> void:
	if walking:
		phase += delta * 8.5
	else:
		phase = lerpf(phase, roundf(phase / PI) * PI, minf(1.0, delta * 6.0))
	var s: float = sin(phase)
	_leg_l.rotation.x = s * 0.55
	_leg_r.rotation.x = -s * 0.55
	_arm_l.rotation.x = -s * 0.5
	_arm_r.rotation.x = s * 0.5
	_body.position.y = absf(s) * 0.05 if walking else sin(Time.get_ticks_msec() / 600.0 + rng.seed % 7) * 0.012


func _choose_next() -> void:
	var p_ride: float = 0.12 if walker_id == "commander" else 0.3
	if rng.randf() < p_ride:
		var other: Array = []
		for r: int in range(int(view.ROWS)):
			if r != deck_row and view.deck_reach_x(r) > 0.0:
				other.append(r)
		if not other.is_empty():
			target_row = int(other[rng.randi() % other.size()])
			target_x = view.ELEV_X
			state = "to_elev"
			return
	target_x = rng.randf_range(0.8, maxf(1.0, view.deck_reach_x(deck_row) - 0.6))
	state = "walk"
