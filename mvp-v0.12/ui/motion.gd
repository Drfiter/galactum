extends RefCounted
## Movimiento de la interfaz (docs/UI_SISTEMA_DISENO.md, sección 6).
## Todas las animaciones pasan por aquí para respetar "Animaciones reducidas":
## con la opción activa las duraciones son 0 y no hay pulsos permanentes.
## Son tweens cortos sobre scale/modulate: no mueven layout ni bloquean toques.

const SETTINGS_PATH: String = "user://settings.cfg"
const FAST: float = 0.10
const MED: float = 0.18
const SLOW: float = 0.32

static var reduced: bool = false
static var _loaded: bool = false


static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		reduced = bool(cfg.get_value("ui", "reduce_motion", false))


static func set_reduced(on: bool) -> void:
	reduced = on
	_loaded = true
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("ui", "reduce_motion", on)
	cfg.save(SETTINGS_PATH)


static func enabled() -> bool:
	load_settings()
	return not reduced and DisplayServer.get_name() != "headless"


static func _tween(c: Node) -> Tween:
	if not is_instance_valid(c) or not c.is_inside_tree():
		return null
	return c.create_tween()


## Aparición: escala desde `from_scale` y fundido. El pivote es el centro.
static func pop_in(c: Control, from_scale: float = 0.95, dur: float = MED, delay: float = 0.0) -> void:
	if not enabled():
		c.modulate.a = 1.0
		c.scale = Vector2.ONE
		return
	c.pivot_offset = c.size / 2.0 if c.size != Vector2.ZERO else c.custom_minimum_size / 2.0
	c.scale = Vector2(from_scale, from_scale)
	c.modulate.a = 0.0
	var tw := _tween(c)
	if tw == null:
		c.scale = Vector2.ONE
		c.modulate.a = 1.0
		return
	tw.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale", Vector2.ONE, dur).set_delay(delay)
	tw.tween_property(c, "modulate:a", 1.0, dur * 0.7).set_delay(delay)


static func fade_in(c: CanvasItem, dur: float = MED) -> void:
	if not enabled():
		c.modulate.a = 1.0
		return
	c.modulate.a = 0.0
	var tw := _tween(c)
	if tw == null:
		c.modulate.a = 1.0
		return
	tw.tween_property(c, "modulate:a", 1.0, dur)


## Respuesta de pulsación: se comprime al bajar y vuelve al soltar.
static func press(b: BaseButton) -> void:
	b.button_down.connect(func() -> void:
		if not enabled():
			return
		b.pivot_offset = b.size / 2.0
		var tw := _tween(b)
		if tw != null:
			tw.tween_property(b, "scale", Vector2(0.96, 0.96), FAST * 0.6))
	b.button_up.connect(func() -> void:
		if b.scale == Vector2.ONE:
			return
		var tw := _tween(b)
		if tw == null:
			b.scale = Vector2.ONE
			return
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "scale", Vector2.ONE, FAST * 1.5))


## Pulso único para llamar la atención (desbloqueo, recompensa, aviso).
static func pulse(c: Control, amount: float = 1.08, dur: float = SLOW) -> void:
	if not enabled():
		return
	c.pivot_offset = c.size / 2.0
	var tw := _tween(c)
	if tw == null:
		return
	tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale", Vector2(amount, amount), dur * 0.4)
	tw.tween_property(c, "scale", Vector2.ONE, dur * 0.6)


## Destello de color que vuelve al color normal (cambio de recursos).
static func flash(c: CanvasItem, color: Color, dur: float = SLOW * 1.6) -> void:
	if not enabled():
		return
	var tw := _tween(c)
	if tw == null:
		return
	c.self_modulate = color
	tw.tween_property(c, "self_modulate", Color.WHITE, dur).set_trans(Tween.TRANS_SINE)


## Entrada escalonada de los hijos de un contenedor (rejillas, recompensas).
static func stagger(container: Control, step: float = 0.04, max_items: int = 12) -> void:
	if not enabled():
		return
	var i: int = 0
	for ch: Node in container.get_children():
		if ch is Control and i < max_items:
			pop_in(ch as Control, 0.85, MED, i * step)
			i += 1


## Llena una barra hasta `value` (progreso, mejoras).
static func bar_to(bar: Range, value: float, dur: float = SLOW) -> void:
	if not enabled():
		bar.value = value
		return
	var tw := _tween(bar)
	if tw == null:
		bar.value = value
		return
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(bar, "value", value, dur)
