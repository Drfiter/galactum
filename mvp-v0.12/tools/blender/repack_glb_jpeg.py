"""Re-encode every embedded image of a .glb as a plain baseline JPEG.

Godot's JPEG loader rejects some JPEGs that Blender embeds (sRGB textures),
so the texture comes in empty. Usage: python repack_glb_jpeg.py in.glb out.glb
"""
import io
import json
import struct
import sys

from PIL import Image


def main(src: str, dst: str, quality: int = 90) -> None:
    data = open(src, "rb").read()
    json_len = struct.unpack("<I", data[12:16])[0]
    gltf = json.loads(data[20:20 + json_len])
    bin_start = 20 + json_len + 8
    bin_len = struct.unpack("<I", data[20 + json_len:24 + json_len])[0]
    old_bin = data[bin_start:bin_start + bin_len]

    image_views = {im["bufferView"]: im for im in gltf.get("images", [])}
    new_bin = bytearray()
    for i, view in enumerate(gltf["bufferViews"]):
        start = view.get("byteOffset", 0)
        chunk = old_bin[start:start + view["byteLength"]]
        if i in image_views:
            img = Image.open(io.BytesIO(chunk)).convert("RGB")
            out = io.BytesIO()
            img.save(out, "JPEG", quality=quality, optimize=False, progressive=False)
            chunk = out.getvalue()
            image_views[i]["mimeType"] = "image/jpeg"
        while len(new_bin) % 4:
            new_bin += b"\0"
        view["byteOffset"] = len(new_bin)
        view["byteLength"] = len(chunk)
        new_bin += chunk
    while len(new_bin) % 4:
        new_bin += b"\0"
    gltf["buffers"][0]["byteLength"] = len(new_bin)

    js = json.dumps(gltf, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(new_bin)
    with open(dst, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<I", len(js)) + b"JSON" + js)
        f.write(struct.pack("<I", len(new_bin)) + b"BIN\0" + new_bin)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
