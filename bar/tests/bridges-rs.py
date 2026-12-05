#!/usr/bin/env python3
"""Equivalence tests: the Rust bridges must behave like the Python scripts they replace.

Run: python3 bar/tests/bridges-rs.py   (build first: sh scripts/build-bridges.sh)
Set ISLA_BRIDGES_BIN to test a binary somewhere else.
"""
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
PALETTE = REPO / "bar/services/artwork_palette.py"
WALLPAPER = REPO / "bar/scripts/theme-wallpaper.py"
STORAGE = REPO / "bar/scripts/isla-device-storage"
BINARY = Path(os.environ.get(
    "ISLA_BRIDGES_BIN",
    Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "azog/bridges-build/release/isla-bridges"))


def close(a, b):
    """Equal, with floats allowed to differ in the last digits."""
    if isinstance(a, float) or isinstance(b, float):
        return abs(a - b) < 1e-4
    if isinstance(a, dict) and isinstance(b, dict):
        return a.keys() == b.keys() and all(close(a[k], b[k]) for k in a)
    if isinstance(a, list) and isinstance(b, list):
        return len(a) == len(b) and all(close(x, y) for x, y in zip(a, b))
    return a == b


@unittest.skipUnless(BINARY.is_file(), "isla-bridges is not built")
class Bridges(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="bridges-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.bin = self.tmp / "bin"
        self.bin.mkdir()
        self.env = dict(os.environ, PATH=f"{self.bin}:{os.environ['PATH']}")

    def stub(self, name, body):
        path = self.bin / name
        path.write_text(body)
        path.chmod(path.stat().st_mode | stat.S_IXUSR)

    def pair(self, python, rust, **kwargs):
        env = kwargs.pop("env", self.env)
        a = subprocess.run(python, capture_output=True, text=True, env=env, **kwargs)
        b = subprocess.run([str(BINARY), *rust], capture_output=True, text=True, env=env, **kwargs)
        return a, b

    def image(self, name, *magick_args):
        path = self.tmp / name
        subprocess.run(["magick", *magick_args, str(path)], check=True)
        return path

    # ---- artwork palette ------------------------------------------------
    def palette(self, source, which):
        cache = self.tmp / f"cache-{which}"
        env = dict(self.env, XDG_CACHE_HOME=str(cache))
        if which == "py":
            run = subprocess.run(["python3", str(PALETTE), source], capture_output=True, text=True, env=env)
        else:
            run = subprocess.run([str(BINARY), "artwork-palette", source], capture_output=True, text=True, env=env)
        self.assertEqual(run.returncode, 0, run.stderr)
        return json.loads(run.stdout), cache

    def test_palette_matches_python(self):
        sources = [
            str(self.image("gradient.png", "-size", "300x300", "gradient:red-blue")),
            str(self.image("gray.png", "-size", "100x100", "xc:#808080")),
            str(self.image("photo.jpg", "-size", "200x120", "plasma:fractal", "-seed", "7")),
            str(self.image("alpha.png", "-size", "80x80", "xc:none", "-fill", "#22aa44", "-draw", "circle 40,40 40,10")),
            str(self.image("art.webp", "-size", "90x90", "gradient:#ffcc00-#003366")),
        ]
        folder = self.tmp / "My Art"
        folder.mkdir()
        shutil.copy(sources[0], folder / "cover one.png")
        sources.append((folder / "cover one.png").as_uri())            # file:// with %20
        sources += [str(self.tmp / "missing.png"), "ftp://example.com/x.png", ""]
        for source in sources:
            with self.subTest(source=source):
                python, _ = self.palette(source, "py")
                rust, _ = self.palette(source, "rs")
                self.assertEqual(rust, python)
        # second run is served from the cache and still agrees
        again, cache = self.palette(sources[0], "rs")
        self.assertRegex(again["color"], r"^#[0-9A-Fa-f]{6}$")
        self.assertEqual(len(list((cache / "isla/artwork-palettes").glob("*.json"))), 6)

    def test_palette_cache_is_shared_between_implementations(self):
        source = str(self.image("shared.png", "-size", "60x60", "gradient:blue-green"))
        env = dict(self.env, XDG_CACHE_HOME=str(self.tmp / "shared-cache"))
        first = subprocess.run(["python3", str(PALETTE), source], capture_output=True, text=True, env=env)
        (self.bin / "magick").write_text("#!/bin/sh\nexit 9\n")
        (self.bin / "magick").chmod(0o755)   # a cache hit must not decode again
        second = subprocess.run([str(BINARY), "artwork-palette", source], capture_output=True, text=True, env=env)
        self.assertEqual(json.loads(second.stdout), json.loads(first.stdout))

    def test_palette_downloads_over_http(self):
        import functools
        import http.server
        import threading
        self.image("remote.png", "-size", "50x50", "gradient:#ff0000-#00ff00")
        handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(self.tmp))
        handler.log_message = lambda *a, **k: None
        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        url = f"http://127.0.0.1:{server.server_port}/remote.png"
        python, _ = self.palette(url, "py")
        rust, _ = self.palette(url, "rs")
        self.assertIsNotNone(python["color"])
        self.assertEqual(rust, python)
        missing, _ = self.palette(url.replace("remote", "nope"), "rs")
        self.assertIsNone(missing["color"])

    # ---- theme wallpaper -------------------------------------------------
    def wallpaper_tree(self, label):
        root = self.tmp / f"walls-{label}"
        folder = root / "tokyo-night"
        folder.mkdir(parents=True)
        subprocess.run(["magick", "-size", "640x360", "gradient:#112233-#ffaa00", str(folder / "wallhaven-abc123.jpg")], check=True)
        return root

    def tree_state(self, root):
        state = {}
        for path in sorted(root.rglob("*")):
            relative = str(path.relative_to(root))
            if path.is_file() and path.suffix == ".json":
                state[relative] = json.loads(path.read_text())
            elif path.is_file():
                state[relative] = path.stat().st_size > 0
        text = json.dumps(state).replace(str(root), "ROOT")
        return json.loads(text)

    def test_download_of_an_existing_file_matches_python(self):
        args = ["--download", "tokyo-night", "abc123", "https://w.wallhaven.cc/full/ab/wallhaven-abc123.jpg"]
        results = []
        for label, command in (("py", ["python3", str(WALLPAPER)]), ("rs", [str(BINARY), "theme-wallpaper"])):
            root = self.wallpaper_tree(label)
            run = subprocess.run([*command, str(root), *args], capture_output=True, text=True, env=self.env)
            self.assertEqual(run.returncode, 0, run.stderr)
            results.append((run.stdout.replace(str(root), "ROOT"), self.tree_state(root)))
        self.assertTrue(close(results[1][1], results[0][1]), results)
        self.assertEqual(json.loads(results[1][0]), json.loads(results[0][0]))
        self.assertIn("thumb", next(iter(results[1][1]["index.json"].values())))

    def test_download_through_curl_reports_progress_and_resumes_like_python(self):
        image = self.image("catalog.png", "-size", "320x180", "gradient:#00aa88-#220044")
        self.stub("curl", f"""#!/bin/sh
out=''
while [ $# -gt 0 ]; do [ "$1" = --output ] && out=$2; shift; done
printf 'HTTP/2 200\\r\\ncontent-length: %s\\r\\n\\r\\n' "$(wc -c < '{image}')"
sleep 0.5
cp '{image}' "$out"
""")
        outputs = []
        for label, command in (("py", ["python3", str(WALLPAPER)]), ("rs", [str(BINARY), "theme-wallpaper"])):
            root = self.tmp / f"net-{label}"
            run = subprocess.run([*command, str(root), "--download", "nord", "item_9", "https://example.com/a.png"],
                                 capture_output=True, text=True, env=self.env)
            self.assertEqual(run.returncode, 0, run.stderr)
            lines = [json.loads(line) for line in run.stdout.splitlines()]
            self.assertEqual(lines[-1]["status"], "ready")
            self.assertTrue(any(line["status"] == "downloading" and line["total"] > 0 for line in lines), lines)
            outputs.append((lines[-1], self.tree_state(root)))
        self.assertEqual(outputs[1][0], outputs[0][0])
        self.assertTrue(close(outputs[1][1], outputs[0][1]), outputs)

    def test_invalid_entries_and_missing_root_match_python(self):
        for args in (["--download", "Bad Theme", "x", "https://a.b/c.jpg"],
                     ["--download", "ok", "x", "http://a.b/c.jpg"],
                     ["--download", "ok", "x", "https://user@a.b/c.jpg"]):
            root = self.tmp / "invalid"
            python, rust = self.pair(["python3", str(WALLPAPER), str(root), *args], ["theme-wallpaper", str(root), *args])
            self.assertEqual((rust.returncode, rust.stdout), (python.returncode, python.stdout), args)
            self.assertEqual(python.returncode, 1)
        missing = self.tmp / "absent"
        python, rust = self.pair(["python3", str(WALLPAPER), str(missing)], ["theme-wallpaper", str(missing)])
        self.assertEqual((rust.returncode, rust.stdout), (python.returncode, python.stdout))
        self.assertFalse(missing.exists())

    def test_prune_drops_entries_whose_files_vanished(self):
        results = []
        for label, command in (("py", ["python3", str(WALLPAPER)]), ("rs", [str(BINARY), "theme-wallpaper"])):
            root = self.wallpaper_tree(label)
            (root / "index.json").write_text(json.dumps({
                "tokyo-night/abc123": {"theme": "tokyo-night", "id": "abc123", "color": {"hue": 1, "sat": 1, "val": 1},
                                       "path": str(root / "tokyo-night/wallhaven-abc123.jpg")},
                "tokyo-night/gone": {"theme": "tokyo-night", "id": "gone", "path": str(root / "gone.jpg")}}))
            run = subprocess.run([*command, str(root)], capture_output=True, text=True, env=self.env)
            self.assertEqual(run.returncode, 0, run.stderr)
            results.append(self.tree_state(root))
        self.assertTrue(close(results[1], results[0]), results)
        self.assertEqual(list(results[1]["index.json"]), ["tokyo-night/abc123"])

    def test_local_index_matches_python(self):
        names = []
        for number, spec in enumerate(["gradient:red-blue", "xc:#336699", "plasma:fractal", "gradient:#fff-#000"]):
            names.append(str(self.image(f"local{number}.png", "-size", "200x150", spec)))
        names.append(str(self.tmp / "not-there.png"))
        payload = json.dumps(names) + "\n"
        outputs = []
        for label, command in (("py", ["python3", str(WALLPAPER)]), ("rs", [str(BINARY), "theme-wallpaper"])):
            root = self.tmp / f"local-{label}"
            for round_number in range(2):          # second pass exercises the stamp cache
                run = subprocess.run([*command, str(root), "--local-index"], input=payload, capture_output=True,
                                     text=True, env=self.env)
                self.assertEqual(run.returncode, 0, run.stderr)
            outputs.append((json.loads(run.stdout), json.loads((root / ".colors-v2.json").read_text())))
        self.assertTrue(close(outputs[1][0], outputs[0][0]), outputs)
        self.assertEqual(outputs[1][1].keys(), outputs[0][1].keys())
        for name in outputs[0][1]:
            self.assertEqual(outputs[1][1][name]["stamp"], outputs[0][1][name]["stamp"])
        self.assertIsNone(outputs[1][0][names[-1]])
        self.assertEqual(oct((self.tmp / "local-rs/.colors-v2.json").stat().st_mode & 0o777), "0o600")

    # ---- device storage --------------------------------------------------
    def test_device_storage_matches_python_stream(self):
        blocks = {
            "block_devices/sdb1": "  Device: '/dev/sdb1'\n  Drive: '/org/freedesktop/UDisks2/drives/USB_DISK'\n  IdLabel: 'Caf\\xe9 \\'Disk'\n  Size: 4096\n  MountPoints: ['/run/media/u/Caf\\040Disk', '/mnt/second']\n",
            "drives/USB_DISK": "  Device: '/dev/sdb'\n  Removable: true\n  ConnectionBus: 'usb'\n",
            "block_devices/sdc1": "  Device: '/dev/sdc1'\n  Drive: '/org/freedesktop/UDisks2/drives/NO_LABEL'\n  Size: 99\n  MountPoints: ['/run/media/u/x']\n",
            "drives/NO_LABEL": "  Device: '/dev/sdc'\n  Removable: true\n  ConnectionBus: 'USB'\n",
            "block_devices/nvme0n1p1": "  Device: '/dev/nvme0n1p1'\n  Drive: '/org/freedesktop/UDisks2/drives/NVME'\n  MountPoints: ['/home']\n",
            "drives/NVME": "  Removable: false\n  ConnectionBus: 'pci'\n",
        }
        cases = "\n".join(f"    {obj}) cat <<'EOF'\n{text}EOF\n    ;;" for obj, text in blocks.items())
        self.stub("udisksctl", f"""#!/bin/sh
if [ "$1" = monitor ]; then
cat <<'EOF'
Monitoring the udisks daemon. Press Ctrl+C to exit.
Added /org/freedesktop/UDisks2/block_devices/sdb1
/org/freedesktop/UDisks2/block_devices/sdb1: org.freedesktop.DBus.Properties.PropertiesChanged
Added /org/freedesktop/UDisks2/block_devices/sdc1
Added /org/freedesktop/UDisks2/block_devices/nvme0n1p1
Added /org/freedesktop/UDisks2/block_devices/vanished
Removed /org/freedesktop/UDisks2/block_devices/sdb1
Removed /org/freedesktop/UDisks2/block_devices/sdb1
Removed /org/freedesktop/UDisks2/block_devices/sdc1/
EOF
exit 0
fi
case "$3" in
{cases}
    *) exit 1 ;;
esac
""")
        python, rust = self.pair(["python3", str(STORAGE)], ["device-storage"], timeout=20)
        self.assertEqual(python.returncode, 0, python.stderr)
        self.assertEqual(rust.returncode, 0, rust.stderr)
        mounted = [json.loads(line) for line in python.stdout.splitlines()]
        self.assertEqual([e["event"] for e in mounted], ["mounted", "mounted", "removed", "removed"])
        self.assertEqual([json.loads(line) for line in rust.stdout.splitlines()], mounted)

    def test_device_storage_without_udisksctl_reports_the_same_error(self):
        env = dict(self.env, PATH=str(self.bin))   # no udisksctl; python3 is reached by absolute path
        python, rust = self.pair([sys.executable, str(STORAGE)], ["device-storage"], env=env)
        self.assertEqual(rust.returncode, python.returncode)
        self.assertEqual(json.loads(rust.stdout), json.loads(python.stdout))
        self.assertEqual(json.loads(python.stdout)["event"], "error")

    def test_device_storage_exits_when_asked_to_stop(self):
        self.stub("udisksctl", "#!/bin/sh\n[ \"$1\" = monitor ] && exec sleep 60\n")
        process = subprocess.Popen([str(BINARY), "device-storage"], stdout=subprocess.PIPE, env=self.env)
        import time
        time.sleep(0.5)
        process.terminate()
        self.assertEqual(process.wait(timeout=5), 0)
        leftovers = subprocess.run(["pgrep", "-f", "sleep 60"], capture_output=True, text=True).stdout.split()
        time.sleep(0.3)
        self.assertEqual(subprocess.run(["pgrep", "-f", f"^sleep 60"], capture_output=True).returncode, 1, leftovers)


if __name__ == "__main__":
    unittest.main()
