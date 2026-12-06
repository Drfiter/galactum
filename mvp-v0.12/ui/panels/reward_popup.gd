extends "res://ui/panels/window.gd"
## Ventana de recompensa obtenida.


func _init() -> void:
	desired_size = Vector2(620, 380)


func window_title() -> String:
	return U.t("¡Recompensa!")


func window_icon() -> String:
	return "ui_gift"


func build() -> void:
	var t := UI.wrap(UI.label(str(args.get("title", "")), 20, UI.GOLD, "bold"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(t)
	var c := UI.panel("CardGold")
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var center := CenterContainer.new()
	c.add_child(center)
	# Cada recompensa como ficha propia, que entra escalonada (celebración
	# breve: no retrasa el botón, que funciona desde el primer cuadro).
	var row := UI.flow(14, 10)
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.custom_minimum_size.x = 520
	var reward: Dictionary = args.get("reward", {})
	for k: String in reward:
		var tile := PanelContainer.new()
		var st := UI.sb(Color("2a1f0e"), Color(UI.GOLD, 0.45), UI.CUT_S, 1, 8)
		st.content_margin_left = 14
		st.content_margin_right = 14
		tile.add_theme_stylebox_override("panel", st)
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tv := UI.vbox(4, BoxContainer.ALIGNMENT_CENTER)
		var ic := UI.icon(UI.res_icon_name(k), 44)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tv.add_child(ic)
		var counted: bool = Catalog.items_by_id.has(k) or Catalog.materials_by_id.has(k)
		var amount := UI.label(("×%d" % int(reward[k])) if counted else "+" + U.fmt_num(int(reward[k])), 20, UI.GREEN if not counted else UI.GOLD, "bold")
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tv.add_child(amount)
		var nm := UI.label(Catalog.res_name(k), 13, UI.TEXT_DIM)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tv.add_child(nm)
		tile.add_child(tv)
		row.add_child(tile)
	center.add_child(row)
	body.add_child(c)
	get_tree().process_frame.connect(func() -> void:
		if is_instance_valid(row):
			UI.Motion.stagger(row, 0.07), CONNECT_ONE_SHOT)
	var ok := UI.button(U.t("¡Genial!"), "GoldButton", "ui_check", Vector2(220, 56))
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.pressed.connect(close_window)
	body.add_child(ok)
