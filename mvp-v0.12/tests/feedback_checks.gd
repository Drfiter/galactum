extends Node
## Pruebas de regresión de los errores reportados en el feedback del 26/10/2026.
## Arrancan el juego completo (cliente + servidor embebido) y simulan al jugador.
## Ejecutar:  godot --headless --path . res://tests/feedback_checks.tscn

const U = preload("res://shared/util.gd")

var game: Node
var passed: int = 0
var failed: int = 0
var chat_log: Array = []


func _ready() -> void:
	print("== Galactum: pruebas del feedback ==")
	GameClient.start_local("Mateo", "p05", true)
	GameClient.chat_received.connect(func(m: Dictionary) -> void: chat_log.append(m))
	game = load("res://ui/game.tscn").instantiate()
	get_tree().root.add_child.call_deferred(game)
	# Arranque completo (generación de la galaxia, bienvenida y encuadre de la
	# nave) antes de simular toques.
	await _wait(3.0)
	await test_popup_tap_survives_refresh()
	await test_menu_bar_waits_after_popup()
	await test_coords_follow_relocation()
	test_no_internal_state_names()
	await test_deck_labels_fit()
	await test_side_view()
	await test_ship_hulls()
	await test_alliance_chat_tags()
	test_no_commander_named_like_crew()
	await test_audio()
	await test_ui_system()
	print("== %d OK, %d FALLIDAS ==" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


func check(cond: bool, name: String) -> void:
	if cond:
		passed += 1
		print("  [OK]   ", name)
	else:
		failed += 1
		print("  [FAIL] ", name)


## Error 1: tocar Cazar debe abrir el envío de flota aunque llegue una
## actualización del servidor entre el toque y el soltar.
func test_popup_tap_survives_refresh() -> void:
	game.show_map()
	await _wait(0.5)
	game.goto_mission({"event": "xeno_hunted"})
	await _wait(0.6)
	var hud: Control = game.hud
	var btn: Button = _find_button(hud.popup, U.t("Cazar"))
	check(btn != null, "la tarjeta de la xenoforma muestra el botón Cazar")
	if btn == null:
		return
	var at: Vector2 = btn.get_global_rect().get_center()
	_mouse(at, true)
	GameClient.player_updated.emit()   # llega una actualización a mitad del toque
	await get_tree().process_frame
	await get_tree().process_frame
	var alive: bool = is_instance_valid(btn) and btn.is_inside_tree()
	check(alive, "el botón sigue vivo tras la actualización")
	if not alive:
		# Diagnóstico para fallos intermitentes (p. ej. la xenoforma murió a
		# manos de un bot justo en ese instante).
		print("    diag: tarjeta_visible=%s entidad=%s existe=%s ventanas=%d" % [str(hud.popup.visible), hud.popup_entity_id, str(GameClient.entities.has(hud.popup_entity_id)), game.modal_root.get_child_count()])
	_mouse(at, false)
	await _wait(0.4)
	check(game.modal_root.get_child_count() > 0, "soltar sobre Cazar abre el envío de flota")
	game.close_all_panels()
	hud.hide_popup()
	game.map_view.clear_selection()
	await _wait(0.6)


## Error 1 (b): al cerrar la tarjeta, la barra inferior no reaparece de
## inmediato bajo el dedo.
func test_menu_bar_waits_after_popup() -> void:
	var hud: Control = game.hud
	game.goto_mission({"event": "xeno_hunted"})
	await _wait(0.5)
	hud.hide_popup()
	await get_tree().process_frame
	await get_tree().process_frame
	check(not hud.menu_bar.visible, "la barra inferior sigue oculta justo después de cerrar la tarjeta")
	await _wait(0.6)
	check(hud.menu_bar.visible, "la barra inferior vuelve a aparecer después")


## Error 2: tras reubicar la Astronave, el indicador de coordenadas debe
## mostrar la nueva posición (la cámara acompaña a la nave).
func test_coords_follow_relocation() -> void:
	game.show_map()
	var hud: Control = game.hud
	var home: Vector2 = GameClient.base_pos()
	game.focus_tile(home)
	await _wait(0.8)
	var sent: bool = false
	for off: Vector2i in [Vector2i(14, 6), Vector2i(-12, 8), Vector2i(10, -12), Vector2i(-14, -6), Vector2i(18, 0), Vector2i(0, 18)]:
		var ok: Array = [false]
		var t: Vector2i = Vector2i(home) + off
		GameClient.intent("relocate", {"x": t.x, "y": t.y}, func(success: bool, _p: Dictionary) -> void: ok[0] = success)
		await _wait(0.3)
		if ok[0]:
			sent = true
			break
	check(sent, "la Astronave inicia el viaje")
	for i: int in range(60):
		U.debug_offset_ms += 1000
		await _wait(0.03)
	await _wait(1.5)
	var now_pos: Vector2 = GameClient.base_pos()
	check(now_pos.distance_to(home) > 5.0, "la Astronave llegó a otra posición (%s -> %s)" % [str(home), str(now_pos)])
	var c: Vector2 = game.map_view.center_tiles()
	check(c.distance_to(now_pos) <= 2.0, "el indicador muestra la nueva posición (%s, nave en %s)" % [hud.coords_label.text, str(now_pos)])


## Error 3: ningún texto visible debe mostrar nombres internos de estado
## como "(TRAVELING)".
func test_no_internal_state_names() -> void:
	var re := RegEx.create_from_string("\\((TRAVELING|ANCHORED|OUTBOUND|RETURNING|WORKING)\\)")
	var hits: Array = []
	var f := FileAccess.open("res://data/i18n_en.json", FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	for k: String in d:
		if re.search(k) != null or re.search(str(d[k])) != null:
			hits.append(k)
	for path: String in ["res://ui/game.gd", "res://ui/hud/hud.gd", "res://ui/base/base_view.gd"]:
		var src: String = FileAccess.get_file_as_string(path)
		for m: RegExMatch in re.search_all(src):
			hits.append(path + ": " + m.get_string())
	check(hits.is_empty(), "sin nombres internos de estado en textos visibles %s" % str(hits))


## Error 4: los nombres de las salas no deben quedar bajo la barra de colas
## ni bajo la barra inferior.
func test_deck_labels_fit() -> void:
	game.show_base()
	await _wait(0.8)
	var labels: Rect2 = game.deck.labels_screen_rect()
	var top: float = game.base_view.free_area_top()
	var bottom: float = game.hud.menu_bar.get_global_rect().position.y
	var left: float = game.hud.mission_card.get_global_rect().end.x
	print("  cubierta: etiquetas=%s  zona libre: y %d..%d, x desde %d" % [str(labels), int(top), int(bottom), int(left)])
	check(labels.position.y >= top, "ninguna etiqueta queda bajo la barra de colas")
	check(labels.end.y <= bottom, "ninguna etiqueta queda bajo la barra inferior")
	check(labels.position.x >= left, "ninguna etiqueta queda bajo la tarjeta de misiones")


## Error 5: en el chat de la alianza, cada combate entre comandantes debe
## mostrar quién es de tu alianza (antes el aliado salía sin etiqueta y el
## mensaje parecía una pelea entre otras alianzas).
func test_alliance_chat_tags() -> void:
	var my_tag: String = "[%s]" % str(GameClient.me.get("tag", ""))
	chat_log.clear()
	for i: int in range(120):
		U.debug_offset_ms += 10000
		await _wait(0.02)
	await _wait(0.5)
	var combats: int = 0
	var bad: Array = []
	for m: Dictionary in chat_log:
		var text: String = str(m.get("text", ""))
		if str(m.get("kind", "")) != "system" or not text.contains("["):
			continue
		combats += 1
		if not text.contains(my_tag):
			bad.append(text)
	print("  chat: %d mensajes de sistema con comandantes, %d sin la etiqueta %s" % [combats, bad.size(), my_tag])
	for t: String in bad.slice(0, 3):
		print("    ej.: ", t)
	check(combats > 0, "hubo combates de la alianza durante la simulación")
	check(bad.is_empty(), "todos los combates del chat muestran la etiqueta de tu alianza")


## Error 7: ningún comandante (bot o humano) se llama igual que un tripulante.
func test_no_commander_named_like_crew() -> void:
	var crew_names: Dictionary = {}
	for pid: String in Catalog.portraits:
		crew_names[U.t(str(Catalog.portraits[pid].get("name", ""))).to_lower()] = true
		crew_names[str(Catalog.portraits[pid].get("name", "")).to_lower()] = true
	var clash: Array = []
	for p: Dictionary in GameClient.local_server.state["players"].values():
		if crew_names.has(str(p.get("name", "")).to_lower()):
			clash.append(p["name"])
	check(clash.is_empty(), "ningún comandante se llama como un tripulante %s" % str(clash))


## Naves de la tienda: se compran con MO, se equipan, viajan al mapa y a la
## vista lateral, y los bots lucen cascos distintos.
func test_ship_hulls() -> void:
	var srv: Node = GameClient.local_server
	var p: Dictionary = srv.player(str(GameClient.me.get("id", "")))
	check(Catalog.hulls().size() >= 6, "la tienda ofrece la Astronave y las 5 naves nuevas")
	var missing: Array = []
	for h: Dictionary in Catalog.hulls():
		if not ResourceLoader.exists(str(h["model"])):
			missing.append(h["id"])
		if not ResourceLoader.exists("res://assets/models/naves/%s_preview.png" % h["id"]):
			missing.append(str(h["id"]) + "_preview")
	check(missing.is_empty(), "cada nave tiene su modelo 3D y su imagen de tienda %s" % str(missing))
	check(Catalog.hull_of(p) == Catalog.default_hull(), "un comandante nuevo luce la Astronave Pionera")
	var mo0: Variant = p["resources"].get("dark_matter", 0)
	p["resources"]["dark_matter"] = 0
	check(not bool(srv.shop.buy_hull(p, "aurora").get("ok", false)), "sin Materia Oscura no se puede comprar una nave")
	p["resources"]["dark_matter"] = 10000
	var r: Dictionary = srv.shop.buy_hull(p, "aurora")
	check(bool(r.get("ok", false)) and int(p["resources"]["dark_matter"]) == 10000 - int(Catalog.hull("aurora")["price_mo"]), "comprar el Corsario Aurora cobra su precio en MO")
	check(Catalog.hull_of(p) == "aurora", "la nave comprada queda equipada")
	check(str(srv._entity_view(str(p["base_id"]), U.now_ms()).get("ship", "")) == "aurora", "el mapa muestra a todos el casco equipado")
	check(str(srv.shop.buy_hull(p, "aurora").get("code", "")) == "ALREADY_BOUGHT", "no se puede comprar dos veces la misma nave")
	check(str(srv.shop.equip_hull(p, "leviathan").get("code", "")) == "NOT_OWNED", "no se puede equipar una nave que no se tiene")
	await _wait(0.8)
	game.show_base()
	await _wait(0.5)
	check(game.deck_side._hull_id == "aurora", "la vista lateral muestra el casco equipado")
	check(bool(srv.shop.equip_hull(p, "astronave").get("ok", false)) and Catalog.hull_of(p) == "astronave", "se puede volver a la Astronave Pionera")
	var bot_hulls: Dictionary = {}
	for o: Dictionary in srv.state["players"].values():
		if bool(o.get("is_bot", false)):
			bot_hulls[Catalog.hull_of(o)] = true
	check(bot_hulls.size() >= 3, "los bots lucen naves distintas en el mapa (%d cascos)" % bot_hulls.size())
	p["resources"]["dark_matter"] = mo0
	await _wait(0.5)


## Error 6: el juego no tenía sonido ni música.
func test_audio() -> void:
	var Sfx: GDScript = load("res://ui/audio.gd")
	var ok_len: bool = true
	for k: String in Sfx.SOUNDS:
		if (Sfx.SOUNDS[k] as AudioStream).get_length() <= 0.0:
			ok_len = false
	check(ok_len and Sfx.SOUNDS.size() >= 9, "%d efectos de sonido cargados" % Sfx.SOUNDS.size())
	check((Sfx.MUSIC as AudioStream).get_length() >= 30.0, "música de %.0f s cargada" % (Sfx.MUSIC as AudioStream).get_length())
	var audio: Node = Sfx.get_instance()
	audio.set_music_enabled(true)
	audio.set_sfx_enabled(true)
	check(audio.is_music_playing(), "la música suena durante la partida")
	var clicks: int = int(audio.played.get("click", 0))
	game.open_panel("settings")
	await _wait(0.5)
	var b: Button = game.modal_root.find_child("Audio_sfx", true, false) as Button
	check(b != null, "el Menú tiene el interruptor de Efectos")
	await _wait(0.1)
	var btn: Button = game.modal_root.find_child("Audio_music", true, false) as Button
	if btn != null:
		btn.pressed.emit()
	check(int(audio.played.get("click", 0)) > clicks, "los botones hacen clic")
	check(not audio.is_music_playing(), "el interruptor de Música la apaga")
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	check(cfg.get_value("audio", "music", true) == false, "la preferencia de Música se guarda")
	if btn != null:
		btn.pressed.emit()
	check(audio.is_music_playing(), "el interruptor de Música la vuelve a encender")
	audio.set_sfx_enabled(false)
	var before: int = int(audio.played.get("collect", 0))
	Sfx.play("collect")
	check(int(audio.played.get("collect", 0)) == before, "con Efectos apagados no suena nada")
	audio.set_sfx_enabled(true)
	game.close_all_panels()


## Rework de UI: el tema define las variaciones del sistema de diseño, las
## ventanas usan su estilo, la barra inferior conserva sus acciones y la opción
## "Animaciones reducidas" se guarda y se puede revertir.
func test_ui_system() -> void:
	var UI: GDScript = load("res://ui/ui.gd")
	var Motion: GDScript = load("res://ui/motion.gd")
	var th: Theme = ThemeDB.get_default_theme()
	var ok_vars: bool = true
	for v: String in ["GameWindow", "WindowHeader", "CardViolet", "HudCard", "IdentityDeck", "TelemetryDeck", "CurrencyDeck", "ObjectiveDeck", "Dock", "DockGroup", "CommandButton", "FeatureButton", "GoldButton"]:
		if th.get_type_variation_base(v) == &"":
			ok_vars = false
	check(ok_vars, "el tema global tiene las variaciones del sistema de diseño")
	var dock_buttons: Array[Node] = game.hud.menu_bar.find_children("*", "Button", true, false)
	check(game.hud.menu_bar.theme_type_variation == "Dock" and dock_buttons.size() == 8, "el dock modular conserva sus 8 acciones")
	var lbl: Label = UI.label("x", 9)
	check(lbl.get_theme_font_size("font_size") >= UI.MIN_FONT, "ningún texto queda bajo el tamaño mínimo")
	lbl.free()
	var w: Control = game.open_panel("settings")
	await _wait(0.4)
	check(w.theme_type_variation == "GameWindow", "las ventanas usan el estilo de ventana del juego")
	var mt: Button = game.modal_root.find_child("MotionToggle", true, false) as Button
	check(mt != null, "el Menú tiene la opción de animaciones")
	var was: bool = Motion.reduced
	if mt != null:
		mt.pressed.emit()
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	check(Motion.reduced != was and bool(cfg.get_value("ui", "reduce_motion", was)) == Motion.reduced, "la opción de animaciones reducidas cambia y se guarda")
	if mt != null:
		mt.pressed.emit()
	check(Motion.reduced == was, "la opción de animaciones se puede revertir")
	game.close_all_panels()
	await _wait(0.2)
	var rp: Control = game.open_panel("research")
	await _wait(0.3)
	check(rp.find_children("Research_*", "Button", true, false).size() > 0, "el árbol de investigación muestra tecnologías en cualquier idioma")
	game.close_all_panels()


func _mouse(pos: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	get_viewport().push_input(ev, true)


func _find_button(root: Node, text_part: String) -> Button:
	for ch: Node in root.find_children("*", "Button", true, false):
		var b: Button = ch
		if b.is_queued_for_deletion():
			continue
		var txt: String = b.text
		for l: Node in b.find_children("*", "Label", true, false):
			txt += " " + (l as Label).text
		if txt.contains(text_part):
			return b
	return null


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


## Vista lateral de la nave: todas las salas, estado abierto/cerrado según lo
## construido, tripulantes caminando y cambio a la vista 3D y de vuelta.
func test_side_view() -> void:
	game.set_side_view(false)
	game.show_base()
	await _wait(0.5)
	check(game.deck == game.deck_3d and game.deck_3d.camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "las instalaciones se pueden ver desde arriba con cámara ortográfica")
	game.set_side_view(true)
	await _wait(0.3)
	var sv: Node3D = game.deck_side
	check(game.deck == sv and sv.visible, "la vista lateral sigue disponible")
	check(sv.rooms.size() == Catalog.room_order.size(), "la vista lateral tiene todas las salas del catálogo (%d)" % sv.rooms.size())
	var ok_state: bool = true
	for id: String in sv.rooms:
		var built: bool = not Catalog.room(id).has("unlock") or GameClient.room_level(id) > 0
		if sv.rooms[id].built != built:
			ok_state = false
	check(ok_state, "cada sala aparece abierta si está construida y con persiana si no")
	var crew_active: int = (GameClient.me.get("crew", {}).get("active", []) as Array).size()
	check(sv._walkers.size() == 1 + crew_active, "camina el Comandante y cada tripulante activo (%d)" % sv._walkers.size())
	check(sv.deck_reach_x(0) > 0.0, "la cubierta del Puente es transitable")
	game.set_side_view(false)
	await _wait(0.3)
	check(game.deck == game.deck_3d and not sv.visible, "el botón cambia a la cubierta 3D")
	game.set_side_view(true)
	await _wait(0.3)
	check(game.deck == sv and sv.visible, "y vuelve a la vista lateral")
