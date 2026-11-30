"""Arma una nueva versión de Windows de Galactum y la deja lista para usar.

    python tools/build_windows_release.py 0.12.6

Pasos:
1. Exporta el juego actual a un .pck con Godot (no necesita plantillas de exportación).
2. Toma el ejecutable de Godot de la última versión ya extraída en releases/windows
   y le cambia el juego empaquetado por el nuevo (la sección "pck" del .exe).
3. Deja la versión nueva extraída en releases/windows/Galactum-<fecha>-v<versión>-windows/
   más su .zip (el .exe pesa más de 100 MB, así que en git solo va el .zip).
4. Borra las carpetas extraídas y los .zip de versiones anteriores.

Godot se busca en la variable de entorno GODOT o en Escritorio/Descargas.
"""
import datetime
import glob
import os
import shutil
import struct
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))          # mvp-v0.12
RELEASES = os.path.join(os.path.dirname(ROOT), "releases", "windows")
HOME = os.path.expanduser("~")
GODOT_CANDIDATES = [
    os.environ.get("GODOT", ""),
    os.path.join(HOME, "Downloads", "Godot_v4.6.2-stable_win64.exe", "Godot_v4.6.2-stable_win64_console.exe"),
    os.path.join(HOME, "Desktop", "Godot_v4.6.2-stable_win64.exe"),
    os.path.join(ROOT, "Godot", "Godot_v4.6.2-stable_win64_console.exe"),
]
PCK_MAGIC = b"GDPC"


def find_godot() -> str:
    for p in GODOT_CANDIDATES:
        if p and os.path.isfile(p):
            return p
    sys.exit("No se encontró Godot 4.6.2. Define la variable GODOT con la ruta al ejecutable.")


def pck_section(exe: bytes) -> tuple[int, int]:
    """Devuelve (offset de la cabecera de la sección 'pck', offset de sus datos)."""
    pe = struct.unpack_from("<I", exe, 0x3C)[0]
    count = struct.unpack_from("<H", exe, pe + 6)[0]
    opt = struct.unpack_from("<H", exe, pe + 20)[0]
    sec = pe + 24 + opt
    for i in range(count):
        h = sec + 40 * i
        if exe[h:h + 8].rstrip(b"\0") == b"pck":
            return h, struct.unpack_from("<I", exe, h + 20)[0]
    sys.exit("El ejecutable base no tiene sección 'pck' (no es un export de Godot con el juego embebido).")


def splice(base_exe: str, pck_path: str, out_exe: str) -> None:
    exe = bytearray(open(base_exe, "rb").read())
    pck = open(pck_path, "rb").read()
    if pck[:4] != PCK_MAGIC:
        sys.exit("El .pck exportado no es válido.")
    header, start = pck_section(bytes(exe))
    old = bytes(exe[start:start + 4])
    if old != PCK_MAGIC:
        sys.exit("No se encontró el juego embebido en el ejecutable base.")
    if exe[start + 4:start + 20] != pck[4:20]:
        sys.exit("El .pck no es de la misma versión de Godot que el ejecutable base.")
    runtime = exe[:start]
    struct.pack_into("<I", runtime, header + 16, len(pck) + 12)          # SizeOfRawData
    with open(out_exe, "wb") as f:
        f.write(runtime)
        f.write(pck)
        f.write(struct.pack("<Q", len(pck)) + PCK_MAGIC)


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit("Uso: python tools/build_windows_release.py <versión>   (ej. 0.12.6)")
    version = sys.argv[1].lstrip("v")
    godot = find_godot()
    previous = sorted(glob.glob(os.path.join(RELEASES, "Galactum-*-windows", "Galactum.exe")), key=os.path.getmtime)
    if not previous:
        sys.exit("No hay ningún Galactum.exe extraído en releases/windows para usar como base.")
    base_exe = previous[-1]

    build_dir = os.path.join(ROOT, "build", "windows")
    os.makedirs(build_dir, exist_ok=True)
    pck_path = os.path.join(build_dir, "Galactum.pck")
    print("Exportando el juego con", godot)
    subprocess.run([godot, "--headless", "--path", ROOT, "--import"], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    subprocess.run([godot, "--headless", "--path", ROOT, "--export-pack", "Windows Desktop", pck_path], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    name = "Galactum-%s-v%s-windows" % (datetime.date.today().isoformat(), version)
    out_dir = os.path.join(RELEASES, name)
    tmp_exe = os.path.join(build_dir, "Galactum.exe")
    splice(base_exe, pck_path, tmp_exe)

    # Quitar versiones anteriores (carpetas extraídas y .zip) antes de dejar la nueva.
    for old in glob.glob(os.path.join(RELEASES, "Galactum-*-windows")):
        if os.path.abspath(old) != os.path.abspath(out_dir):
            shutil.rmtree(old)
    for old in glob.glob(os.path.join(RELEASES, "Galactum-*-windows.zip")):
        if os.path.basename(old) != name + ".zip":
            os.remove(old)

    os.makedirs(out_dir, exist_ok=True)
    final_exe = os.path.join(out_dir, "Galactum.exe")
    shutil.move(tmp_exe, final_exe)
    with zipfile.ZipFile(os.path.join(RELEASES, name + ".zip"), "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        z.write(final_exe, "Galactum.exe")
    print("Listo:", final_exe)


if __name__ == "__main__":
    main()
