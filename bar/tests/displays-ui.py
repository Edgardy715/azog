"""Run the display page with injected monitors; never contact the compositor."""
import os
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

source = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="azog-displays-ui-") as directory:
    root = Path(directory)
    shutil.copytree(source, root / "bar")
    fixture = root / "bar/displays-regression.qml"
    fixture.write_text((source / "tests/displays-regression.qml").read_text().replace('"../Singletons"', '"Singletons"').replace('"../settings"', '"settings"'))
    config = root / "shell.json"
    config.write_text('{"appearance":{"reduceMotion":true}}')
    output = Path(os.environ.get("ISLA_TEST_OUTPUT", str(root / "images")))
    output.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, ISLA_CONFIG=str(config), ISLA_TEST_OUTPUT=str(output),
               QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
               QT_QPA_PLATFORMTHEME="basic", XDG_RUNTIME_DIR=str(root), DISPLAY="")
    result = subprocess.run(["qs", "-p", str(fixture)],
                            env=env, capture_output=True, text=True, timeout=25)
    print(result.stdout + result.stderr)
    assert result.returncode == 0 and "PASS: Displays QML" in result.stdout + result.stderr

    # Exercise the production QML singleton and Python bridge together.
    fake = root / "hyprctl"
    state = root / "monitors.json"
    saved = root / "saved/monitors.json"
    state.write_text(json.dumps([dict(name="eDP-1", description="Built-in", width=1920,
        height=1080, refreshRate=60, scale=1, transform=0, x=0, y=0, disabled=False,
        vrr=False, mirrorOf="none", availableModes=["1920x1080@60.00Hz"]),
        dict(name="DP-1", description="External", width=2560, height=1440,
             refreshRate=60, scale=1, transform=0, x=1920, y=0, disabled=False,
             vrr=False, mirrorOf="none", availableModes=["2560x1440@60.00Hz"])]))
    fake.write_text(r'''#!/usr/bin/env python3
import json, os, re, sys
from pathlib import Path
p = Path(os.environ["FAKE_STATE"])
m = json.loads(p.read_text())
if sys.argv[1:] == ["-j", "monitors", "all"]:
    print(json.dumps(m))
else:
    assert sys.argv[1] == "eval"
    fields = dict(re.findall(r'(\w+) = ("[^"\\]*(?:\\.[^"\\]*)*"|true|false|[0-9.]+)', sys.argv[2]))
    name = json.loads(fields.pop("output"))
    target = next(item for item in m if item["name"] == name)
    for key, raw in fields.items():
        value = json.loads(raw)
        if key == "mirror":
            target["mirrorOf"] = value or "none"
        elif key == "position":
            target["x"], target["y"] = map(int, value.split("x"))
        else:
            target[key] = value
    p.write_text(json.dumps(m))
    print("ok")
''')
    fake.chmod(0o755)
    fixture = root / "bar/displays-bridge.qml"
    fixture.write_text('''import QtQuick
import Quickshell
import "Singletons"
ShellRoot {
    property int stage: 0
    property int ticks: 0
    Component.onCompleted: DisplaySettings.initialize()
    Timer {
        interval: 50; running: true; repeat: true
        onTriggered: {
            if (++ticks > 160) throw new Error("Display bridge integration timed out")
            if (DisplaySettings.busy) return
            if (DisplaySettings.error) throw new Error(DisplaySettings.error)
            if (stage === 0 && DisplaySettings.available) {
                if (DisplaySettings.monitors.length !== 2) throw new Error("Monitor list missing")
                if (DisplaySettings.primary !== "DP-1") throw new Error("Default primary missing")
                stage = 7; DisplaySettings.setPrimary("eDP-1")
            } else if (stage === 7) {
                if (DisplaySettings.primary !== "eDP-1" || DisplaySettings.dirty) throw new Error("Immediate primary missing")
                stage = 1; DisplaySettings.update("eDP-1", {scale: 1.25})
            } else if (stage === 1 && DisplaySettings.dirty) {
                if (DisplaySettings.remaining <= 0) throw new Error("Countdown missing")
                stage++; DisplaySettings.save()
            } else if (stage === 2 && !DisplaySettings.dirty) {
                stage++; DisplaySettings.update("DP-1", {mirror: "eDP-1"})
            } else if (stage === 3 && DisplaySettings.dirty) {
                if (DisplaySettings.monitors[1].mirror !== "eDP-1") throw new Error("Mirror update missing")
                stage++; DisplaySettings.save()
            } else if (stage === 4 && !DisplaySettings.dirty) {
                stage++; DisplaySettings.update("DP-1", {mirror: ""})
            } else if (stage === 5 && DisplaySettings.dirty) {
                if (DisplaySettings.monitors[1].mirror !== "") throw new Error("Mirror removal missing")
                stage++; DisplaySettings.discard()
            } else if (stage === 6 && !DisplaySettings.dirty) {
                if (DisplaySettings.monitors[0].scale !== 1.25) throw new Error("Saved scale missing")
                if (DisplaySettings.monitors[1].mirror !== "eDP-1") throw new Error("Mirror rollback missing")
                console.log("PASS: Displays bridge integration"); Qt.quit()
            }
        }
    }
}''')
    env.update(AZOG_HYPRCTL=str(fake), AZOG_MONITORS_CONFIG=str(saved), FAKE_STATE=str(state))
    try:
        result = subprocess.run(["qs", "-p", str(fixture)], env=env,
                                capture_output=True, text=True, timeout=15)
    except subprocess.TimeoutExpired as error:
        print((error.stdout or b"").decode() + (error.stderr or b"").decode())
        raise
    print(result.stdout + result.stderr)
    assert result.returncode == 0 and "PASS: Displays bridge integration" in result.stdout + result.stderr
    assert json.loads(saved.read_text())["primary"] == "eDP-1"
    persisted = json.loads(saved.read_text())["monitors"]
    assert persisted["eDP-1"]["scale"] == 1.25
    assert persisted["DP-1"]["mirror"] == "eDP-1"
