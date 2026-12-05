#!/usr/bin/env python3
"""The azog command maps each word to the right Quickshell call (fake qs, no shell needed)."""
import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CLI = ROOT / "fish/.local/bin/azog"

with tempfile.TemporaryDirectory() as tmp:
    tmp = Path(tmp)
    home = tmp / "home"
    (home / ".config/quickshell").mkdir(parents=True)
    (home / ".config/quickshell/azog").symlink_to(ROOT / "bar", target_is_directory=True)
    bin_dir = tmp / "bin"
    bin_dir.mkdir()
    qs = bin_dir / "qs"
    qs.write_text('#!/bin/sh\nfor a in "$@"; do printf "[%s]" "$a"; done; echo\n')
    qs.chmod(0o755)
    # The command is reached through a link in ~/.local/bin, as the installer makes it.
    (home / ".local/bin").mkdir(parents=True)
    link = home / ".local/bin/azog"
    link.symlink_to(CLI)
    env = dict(os.environ, HOME=str(home), PATH=f"{bin_dir}:/usr/bin:/bin", XDG_CONFIG_HOME=str(home / ".config"))

    def run(*args):
        result = subprocess.run([str(link), *args], env=env, text=True, capture_output=True)
        return result.returncode, result.stdout.strip(), result.stderr.strip()

    def ipc(*words):
        return "[-c][azog][ipc][call]" + "".join(f"[{w}]" for w in words)

    cases = {
        ("setup",): ipc("azog", "setup"),
        ("reload",): ipc("azog", "reload"),
        ("launcher",): ipc("azog", "launcher", ""),
        ("settings",): ipc("azog", "settings"),
        ("colors",): ipc("azog", "reloadColors"),
        ("files", "/tmp"): ipc("azog", "files", "/tmp"),
        ("perf", "processes"): ipc("perf", "open", "processes"),
        ("brightness", "up"): ipc("brightness", "up"),
        ("brightness", "step", "10"): ipc("brightness", "step", "10"),
        ("keepawake", "toggle"): ipc("keepAwake", "toggle"),
        ("config", "get"): ipc("settings", "get"),
        ("config", "update", "{}"): ipc("settings", "update", "{}"),
        ("ipc", "perf", "status"): ipc("perf", "status"),
        ("wallpaper",): ipc("azog", "wallpaper", ""),
        ("wallpaper", "DP-1"): ipc("azog", "wallpaper", "DP-1"),
        ("wallpaper", "next"): ipc("wallpaper", "next"),
        ("wallpaper", "prev"): ipc("wallpaper", "previous"),
        ("wallpaper", "random"): ipc("wallpaper", "random"),
        ("wallpaper", "set", "/tmp"): ipc("wallpaper", "set", "/tmp"),
        ("wallpaper", "set", "/tmp", "DP-2"): ipc("wallpaper", "setOn", "/tmp", "DP-2"),
        ("wallpaper", "follow", "DP-2"): ipc("wallpaper", "follow", "DP-2"),
        ("theme", "set", "nord"): ipc("theme", "set", "nord"),
        ("theme", "next"): ipc("theme", "next"),
        ("theme", "list"): ipc("theme", "list"),
        ("screenshot",): ipc("azog", "screenshot", "region"),
        ("screenshot", "screen"): ipc("azog", "screenshot", "screen"),
        ("dnd", "on"): ipc("notifctl", "enableDnd"),
        ("notifs", "clear"): ipc("notifctl", "clear"),
        ("notifs",): ipc("azog", "notifs", ""),
        ("session", "reboot"): ipc("session", "reboot"),
        ("session",): ipc("azog", "session", ""),
        ("menu",): ipc("azog", "menu", ""),
    }
    for args, expected in cases.items():
        code, out, err = run(*args)
        assert code == 0 and out == expected, (args, code, out, err)

    code, out, _ = run("help")
    assert code == 0 and "azog setup" in out and "island" not in out.lower(), out
    for args in (("--help",), ("-h",), ("help",), ("start", "--help"), ("setup", "-h")):
        code, out, _ = run(*args)
        assert code == 0 and out.startswith("azog [start]") and "[-c]" not in out, (args, out)
    for args in (("--bogus",), ("start", "--bogus"), ("-x",)):
        code, out, err = run(*args)
        assert code == 2 and "unknown option" in err and not out, (args, code, out, err)
    code, out, _ = run("--no-duplicate")
    assert code == 0 and "[-c][azog][--no-duplicate]" in out, out
    code, _, err = run("nonsense")
    assert code == 2 and "unknown command" in err, (code, err)
    code, _, _ = run("brightness")
    assert code == 2
    for args in (("wallpaper", "rnadom"), ("theme",), ("theme", "set"), ("dnd",), ("screenshot", "window"),
                 ("wallpaper", "set", "/no/such/image.png")):
        code, out, _ = run(*args)
        assert code != 0 and not out, (args, code, out)
    # No link, no shell: a clear message rather than a Quickshell error.
    (home / ".config/quickshell/azog").unlink()
    code, _, err = run("setup")
    assert code == 1 and "install.sh" in err, (code, err)
print("PASS: azog command maps to Quickshell calls, rejects unknown commands, explains a missing link")
