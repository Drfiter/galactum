extends Node
## Capturas de las naves de la flota: pestaña Naves de la tienda, vista lateral
## realista con el casco equipado y naves distintas en el mapa.
## Ejecutar con pantalla:  godot --path . res://tests/shots_naves.tscn

const U = preload("res://shared/util.gd")
var game: Node
var out_dir: String = OS.get_environment("GALACTUM_SHOTS_DIR") if not OS.get_environment("GALACTUM_SHOTS_DIR").is_empty() else "user://"


func _ready() -> void:
	GameClient.start_local("Mateo", "p05", true)
	game = load("res://ui/game.tscn").instantiate()
	get_tree().root.add_child.call_deferred(game)
	await _wait(2.0)
	var srv: Node = GameClient.local_server
	var p: Dictionary = srv.player(str(GameClient.me.get("id", "")))
	p["resources"]["dark_matter"] = 5000
	if not game.side_view:
		game.set_side_view(true)
	game.show_base()
	await _wait(1.5)
	await shot("N1_lateral_astronave")
	await _intent("buy_hull", {"ship": "lance"})
	await _wait(1.0)
	await shot("N2_lateral_lanza")
	game.deck._set_zoom(2.4, game.deck.building_screen_pos("sensors"))
	await _wait(0.8)
	await shot("N3_lateral_zoom")
	game.deck._set_zoom(1.0, Vector2.ZERO)
	game.open_panel("shop", {"tab": "ships"})
	await _wait(0.8)
	await shot("N4_tienda_naves")
	game.close_all_panels()
	game.show_map()
	await _wait(1.0)
	# Busca la nave de un bot cercana para ver cascos distintos lado a lado.
	var mine: Vector2 = Vector2(GameClient.base_pos())
	var best: Vector2 = mine
	var best_d: float = 1e9
	for e: Dictionary in srv.world.entities().values():
		if str(e.get("kind", "")) == "base" and str(e.get("owner", "")).begins_with("bot_"):
			var pos := Vector2(float(e["pos"][0]), float(e["pos"][1]))
			if pos.distance_to(mine) < best_d:
				best_d = pos.distance_to(mine)
				best = pos
	game.focus_tile((mine + best) / 2.0)
	game.map_view.set_zoom(1.4)
	await _wait(1.5)
	await shot("N5_mapa")
	game.focus_tile(best)
	game.map_view.set_zoom(2.2)
	await _wait(1.5)
	await shot("N6_mapa_bot")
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
