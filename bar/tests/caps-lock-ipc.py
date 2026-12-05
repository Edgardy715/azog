#!/usr/bin/env python3
"""Exercise Caps Lock against an isolated socket with Hyprland's request protocol."""
import json
import os
from pathlib import Path
import socket
import socketserver
import subprocess
import tempfile
import threading

ROOT = Path(__file__).resolve().parents[2]
requests = []
closed_incomplete = threading.Event()


class Devices(socketserver.BaseRequestHandler):
    def handle(self):
        command = self.request.recv(256)
        if command != b"j/devices":
            self.request.sendall(b"[]")
            return

        requests.append(command)
        index = len(requests)
        if index == 2:
            self.request.sendall(b'{"keyboards":')
            self.request.settimeout(1.7)
            try:
                if self.request.recv(1) == b"":
                    closed_incomplete.set()
            except (OSError, TimeoutError):
                pass
            return

        locked = index == 1
        self.request.sendall(json.dumps({"keyboards": [
            {"main": False, "capsLock": not locked},
            {"main": True, "capsLock": locked},
        ]}).encode())


with tempfile.TemporaryDirectory(prefix="azog-caps-") as tmp:
    base = Path(tmp)
    instance = base / "hypr/test"
    instance.mkdir(parents=True, mode=0o700)
    env = dict(os.environ, HOME=tmp, XDG_RUNTIME_DIR=tmp, XDG_CONFIG_HOME=tmp,
               XDG_STATE_HOME=tmp, XDG_CACHE_HOME=tmp, ISLA_CONFIG=str(base / "missing.json"),
               PIPEWIRE_RUNTIME_DIR=tmp, PULSE_SERVER=f"unix:{tmp}/pulse/native",
               HYPRLAND_INSTANCE_SIGNATURE="test", AZOG_CAPS_IPC_TEST="1", QT_QPA_PLATFORM="offscreen",
               QT_QPA_PLATFORMTHEME="basic", QT_QUICK_CONTROLS_STYLE="Basic")
    for key in ("WAYLAND_DISPLAY", "DISPLAY", "DBUS_SESSION_BUS_ADDRESS"):
        env.pop(key, None)
    with socketserver.UnixStreamServer(str(instance / ".socket.sock"), Devices) as server, \
            socket.socket(socket.AF_UNIX) as events:
        events.bind(str(instance / ".socket2.sock"))
        events.listen()
        serving = threading.Thread(target=server.serve_forever, daemon=True)
        serving.start()
        try:
            result = subprocess.run(
                ["quickshell", "-p", str(ROOT / "bar/desktop-status-capslock-regression.qml")],
                cwd=ROOT, env=env, timeout=20, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
            )
        finally:
            server.shutdown()
            serving.join()
        print(result.stdout, end="")
        assert result.returncode == 0, result.returncode
        assert len(requests) >= 3, requests
        assert closed_incomplete.is_set(), "the shell kept the incomplete connection open"
