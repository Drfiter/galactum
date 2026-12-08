extends RefCounted

const U = preload("res://shared/util.gd")
## Generador de modelos 3D low-poly estilo "juego móvil" (Clash of Clans / Mobile
## Legends): todo se construye con primitivas en UNA sola malla por modelo, con
## color por vértice (COLOR.a = máscara de emisión). Pocas llamadas de dibujo =
## buen rendimiento en Android. Las mallas se cachean por clave.

const TOON = preload("res://assets/shaders/toon.gdshader")
const OUTLINE = preload("res://assets/shaders/outline.gdshader")

static var _cache: Dictionary = {}
static var _materials: Dictionary = {}


class Builder:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

	func add(mesh: PrimitiveMesh, xf: Transform3D, color: Color, emissive: float = 0.0) -> void:
		var arr: Array = mesh.get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var ind: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var base: int = verts.size()
		var nb: Basis = xf.basis.inverse().transposed()
		var c := Color(color.r, color.g, color.b, emissive)
		for i: int in range(v.size()):
			verts.append(xf * v[i])
			norms.append((nb * n[i]).normalized())
			cols.append(c)
		if ind.is_empty():
			for i: int in range(v.size()):
				idx.append(base + i)
		else:
			for i: int in ind:
				idx.append(base + i)

	## Triángulos con normal plana (aspecto facetado).
	func add_flat_tris(points: PackedVector3Array, color: Color, emissive: float = 0.0) -> void:
		var c := Color(color.r, color.g, color.b, emissive)
		for i: int in range(0, points.size(), 3):
			var a: Vector3 = points[i]
			var b: Vector3 = points[i + 1]
			var d: Vector3 = points[i + 2]
			var nrm: Vector3 = (b - a).cross(d - a).normalized()
			for p: Vector3 in [a, b, d]:
				idx.append(verts.size())
				verts.append(p)
				norms.append(nrm)
				cols.append(c)

	func commit() -> ArrayMesh:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m


# ---------------------------------------------------------------- primitivas

static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func sphere(r: float, radial: int = 14, rings: int = 8) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = radial
	s.rings = rings
	return s


static func cyl(top: float, bottom: float, h: float, radial: int = 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = radial
	c.rings = 1
	return c


static func capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 10
	c.rings = 3
	return c


static func torus(inner: float, outer: float, rings: int = 28, seg: int = 8) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = rings
	t.ring_segments = seg
	return t


static func xf(pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> Transform3D:
	var b := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	return Transform3D(b.scaled(scl), pos)


static func material(outline_width: float = 0.035, tint: Color = Color.WHITE) -> ShaderMaterial:
	var key: String = "%s|%s" % [outline_width, tint.to_html()]
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = TOON
	m.set_shader_parameter("tint", tint)
	if outline_width > 0.0:
		var o := ShaderMaterial.new()
		o.shader = OUTLINE
		o.set_shader_parameter("width", outline_width)
		m.next_pass = o
	_materials[key] = m
	return m


static func hash01(text: String, salt: int = 0) -> float:
	return float((text + str(salt)).hash() & 0xffff) / 65535.0


# ---------------------------------------------------------------- modelos

const SHIP_MODEL_PATH := "res://assets/models/visual/ship_large.glb"
const VISUAL_ASTEROID := preload("res://assets/models/visual/asteroid.glb")
const VISUAL_FIGHTER := preload("res://assets/models/visual/ship_small.glb")
const VISUAL_XENOFORM := preload("res://assets/models/visual/xenoform.glb")
const VISUAL_PLANETS: Array[PackedScene] = [
	preload("res://assets/models/visual/planet_lava.glb"),
	preload("res://assets/models/visual/planet_earth.glb"),
	preload("res://assets/models/visual/planet_rings.glb"),
	preload("res://assets/models/visual/planet_earth.glb"),
]
const CRYSTAL_DIR := "res://assets/models/visual/crystals/"
static var _visual_meshes: Dictionary[PackedScene, Mesh] = {}
static var _crystal_materials: Dictionary[String, StandardMaterial3D] = {}
static var _fighter_materials: Dictionary[Color, StandardMaterial3D] = {}


static func visual_mesh(scene: PackedScene) -> Mesh:
	if not _visual_meshes.has(scene):
		var root := scene.instantiate()
		var instance := root as MeshInstance3D
		if instance == null:
			instance = root.find_children("*", "MeshInstance3D", true, false).front() as MeshInstance3D
		_visual_meshes[scene] = instance.mesh
		root.free()
	return _visual_meshes[scene]


static func crystal_material(element: String) -> StandardMaterial3D:
	if not _crystal_materials.has(element):
		var path := CRYSTAL_DIR + element + ".png"
		var material := visual_mesh(VISUAL_ASTEROID).surface_get_material(0) as StandardMaterial3D
		if ResourceLoader.exists(path):
			material = material.duplicate() as StandardMaterial3D
			material.albedo_texture = load(path) as Texture2D
		_crystal_materials[element] = material
	return _crystal_materials[element]


static func fighter_material(team: Color) -> StandardMaterial3D:
	if not _fighter_materials.has(team):
		var source := visual_mesh(VISUAL_FIGHTER).surface_get_material(0) as StandardMaterial3D
		var material := source.duplicate() as StandardMaterial3D
		material.albedo_color = Color.WHITE.lerp(team, 0.4)
		_fighter_materials[team] = material
	return _fighter_materials[team]


static func visual_planet(planet_id: String) -> Mesh:
	var index := planet_id.trim_prefix("planet_")
	var variant := index.to_int() if index.is_valid_int() else planet_id.hash()
	return visual_mesh(VISUAL_PLANETS[posmod(variant, VISUAL_PLANETS.size())])
## Largo de la Astronave importada, en unidades del mundo (sin la escala de la entidad).
const SHIP_MODEL_LENGTH := 4.5


## Escena del casco `hull_id` (catálogo de la tienda) o null si no se puede cargar.
## Devuelve también si el modelo ya viene centrado en altura.
static func hull_scene(hull_id: String) -> Array:
	var h: Dictionary = Catalog.hull(hull_id if not hull_id.is_empty() else Catalog.default_hull())
	var path: String = str(h.get("model", SHIP_MODEL_PATH))
	if not ResourceLoader.exists(path):
		path = SHIP_MODEL_PATH
		h = {}
	# load() ya deja el recurso en la caché de Godot: no hace falta guardarlo aquí.
	var scene: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	return [scene, bool(h.get("center", path == SHIP_MODEL_PATH))]


## Astronave tal como la ven todos en el mundo: el casco 3D que luce el comandante
## (ver "hulls" en catalog_shop.json), con la proa hacia -Z y centrado en su altura.
## El color de relación lo siguen marcando el anillo y el nombre de la entidad.
## Si el modelo no se puede cargar, vuelve a la nave hecha en código.
static func ship_model(team: Color, hull_id: String = "") -> Node3D:
	var root := Node3D.new()
	var hs: Array = hull_scene(hull_id)
	var scene: PackedScene = hs[0]
	if scene == null:
		var mi := MeshInstance3D.new()
		mi.mesh = ship(team)
		mi.material_override = material(0.04)
		root.add_child(mi)
		return root
	var inst: Node3D = scene.instantiate()
	# El .glb mide 1 de largo sobre X con la proa en -X; la Astronave original
	# apoya la quilla en y=0 y los cascos nuevos vienen centrados en altura.
	inst.rotation_degrees = Vector3(0, -90, 0)
	inst.scale = Vector3.ONE * SHIP_MODEL_LENGTH
	inst.position.y = 0.0 if bool(hs[1]) else -SHIP_MODEL_LENGTH * 0.115
	root.add_child(inst)
	return root


## Astronave hecha en código: fuselaje blanco, alas y franjas del color de relación.
## Respaldo de ship_model() si falta el modelo importado.
static func ship(team: Color) -> ArrayMesh:
	var key: String = "ship|" + team.to_html()
	if _cache.has(key):
		return _cache[key]
	var b := Builder.new()
	var hull := Color("e9eff8")
	var dark := Color("3a4466")
	b.add(sphere(0.5, 16, 10), xf(Vector3(0, 0, 0), Vector3.ZERO, Vector3(1.1, 0.8, 2.6)), hull)
	b.add(cyl(0.0, 0.42, 0.9, 12), xf(Vector3(0, 0, -1.5), Vector3(-90, 0, 0)), team)
	b.add(sphere(0.5, 14, 8), xf(Vector3(0, 0.32, -0.45), Vector3.ZERO, Vector3(0.62, 0.45, 0.95)), Color("5ff2ff"), 0.55)
	b.add(box(Vector3(3.6, 0.14, 1.05)), xf(Vector3(0, -0.08, 0.35), Vector3(0, 0, 0)), team)
	b.add(box(Vector3(3.2, 0.1, 0.35)), xf(Vector3(0, -0.02, 0.05)), hull)
	for s: float in [-1.0, 1.0]:
		b.add(box(Vector3(0.24, 0.6, 0.85)), xf(Vector3(1.8 * s, 0.14, 0.45)), hull)
		b.add(cyl(0.05, 0.05, 0.5, 6), xf(Vector3(1.8 * s, 0.5, 0.3)), dark)
		b.add(sphere(0.09, 8, 4), xf(Vector3(1.8 * s, 0.78, 0.3)), Color("ff5d73"), 1.0)
		b.add(cyl(0.26, 0.3, 0.8, 12), xf(Vector3(0.55 * s, -0.08, 1.15), Vector3(90, 0, 0)), Color("c9d2e4"))
		b.add(cyl(0.2, 0.2, 0.12, 12), xf(Vector3(0.55 * s, -0.08, 1.58), Vector3(90, 0, 0)), Color("ffb040"), 1.0)
	b.add(box(Vector3(0.12, 0.85, 0.7)), xf(Vector3(0, 0.55, 0.95), Vector3(-15, 0, 0)), team)
	b.add(box(Vector3(0.22, 0.05, 2.0)), xf(Vector3(0, 0.41, 0.1)), team)
	b.add(box(Vector3(0.7, 0.18, 0.5)), xf(Vector3(0, -0.36, 0.2)), dark)
	_cache[key] = b.commit()
	return _cache[key]


## Caza pequeño (las flotas se dibujan como formación de 3).
static func fighter(team: Color) -> ArrayMesh:
	var key: String = "fighter|" + team.to_html()
	if _cache.has(key):
		return _cache[key]
	var b := Builder.new()
	b.add(cyl(0.0, 0.26, 1.2, 8), xf(Vector3(0, 0, -0.1), Vector3(-90, 0, 0)), Color("eef3fb"))
	b.add(box(Vector3(1.25, 0.07, 0.42)), xf(Vector3(0, 0, 0.25)), team)
	b.add(box(Vector3(0.07, 0.35, 0.35)), xf(Vector3(0, 0.15, 0.4)), team)
	b.add(sphere(0.12, 8, 4), xf(Vector3(0, 0.1, -0.15), Vector3.ZERO, Vector3(1, 0.8, 1.6)), Color("5ff2ff"), 0.6)
	b.add(cyl(0.14, 0.14, 0.1, 8), xf(Vector3(0, 0, 0.52), Vector3(90, 0, 0)), Color("ffb040"), 1.0)
	_cache[key] = b.commit()
	return _cache[key]


## Asteroide facetado con cristales brillantes del elemento que contiene.
static func asteroid(level: int, crystal: Color, variant: int) -> ArrayMesh:
	var key: String = "ast|%d|%s|%d" % [level, crystal.to_html(), variant]
	if _cache.has(key):
		return _cache[key]
	var b := Builder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = variant * 7919 + level * 131
	var radius: float = 0.55 + level * 0.11
	var rock_cols: Array = [Color("8d7f74"), Color("7c8390"), Color("94806a"), Color("6f7685")]
	var rock: Color = rock_cols[variant % 4]
	# Icosfera irregular (desplazamiento determinista por vértice).
	var sm := sphere(1.0, 9, 6)
	var arr: Array = sm.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ind: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var disp: Dictionary = {}
	var pts := PackedVector3Array()
	for i: int in ind:
		var p: Vector3 = v[i]
		var k: Vector3i = Vector3i((p * 100.0).round())
		if not disp.has(k):
			disp[k] = rng.randf_range(0.78, 1.18)
		pts.append(p * Vector3(1.0, 0.78, 0.92) * radius * float(disp[k]))
	b.add_flat_tris(pts, rock)
	for i: int in range(3 + level):
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.1, 1.0), rng.randf_range(-1, 1)).normalized()
		var pos: Vector3 = dir * radius * 0.78
		var basis := Basis(Quaternion(Vector3.UP, dir))
		var h: float = rng.randf_range(0.35, 0.65) * (0.8 + level * 0.12)
		var t := Transform3D(basis, pos + dir * h * 0.4)
		b.add(cyl(0.02, rng.randf_range(0.08, 0.14), h, 6), t, crystal, 0.75)
	_cache[key] = b.commit()
	return _cache[key]


## Criatura xenoforma "cartoon": cuerpo blando, ojos grandes, púas y patas.
static func xenoform(species: String, level: int, body: Color) -> ArrayMesh:
	var key: String = "xeno|%s|%d" % [species, level]
	if _cache.has(key):
		return _cache[key]
	var b := Builder.new()
	var belly: Color = body.lightened(0.35)
	var dark: Color = body.darkened(0.35)
	var spike: Color = body.darkened(0.45)
	var eyes: int = 1 + int(hash01(species, 1) * 3.0)
	var spikes: int = 3 + int(hash01(species, 2) * 4.0) + (2 if level >= 4 else 0)
	var tall: float = 0.85 + hash01(species, 3) * 0.35
	b.add(sphere(0.5, 16, 10), xf(Vector3(0, 0.62, 0), Vector3.ZERO, Vector3(1.0, tall, 0.95)), body)
	b.add(sphere(0.5, 12, 8), xf(Vector3(0, 0.52, -0.2), Vector3.ZERO, Vector3(0.72, tall * 0.62, 0.62)), belly)
	for i: int in range(eyes):
		var x: float = (i - (eyes - 1) / 2.0) * 0.26
		var y: float = 0.72 + tall * 0.12 + (0.06 if eyes == 3 and i == 1 else 0.0)
		b.add(sphere(0.135, 10, 6), xf(Vector3(x, y, -0.4)), Color.WHITE)
		b.add(sphere(0.07, 8, 4), xf(Vector3(x, y, -0.515)), Color("10121e"))
		b.add(sphere(0.025, 6, 3), xf(Vector3(x + 0.025, y + 0.03, -0.575)), Color.WHITE, 1.0)
	b.add(box(Vector3(0.42, 0.07, 0.06)), xf(Vector3(0, 0.42, -0.45)), Color("2a0d1a"))
	for i: int in range(4):
		b.add(cyl(0.0, 0.035, 0.09, 4), xf(Vector3(-0.15 + i * 0.1, 0.36, -0.46), Vector3(180, 0, 0)), Color.WHITE)
	for i: int in range(spikes):
		var ang: float = PI * (0.15 + 0.7 * i / maxf(1.0, spikes - 1.0))
		var dir := Vector3(cos(ang) * 0.9, sin(ang), 0.35).normalized()
		var base_pos := Vector3(dir.x * 0.45, 0.62 + dir.y * 0.45 * tall, 0.15)
		b.add(cyl(0.0, 0.09, 0.32 + level * 0.03, 6), Transform3D(Basis(Quaternion(Vector3.UP, dir)), base_pos + dir * 0.12), spike)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.add(capsule(0.085, 0.42), xf(Vector3(0.27 * sx, 0.14, 0.2 * sz), Vector3(10 * sz, 0, -12 * sx)), dark)
	if level >= 5:
		b.add(torus(0.42, 0.5, 24, 6), xf(Vector3(0, 1.15 + tall * 0.25, 0), Vector3(0, 0, 0), Vector3(1, 0.4, 1)), Color("ffd54a"), 0.9)
	_cache[key] = b.commit()
	return _cache[key]


## Planeta con franjas de latitud y anillo.
## Plataforma Orbital: anillo con módulos, mástil y faro del color del dueño.
static func platform(team: Color, citadel: bool) -> ArrayMesh:
	var key: String = "platform|%s|%s" % [team.to_html(), str(citadel)]
	if _cache.has(key):
		return _cache[key]
	var b := Builder.new()
	var hull := Color("d9e2f2")
	var dark := Color("39456a")
	b.add(cyl(1.5, 1.7, 0.35, 16), xf(Vector3.ZERO), hull)
	b.add(torus(1.9, 2.3, 32, 6), xf(Vector3(0, 0.05, 0), Vector3.ZERO, Vector3(1, 0.6, 1)), team, 0.35)
	b.add(cyl(0.9, 1.1, 0.5, 12), xf(Vector3(0, 0.4, 0)), dark)
	for i: int in range(4):
		var a: float = TAU * i / 4.0 + PI / 4.0
		b.add(box(Vector3(0.55, 0.45, 0.55)), xf(Vector3(cos(a) * 1.25, 0.35, sin(a) * 1.25)), hull)
		b.add(sphere(0.12, 8, 4), xf(Vector3(cos(a) * 1.25, 0.66, sin(a) * 1.25)), team, 1.0)
	var mast_h: float = 2.2 if citadel else 1.4
	b.add(cyl(0.12, 0.2, mast_h, 8), xf(Vector3(0, 0.65 + mast_h / 2.0, 0)), hull)
	b.add(sphere(0.32 if citadel else 0.24, 12, 8), xf(Vector3(0, 0.75 + mast_h, 0)), team, 1.0)
	if citadel:
		b.add(torus(0.5, 0.62, 20, 4), xf(Vector3(0, 0.75 + mast_h, 0), Vector3(90, 0, 0)), Color("ffd166"), 0.8)
	_cache[key] = b.commit()
	return _cache[key]


static func planet(col: Color) -> ArrayMesh:
	var key: String = "planet|" + col.to_html()
	if _cache.has(key):
		return _cache[key]
	var b := Builder.new()
	var sm := sphere(1.0, 28, 16)
	var arr: Array = sm.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var ind: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i: int in range(v.size()):
		var band: float = sin(v[i].y * 9.0) * 0.5 + 0.5
		b.verts.append(v[i])
		b.norms.append(n[i])
		var c: Color = col.darkened(0.15).lerp(col.lightened(0.25), band)
		b.cols.append(Color(c.r, c.g, c.b, 0.0))
	for i: int in ind:
		b.idx.append(i)
	b.add(torus(1.45, 1.75, 40, 4), xf(Vector3.ZERO, Vector3(0, 0, 0), Vector3(1, 0.05, 1)), col.lightened(0.45), 0.25)
	_cache[key] = b.commit()
	return _cache[key]


static func quad(size: Vector2) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = size
	q.orientation = PlaneMesh.FACE_Y
	return q
