extends RefCounted
## Materiales y mobiliario 3D de las salas, hechos con primitivas de Godot
## (cajas, cilindros, esferas...). Las superficies usan texturas PBR reales
## (assets/textures/pbr, CC0 de ambientCG) para un acabado de metal pintado y
## gastado en vez de colores planos. Los materiales se comparten (caché).

const PANEL = preload("res://assets/shaders/room_panel.gdshader")
const PBR_DIR := "res://assets/textures/pbr/"

## Superficies PBR: repeticiones de la textura por panel y brillo relativo
## (el shader normaliza cada textura por su color medio).
const SURFACES: Dictionary = {
	"wall": [0.35, 1.0], "floor": [0.6, 1.0], "hull": [0.4, 1.0], "plain": [0.5, 1.0], "grate": [0.6, 0.9],
}

static var _mats: Dictionary = {}


static func pbr_tex(surface: String, kind: String) -> Texture2D:
	var path: String = PBR_DIR + "%s_%s.jpg" % [surface, kind]
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Colores sobrios: apaga la saturación de la paleta de la interfaz para que
## el mobiliario parezca metal pintado y no plástico.
static func real_color(col: Color, keep: float = 0.45) -> Color:
	var l: float = col.get_luminance()
	return Color(l, l, l * 1.03).lerp(col, keep)


## Material iluminado de metal pintado (textura en triplanar, sin depender de UV).
static func mat(col: Color, metallic: float = 0.3, rough: float = 0.55) -> StandardMaterial3D:
	var key: String = "m%s_%.2f_%.2f" % [col.to_html(), metallic, rough]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		var c: Color = real_color(col)
		m.albedo_color = Color(minf(c.r * 1.7, 1.0), minf(c.g * 1.7, 1.0), minf(c.b * 1.7, 1.0))
		m.metallic = metallic
		m.roughness = rough
		var at: Texture2D = pbr_tex("plain", "albedo")
		if at != null:
			m.albedo_texture = at
			m.roughness_texture = pbr_tex("plain", "rough")
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			m.roughness = minf(1.0, rough * 1.6)
			m.normal_enabled = true
			m.normal_texture = pbr_tex("plain", "normal")
			m.normal_scale = 0.3
			m.uv1_triplanar = true
			m.uv1_scale = Vector3.ONE * 1.4
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_mats[key] = m
	return _mats[key]


## Material que brilla (pantallas, tiras de luz, llamas).
static func glow(col: Color, energy: float = 1.6) -> StandardMaterial3D:
	var key: String = "g%s_%.2f" % [col.to_html(), energy]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = energy
		_mats[key] = m
	return _mats[key]


## Vidrio translúcido (cápsulas, cúpulas, cascos).
static func glass(col: Color, alpha: float = 0.3) -> StandardMaterial3D:
	var key: String = "v%s_%.2f" % [col.to_html(), alpha]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(col, alpha)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.metallic = 0.1
		m.roughness = 0.08
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 0.25
		_mats[key] = m
	return _mats[key]


## Paneles metálicos (paredes, suelos, casco, persianas) con textura PBR.
## surface: "wall", "floor", "hull", "plain" o "grate" (ver SURFACES).
static func panel(col: Color, tiles: Vector2, slats: float = 0.0, glow_col: Color = Color.BLACK, glow_line: float = 0.0, surface: String = "wall") -> ShaderMaterial:
	var key: String = "p%s_%s_%.1f_%s_%.2f_%s" % [col.to_html(), str(tiles), slats, glow_col.to_html(), glow_line, surface]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = PANEL
		m.set_shader_parameter("base", real_color(col, 0.35))
		var at: Texture2D = pbr_tex(surface, "albedo")
		if at != null:
			var sv: Array = SURFACES.get(surface, [0.5, 2.0])
			m.set_shader_parameter("use_tex", true)
			m.set_shader_parameter("albedo_tex", at)
			m.set_shader_parameter("normal_tex", pbr_tex(surface, "normal"))
			m.set_shader_parameter("rough_tex", pbr_tex(surface, "rough"))
			m.set_shader_parameter("tex_mul", float(sv[0]))
			m.set_shader_parameter("tint_gain", float(sv[1]))
			m.set_shader_parameter("metallic_v", 0.55)
		m.set_shader_parameter("tiles", tiles)
		m.set_shader_parameter("slats", slats)
		m.set_shader_parameter("bolts", 1.0 if slats <= 0.0 else 0.0)
		m.set_shader_parameter("glow", glow_col)
		m.set_shader_parameter("glow_line", glow_line)
		_mats[key] = m
	return _mats[key]


## Pantalla que muestra una imagen (el emblema de la sala) y brilla.
static func screen(tex: Texture2D, tint: Color) -> StandardMaterial3D:
	var key: String = "s%d_%s" % [tex.get_instance_id() if tex != null else 0, tint.to_html()]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = tint
		if tex != null:
			m.albedo_texture = tex
			m.uv1_scale = Vector3(0.62, 0.62, 1)
			m.uv1_offset = Vector3(0.19, 0.17, 0)
		_mats[key] = m
	return _mats[key]


# ---------------------------------------------------------------- piezas

static func add(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func cyl(r_top: float, r_bot: float, h: float, seg: int = 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func sphere(r: float, seg: int = 16) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = maxi(6, seg / 2)
	return s


static func capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 12
	c.rings = 4
	return c


static func torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 24
	t.ring_segments = 8
	return t


static func quad(size: Vector2) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = size
	return q


# ---------------------------------------------------------------- mobiliario
## Cada función recibe la sala (Node3D), su ancho w, alto h, fondo d, el color
## de la categoría y devuelve nodos animables: [[nodo, tipo, parámetro], ...].
## El suelo está en y = 0, la pared del fondo en z = -d, el frente en z = 0.

static func console(parent: Node3D, x: float, z: float, c: Color) -> void:
	add(parent, box(Vector3(0.9, 0.55, 0.55)), mat(Color("2a3358"), 0.5, 0.4), Vector3(x, 0.275, z))
	add(parent, box(Vector3(0.9, 0.06, 0.5)), mat(Color("3a4572"), 0.5, 0.4), Vector3(x, 0.62, z + 0.05), Vector3(-28, 0, 0))
	add(parent, quad(Vector2(0.74, 0.36)), glow(c.lightened(0.35), 1.4), Vector3(x, 0.66, z + 0.07), Vector3(-28, 0, 0))


static func core(p: Node3D, w: float, h: float, d: float, c: Color) -> Array:
	var anim: Array = []
	for k: int in range(3):
		console(p, w * (0.2 + 0.3 * k), -d * 0.38, c)
	# Sillón del capitán.
	add(p, cyl(0.12, 0.18, 0.45), mat(Color("3a4572")), Vector3(w * 0.5, 0.22, -d * 0.12))
	add(p, box(Vector3(0.6, 0.12, 0.55)), mat(c.darkened(0.2), 0.1, 0.7), Vector3(w * 0.5, 0.5, -d * 0.12))
	add(p, box(Vector3(0.6, 0.7, 0.12)), mat(c.darkened(0.2), 0.1, 0.7), Vector3(w * 0.5, 0.85, -d * 0.12 - 0.25))
	# Holograma giratorio.
	var holo := add(p, sphere(0.28, 12), glass(c.lightened(0.5), 0.35), Vector3(w * 0.84, h * 0.42, -d * 0.55))
	anim.append([holo, "spin", 1.2])
	add(p, cyl(0.3, 0.38, 0.12), mat(Color("2a3358"), 0.6, 0.3), Vector3(w * 0.84, 0.06, -d * 0.55))
	return anim


static func production(p: Node3D, w: float, h: float, d: float, c: Color) -> Array:
	var anim: Array = []
	for k: int in range(2):
		var x: float = w * (0.13 + 0.74 * k)
		add(p, box(Vector3(0.9, 1.5, 1.0)), mat(c.darkened(0.35), 0.5, 0.45), Vector3(x, 0.75, -d * 0.55))
		add(p, cyl(0.28, 0.28, 0.9), glass(c.lightened(0.4), 0.45), Vector3(x, 1.95, -d * 0.55))
		var g := add(p, torus(0.12, 0.16), glow(c.lightened(0.25), 1.1), Vector3(x, 0.95, -d * 0.55 + 0.51), Vector3(90, 0, 0))
		anim.append([g, "pulse", 3.0 + k])
	# Cinta transportadora con cajas que avanzan.
	add(p, box(Vector3(w * 0.5, 0.18, 0.7)), mat(Color("1d2444"), 0.6, 0.4), Vector3(w * 0.5, 0.42, -d * 0.35))
	for k2: int in range(2):
		add(p, box(Vector3(0.1, 0.42, 0.6)), mat(Color("2a3358")), Vector3(w * (0.27 + 0.46 * k2), 0.21, -d * 0.35))
	for k3: int in range(3):
		var crate := add(p, box(Vector3(0.32, 0.28, 0.32)), mat(Color("ffc24a").darkened(0.2), 0.2, 0.6), Vector3(w * 0.3, 0.65, -d * 0.35))
		anim.append([crate, "conveyor", [w * 0.27, w * 0.73, k3 / 3.0]])
	# Tuberías en la pared.
	add(p, cyl(0.07, 0.07, w * 0.9), mat(Color("5b6d94"), 0.7, 0.3), Vector3(w * 0.5, h * 0.78, -d + 0.15), Vector3(0, 0, 90))
	add(p, cyl(0.05, 0.05, w * 0.9), mat(c.darkened(0.1), 0.7, 0.3), Vector3(w * 0.5, h * 0.72, -d + 0.15), Vector3(0, 0, 90))
	return anim


static func military(p: Node3D, w: float, h: float, d: float, c: Color) -> Array:
	var anim: Array = []
	# Estantes de armas con luces.
	for k: int in range(2):
		var x: float = w * (0.1 + 0.8 * k)
		add(p, box(Vector3(0.7, 2.0, 0.6)), mat(Color("232b4c"), 0.5, 0.5), Vector3(x, 1.0, -d * 0.7))
		for j: int in range(4):
			add(p, box(Vector3(0.55, 0.08, 0.5)), mat(Color("3a4572")), Vector3(x, 0.3 + j * 0.45, -d * 0.7 + 0.05))
			add(p, box(Vector3(0.45, 0.12, 0.12)), glow(c.lightened(0.3) if (j + k) % 2 == 0 else Color("ff4d6d"), 1.2), Vector3(x, 0.42 + j * 0.45, -d * 0.7 + 0.25))
	# Cajas apiladas.
	for k2: int in range(3):
		var y: float = 0.25 if k2 < 2 else 0.75
		add(p, box(Vector3(0.5, 0.5, 0.5)), mat(Color("4a5687"), 0.3, 0.6), Vector3(w * 0.33 + (k2 % 2) * 0.55 + (0.27 if k2 == 2 else 0.0), y, -d * 0.3))
	# Dron de guardia flotando.
	var drone := Node3D.new()
	drone.position = Vector3(w * 0.66, h * 0.45, -d * 0.45)
	p.add_child(drone)
	add(drone, sphere(0.26, 12), mat(Color("cfd8ea"), 0.6, 0.3), Vector3.ZERO)
	add(drone, sphere(0.1, 8), glow(Color("ff4d6d"), 2.0), Vector3(0, 0, 0.22))
	add(drone, torus(0.3, 0.36), mat(Color("5b6d94"), 0.6, 0.3), Vector3.ZERO, Vector3(90, 0, 0))
	anim.append([drone, "hover", 1.6])
	return anim


static func defense(p: Node3D, w: float, h: float, d: float, c: Color) -> Array:
	var anim: Array = []
	# Cápsulas de vidrio con líquido luminoso.
	for k: int in range(2):
		var x: float = w * (0.14 + 0.72 * k)
		add(p, cyl(0.4, 0.45, 0.2), mat(Color("2a3358"), 0.6, 0.3), Vector3(x, 0.1, -d * 0.55))
		add(p, cyl(0.4, 0.4, 2.0), glass(c.lightened(0.4), 0.22), Vector3(x, 1.2, -d * 0.55))
		var liquid := add(p, cyl(0.34, 0.34, 1.2), glow(c.lightened(0.2), 0.7), Vector3(x, 0.8, -d * 0.55))
		anim.append([liquid, "breathe", 1.2 + k * 0.4])
		add(p, cyl(0.42, 0.42, 0.14), mat(Color("2a3358"), 0.6, 0.3), Vector3(x, 2.25, -d * 0.55))
	# Generador central con anillo que gira.
	add(p, cyl(0.35, 0.5, 0.9), mat(Color("2a3358"), 0.6, 0.35), Vector3(w * 0.5, 0.45, -d * 0.45))
	var core_s := add(p, sphere(0.3, 14), glow(c.lightened(0.15), 1.1), Vector3(w * 0.5, 1.25, -d * 0.45))
	anim.append([core_s, "pulse", 2.0])
	var ring := add(p, torus(0.48, 0.56), mat(Color("8fa3c8"), 0.8, 0.25), Vector3(w * 0.5, 1.25, -d * 0.45))
	anim.append([ring, "gyro", 1.4])
	return anim


static func crew(p: Node3D, w: float, h: float, d: float, c: Color) -> Array:
	var anim: Array = []
	for k: int in range(2):
		var x: float = w * (0.27 + 0.42 * k)
		add(p, cyl(0.55, 0.55, 0.08), mat(Color("4a5687"), 0.2, 0.5), Vector3(x, 0.78, -d * 0.45))
		add(p, cyl(0.08, 0.12, 0.76), mat(Color("2a3358")), Vector3(x, 0.38, -d * 0.45))
		for s: int in [-1, 1]:
			add(p, cyl(0.2, 0.18, 0.45), mat(c.darkened(0.15), 0.1, 0.7), Vector3(x + s * 0.75, 0.22, -d * 0.45))
		var cup := add(p, cyl(0.06, 0.05, 0.14), glow(c.lightened(0.5), 1.0), Vector3(x + 0.15, 0.89, -d * 0.45))
		anim.append([cup, "steam", k])
	# Plantas y lámpara.
	add(p, cyl(0.22, 0.16, 0.4), mat(Color("6a4a35"), 0.0, 0.8), Vector3(w * 0.92, 0.2, -d * 0.7))
	var leaves := add(p, sphere(0.42, 12), mat(Color("3fa36a"), 0.0, 0.8), Vector3(w * 0.92, 0.72, -d * 0.7))
	anim.append([leaves, "sway", 0.8])
	add(p, cyl(0.03, 0.03, 0.9), mat(Color("8fa3c8")), Vector3(w * 0.06, h - 0.45, -d * 0.45))
	add(p, cyl(0.12, 0.3, 0.22), glow(Color("ffd98a"), 1.6), Vector3(w * 0.06, h - 0.95, -d * 0.45))
	return anim


static func economy(p: Node3D, w: float, h: float, d: float, c: Color) -> Array:
	var anim: Array = []
	# Estanterías con mercancía.
	for k: int in range(2):
		var x: float = w * (0.12 + 0.76 * k)
		for j: int in range(3):
			add(p, box(Vector3(1.0, 0.07, 0.6)), mat(Color("3a4572")), Vector3(x, 0.35 + j * 0.6, -d * 0.75))
			for b: int in range(2):
				add(p, box(Vector3(0.3, 0.3, 0.3)), mat(c.lightened(0.1 * b), 0.2, 0.6), Vector3(x - 0.2 + b * 0.42, 0.54 + j * 0.6, -d * 0.75))
	# Mostrador y holograma de cotizaciones.
	add(p, box(Vector3(1.8, 0.8, 0.6)), mat(Color("2a3358"), 0.4, 0.45), Vector3(w * 0.5, 0.4, -d * 0.3))
	add(p, box(Vector3(1.8, 0.05, 0.62)), glow(c.lightened(0.4), 1.2), Vector3(w * 0.5, 0.82, -d * 0.3))
	var holo := add(p, cyl(0.5, 0.5, 0.9, 12), glass(c.lightened(0.55), 0.18), Vector3(w * 0.5, 1.4, -d * 0.3))
	anim.append([holo, "spin", 0.6])
	var bar := add(p, box(Vector3(0.12, 0.5, 0.12)), glow(Color("3ddc97"), 1.6), Vector3(w * 0.5 - 0.2, 1.35, -d * 0.3))
	anim.append([bar, "breathe", 2.5])
	return anim


static func furnish(p: Node3D, category: String, w: float, h: float, d: float, c: Color) -> Array:
	match category:
		"production":
			return production(p, w, h, d, c)
		"military":
			return military(p, w, h, d, c)
		"defense":
			return defense(p, w, h, d, c)
		"crew":
			return crew(p, w, h, d, c)
		"economy":
			return economy(p, w, h, d, c)
	return core(p, w, h, d, c)


## Animaciones baratas de los objetos de las salas.
static func animate(items: Array, t: float, delta: float) -> void:
	for it: Array in items:
		var n: Node3D = it[0]
		if not is_instance_valid(n):
			continue
		match str(it[1]):
			"spin":
				n.rotation.y += delta * float(it[2])
			"gyro":
				n.rotation.x += delta * float(it[2])
				n.rotation.z += delta * float(it[2]) * 0.6
			"pulse":
				n.scale = Vector3.ONE * (1.0 + 0.08 * sin(t * float(it[2])))
			"breathe":
				n.scale.y = 0.85 + 0.15 * sin(t * float(it[2]))
			"hover":
				n.position.y += sin(t * float(it[2])) * delta * 0.25
				n.rotation.y = sin(t * 0.7) * 0.8
			"sway":
				n.rotation.z = sin(t * float(it[2])) * 0.08
			"steam":
				n.rotation.y += delta
			"conveyor":
				var a: Array = it[2]
				var span: float = float(a[1]) - float(a[0])
				n.position.x = float(a[0]) + fposmod(t * 0.35 / span + float(a[2]), 1.0) * span
