import bpy, bmesh, sys, math, time
import numpy as np
from mathutils.bvhtree import BVHTree

args = sys.argv[sys.argv.index('--') + 1:]
SRC, OUT, TEX = args[0], args[1], int(args[2])
t0 = time.time()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
parts = [o for o in bpy.data.objects if o.type == 'MESH']
for o in bpy.data.objects:
    o.select_set(False)
for o in parts:
    o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.join()
ship = bpy.context.view_layer.objects.active
ship.name = 'Astronave'
for o in list(bpy.data.objects):
    if o.type != 'MESH':
        bpy.data.objects.remove(o)
me = ship.data
bm = bmesh.new(); bm.from_mesh(me)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
bm.to_mesh(me); bm.free()
print("joined tris", sum(len(p.vertices) - 2 for p in me.polygons), time.time() - t0)

# ---------- core filler from top-down occupancy
bvh = BVHTree.FromObject(ship, bpy.context.evaluated_depsgraph_get())
xs = np.arange(-0.5, 0.5, 0.004); ys = np.arange(-0.2, 0.2, 0.004)
ZTOP = 0.125
occ = np.zeros((len(xs), len(ys)), bool)
for i, x in enumerate(xs):
    for j, y in enumerate(ys):
        h = bvh.ray_cast((x, y, ZTOP), (0, 0, -1), 0.2)
        occ[i, j] = h[0] is not None

def dil(m, r):
    o = m.copy()
    for dx in range(-r, r + 1):
        for dy in range(-r, r + 1):
            o |= np.roll(np.roll(m, dx, 0), dy, 1)
    return o

def ero(m, r):
    return ~dil(~m, r)

cl = ero(dil(occ, 3), 3)
cj = int(np.argmin(abs(ys)))
rings = []
for i, x in enumerate(xs):
    if not cl[i, cj]:
        rings.append(None); continue
    a = cj
    while a > 0 and cl[i, a - 1]:
        a -= 1
    b = cj
    while b < len(ys) - 1 and cl[i, b + 1]:
        b += 1
    if x < -0.44 or x > 0.40:
        rings.append(None); continue
    hw = 0.062 if x >= -0.36 else 0.035
    y0 = max(ys[a] + 0.03, -hw); y1 = min(ys[b] - 0.03, hw)
    h = bvh.ray_cast((x, 0, -0.05), (0, 0, 1), 0.3)
    z0 = (h[0].z + 0.012) if (h[0] is not None and h[0].z < 0.08) else 0.03
    rings.append((x, y0, y1, z0, 0.112) if y1 - y0 > 0.01 else None)
cm = bpy.data.meshes.new('core'); cbm = bmesh.new()
prev = None; segs = 0
for r in rings:
    if r is None:
        prev = None; continue
    x, y0, y1, z0, z1 = r
    vs = [cbm.verts.new((x, y0, z0)), cbm.verts.new((x, y1, z0)), cbm.verts.new((x, y1, z1)), cbm.verts.new((x, y0, z1))]
    if prev is None:
        segs += 1
    else:
        for k in range(4):
            cbm.faces.new((prev[k], prev[(k + 1) % 4], vs[(k + 1) % 4], vs[k]))
    prev = vs
cbm.to_mesh(cm); cbm.free()
core = bpy.data.objects.new('Nucleo', cm)
bpy.context.scene.collection.objects.link(core)
bpy.ops.object.select_all(action='DESELECT'); core.select_set(True)
bpy.context.view_layer.objects.active = core
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.mesh.fill_holes(sides=0); bpy.ops.mesh.normals_make_consistent(inside=False)
bpy.ops.object.mode_set(mode='OBJECT')
print("core segments", segs, "slices", sum(1 for r in rings if r), time.time() - t0)

# ---------- atlas UV + bake
uv_src = me.uv_layers[0]; uv_src.name = 'UVMap'
atlas = me.uv_layers.new(name='Atlas')
me.uv_layers.active = atlas; uv_src.active_render = True
bpy.ops.object.select_all(action='DESELECT'); ship.select_set(True)
bpy.context.view_layer.objects.active = ship
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0015, area_weight=0.0, scale_to_bounds=False)
bpy.ops.uv.pack_islands(margin=0.0015, rotate=True)
bpy.ops.object.mode_set(mode='OBJECT')
print("uv done", time.time() - t0)
img_c = bpy.data.images.new('bake_color', TEX, TEX)
img_n = bpy.data.images.new('bake_normal', TEX, TEX)
img_n.colorspace_settings.name = 'Non-Color'
for m in me.materials:
    nt = m.node_tree
    uvn = nt.nodes.new('ShaderNodeUVMap'); uvn.uv_map = 'UVMap'
    for n in list(nt.nodes):
        if n.type == 'TEX_IMAGE':
            nt.links.new(uvn.outputs[0], n.inputs['Vector'])
    t = nt.nodes.new('ShaderNodeTexImage'); t.name = 'BAKE'
    nt.nodes.active = t
sc = bpy.context.scene
sc.render.engine = 'CYCLES'; sc.cycles.samples = 1
sc.render.bake.margin = 8
for img, typ in ((img_c, 'DIFFUSE'), (img_n, 'NORMAL')):
    for m in me.materials:
        m.node_tree.nodes['BAKE'].image = img
        m.node_tree.nodes.active = m.node_tree.nodes['BAKE']
    if typ == 'DIFFUSE':
        sc.render.bake.use_pass_direct = False
        sc.render.bake.use_pass_indirect = False
        sc.render.bake.use_pass_color = True
    bpy.ops.object.bake(type=typ)
    print("baked", typ, time.time() - t0)

# ---------- post: sharpen, PBR maps
def arr(img):
    return np.array(img.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)

def blur(a, r=2):
    o = np.zeros_like(a); k = 0
    for dx in range(-r, r + 1):
        for dy in range(-r, r + 1):
            o += np.roll(np.roll(a, dx, 0), dy, 1); k += 1
    return o / k

c = arr(img_c)[:, :, :3]
c = np.clip(c + 0.8 * (c - blur(c, 2)), 0, 1)
c = np.clip(np.power(c, 0.8) * 1.08, 0, 1)
mx = c.max(2); mn = c.min(2)
sat = np.where(mx > 1e-4, (mx - mn) / np.maximum(mx, 1e-4), 0)
r, g, b = c[..., 0], c[..., 1], c[..., 2]
cyan = (b > 0.45) & (g > 0.4) & (r < 0.45 * b) & (sat > 0.35)
warm = (r > 0.6) & (sat > 0.55) & (b < 0.35) & (g < 0.7 * r)
emis = np.zeros_like(c); emis[cyan] = c[cyan]; emis[warm] = c[warm]
emis = np.maximum(emis, 0.6 * blur(emis, 1))
paint = (sat > 0.3) & ~cyan & ~warm
metal = np.where(paint, 0.05, 0.2)
rough = np.where(paint, 0.55, 0.4)
rough = np.where(cyan | warm, 0.25, rough)

def mk(name, rgb, noncolor=False):
    im = bpy.data.images.new(name, TEX, TEX)
    if noncolor:
        im.colorspace_settings.name = 'Non-Color'
    px = np.ones((TEX, TEX, 4), np.float32); px[..., :3] = rgb
    im.pixels.foreach_set(px.ravel()); im.pack(); return im

im_base = mk('astronave_basecolor', c)
im_orm = mk('astronave_orm', np.stack([np.ones_like(metal), rough, metal], -1), True)
im_em = mk('astronave_emission', emis)
img_n.name = 'astronave_normal'
for im in (im_base, im_orm, im_em, img_n):
    im.scale(2048, 2048); im.pack()
print("cyan px", float(cyan.mean()), "warm px", float(warm.mean()), time.time() - t0)

# ---------- final materials
fm = bpy.data.materials.new('Astronave'); fm.use_nodes = True; nt = fm.node_tree
bsdf = nt.nodes['Principled BSDF']

def tex(im):
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = im; return t

tb = tex(im_base); nt.links.new(tb.outputs[0], bsdf.inputs['Base Color'])
to = tex(im_orm); sp = nt.nodes.new('ShaderNodeSeparateColor'); nt.links.new(to.outputs[0], sp.inputs[0])
nt.links.new(sp.outputs[1], bsdf.inputs['Roughness']); nt.links.new(sp.outputs[2], bsdf.inputs['Metallic'])
tn = tex(img_n); nmn = nt.nodes.new('ShaderNodeNormalMap')
nt.links.new(tn.outputs[0], nmn.inputs['Color']); nt.links.new(nmn.outputs[0], bsdf.inputs['Normal'])
te = tex(im_em); nt.links.new(te.outputs[0], bsdf.inputs['Emission Color'])
bsdf.inputs['Emission Strength'].default_value = 2.5
fm.use_backface_culling = False
me.materials.clear(); me.materials.append(fm)
me.uv_layers.remove(me.uv_layers['UVMap'])
me.uv_layers['Atlas'].active_render = True
cmat = bpy.data.materials.new('Nucleo'); cmat.use_nodes = True
cb = cmat.node_tree.nodes['Principled BSDF']
cb.inputs['Base Color'].default_value = (0.035, 0.04, 0.05, 1)
cb.inputs['Metallic'].default_value = 0.6; cb.inputs['Roughness'].default_value = 0.55
core.data.materials.append(cmat)
for o in (ship, core):
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
for i in list(bpy.data.images):
    if i.users == 0:
        bpy.data.images.remove(i)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True,
                          export_image_format='JPEG', export_jpeg_quality=90, export_apply=True)
bpy.ops.wm.save_as_mainfile(filepath=OUT.replace('.glb', '.blend'))
print("DONE", time.time() - t0)
