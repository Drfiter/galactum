extends Node
## Capturas de la vista lateral de la nave: salas abiertas, mejora en curso,
## producción para recolectar y una sala de Fase 2 que abre su persiana.
## Ejecutar con pantalla:  godot --path . res://tests/shots_side.tscn

const U = preload("res://shared/util.gd")
var game: Node
var out_dir: String = OS.get_environment("GALACTUM_SHOTS_DIR") if not OS.get_environment("GALACTUM_SHOTS_DIR").is_empty() else "user://"


func _ready() -> void:
	GameClient.start_local("Mateo", "p05", true)
	game = load("res://ui/game.tscn").instantiate()
	get_tree().root.add_child.call_deferred(game)
	await _wait(2.0)
	if not game.side_view:
		game.set_side_view(true)
	game.show_base()
	await _wait(1.5)
	await shot("S1_nave_lateral")
	# Zoom sobre el Puente para ver de cerca salas y tripulantes.
	if game.deck.has_method("_set_zoom"):
		game.deck._set_zoom(2.4, game.deck.building_screen_pos("sensors"))
		await _wait(0.8)
		await shot("S1b_zoom")
		game.deck._set_zoom(1.0, Vector2.ZERO)
	# Producción acumulada: burbujas para recolectar.
	U.debug_offset_ms += 8 * 60 * 1000
	await _wait(1.0)
	await shot("S2_produccion")
	# Mejora en curso: andamio, chispas, barra y tiempo.
	await _intent("upgrade_room", {"room": "factory"})
	U.debug_offset_ms += 6000
	await _wait(1.2)
	await shot("S3_mejora")
	# Termina la mejora: destello «¡Nv 2!».
	U.debug_offset_ms += 60000
	await _wait(0.6)
	await shot("S4_mejora_lista")
	# Sala nueva: la persiana sube.
	await _intent("upgrade_room", {"room": "cantina"})
	U.debug_offset_ms += 10 * 60 * 1000
	await _wait(0.7)
	await shot("S5_persiana_subiendo")
	await _wait(1.5)
	await shot("S6_sala_abierta")
	get_tree().quit()


func _intent(action: String, params: Dictionary) -> void:
	var done: Array = [false]
	GameClient.intent(action, params, func(ok: bool, payload: Dictionary) -> void:
		print(action, " -> ", ok, " ", payload.get("message", ""))
		done[0] = true)
	for i: int in range(40):
		if done[0]:
			break
		await _wait(0.05)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir + name + ".png")
	print("shot ", name)
