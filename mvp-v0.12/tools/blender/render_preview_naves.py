"""Imágenes de la tienda para los cascos (fondo transparente).

Uso: blender -b --factory-startup -P render_preview_naves.py -- <salida_dir> <id>=<modelo.glb> ...
"""
import bpy, sys, os, math, mathutils

args = sys.argv[sys.argv.index('--') + 1:]
OUT = args[0]
for spec in args[1:]:
    hid, path = spec.split('=', 1)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    sc = bpy.context.scene
    ms = [o for o in sc.objects if o.type == 'MESH']
    mn = mathutils.Vector((1e9,) * 3); mx = -mn
    for o in ms:
        for c in o.bound_box:
            w = o.matrix_world @ mathutils.Vector(c)
            mn = mathutils.Vector(map(min, mn, w)); mx = mathutils.Vector(map(max, mx, w))
    ctr = (mn + mx) / 2; r = (mx - mn).length
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam)
    sc.camera = cam; cam.data.lens = 50
    az, el = 2.25, 0.32   # tres cuartos, proa hacia la izquierda
    d = mathutils.Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el)))
    cam.location = ctr + d * r * 1.75
    cam.rotation_euler = (ctr - cam.location).to_track_quat('-Z', 'Y').to_euler()
    for name, energy, rot, col in (('key', 4.5, (0.9, 0.25, 2.2), (1, 0.96, 0.9)),
                                   ('rim', 3.0, (-1.1, 0.1, 0.4), (0.55, 0.7, 1.0)),
                                   ('fill', 0.8, (1.3, 0, -1.4), (0.8, 0.85, 1.0))):
        l = bpy.data.objects.new(name, bpy.data.lights.new(name, 'SUN'))
        l.data.energy = energy; l.data.color = col; l.rotation_euler = rot
        sc.collection.objects.link(l)
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
    w.node_tree.nodes['Background'].inputs[0].default_value = (0.09, 0.1, 0.13, 1)
    w.node_tree.nodes['Background'].inputs[1].default_value = 0.6
    sc.render.engine = 'BLENDER_EEVEE'
    sc.render.film_transparent = True
    sc.render.resolution_x, sc.render.resolution_y = 640, 300
    sc.view_settings.view_transform = 'AgX'
    sc.render.image_settings.file_format = 'PNG'
    sc.render.image_settings.color_mode = 'RGBA'
    sc.render.filepath = os.path.join(OUT, hid + '_preview.png')
    bpy.ops.render.render(write_still=True)
