#!/usr/bin/env python3
"""Azog Files as a desktop service. One process, two bus names:

  org.freedesktop.FileManager1                   ShowFolders / ShowItems / ShowItemProperties
  org.freedesktop.impl.portal.desktop.azog       FileChooser backend (OpenFile, SaveFile, SaveFiles)

FileManager1 hands the paths to scripts/isla-files. The FileChooser backend starts
files-chooser.qml (one process per request), waits for its JSON result and answers the portal.
Needs dbus-python and PyGObject. Idle after 5 min without requests -> exits (bus activation restarts it).
"""
import json, os, shutil, subprocess, sys, tempfile
from urllib.parse import unquote, urlparse

import dbus, dbus.mainloop.glib, dbus.service
from gi.repository import GLib

HERE = os.path.dirname(os.path.abspath(__file__))
BAR = os.path.dirname(HERE)
OPEN_SCRIPT = os.path.join(BAR, "scripts", "azog-files")
CHOOSER_QML = os.path.join(BAR, "files-chooser.qml")
IDLE_SECONDS = 300

FM_NAME, FM_PATH, FM_IFACE = "org.freedesktop.FileManager1", "/org/freedesktop/FileManager1", "org.freedesktop.FileManager1"
PORTAL_NAME, PORTAL_PATH = "org.freedesktop.impl.portal.desktop.azog", "/org/freedesktop/portal/desktop"
FC_IFACE, REQ_IFACE = "org.freedesktop.impl.portal.FileChooser", "org.freedesktop.impl.portal.Request"

_idle = None
def touch():
    global _idle
    if _idle: GLib.source_remove(_idle)
    _idle = GLib.timeout_add_seconds(IDLE_SECONDS, lambda: (loop.quit(), False)[1])

def uri_path(uri):
    u = urlparse(str(uri))
    return unquote(u.path) if u.scheme == "file" else ""

def open_path(path):
    if path: subprocess.Popen([OPEN_SCRIPT, path], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)

def text_of(value):
    """A portal 'ay' path (bytes, ByteArray or list of ints) as str, without the trailing NUL."""
    raw = bytes(value) if isinstance(value, (bytes, str)) and not isinstance(value, str) else bytes(bytearray(int(b) for b in value))
    return raw.split(b"\0")[0].decode(errors="replace")

class FileManager(dbus.service.Object):
    @dbus.service.method(FM_IFACE, in_signature="ass")
    def ShowFolders(self, uris, startup_id):
        touch()
        for u in uris: open_path(uri_path(u))
    @dbus.service.method(FM_IFACE, in_signature="ass")
    def ShowItems(self, uris, startup_id):
        touch()
        for u in uris: open_path(uri_path(u))   # isla-files opens the parent and selects a file
    @dbus.service.method(FM_IFACE, in_signature="ass")
    def ShowItemProperties(self, uris, startup_id):
        touch()
        for u in uris: open_path(uri_path(u))

class Request(dbus.service.Object):
    """The portal's Request object: Close() cancels the chooser process."""
    def __init__(self, bus, handle, proc):
        super().__init__(bus, handle)
        self.proc = proc
    @dbus.service.method(REQ_IFACE)
    def Close(self):
        if self.proc.poll() is None: self.proc.terminate()

class FileChooser(dbus.service.Object):
    def __init__(self, bus):
        super().__init__(bus, PORTAL_PATH)
        self.bus = bus

    def _run(self, mode, handle, title, options, ok, fail):
        touch()
        folder, name = "", ""
        raw = options.get("current_folder")
        if raw: folder = text_of(raw)
        cur = options.get("current_file")
        if cur:
            f = text_of(cur)
            folder, name = os.path.dirname(f) or folder, os.path.basename(f)
        name = str(options.get("current_name", name))
        if mode == "files":
            mode = "save"
        cfg = {"mode": mode, "multiple": bool(options.get("multiple", False)), "directory": bool(options.get("directory", False)),
               "folder": folder if os.path.isdir(folder) else "", "name": name, "label": str(options.get("accept_label", "")).replace("_", "")}
        out_dir = tempfile.mkdtemp(prefix="azog-chooser-")
        cfg["out"] = os.path.join(out_dir, "result.json")
        env = dict(os.environ, AZOG_CHOOSER=json.dumps(cfg))
        # Bus activation starts us without the plugin path that `azog` exports; the QML needs Wpscan.
        plugins = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "azog", "qml")
        if os.path.isdir(os.path.join(plugins, "Wpscan")):
            env["QML_IMPORT_PATH"] = ":".join(filter(None, [plugins, os.environ.get("QML_IMPORT_PATH")]))
        try:
            proc = subprocess.Popen(["qs", "-p", CHOOSER_QML],
                                    env=env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except OSError:
            shutil.rmtree(out_dir, ignore_errors=True)
            ok(dbus.UInt32(2), {})
            return
        req = Request(self.bus, handle, proc)

        def done(pid, status):
            touch()
            req.remove_from_connection()
            paths = []
            try:
                with open(cfg["out"]) as fh: paths = json.load(fh).get("paths", [])
            except (OSError, ValueError): pass
            shutil.rmtree(out_dir, ignore_errors=True)
            if not paths:
                ok(dbus.UInt32(1), {})          # cancelled
                return
            ok(dbus.UInt32(0), {"uris": dbus.Array([dbus.String("file://" + p) for p in paths], signature="s")})
        GLib.child_watch_add(proc.pid, done)

    @dbus.service.method(FC_IFACE, in_signature="osssa{sv}", out_signature="ua{sv}", async_callbacks=("ok", "fail"))
    def OpenFile(self, handle, app_id, parent_window, title, options, ok, fail):
        self._run("open", handle, title, options, ok, fail)
    @dbus.service.method(FC_IFACE, in_signature="osssa{sv}", out_signature="ua{sv}", async_callbacks=("ok", "fail"))
    def SaveFile(self, handle, app_id, parent_window, title, options, ok, fail):
        self._run("save", handle, title, options, ok, fail)
    @dbus.service.method(FC_IFACE, in_signature="osssa{sv}", out_signature="ua{sv}", async_callbacks=("ok", "fail"))
    def SaveFiles(self, handle, app_id, parent_window, title, options, ok, fail):
        # Several files into one folder: the chooser picks the folder (directory mode); uris = folder + each name.
        options = dict(options); options["directory"] = True
        names = [text_of(n) for n in options.get("files", [])]
        def expand(code, res):
            if code == 0 and res.get("uris"):
                base = str(res["uris"][0]).rstrip("/")
                res = {"uris": dbus.Array([dbus.String(base + "/" + n) for n in names] or [dbus.String(base)], signature="s")}
            ok(code, res)
        self._run("open", handle, title, options, expand, fail)

if __name__ == "__main__":
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    names = [dbus.service.BusName(FM_NAME, bus, do_not_queue=True), dbus.service.BusName(PORTAL_NAME, bus, do_not_queue=True)]
    FileManager(bus, FM_PATH)
    FileChooser(bus)
    loop = GLib.MainLoop()
    touch()
    loop.run()
