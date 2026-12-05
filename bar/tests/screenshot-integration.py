#!/usr/bin/env python3
"""Run the screenshot QML and helper offscreen with fake tools and no desktop bus."""
import base64
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

SOURCE = Path(__file__).resolve().parents[1]
PNG = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")
FAKE = '''#!PYTHON
import json, os, sys
from pathlib import Path
name = Path(sys.argv[0]).name
scenario = os.environ['SCREENSHOT_SCENARIO']
root = Path(os.environ['SCREENSHOT_ROOT'])
with (root / 'calls.jsonl').open('a') as stream:
    stream.write(json.dumps([name, *sys.argv[1:]]) + '\\n')
if name == 'grim':
    if scenario == 'grim-error':
        print('capture failed', file=sys.stderr); sys.exit(1)
    if scenario != 'empty-png': sys.stdout.buffer.write((root / 'fixture.png').read_bytes())
elif name == 'magick':
    if scenario == 'crop-error':
        print('crop failed', file=sys.stderr); sys.exit(1)
    Path(sys.argv[-1]).write_bytes(Path(sys.argv[1]).read_bytes())
elif name == 'wl-copy':
    data = sys.stdin.buffer.read()
    (root / 'clipboard.png').write_bytes(data)
    if scenario == 'copy-error':
        print('clipboard failed', file=sys.stderr); sys.exit(1)
'''


def run():
    qs = shutil.which("quickshell") or shutil.which("qs")
    if not qs:
        raise SystemExit("quickshell is required")
    scenarios = ("region", "screen", "cancel", "crop-error",
                 "grim-error", "empty-png", "copy-error",
                 "missing-magick", "missing-grim", "missing-wl-copy", "save-error", "missing-python", "missing-helper")
    with tempfile.TemporaryDirectory(prefix="azog-screenshot-") as directory:
        suite = Path(directory)
        fixture = suite / "bar"
        fixture.mkdir()
        for name in ("body", "components", "i18n"):
            shutil.copytree(SOURCE / name, fixture / name)
        singletons = fixture / "Singletons"
        singletons.mkdir()
        names = ("Screenshot", "Notifs", "NotifData", "Activities", "Config", "Flags",
                 "I18n", "Theme", "Motion", "IslaPalette", "Regional", "SurfaceGeometry")
        for name in names:
            shutil.copy2(SOURCE / "Singletons" / (name + ".qml"), singletons)
        for script in (SOURCE / "Singletons").glob("*.js"):
            shutil.copy2(script, singletons)
        lines = (SOURCE / "Singletons/qmldir").read_text().splitlines()
        (singletons / "qmldir").write_text("\n".join(
            line for line in lines if any(line.endswith(name + ".qml") for name in names)))
        (fixture / "services").mkdir()
        shutil.copy2(SOURCE / "services/screenshot.py", fixture / "services")
        shutil.copy2(SOURCE / "screenshot-regression.qml", fixture)
        shutil.copy2(SOURCE / "CtrlBtn.qml", fixture)
        for scenario in scenarios:
            root = suite / scenario
            root.mkdir()
            (root / "fixture.png").write_bytes(PNG)
            binary = root / "bin"
            binary.mkdir()
            if scenario != "missing-python":
                (binary / "python3").symlink_to(sys.executable)
            (binary / "mkdir").symlink_to(shutil.which("mkdir"))
            for name in ("grim", "magick", "wl-copy"):
                if scenario == "missing-" + name:
                    continue
                tool = binary / name
                tool.write_text(FAKE.replace("PYTHON", sys.executable, 1))
                tool.chmod(0o700)
            for name in ("home", "config", "cache", "state", "data", "runtime"):
                (root / name).mkdir(mode=0o700)
            config = root / "config/shell.json"
            config.write_text(json.dumps({}))
            pictures = root / "Pictures with spaces"
            if scenario == "save-error":
                pictures.write_text("A file blocks the directory")
            if scenario == "missing-helper":
                (fixture / "services/screenshot.py").unlink()
            # An allowlist prevents inherited display, bus, plugin and config settings.
            env = {
                "HOME": str(root / "home"), "PATH": str(binary), "LANG": "C.UTF-8",
                "XDG_CONFIG_HOME": str(root / "config"), "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"), "XDG_DATA_HOME": str(root / "data"),
                "XDG_RUNTIME_DIR": str(root / "runtime"),
                "XDG_PICTURES_DIR": str(pictures),
                "AZOG_CONFIG": str(config), "ISLA_CONFIG": str(config),
                "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                "DBUS_SESSION_BUS_ADDRESS": "unix:path=" + str(root / "no-session-bus"),
                "SCREENSHOT_ROOT": str(root), "SCREENSHOT_SCENARIO": scenario,
            }
            result = subprocess.run([qs, "-p", str(fixture / "screenshot-regression.qml")],
                                    env=env, capture_output=True, text=True, timeout=15)
            log = result.stdout + result.stderr
            assert result.returncode == 0 and f"PASS: Screenshot {scenario}" in log and "FAIL!" not in log, log
            call_log = root / "calls.jsonl"
            calls = [json.loads(line) for line in call_log.read_text().splitlines()] if call_log.exists() else []
            by_name = {name: [args[1:] for args in calls if args[0] == name]
                       for name in ("grim", "magick", "wl-copy")}
            if scenario in ("region", "screen"):
                assert len(by_name["grim"]) == len(by_name["wl-copy"]) == 1, calls
                assert by_name["wl-copy"][0] == ["--type", "image/png"], calls
                assert (root / "clipboard.png").read_bytes() == PNG
                captures = list(pictures.glob("Screenshots/*"))
                assert len(captures) == 1 and captures[0].read_bytes() == PNG, captures
                assert captures[0].stat().st_mode & 0o077 == 0, "PNG must be private"
                assert captures[0].parent.stat().st_mode & 0o077 == 0, "capture directory must be private"
                assert re.fullmatch(r"azog-\d{8}-\d{6}-\d{6}\.png", captures[0].name)
                assert by_name["grim"][0] == ["-o", "TEST-1", "-"], calls
                if scenario == "screen":
                    assert not by_name["magick"], calls
                else:
                    assert len(by_name["magick"]) == 1 and by_name["magick"][0][1:4] == ["-crop", "1x1+0+0", "+repage"], calls
            # La imagen congelada nunca se queda en el runtime.
            assert not list((root / "runtime").glob("azog-freeze-*")), list((root / "runtime").iterdir())
            if scenario in ("cancel", "missing-python", "missing-helper"):
                assert not by_name["magick"] and not by_name["wl-copy"], calls
                assert not list(pictures.glob("Screenshots/*.png"))
            if scenario in ("crop-error", "missing-magick"):
                assert not by_name["wl-copy"], calls
            if scenario in ("grim-error", "empty-png", "missing-grim", "save-error"):
                assert not by_name["wl-copy"], calls
                assert not list(pictures.glob("Screenshots/*.png"))
            if scenario in ("copy-error", "missing-wl-copy"):
                captures = list(pictures.glob("Screenshots/*.png"))
                assert len(captures) == 1 and captures[0].read_bytes() == PNG
            print(f"PASS: Screenshot {scenario}")
    print(f"PASS: {len(scenarios)} isolated screenshot integration scenarios")


if __name__ == "__main__":
    run()
