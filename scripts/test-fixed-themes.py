#!/usr/bin/env python3
"""Verify theme generation, offline catalog transfers, and isolated QML fixtures."""

import argparse
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile

REPO = Path(__file__).resolve().parents[1]
GENERATOR = Path("matugen/.config/matugen/generate.py")
DOWNLOADER = REPO / "bar/scripts/theme-wallpaper.py"
WALL = REPO / "assets/wallpapers/azog-mercury.jpg"
MANIFEST = json.loads((REPO / GENERATOR.parent / "templates/manifest.json").read_text())


def fixture(root):
    root.mkdir()
    env = os.environ.copy()
    for name in ("AZOG_CONFIG", "DISPLAY", "WAYLAND_DISPLAY", "WAYLAND_SOCKET",
                 "HYPRLAND_INSTANCE_SIGNATURE", "DBUS_SESSION_BUS_ADDRESS", "FONTCONFIG_FILE", "ISLA_THEME_MODE"):
        env.pop(name, None)
    for name, folder in (("HOME", "home"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache"),
                         ("XDG_DATA_HOME", "data"), ("XDG_STATE_HOME", "state"), ("XDG_RUNTIME_DIR", "run")):
        path = root / folder
        path.mkdir(mode=0o700)
        env[name] = str(path)
    config = Path(env["XDG_CONFIG_HOME"])
    env.update(ISLA_CONFIG=str(config / "azog.json"), AZOG_SDDM_LIVE=str(root / "sddm"),
               QT_QPA_PLATFORM="offscreen",
               QT_QPA_PLATFORMTHEME="xdgdesktopportal", QT_QUICK_BACKEND="software")
    bin_dir = root / "bin"
    bin_dir.mkdir()
    env["PATH"] = f"{bin_dir}:{env['PATH']}"
    for name in ("awww", "fish", "gsettings", "hyprctl", "pgrep", "pkill", "quickshell"):
        body = "printf '[]\\n'" if name == "quickshell" else "exit 1" if name == "pgrep" else "exit 0"
        stub(bin_dir / name, "#!/bin/sh\n" + body + "\n")
    (config / "starship").mkdir()
    shutil.copy(REPO / "terminal/starship/matugen.py", config / "starship")
    shutil.copy(REPO / "terminal/starship.toml", config)
    return env


def stub(path, source):
    path.write_text(source)
    path.chmod(0o755)


def generate(env, *args, repo=REPO):
    subprocess.run([sys.executable, repo / GENERATOR, *args], env=env, check=True, capture_output=True)


def published(env):
    cache = Path(env["XDG_CACHE_HOME"]) / "matugen"
    return cache, json.loads((cache / "palette.json").read_text())


def dynamic_comparison(root, baseline):
    for mode in ("dark", "light"):
        before = fixture(root / ("baseline-" + mode))
        after = fixture(root / ("current-" + mode))
        generate(before, WALL, "--mode", mode, repo=baseline)
        generate(after, WALL, "--mode", mode)
        source = published(before)[0]
        target = published(after)[0]
        for relative in ("palette.json", "current/wallpaper.txt", *("outputs/" + e["output"] for e in MANIFEST)):
            assert (source / relative).read_bytes() == (target / relative).read_bytes(), (mode, relative)
        old_starship = Path(before["XDG_CACHE_HOME"]) / "starship/matugen.toml"
        new_starship = Path(after["XDG_CACHE_HOME"]) / "starship/matugen.toml"
        assert old_starship.read_bytes() == new_starship.read_bytes()
    print("PASS: modo dinámico idéntico a origin/main en oscuro y claro", flush=True)


def fixed_generation(env):
    bin_dir = Path(env["PATH"].split(":")[0])
    stub(bin_dir / "matugen", "#!/bin/sh\nexit 99\n")
    definitions = sorted((REPO / "bar/themes").glob("*.json"))
    assert len(definitions) == 12
    for path in definitions:
        theme = json.loads(path.read_text())
        assert theme["id"] == path.stem and theme["credit"]
        assert theme["wallpapers"] == f"wallpapers/{path.stem}.json"
        generate(env, "--theme", path.stem)
        cache, palette = published(env)
        assert palette["theme"] == path.stem and palette["mode"] == theme["kind"]
        assert palette["colors"]["primary"] == theme["palette"]["primary"]
        assert len(palette["terminal"]) == 19
        for entry in MANIFEST:
            output = cache / "outputs" / entry["output"]
            assert output.is_symlink() and output.stat().st_size > 0
            assert b"{{" not in output.read_bytes(), output
        assert "[palettes.matugen]" in (Path(env["XDG_CACHE_HOME"]) / "starship/matugen.toml").read_text()
    entry = cache / "outputs" / MANIFEST[0]["output"]
    inode = entry.stat().st_ino
    Path(env["ISLA_CONFIG"]).write_text(json.dumps({"theme": {"mode": palette["theme"]}}))
    generate(env, WALL, "--reduce-motion")
    applied = published(env)[1]
    assert applied["wallpaper"] == str(WALL) and applied["colors"] == palette["colors"]
    assert (cache / "current-wallpaper").resolve() == WALL and entry.stat().st_ino == inode
    # Keep a working dynamic backend for the QML journeys.
    (bin_dir / "matugen").unlink()
    print("PASS: 12 temas, plantillas, Starship y cambio de fondo con paleta fija", flush=True)


def catalog_fixture(env, include_assets=False):
    home = Path(env["HOME"])
    local = home / "Wallpapers"
    local.mkdir()
    for name, color in (("nord-local.png", "#5e81ac"), ("otro.png", "#ff00ff")):
        subprocess.run(["magick", "-size", "512x288", "xc:" + color, local / name], env=env, check=True)
    if include_assets:
        shutil.copy(WALL, local)
        shutil.copy(WALL.with_name("azog-paper.png"), local)
        subprocess.run(["magick", "-size", "512x288", "xc:#333437", "-fill", "#ff00ff",
                        "-draw", "rectangle 0,0 49,287", local / "nord-con-magenta.png"], env=env, check=True)
    env["THEME_TEST_IMAGE"] = str(local / "nord-local.png")
    shutil.copy(local / "nord-local.png", home / ".face")
    bin_dir = Path(env["PATH"].split(":")[0])
    stub(bin_dir / "curl", """#!/usr/bin/env python3
import os, pathlib, sys, time
args = sys.argv[1:]
path = pathlib.Path(args[args.index('--output') + 1])
data = b'<html>no image</html>' if args[-1].endswith('/bad') else pathlib.Path(os.environ['THEME_TEST_IMAGE']).read_bytes()
start = path.stat().st_size if '--continue-at' in args else 0
if start:
    print('HTTP/1.1 206 Partial Content', flush=True)
    print(f'Content-Range: bytes {start}-{len(data)-1}/{len(data)}', flush=True)
else:
    print('HTTP/1.1 200 OK', flush=True)
print(f'Content-Length: {len(data)-start}', flush=True)
with path.open('ab' if start else 'wb') as stream:
    cut = start + max(1, (len(data) - start) // 2)
    stream.write(data[start:cut])
    stream.flush()
    time.sleep(0.8)
    stream.write(data[cut:])
""")


def transfers(env):
    catalog_fixture(env)
    root = Path(env["XDG_DATA_HOME"]) / "azog/themes"
    base = [sys.executable, DOWNLOADER, root]
    download = [*base, "--download", "nord", "test", "https://example.org/image.png"]
    with subprocess.Popen(download, env=env, stdout=subprocess.PIPE, text=True) as process:
        try:
            for line in iter(process.stdout.readline, ""):
                state = json.loads(line)
                if 0 < state.get("received", 0) < state.get("total", 0):
                    break
            else:
                raise AssertionError("No partial transfer progress")
            process.send_signal(signal.SIGTERM)
            assert process.wait(timeout=5) == 2
        finally:
            if process.poll() is None:
                process.kill()
    partial = root / "nord/wallhaven-test.part"
    assert 0 < partial.stat().st_size < Path(env["THEME_TEST_IMAGE"]).stat().st_size
    resumed = subprocess.check_output(download, env=env, text=True)
    assert json.loads(resumed.splitlines()[-1])["status"] == "ready" and not partial.exists()
    index = root / "index.json"
    entry = json.loads(index.read_text())["nord/test"]
    assert Path(entry["path"]).read_bytes() == Path(env["THEME_TEST_IMAGE"]).read_bytes()
    assert 190 < entry["color"]["hue"] < 240
    bad = subprocess.run([*base, "--download", "nord", "bad", "https://example.org/bad"], env=env, capture_output=True)
    assert bad.returncode == 1 and "nord/bad" not in index.read_text()
    Path(entry["path"]).unlink()
    subprocess.run(base, env=env, check=True)
    assert json.loads(index.read_text()) == {}
    print("PASS: progreso, cancelación, reanudación, validación y limpieza del índice", flush=True)


def qml(root, output):
    qs = shutil.which("qs")
    fonts = []
    if shutil.which("fc-match"):
        for family in ("Inter", "Material Symbols Rounded"):
            match = subprocess.check_output(["fc-match", "-f", "%{family}\n%{file}", family], text=True)
            if match.startswith(family + "\n"):
                fonts.append(Path(match.split("\n", 1)[1]))
    for name in ("settings-themes-regression", "wallpaper-themes-regression"):
        case = root / name
        env = fixture(case)
        font_dir = Path(env["XDG_DATA_HOME"]) / "fonts"
        font_dir.mkdir()
        for font in fonts:
            (font_dir / font.name).symlink_to(font)
        catalog_fixture(env, include_assets=name == "wallpaper-themes-regression")
        generate(env, WALL, "--seed", "--mode", "dark")
        # Read production components and definitions without loading live catalogs.
        bar = case / "bar"
        bar.mkdir()
        for entry in (REPO / "bar").iterdir():
            if entry.name not in ("themes", name + ".qml"):
                (bar / entry.name).symlink_to(entry, target_is_directory=entry.is_dir())
        for folder in ("assets", "matugen"):
            (case / folder).symlink_to(REPO / folder, target_is_directory=True)
        (bar / "themes").mkdir()
        for definition in (REPO / "bar/themes").glob("*.json"):
            (bar / "themes" / definition.name).symlink_to(definition)
        scene = bar / (name + ".qml")
        shutil.copy(REPO / "bar" / scene.name, scene)
        config = Path(env["XDG_CONFIG_HOME"])
        (config / "matugen").symlink_to(REPO / GENERATOR.parent, target_is_directory=True)
        apply = config / "hypr/scripts/apply-wallpaper.sh"
        apply.parent.mkdir(parents=True)
        apply.symlink_to(REPO / "hypr/.config/hypr/scripts/apply-wallpaper.sh")
        if output:
            env["ISLA_TEST_OUTPUT"] = str(output)
        result = subprocess.run([qs, "-p", scene], env=env, timeout=35,
                                text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        print(result.stdout, end="", flush=True)
        result.check_returncode()
        assert "PASS:" in result.stdout, name


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", type=Path, required=True, help="Temporary extract of origin/main")
    parser.add_argument("--output", type=Path, help="Save the isolated QML screenshots in this directory")
    parser.add_argument("--qml", action="store_true", help="Also run both Quickshell regressions")
    args = parser.parse_args()
    if args.output:
        args.output = args.output.absolute()
        args.output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="azog-test-") as directory:
        root = Path(directory)
        dynamic_comparison(root, args.baseline)
        fixed_generation(fixture(root / "fixed"))
        transfers(fixture(root / "catalog"))
        if args.qml:
            qml(root, args.output)


if __name__ == "__main__":
    main()
