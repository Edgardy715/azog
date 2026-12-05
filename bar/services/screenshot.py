"""Captura puntual para el servicio Screenshot de Azog.

freeze <monitor>           congela el monitor en un PNG temporal que muestra el selector
crop <png> <x> <y> <w> <h> recorta esa imagen (píxeles físicos), la guarda y la copia
discard <png>              borra la imagen congelada al cancelar
screen <monitor>           captura el monitor entero, la guarda y la copia
"""
from datetime import datetime
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryFile


def screenshot_dir(pictures, home):
    base = Path(pictures) if pictures and Path(pictures).is_absolute() else Path(home) / "Pictures"
    return base / "Screenshots"


def filename(when):
    return when.strftime("azog-%Y%m%d-%H%M%S-%f.png")


def crop_box(x, y, w, h, width, height):
    """Ajusta la selección a la imagen y devuelve la geometría de ImageMagick."""
    left, top = max(0, round(x)), max(0, round(y))
    right, bottom = min(width, round(x + w)), min(height, round(y + h))
    if right - left < 1 or bottom - top < 1:
        raise ValueError("crop: empty selection")
    return f"{right - left}x{bottom - top}+{left}+{top}"


def frozen_dir():
    runtime = os.getenv("XDG_RUNTIME_DIR")
    return Path(runtime) if runtime and Path(runtime).is_absolute() else Path("/tmp")


def png_size(path):
    with open(path, "rb") as image:
        header = image.read(24)
    if header[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("crop: not a PNG")
    return int.from_bytes(header[16:20], "big"), int.from_bytes(header[20:24], "big")


def grim(monitor, path):
    with path.open("xb") as output:
        try:
            subprocess.run(["grim", "-o", monitor, "-"], stdout=output, check=True)
            if output.tell() == 0:
                raise ValueError("grim: 0 bytes")
        except (OSError, ValueError, subprocess.CalledProcessError):
            path.unlink()
            raise


def destination():
    directory = screenshot_dir(os.getenv("XDG_PICTURES_DIR"), Path.home())
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    return directory / filename(datetime.now())


def deliver(path):
    print(path, flush=True)
    # The clipboard owner may outlive the helper; it must not hold on to its pipes.
    with path.open("rb") as image, TemporaryFile() as errors:
        copy = subprocess.run(["wl-copy", "--type", "image/png"], stdin=image,
                              stdout=subprocess.DEVNULL, stderr=errors)
        if copy.returncode:
            errors.seek(0)
            raise ValueError("wl-copy: " + (errors.read().decode(errors="replace").strip()
                                            or str(copy.returncode)))
    return 0


def main(mode="", *args):
    if mode == "freeze" and len(args) == 1 and args[0]:
        path = frozen_dir() / ("azog-freeze-" + filename(datetime.now()))
        grim(args[0], path)
        print(path, flush=True)
        return 0
    if mode == "crop" and len(args) == 5:
        source = Path(args[0])
        try:
            box = crop_box(*map(float, args[1:]), *png_size(source))
            path = destination()
            subprocess.run(["magick", str(source), "-crop", box, "+repage", str(path)], check=True)
        finally:
            source.unlink(missing_ok=True)
        return deliver(path)
    if mode == "discard" and len(args) == 1:
        Path(args[0]).unlink(missing_ok=True)
        return 0
    if mode == "screen" and len(args) == 1 and args[0]:
        path = destination()
        grim(args[0], path)
        return deliver(path)
    raise ValueError(f"{mode}: {args!r}")


if __name__ == "__main__":
    os.umask(0o077)
    try:
        sys.exit(main(*sys.argv[1:]))
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(error, file=sys.stderr)
        sys.exit(1)
