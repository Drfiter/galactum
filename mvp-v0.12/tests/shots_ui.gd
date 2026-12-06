extends Node
## Capturas de toda la interfaz (rework de UI): portada, HUD en nave y mapa,
## ficha contextual, flota y cada ventana. Uso:
##   GALACTUM_SHOTS_DIR=C:/ruta/ godot --path . --resolution 1600x900 res://tests/shots_ui.tscn
## GALACTUM_SHOTS_SET=quick captura sólo las pantallas principales.

var out_dir: String = OS.get_environment("GALACTUM_SHOTS_DIR")
var quick: bool = OS.get_environment("GALACTUM_SHOTS_SET") == "quick"

const WINDOWS: Array = [
	["missions", {}], ["reports", {}], ["alliance", {}], ["inventory", {}], ["elements", {}],
	["settings", {}], ["galaxy", {}], ["shop", {}], ["login", {}], ["events", {}], ["crew", {}],
	["commander", {}], ["armory", {}], ["research", {}], ["liveops", {}], ["expedition", {}],
	["endgame", {}], ["room", {"room": "hangar"}], ["room", {"room": "bridge"}],
]


func _ready() -> void:
	if not out_dir.is_empty() and not out_dir.ends_with("/"):
		out_dir += "/"
	var title: Node = load("res://ui/title.tscn").instantiate()
	get_tree().root.add_child.call_deferred(title)
	await get_tree().create_timer(1.2).timeout
	await shot("00_title")
	title.queue_free()
	GameClient.start_local("Mateo", "p05", true)
	var game: Node = load("res://ui/game.tscn").instantiate()
	get_tree().root.add_child.call_deferred(game)
	await get_tree().create_timer(2.5).timeout
	await shot("01_base")
	game.toast("Construcción completada: Hangar nivel 2", "success")
	game.toast("Recursos insuficientes", "error")
	await get_tree().create_timer(0.4).timeout
	await shot("02_toasts")
	await get_tree().create_timer(4.5).timeout
	game.show_map()
	await get_tree().create_timer(1.0).timeout
	await shot("03_map")
	game.goto_mission({"event": "gather_started"})
	await get_tree().create_timer(1.0).timeout
	await shot("04_popup")
	var e: Dictionary = GameClient.entities.get(game.map_view.selected_id, {})
	if not e.is_empty():
		game.open_fleet_dialog("gather", e)
		await get_tree().create_timer(0.6).timeout
		await shot("05_fleet")
		game.close_all_panels()
	game.hud.hide_popup()
	game.show_base()
	await get_tree().create_timer(0.6).timeout
	if quick:
		for w: Array in [["shop", {}], ["room", {"room": "hangar"}], ["missions", {}]]:
			await _window(game, w)
		get_tree().quit()
		return
	for w: Array in WINDOWS:
		await _window(game, w)
	game.confirm("¿Mejorar el Hangar al nivel 2?", func() -> void: pass, "Mejorar", "GoldButton")
	await get_tree().create_timer(0.5).timeout
	await shot("30_confirm")
	game.close_all_panels()
	await get_tree().create_timer(0.3).timeout
	game.show_reward({"credits": 500, "dark_matter": 20, "copper": 1200}, "Misión completada")
	await get_tree().create_timer(0.8).timeout
	await shot("31_reward")
	game.close_all_panels()
	get_tree().quit()


func _window(game: Node, w: Array) -> void:
	game.close_all_panels()
	await get_tree().create_timer(0.25).timeout
	game.open_panel(w[0], w[1])
	await get_tree().create_timer(0.7).timeout
	var suffix: String = str(w[1].get("room", ""))
	await shot("1x_" + str(w[0]) + ("_" + suffix if not suffix.is_empty() else ""))


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir + name + ".png")
	print("shot ", name)
