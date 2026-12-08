"""Preparar los FBX del paquete de arte con Blender en modo background.

Argumentos después de --: carpeta de ZIP, carpeta de trabajo y modelos opcionales.
"""

import json
import math
import sys
import zipfile
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector


MODELS = {
    "asteroid": ("Ateroide_morado.zip", 3200, 2.3),
    "planet_lava": ("lava planet 3d model.zip", 4800, 2.0),
    "planet_earth": ("stylized earth 3d model.zip", 4800, 2.0),
    "planet_rings": ("planet with rings 3d model.zip", 4800, 3.45),
    "xenoform": ("spiky monster 3d model.zip", 4200, 2.0),
    "ship_large": ("nave grande.zip", 6500, 1.0),
    "ship_small": ("nave pequeña 3d model.zip", 3000, 1.45),
}


def crystal_variants(image, elements, output):
    image.scale(512, 512)
    pixels = np.empty(512 * 512 * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    original = pixels.reshape((-1, 4))
    red, green, blue = original[:, :3].T
    # Selecciona los violetas saturados de la textura, dejando intacta la roca.
    value = np.max(original[:, :3], axis=1)
    mask = np.clip((blue - green - 0.025) / 0.13, 0, 1)
    mask *= np.clip((value - 0.30) / 0.24, 0, 1)
    mask *= np.clip((red + 0.06 - green) / 0.09, 0, 1)
    output.mkdir(exist_ok=True)
    for element in elements:
        if element.get("source") != "mining":
            continue
        color = element["color"].lstrip("#")
        rgb = np.array([int(color[i:i + 2], 16) / 255 for i in (0, 2, 4)])
        rgb /= max(rgb)
        recolored = original.copy()
        highlight = np.clip((value - 0.70) * 0.75, 0, 0.2)
        tint = rgb + (1 - rgb) * highlight[:, None]
        recolored[:, :3] = original[:, :3] * (1 - mask[:, None]) + tint * value[:, None] * mask[:, None]
        variant = bpy.data.images.new(element["id"], width=512, height=512, alpha=False)
        variant.pixels.foreach_set(recolored.flatten())
        variant.filepath_raw = str(output / (element["id"] + ".png"))
        variant.file_format = "PNG"
        variant.save()
        bpy.data.images.remove(variant)


def prepare_model(name, archive, triangle_limit, size, work, output, elements):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    source = work / name
    source.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as package:
        for member in package.namelist():
            if Path(member).suffix.lower() not in {".fbx", ".jpg"}:
                continue
            (source / Path(member).name).write_bytes(package.read(member))
    bpy.ops.import_scene.fbx(filepath=str(next(source.glob("*.fbx"))))
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    if len(meshes) != 1:
        raise ValueError(f"{name}: se esperaba un solo mesh, se encontraron {len(meshes)}")
    obj = meshes[0]
    obj.data.transform(obj.matrix_world)
    obj.parent = None
    obj.matrix_world = Matrix.Identity(4)

    def bounds():
        coords = [v.co for v in obj.data.vertices]
        low = Vector(tuple(min(v[i] for v in coords) for i in range(3)))
        high = Vector(tuple(max(v[i] for v in coords) for i in range(3)))
        return coords, low, high

    if name.startswith("ship_"):
        # La proa del FBX pequeño viene girada unos 40° respecto a +X.
        # Tras corregirla, +Y de Blender sale del GLB como -Z de Godot.
        yaw = 180.0 if name == "ship_large" else 130.0
        obj.data.transform(Matrix.Rotation(math.radians(yaw), 4, "Z"))
    _, low, high = bounds()
    center = (low + high) / 2
    if name == "xenoform":
        center.z = low.z
    measure = (high - low).x if name == "ship_large" else max(high - low)
    obj.data.transform(Matrix.Scale(size / measure, 4) @ Matrix.Translation(-center))
    obj.name = name
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    obj.data.validate()
    obj.data.calc_loop_triangles()
    if len(obj.data.loop_triangles) > triangle_limit:
        decimate = obj.modifiers.new("Presupuesto móvil", "DECIMATE")
        decimate.ratio = triangle_limit / len(obj.data.loop_triangles)
        bpy.ops.object.modifier_apply(modifier=decimate.name)
        obj.data.validate()
    obj.data.calc_loop_triangles()

    texture = bpy.data.images.load(str(next(source.glob("*.jpg"))), check_existing=True)
    texture.scale(1024, 1024)
    texture.filepath_raw = str(work / (name + ".png"))
    texture.file_format = "PNG"
    texture.save()
    texture = bpy.data.images.load(texture.filepath_raw)
    texture.pack()
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    surface = nodes.get("Principled BSDF")
    surface.inputs["Metallic"].default_value = 0.0
    surface.inputs["Roughness"].default_value = 0.85
    albedo = nodes.new("ShaderNodeTexImage")
    albedo.image = texture
    material.node_tree.links.new(albedo.outputs["Color"], surface.inputs["Base Color"])
    obj.data.materials.clear()
    obj.data.materials.append(material)
    if name == "asteroid":
        crystal_variants(texture.copy(), elements, output / "crystals")
    bpy.ops.export_scene.gltf(
        filepath=str(output / (name + ".glb")), export_format="GLB",
        use_selection=True, export_image_format="AUTO",
    )
    print(f"{name}: {len(obj.data.loop_triangles)} triángulos", flush=True)


def main():
    source_arg, work_arg, *selected = sys.argv[sys.argv.index("--") + 1:]
    source, work = Path(source_arg).resolve(), Path(work_arg).resolve()
    project = Path(__file__).resolve().parents[2]
    output = project / "assets" / "models" / "visual"
    output.mkdir(parents=True, exist_ok=True)
    elements = json.loads((project / "data" / "catalog_elements.json").read_text(encoding="utf-8"))["elements"]
    for name in selected or MODELS:
        archive, triangles, size = MODELS[name]
        prepare_model(name, source / archive, triangles, size, work, output, elements)


if __name__ == "__main__":
    main()
