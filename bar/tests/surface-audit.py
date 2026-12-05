#!/usr/bin/env python3
"""Serial offscreen UI fixtures with private runtime/config/auth/D-Bus and retained evidence."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--output", type=Path, required=True)
parser.add_argument("fixtures", nargs="*")
args = parser.parse_args()
# Config/D-Bus isolation does not isolate the Wayland compositor. A timed-out
# native drag client crashed the user's Hyprland during this audit. This fixture
# must move to a disposable nested compositor before it can run here again.
if any(name.removesuffix("-regression.qml") == "files-interaction" for name in args.fixtures):
    parser.error("files-interaction disabled: native DnD requires a disposable nested compositor; see docs/surface-audit-2026-11-13/INCIDENT.md")
if any(name.removesuffix("-regression.qml") == "surface-navigation" for name in args.fixtures):
    parser.error("surface-navigation needs PanelWindow: run in a disposable compositor; offscreen has no backend")
source = Path(__file__).resolve().parents[1]
output = args.output.resolve()
output.mkdir(parents=True, exist_ok=True)
fixtures = args.fixtures or [
    "auth-prompt", "calendar-design", "calendar-data", "clipboard-interaction",
    "clipboard-workflow", "connectivity-design", "focus-session", "recording-view",
    "launcher-input-safety", "media-presentation", "media-session", "mixer-surface",
    "notifs-surface", "overview", "perf-center", "session", "quick-controls",
    "wallpaper-view", "wallpaper-surface", "shortcut-explorer", "settings-controls",
    "settings-ux", "settings-surface-switch",
]
results = []
for name in fixtures:
    fixture = name.removesuffix("-regression.qml")
    assert "/" not in fixture and (source / (fixture + "-regression.qml")).is_file(), name
    destination = output / fixture
    destination.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="isla-surface-audit-") as temporary:
        root = Path(temporary)
        shutil.copytree(source, root / "bar")
        # Gallery fixtures use the repository's read-only sample artwork.
        (root / "wallpapers").symlink_to(source.parent / "wallpapers", target_is_directory=True)
        auth = root / "bar/Singletons/Auth.qml"
        expression = 'Quickshell.env("XDG_RUNTIME_DIR")\n        + "/isla-sudo-askpass.sock"'
        assert expression in auth.read_text(), "Auth isolation contract changed"
        auth.write_text(auth.read_text().replace(expression, json.dumps(str(root / "askpass.sock"))))
        fonts = Path(os.environ.get("XDG_DATA_HOME", str(Path.home() / ".local/share"))) / "fonts"
        (root / "data").mkdir()
        if fonts.is_dir():
            (root / "data/fonts").symlink_to(fonts, target_is_directory=True)
        config = root / "config.json"
        config.write_text("{}")
        (root / "runtime").mkdir(mode=0o700)
        (root / "home").mkdir()
        env = dict(os.environ, QT_QPA_PLATFORM="offscreen", ISLA_CONFIG=str(config),
                   HOME=str(root / "home"), XDG_CONFIG_HOME=str(root / "home/.config"),
                   XDG_RUNTIME_DIR=str(root / "runtime"), QT_QPA_PLATFORMTHEME="basic",
                   XDG_STATE_HOME=str(root / "state"), XDG_CACHE_HOME=str(root / "cache"),
                   XDG_DATA_HOME=str(root / "data"), ISLA_TEST_OUTPUT=str(destination),
                   ISLA_AUDIO_SHOTS=str(destination), ISLA_SETTINGS_UX_CAPTURE_DIR=str(destination),
                   ISLA_AUTH_SHOTS=str(destination) + "/", ISLA_HYPRLAND_CONFIG=str(root / "hyprland.json"),
                   QT_NO_XDG_DESKTOP_PORTAL="1", ISLA_LOCK_CAPTURE_DIR=str(destination))
        for key in ("WAYLAND_DISPLAY", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "DBUS_SESSION_BUS_ADDRESS"):
            env.pop(key, None)
        started = time.monotonic()
        try:
            command = ["qs", "-p", str(root / "bar" / (fixture + "-regression.qml"))]
            if fixture == "media-presentation":
                command = ["python", str(root / "bar/tests/media-presentation.py")]
            if fixture == "clipboard-workflow":
                command = ["bash", str(root / "bar/tests/clipboard-workflow-regression.sh")]
            limit = 260 if fixture == "surface-navigation" else 90
            with (destination / "runtime.log").open("w") as stream:
                result = subprocess.run(["timeout", str(limit), "dbus-run-session", "--", *command],
                                        cwd=root, env=env, stdout=stream, stderr=subprocess.STDOUT,
                                        text=True, timeout=limit + 10)
            code = result.returncode
        except subprocess.TimeoutExpired:
            code = 124
        log = (destination / "runtime.log").read_text()
        markers = [line for line in log.splitlines() if "PASS:" in line or "FAIL" in line]
        errors = [line for line in log.splitlines() if any(word in line for word in
                  ("FAIL", "TypeError", "ReferenceError", "Binding loop", "Error loading configuration"))]
        passed = code == 0 and any("PASS:" in line for line in markers) and not errors
        results.append(dict(fixture=fixture, passed=passed, exit=code,
                            seconds=round(time.monotonic() - started, 3), markers=markers, errors=errors))
        (output / "results.json").write_text(json.dumps(results, indent=2))
        print(f"{'PASS' if passed else 'FAIL'} {fixture} ({results[-1]['seconds']}s)", flush=True)
        if not passed:
            print("\n".join(errors) or log[-2500:], flush=True)
raise SystemExit(0 if all(row["passed"] for row in results) else 1)
