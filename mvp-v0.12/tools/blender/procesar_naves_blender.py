"""Prepara una nave de la flota (modelo Tripo de muchas piezas) para Galactum.

Uso:
  blender -b --factory-startup -P procesar_naves_blender.py -- \
      <entrada.glb> <salida.glb> <rot_z_grados> <tris_objetivo> <tam_bake> <carpeta_texturas_pbr>

Pasos:
  1. Une todas las piezas, gira la nave para que la proa quede en -X y la normaliza:
     1 unidad de largo sobre X y centrada en el origen (también en altura).
  2. Copia de baja poligonización (decimate) con un atlas UV propio.
  3. Hornea del modelo original al de baja: color base y normales (selected -> active).
  4. Sobre el de baja hornea oclusión ambiental y el detalle de paneles metálicos
     (texturas CC0 de ambientCG proyectadas en caja): normal, rugosidad y suciedad.
  5. Combina todo en basecolor / normal / ORM (oclusión, rugosidad, metal) / emisión
     y exporta un .glb con texturas JPEG de 2048.
"""
import bpy, bmesh, sys, os, math, time
import numpy as np

args = sys.argv[sys.argv.index('--') + 1:]
SRC, OUT = args[0], args[1]
ROT_Z, TARGET, TEX, PBR = float(args[2]), int(args[3]), int(args[4]), args[5]
OUT_TEX = 2048
NAME = os.path.splitext(os.path.basename(OUT))[0]
t0 = time.time()


def log(*a):
    print("[naves]", NAME, *a, "%.1fs" % (time.time() - t0), flush=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = 'CYCLES'
try:
    prefs = bpy.context.preferences.addons['cycles'].preferences
    for dev_type in ('OPTIX', 'CUDA'):
        try:
            prefs.compute_device_type = dev_type
            prefs.get_devices()
            if any(d.type == dev_type for d in prefs.devices):
                for d in prefs.devices:
                    d.use = d.type == dev_type
                sc.cycles.device = 'GPU'
                log("GPU", dev_type)
                break
        except TypeError:
            pass
except Exception as e:
    log("sin GPU:", e)

bpy.ops.import_scene.gltf(filepath=SRC)
parts = [o for o in bpy.data.objects if o.type == 'MESH']
bpy.ops.object.select_all(action='DESELECT')
for o in parts:
    o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.join()
high = bpy.context.view_layer.objects.active
high.name = 'Alta'
for o in list(bpy.data.objects):
    if o.type != 'MESH':
        bpy.data.objects.remove(o)

# ---------- orientación y escala: proa en -X, 1 de largo, centrada
me = high.data
rot = np.array([[math.cos(math.radians(ROT_Z)), -math.sin(math.radians(ROT_Z)), 0],
                [math.sin(math.radians(ROT_Z)), math.cos(math.radians(ROT_Z)), 0], [0, 0, 1]])
co = np.empty(len(me.vertices) * 3, np.float64)
me.vertices.foreach_get('co', co)
co = co.reshape(-1, 3) @ rot.T
mn, mx = co.min(0), co.max(0)
co = (co - (mn + mx) / 2) / (mx[0] - mn[0])
me.vertices.foreach_set('co', co.astype(np.float32).ravel())
me.update()
bm = bmesh.new(); bm.from_mesh(me)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
bm.to_mesh(me); bm.free()
size = co.max(0) - co.min(0)
hi_tris = sum(len(p.vertices) - 2 for p in me.polygons)
log("alta tris", hi_tris, "tamaño", np.round(size, 3))

# ---------- copia de baja
low = high.copy(); low.data = high.data.copy(); low.name = NAME
sc.collection.objects.link(low)
bpy.ops.object.select_all(action='DESELECT'); low.select_set(True)
bpy.context.view_layer.objects.active = low
if hi_tris > TARGET:
    dm = low.modifiers.new('dec', 'DECIMATE'); dm.ratio = TARGET / hi_tris
    dm.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier='dec')
lme = low.data
for uv in list(lme.uv_layers):
    lme.uv_layers.remove(uv)
lme.materials.clear()
lme.uv_layers.new(name='Atlas')
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.002, area_weight=0.0, scale_to_bounds=False)
bpy.ops.uv.pack_islands(margin=0.002, rotate=True)
bpy.ops.object.mode_set(mode='OBJECT')
log("baja tris", sum(len(p.vertices) - 2 for p in lme.polygons))


def new_img(name, noncolor=False):
    im = bpy.data.images.new(name, TEX, TEX)
    if noncolor:
        im.colorspace_settings.name = 'Non-Color'
    return im


# Material de horneado de la baja: un nodo imagen activo y, para el detalle,
# texturas de paneles proyectadas en caja (coordenadas de objeto).
bake_mat = bpy.data.materials.new('bake'); bake_mat.use_nodes = True
lme.materials.append(bake_mat)
nt = bake_mat.node_tree
bsdf = nt.nodes['Principled BSDF']
target_node = nt.nodes.new('ShaderNodeTexImage'); nt.nodes.active = target_node


def pbr(asset, kind):
    for f in os.listdir(os.path.join(PBR, asset)):
        if f.endswith('_' + kind + '.jpg'):
            return os.path.join(PBR, asset, f)
    raise FileNotFoundError(asset + ' ' + kind)


tc = nt.nodes.new('ShaderNodeTexCoord')
mp = nt.nodes.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (7, 7, 7)
nt.links.new(tc.outputs['Object'], mp.inputs['Vector'])


def box_tex(path, noncolor=True):
    t = nt.nodes.new('ShaderNodeTexImage')
    t.image = bpy.data.images.load(path)
    if noncolor:
        t.image.colorspace_settings.name = 'Non-Color'
    t.projection = 'BOX'; t.projection_blend = 0.25
    nt.links.new(mp.outputs[0], t.inputs['Vector'])
    return t


d_norm = box_tex(pbr('MetalPlates006', 'NormalGL'))
d_rough = box_tex(pbr('MetalPlates006', 'Roughness'))
d_grime = box_tex(pbr('MetalPlates013', 'Color'), False)
nmap = nt.nodes.new('ShaderNodeNormalMap'); nmap.inputs['Strength'].default_value = 1.0
emit = nt.nodes.new('ShaderNodeEmission')
out_node = nt.nodes['Material Output']

sc.render.bake.margin = 12
sc.cycles.samples = 1


def bake(img, typ, selected=False):
    target_node.image = img
    nt.nodes.active = target_node
    bpy.ops.object.select_all(action='DESELECT')
    if selected:
        high.select_set(True)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    sc.render.bake.use_selected_to_active = selected
    sc.render.bake.cage_extrusion = 0.004
    sc.render.bake.max_ray_distance = 0.02
    sc.render.bake.use_pass_direct = False
    sc.render.bake.use_pass_indirect = False
    sc.render.bake.use_pass_color = True
    bpy.ops.object.bake(type=typ)
    log("horneado", img.name)


img_c = new_img('c'); bake(img_c, 'DIFFUSE', True)
img_n = new_img('n', True); bake(img_n, 'NORMAL', True)
high.hide_render = True
sc.cycles.samples = 48
img_ao = new_img('ao', True); bake(img_ao, 'AO')
sc.cycles.samples = 1
nt.links.new(d_norm.outputs[0], nmap.inputs['Color']); nt.links.new(nmap.outputs[0], bsdf.inputs['Normal'])
img_dn = new_img('dn', True); bake(img_dn, 'NORMAL')
nt.links.new(emit.outputs[0], out_node.inputs['Surface'])
nt.links.new(d_rough.outputs[0], emit.inputs['Color'])
img_dr = new_img('dr', True); bake(img_dr, 'EMIT')
nt.links.new(d_grime.outputs[0], emit.inputs['Color'])
img_dg = new_img('dg', True); bake(img_dg, 'EMIT')


# ---------- combinación en numpy
def arr(img):
    return np.array(img.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)[:, :, :3]


def blur(a, r=2):
    o = np.zeros_like(a); k = 0
    for dx in range(-r, r + 1):
        for dy in range(-r, r + 1):
            o += np.roll(np.roll(a, dx, 0), dy, 1); k += 1
    return o / k


c = arr(img_c)
c = np.clip(c + 0.6 * (c - blur(c, 2)), 0, 1)           # recupera nitidez del horneado
ao = arr(img_ao)[..., 0]
ao = np.clip(0.35 + 0.65 * ao, 0, 1)
grime = arr(img_dg).mean(2)
grime = grime / max(float(grime.mean()), 1e-4)
mxc = c.max(2); mnc = c.min(2)
sat = np.where(mxc > 1e-4, (mxc - mnc) / np.maximum(mxc, 1e-4), 0)
r_, g_, b_ = c[..., 0], c[..., 1], c[..., 2]
lum = c.mean(2)
cyan = (b_ > 0.45) & (g_ > 0.4) & (r_ < 0.5 * b_) & (sat > 0.4)
warm = (r_ > 0.65) & (sat > 0.6) & (b_ < 0.3) & (g_ < 0.75 * r_)
glow = (cyan | warm) & (lum > 0.35)
emis = np.zeros_like(c); emis[glow] = c[glow]
emis = np.maximum(emis, 0.5 * blur(emis, 1))
# Color: suciedad sutil y oclusión en las zonas no luminosas.
dirt = np.clip(1.0 + 0.22 * (grime - 1.0), 0.78, 1.15)[..., None]
shade = np.where(glow[..., None], 1.0, (0.55 + 0.45 * ao)[..., None])
base = np.clip(c * dirt * shade, 0, 1)
# Material: lo saturado es pintura (poco metal); lo gris es metal desnudo.
paint = (sat > 0.25) & ~glow
metal = np.where(paint, 0.12, 0.55)
dr = arr(img_dr)[..., 0]
rough = np.where(paint, 0.48, 0.38) + 0.35 * (dr - dr.mean())
rough = np.where(glow, 0.2, np.clip(rough, 0.18, 0.85))
# Normales: whiteout entre la forma (alta) y el detalle de paneles.
n1 = arr(img_n) * 2 - 1
n2 = arr(img_dn) * 2 - 1
n2[..., :2] *= 0.55
n = np.stack([n1[..., 0] + n2[..., 0], n1[..., 1] + n2[..., 1], n1[..., 2] * n2[..., 2]], -1)
n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-5)
n = n * 0.5 + 0.5
log("emisión px", round(float(glow.mean()), 4), "pintura px", round(float(paint.mean()), 3))


def mk(name, rgb, noncolor=False):
    im = bpy.data.images.new(name, TEX, TEX)
    if noncolor:
        im.colorspace_settings.name = 'Non-Color'
    px = np.ones((TEX, TEX, 4), np.float32); px[..., :3] = rgb
    im.pixels.foreach_set(px.ravel())
    im.scale(OUT_TEX, OUT_TEX); im.pack()
    return im


im_base = mk(NAME + '_basecolor', base)
im_orm = mk(NAME + '_orm', np.stack([ao, rough, metal], -1), True)
im_n = mk(NAME + '_normal', n, True)
im_em = mk(NAME + '_emission', emis)

# ---------- material final
lme.materials.clear()
fm = bpy.data.materials.new(NAME); fm.use_nodes = True; nt = fm.node_tree
bsdf = nt.nodes['Principled BSDF']


def tex(im):
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = im; return t


nt.links.new(tex(im_base).outputs[0], bsdf.inputs['Base Color'])
sp = nt.nodes.new('ShaderNodeSeparateColor'); nt.links.new(tex(im_orm).outputs[0], sp.inputs[0])
nt.links.new(sp.outputs[1], bsdf.inputs['Roughness']); nt.links.new(sp.outputs[2], bsdf.inputs['Metallic'])
nmn = nt.nodes.new('ShaderNodeNormalMap')
nt.links.new(tex(im_n).outputs[0], nmn.inputs['Color']); nt.links.new(nmn.outputs[0], bsdf.inputs['Normal'])
nt.links.new(tex(im_em).outputs[0], bsdf.inputs['Emission Color'])
bsdf.inputs['Emission Strength'].default_value = 3.0
fm.use_backface_culling = False
lme.materials.append(fm)
bpy.data.objects.remove(high)
bpy.ops.object.select_all(action='DESELECT'); low.select_set(True)
bpy.context.view_layer.objects.active = low
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True,
                          export_image_format='JPEG', export_jpeg_quality=90, export_apply=True)
log("LISTO", OUT, "alto/largo", round(float(size[2] / size[0]), 3), "ancho/largo", round(float(size[1] / size[0]), 3))
