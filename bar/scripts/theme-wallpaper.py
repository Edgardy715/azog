#!/usr/bin/env python3
"""Download a catalog image and publish its path and dominant color."""
import argparse
import colorsys
from collections import Counter
import fcntl
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import tempfile
import time
from urllib.parse import urlsplit

FORMATS = {"JPEG": ".jpg", "PNG": ".png", "WEBP": ".webp"}
LIMIT = 64 * 1024 * 1024


class Cancelled(Exception):
    pass


def cancel(_signal, _frame):
    raise Cancelled


def image_info(path):
    with path.open("rb") as stream:
        signature = stream.read(12)
    if signature.startswith(b"\xff\xd8\xff"):
        format_name = "JPEG"
    elif signature.startswith(b"\x89PNG\r\n\x1a\n"):
        format_name = "PNG"
    elif signature.startswith(b"RIFF") and signature[8:12] == b"WEBP":
        format_name = "WEBP"
    else:
        return None

    decoded = subprocess.run(
        ["magick", "-limit", "thread", "2", "-limit", "disk", "256MiB", "-regard-warnings",
         format_name + ":" + str(path),
         "-colorspace", "sRGB", "-alpha", "off", "-scale", "1x1!", "-depth", "8",
         "-format", "%m %[hex:p{0,0}]\n", "info:"],
        capture_output=True, text=True, timeout=30)
    match = re.fullmatch(r"(\w+) ([a-fA-F0-9]{6})\s*", decoded.stdout)
    if decoded.returncode or not match or match[1] not in FORMATS:
        return None
    rgb = bytes.fromhex(match[2])
    hue, sat, val = colorsys.rgb_to_hsv(*(channel / 255 for channel in rgb))
    return FORMATS[match[1]], dict(hue=hue * 360, sat=sat, val=val)


def thumbnail(root, path):
    # The picker and the store show these at about 192x108; decoding an 8K PNG
    # for every tile stalls the shell, so keep a small JPEG beside the index.
    folder = root / ".thumbs"
    folder.mkdir(exist_ok=True)
    thumb = folder / (path.parent.name + "-" + path.stem + ".jpg")
    try:
        if thumb.is_file() and thumb.stat().st_mtime_ns >= path.stat().st_mtime_ns:
            return thumb
        partial = thumb.with_suffix(".tmp.jpg")
        made = subprocess.run(
            ["magick", "-limit", "thread", "2", "-limit", "disk", "256MiB", str(path) + "[0]",
             "-colorspace", "sRGB", "-alpha", "off", "-thumbnail", "480x270^", "-gravity", "center",
             "-extent", "480x270", "-quality", "82", "-strip", str(partial)],
            capture_output=True, timeout=60)
        if made.returncode or not partial.is_file():
            partial.unlink(missing_ok=True)
            return None
        partial.replace(thumb)
        return thumb
    except (OSError, subprocess.SubprocessError):
        return None


def report(**state):
    print(json.dumps(state), flush=True)


def read_index(path):
    try:
        entries = json.loads(path.read_text())
        if isinstance(entries, dict):
            return entries
    except (OSError, ValueError):
        pass
    return {}


def local_color(path):
    # Area sampling preserves the amount of each color. Quantize the small image
    # without dithering so the shell only needs to compare up to 16 swatches.
    decoded = subprocess.run(
        ["magick", "-limit", "thread", "2", "-limit", "disk", "256MiB", "-regard-warnings",
         str(path) + "[0]", "-colorspace", "sRGB", "-alpha", "off", "-scale", "48x32!",
         "+dither", "-colors", "16", "-depth", "8", "rgb:-"],
        capture_output=True, timeout=30)
    pixels = decoded.stdout
    if decoded.returncode or len(pixels) != 48 * 32 * 3:
        return None
    channels = [pixels[channel::3] for channel in range(3)]
    groups = Counter(zip(*channels))
    total = len(pixels) // 3
    hue, sat, val = colorsys.rgb_to_hsv(*(sum(channel) / (255 * total) for channel in channels))
    return dict(hue=hue * 360, sat=sat, val=val, swatches=[
        [*(round(value, 4) for value in colorsys.rgb_to_hsv(*(c / 255 for c in rgb))), round(count / total, 5)]
        for rgb, count in groups.most_common()
    ])


def write_index(path, entries):
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as stream:
        temporary = Path(stream.name)
        try:
            json.dump(entries, stream, indent=2)
            stream.flush()
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


def index_local(root):
    paths = json.loads(sys.stdin.readline())
    root.mkdir(parents=True, exist_ok=True)
    with (root / ".colors.lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        index = root / ".colors-v2.json"
        previous = read_index(index)
        entries = {}
        for name in paths:
            path = Path(name)
            try:
                stat = path.stat()
                stamp = [stat.st_size, stat.st_mtime_ns]
                if previous.get(name, {}).get("stamp") == stamp:
                    entries[name] = previous[name]
                    continue
                entries[name] = {"stamp": stamp, "color": local_color(path)}
            except (OSError, subprocess.SubprocessError):
                continue
        if entries != previous:
            write_index(index, entries)
        report(**{name: entries.get(name, {}).get("color") for name in paths})


def transfer(url, partial, resume):
    start = partial.stat().st_size if resume and partial.exists() else 0
    with tempfile.TemporaryFile() as headers:
        args = ["curl", "--fail", "--silent", "--show-error", "--location",
                "--proto", "=https", "--proto-redir", "=https", "--connect-timeout", "15",
                "--max-time", "600", "--max-filesize", str(LIMIT), "--dump-header", "-",
                "--output", str(partial)]
        if start:
            args.extend(("--continue-at", "-"))
        child = subprocess.Popen([*args, "--", url], stdout=headers)
        try:
            while child.poll() is None:
                received = partial.stat().st_size if partial.exists() else 0
                data = os.pread(headers.fileno(), os.fstat(headers.fileno()).st_size, 0)
                final = data.rsplit(b"HTTP/", 1)[-1]
                span = re.search(rb"(?im)^content-range: bytes [0-9]+-[0-9]+/([0-9]+)", final)
                length = re.search(rb"(?im)^content-length: ([0-9]+)", final)
                total = int(span[1]) if span else start + int(length[1]) if length else 0
                report(status="downloading", received=received, total=total)
                time.sleep(0.2)
            return child.returncode
        finally:
            if child.poll() is None:
                child.terminate()
                child.wait(timeout=5)


def download(root, theme, item, url):
    remote = urlsplit(url)
    if (not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,63}", theme)
            or not re.fullmatch(r"[a-zA-Z0-9_-]{1,64}", item)
            or remote.scheme != "https" or not remote.hostname or remote.username):
        raise ValueError("Invalid catalog entry")
    folder = root / theme
    folder.mkdir(exist_ok=True)
    key = folder / ("wallhaven-" + item)
    partial = key.with_suffix(".part")
    for suffix in FORMATS.values():
        existing = key.with_suffix(suffix)
        if existing.is_file() and (info := image_info(existing)):
            return existing, info[1]
    code = transfer(url, partial, resume=True)
    if code in (22, 33, 36) and partial.is_file():
        # A completed partial may already be valid after interruption at EOF.
        if info := image_info(partial):
            target = key.with_suffix(info[0])
            partial.replace(target)
            return target, info[1]
        if code in (33, 36):
            code = transfer(url, partial, resume=False)
    if code != 0:
        raise RuntimeError(f"curl exited with status {code}")
    if not partial.is_file() or not (info := image_info(partial)):
        partial.unlink(missing_ok=True)
        raise ValueError("Downloaded file is not a supported image")
    target = key.with_suffix(info[0])
    partial.replace(target)
    return target, info[1]


def run(args):
    root = args.root
    if args.item is None and not root.is_dir():
        return
    root.mkdir(parents=True, exist_ok=True)
    with (root / ".lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        index = root / "index.json"
        original = read_index(index)
        entries = {key: value for key, value in original.items()
                   if isinstance(value, dict) and isinstance(value.get("path"), str) and Path(value["path"]).is_file()}
        if args.item is not None:
            path, color = download(root, args.theme, args.item, args.url)
            entries[args.theme + "/" + args.item] = {
                "theme": args.theme, "id": args.item, "path": str(path), "color": color}
        for key, value in entries.items():
            # Downloads from before thumbnails existed get theirs on the next refresh.
            if not (isinstance(value.get("thumb"), str) and Path(value["thumb"]).is_file()):
                if args.item is not None and key != args.theme + "/" + args.item:
                    continue
                made = thumbnail(root, Path(value["path"]))
                entries[key] = dict(value, thumb=str(made)) if made else value
        if entries != original:
            write_index(index, entries)
        if args.item is not None:
            report(status="ready", received=path.stat().st_size, total=path.stat().st_size)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--download", nargs=3, metavar=("THEME", "ID", "URL"))
    mode.add_argument("--local-index", action="store_true")
    args = parser.parse_args()
    args.theme, args.item, args.url = args.download or (None, None, None)
    signal.signal(signal.SIGTERM, cancel)
    try:
        if args.local_index:
            index_local(args.root)
        else:
            run(args)
    except Cancelled:
        report(status="cancelled")
        sys.exit(2)
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        print(error, file=sys.stderr)
        sys.exit(1)
