#!/usr/bin/env python3
"""Parity tests: services/files-helper (Rust) against services/files_helper.py (Python).

Every scenario is built twice in separate temp roots (HOME/XDG redirected), run through the CLI of
each implementation and compared event by event (progress is reduced to its first and last event,
roots and pids are normalised) plus the resulting file tree. The Python is the specification.
Build first: cargo build --release in bar/services/files-helper.
"""
import hashlib
import json
import os
import re
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
import unittest
import urllib.parse
from pathlib import Path

SERVICES = Path(__file__).resolve().parents[1] / "services"
PY = SERVICES / "files_helper.py"
RS = SERVICES / "files-helper/target/release/azog-files-helper"
BASE_MTIME = 1_700_000_000


class Runner:
    def __init__(self, kind, root, shm, bindir=None):
        self.kind, self.root, self.shm = kind, root, shm
        self.bindir = bindir
        (root / "home").mkdir(parents=True, exist_ok=True)
        self.env = dict(os.environ, HOME=str(root / "home"), XDG_DATA_HOME=str(root / "home/.local/share"),
                        XDG_CACHE_HOME=str(root / "home/.cache"))
        if bindir:
            self.env["PATH"] = f"{bindir}:{self.env['PATH']}"
        self.counter = 0

    def cmd(self, op):
        return [sys.executable, str(PY), op] if self.kind == "py" else [str(RS), op]

    def p(self, rel):
        return self.root / rel

    # ---- fixtures (deterministic mtimes)
    def _stamp(self, path):
        self.counter += 1
        if not path.is_symlink():
            os.utime(path, ns=((BASE_MTIME + self.counter) * 10**9, (BASE_MTIME + self.counter) * 10**9))

    def file(self, rel, text="x", mode=None, base=None):
        path = (base or self.root) / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
        if mode is not None:
            path.chmod(mode)
        self._stamp(path)
        return path

    def dir(self, rel, base=None):
        path = (base or self.root) / rel
        path.mkdir(parents=True, exist_ok=True)
        return path

    def link(self, rel, target):
        path = self.root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        os.symlink(target, path)
        return path

    # ---- execution
    def run(self, op, req, raw=None, cancel_after_first=False):
        data = raw if raw is not None else json.dumps(req) + "\n"
        proc = subprocess.Popen(self.cmd(op), stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE, env=self.env, text=True)
        proc.stdin.write(data)
        proc.stdin.close()
        events = []
        for line in proc.stdout:
            events.append(json.loads(line))
            if cancel_after_first and len(events) == 1:
                proc.send_signal(signal.SIGTERM)
        rc = proc.wait(timeout=60)
        proc.stderr.read()
        return rc, events


def normalise(events, runner):
    text = json.dumps(events)
    for root, tag in ((runner.root, "<R>"), (runner.shm, "<S>")):
        text = text.replace(str(root), tag)
    text = re.sub(r"\.azog-\d+\.tmp", ".azog-PID.tmp", text)
    text = re.sub(r"\.[0-9a-f]{32}\.\d+\.tmp\.png", ".MD5.PID.tmp.png", text)
    text = re.sub(r"/thumbnails/(normal|large)/[0-9a-f]{32}\.png", r"/thumbnails/\1/MD5.png", text)
    events = json.loads(text)
    progress = [i for i, e in enumerate(events) if e["event"] == "progress"]
    keep = {progress[0], progress[-1]} if progress else set()
    return [e for i, e in enumerate(events) if e["event"] != "progress" or i in keep]


def snapshot(*roots):
    out = {}
    for root in roots:
        for dirpath, dirs, files in os.walk(root):
            for name in sorted(dirs + files):
                path = Path(dirpath) / name
                rel = re.sub(r"[0-9a-f]{32}", "MD5", str(path).replace(str(root), "<ROOT>"))
                st = path.lstat()
                mode = stat.S_IMODE(st.st_mode)
                if stat.S_ISLNK(st.st_mode):
                    out[rel] = ("link", os.readlink(path).replace(str(root), "<ROOT>"))
                elif stat.S_ISDIR(st.st_mode):
                    out[rel] = ("dir", mode)
                elif stat.S_ISREG(st.st_mode):
                    text = path.read_bytes() if st.st_size < 4096 else hashlib.md5(path.read_bytes()).hexdigest()
                    if path.name.endswith(".trashinfo"):
                        text = re.sub(rb"DeletionDate=.*", b"DeletionDate=X", text).replace(str(root).encode(), b"<ROOT>")
                    out[rel] = ("file", mode, st.st_size, st.st_mtime_ns, text)
                else:
                    out[rel] = ("special", stat.S_IFMT(st.st_mode))
    return out


class Parity(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not os.access(RS, os.X_OK):
            raise unittest.SkipTest(f"{RS} not built")

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.shm_tmp = tempfile.TemporaryDirectory(dir="/dev/shm")
        self.addCleanup(self.tmp.cleanup)
        self.addCleanup(self.shm_tmp.cleanup)
        # fake gio for trash across devices: reads GIO_MODE
        self.bin = Path(self.tmp.name) / "bin"
        self.bin.mkdir()
        gio = self.bin / "gio"
        gio.write_text('#!/bin/sh\ncase "$GIO_MODE" in\n ok) exit 0;;\n fail) echo "fake gio failure" >&2; exit 1;;\n'
                       ' hang) exec sleep 30;;\nesac\nexit 0\n')
        gio.chmod(0o755)

    def both(self, scenario, **kw):
        outs, snaps = {}, {}
        self.n = getattr(self, "n", 0) + 1
        for kind in ("py", "rs"):
            root = Path(self.tmp.name) / f"{self.n}-{kind}"
            shm = Path(self.shm_tmp.name) / f"{self.n}-{kind}"
            root.mkdir()
            shm.mkdir()
            runner = Runner(kind, root, shm, self.bin)
            result = scenario(runner)
            outs[kind] = [(rc, normalise(ev, runner)) for rc, ev in result]
            snaps[kind] = snapshot(root, shm)
        self.assertEqual(outs["rs"], outs["py"], json.dumps(outs, indent=1))
        self.assertEqual(snaps["rs"], snaps["py"])
        return outs["rs"]

    # ---- copy / move
    def test_copy_file(self):
        def s(r):
            r.file("src/a.txt", "hello")
            r.dir("dst")
            return [r.run("copy", {"sources": [str(r.p("src/a.txt"))], "dest": str(r.p("dst"))})]
        out = self.both(s)
        self.assertTrue(out[0][1][-1]["ok"])

    def test_copy_empty_file_and_modes(self):
        def s(r):
            r.file("src/empty", "")
            r.file("src/run.sh", "#!/bin/sh\n", mode=0o755)
            r.file("src/.hidden", "h", mode=0o600)
            r.dir("dst")
            return [r.run("copy", {"sources": [str(r.p("src/empty")), str(r.p("src/run.sh")), str(r.p("src/.hidden"))],
                                   "dest": str(r.p("dst"))})]
        self.both(s)

    def test_copy_tree_with_links_fifo_and_empty_dirs(self):
        def s(r):
            r.file("src/tree/sub/f.txt", "hello")
            r.file("src/tree/z.txt", "z")
            r.file("src/tree/A.txt", "a")
            r.dir("src/tree/empty")
            r.link("src/tree/sub/rel", "f.txt")
            r.link("src/tree/dangling", "/nonexistent/target")
            r.link("src/tree/abs", str(r.p("src/tree/z.txt")))
            os.mkfifo(r.p("src/tree/pipe"))
            r.dir("dst")
            return [r.run("copy", {"sources": [str(r.p("src/tree"))], "dest": str(r.p("dst"))})]
        out = self.both(s)
        self.assertIn("unsupported file type", json.dumps(out))

    def test_copy_policies(self):
        for policy in (None, "skip", "keepboth", "overwrite", "bogus"):
            with self.subTest(policy=policy):
                def s(r):
                    r.file("src/a.txt", "new")
                    r.file("src/d/in.txt", "new")
                    r.file("src/d/only-src.txt", "s")
                    r.file("dst/a.txt", "old")
                    r.file("dst/a (2).txt", "old2")
                    r.file("dst/d/in.txt", "old")
                    r.file("dst/d/only-dst.txt", "d")
                    req = {"sources": [str(r.p("src/a.txt")), str(r.p("src/d"))], "dest": str(r.p("dst"))}
                    if policy:
                        req["conflict"] = policy
                    return [r.run("copy", req)]
                self.both(s)

    def test_copy_overwrite_symlink_and_type_clash(self):
        def s(r):
            r.link("src/l", "target")
            r.file("src/f", "file")
            r.dir("src/d")
            r.file("dst/l", "was a file")
            r.dir("dst/f")
            r.file("dst/d", "was a file")
            return [r.run("copy", {"sources": [str(r.p("src/l")), str(r.p("src/f")), str(r.p("src/d"))],
                                   "dest": str(r.p("dst")), "conflict": "overwrite"})]
        self.both(s)

    def test_copy_into_same_folder_keeps_both(self):
        def s(r):
            r.file("src/a.txt", "a")
            r.file("src/d/x", "x")
            r.file("src/.bashrc", "b")
            return [r.run("copy", {"sources": [str(r.p("src/a.txt")), str(r.p("src/d")), str(r.p("src/.bashrc"))],
                                   "dest": str(r.p("src"))}),
                    r.run("copy", {"sources": [str(r.p("src/a.txt"))], "dest": str(r.p("src"))})]
        self.both(s)

    def test_copy_unreadable(self):
        def s(r):
            r.file("src/t/ok.txt", "ok")
            r.file("src/t/secret.txt", "no", mode=0)
            r.file("src/t/locked/in.txt", "no")
            r.p("src/t/locked").chmod(0)
            r.dir("dst")
            result = [r.run("copy", {"sources": [str(r.p("src/t"))], "dest": str(r.p("dst"))})]
            r.p("src/t/locked").chmod(0o755)
            r.p("src/t/secret.txt").chmod(0o600)
            return result
        out = self.both(s)
        self.assertFalse(out[0][1][-1]["ok"])

    def test_move_variants(self):
        def s(r):
            r.file("src/a.txt", "a")
            r.file("src/tree/sub/f.txt", "f")
            r.link("src/tree/l", "sub")
            r.file("src/c.txt", "new")
            r.file("dst/c.txt", "old")
            r.dir("dst")
            return [r.run("move", {"sources": [str(r.p("src/a.txt")), str(r.p("src/tree")), str(r.p("src/c.txt"))],
                                   "dest": str(r.p("dst"))}),
                    r.run("move", {"sources": [str(r.p("dst/a.txt"))], "dest": str(r.p("dst"))})]
        out = self.both(s)
        self.assertEqual(out[0][1][-1]["undo"]["op"], "moveback")

    def test_move_overwrite_and_merge(self):
        for policy in ("overwrite", "keepboth"):
            with self.subTest(policy=policy):
                def s(r):
                    r.file("src/a.txt", "new")
                    r.file("src/d/in.txt", "new")
                    r.file("src/d/new.txt", "n")
                    r.file("dst/a.txt", "old")
                    r.file("dst/d/in.txt", "old")
                    r.file("dst/d/keep.txt", "k")
                    return [r.run("move", {"sources": [str(r.p("src/a.txt")), str(r.p("src/d"))],
                                           "dest": str(r.p("dst")), "conflict": policy})]
                out = self.both(s)
                if policy == "overwrite":
                    self.assertIsNone(out[0][1][-1]["undo"])

    def test_move_then_moveback(self):
        def s(r):
            r.file("src/a.txt", "a")
            r.file("src/d/x.txt", "x")
            r.dir("dst")
            first = r.run("move", {"sources": [str(r.p("src/a.txt")), str(r.p("src/d"))], "dest": str(r.p("dst"))})
            undo = first[1][-1]["undo"]
            # undo is expressed with this runner's paths; run it for real
            return [first, r.run("moveback", {"pairs": undo["pairs"]}),
                    r.run("moveback", {"pairs": undo["pairs"]}),
                    r.run("moveback", {"pairs": [{"from": str(r.p("dst/none")), "to": str(r.p("src/deep/er/none"))}]})]
        self.both(s)

    def test_move_cross_device(self):
        def s(r):
            r.file("src/a.txt", "a")
            r.file("src/tree/sub/f.txt", "f" * 5000)
            r.link("src/tree/l", "sub")
            r.dir("src/tree/empty")
            r.file("src/c.txt", "new")
            dst = r.shm / "dst"
            dst.mkdir()
            (dst / "c.txt").write_text("old")
            first = r.run("move", {"sources": [str(r.p("src/a.txt")), str(r.p("src/tree")), str(r.p("src/c.txt"))],
                                   "dest": str(dst), "conflict": "overwrite"})
            return [first]
        out = self.both(s)
        self.assertTrue(out[0][1][-1]["ok"])

    def test_move_cross_device_then_undo(self):
        def s(r):
            r.file("src/a.txt", "a")
            r.file("src/tree/sub/f.txt", "f")
            dst = r.shm / "dst"
            dst.mkdir()
            first = r.run("move", {"sources": [str(r.p("src/a.txt")), str(r.p("src/tree"))], "dest": str(dst)})
            return [first, r.run("moveback", {"pairs": first[1][-1]["undo"]["pairs"]})]
        self.both(s)

    # ---- trash / restore
    def test_trash_and_restore(self):
        def s(r):
            r.file("w/a.txt", "a")
            r.file("w/d/x", "x")
            r.link("w/l", "a.txt")
            r.file("w2/a.txt", "other a")
            paths = [str(r.p("w/a.txt")), str(r.p("w/d")), str(r.p("w/l")), str(r.p("w2/a.txt")), str(r.p("w/missing"))]
            first = r.run("trash", {"paths": paths})
            entries = first[1][-1]["undo"]["entries"]
            r.file("w/a.txt", "occupied")
            second = r.run("restore", {"entries": entries + [{"trashed": str(r.p("home/.local/share/Trash/files/none")),
                                                              "original": str(r.p("w/none"))}]})
            again = r.run("trash", {"paths": [str(r.p("home/.local/share/Trash/files"))]})
            return [first, second, again]
        out = self.both(s)
        self.assertEqual(out[0][1][-1]["undo"]["op"], "restore")

    def test_trash_cross_device_with_fake_gio(self):
        for mode in ("ok", "fail"):
            with self.subTest(mode=mode):
                def s(r):
                    r.env["GIO_MODE"] = mode
                    r.file("f.txt", "x", base=r.shm)
                    return [r.run("trash", {"paths": [str(r.shm / "f.txt")]})]
                self.both(s)

    def test_cancel_trash_stalled_gio(self):
        def s(r):
            r.env["GIO_MODE"] = "hang"
            r.file("f.txt", "x", base=r.shm)
            t = time.monotonic()
            result = r.run("trash", {"paths": [str(r.shm / "f.txt")]}, cancel_after_first=True)
            self.assertLess(time.monotonic() - t, 5, r.kind)
            return [result]
        out = self.both(s)
        self.assertTrue(out[0][1][-1]["cancelled"])

    # ---- rename / mkdir / conflicts / validation
    def test_rename_cases(self):
        def s(r):
            r.file("w/a.txt", "a")
            r.file("w/b.txt", "b")
            w = lambda n: str(r.p("w/" + n))
            return [r.run("rename", {"path": w("a.txt"), "name": "c.txt"}),
                    r.run("rename", {"path": w("c.txt"), "name": "c.txt"}),
                    r.run("rename", {"path": w("c.txt"), "name": "b.txt"}),
                    r.run("rename", {"path": w("zzz"), "name": "q"}),
                    r.run("rename", {"path": w("b.txt"), "name": "x/y"}),
                    r.run("rename", {"path": w("b.txt"), "name": ".."}),
                    r.run("rename", {"path": "rel", "name": "q"}),
                    r.run("rename", {"path": w("b.txt")})]
        self.both(s)

    def test_mkdir_cases(self):
        def s(r):
            r.dir("w")
            w = str(r.p("w"))
            return [r.run("mkdir", {"parent": w, "name": "new"}), r.run("mkdir", {"parent": w, "name": "new"}),
                    r.run("mkdir", {"parent": w + "/missing", "name": "n"}), r.run("mkdir", {"parent": w, "name": "a/b"}),
                    r.run("mkdir", {"parent": "rel", "name": "n"}), r.run("mkdir", {"parent": w, "name": ""})]
        self.both(s)

    def test_conflicts(self):
        def s(r):
            r.file("src/a.txt", "a")
            r.file("src/b.txt", "b")
            r.file("dst/a.txt", "a")
            r.link("dst/b.txt", "nowhere")
            d, a, b = str(r.p("dst")), str(r.p("src/a.txt")), str(r.p("src/b.txt"))
            return [r.run("conflicts", {"sources": [a, b, a], "dest": d}),
                    r.run("conflicts", {"sources": [str(r.p("dst/a.txt"))], "dest": d}),
                    r.run("conflicts", {"sources": [], "dest": d}),
                    r.run("conflicts", {"sources": ["rel"], "dest": d}),
                    r.run("conflicts", {"sources": "x", "dest": d}),
                    r.run("conflicts", {"sources": [a]}),
                    r.run("conflicts", {"sources": [7], "dest": d})]
        self.both(s)

    def test_validation_errors(self):
        def s(r):
            r.file("src/a.txt", "a")
            r.file("src/d/x", "x")
            r.dir("dst")
            a, d, dst = str(r.p("src/a.txt")), str(r.p("src/d")), str(r.p("dst"))
            res = []
            for op in ("copy", "move"):
                res += [r.run(op, {}), r.run(op, {"sources": []}), r.run(op, {"sources": ["rel"], "dest": dst}),
                        r.run(op, {"sources": [a], "dest": "rel"}), r.run(op, {"sources": [a], "dest": a}),
                        r.run(op, {"sources": [str(r.p("src/zz"))], "dest": dst}),
                        r.run(op, {"sources": [d], "dest": d}),
                        r.run(op, {"sources": ["/"], "dest": dst}), r.run(op, {"sources": [a + "/.."], "dest": dst}),
                        r.run(op, {"sources": [3], "dest": dst})]
            r.dir("src/d/inner")
            res.append(r.run("copy", {"sources": [d], "dest": str(r.p("src/d/inner"))}))
            res += [r.run("moveback", {}), r.run("moveback", {"pairs": [1]}), r.run("moveback", {"pairs": [{"from": "x"}]}),
                    r.run("trash", {}), r.run("trash", {"paths": []}), r.run("trash", {"paths": ["rel"]}),
                    r.run("restore", {"entries": []}), r.run("restore", {"entries": ["x"]}),
                    r.run("restore", {"entries": [{"trashed": "/a"}]})]
            return res
        self.both(s)

    def test_cli_protocol_errors(self):
        def s(r):
            return [r.run("nope", {}), r.run("copy", None, raw=""), r.run("copy", None, raw="not json\n"),
                    r.run("copy", None, raw="[1,2]\n"), r.run("copy", None, raw='{"a":1} x\n')]
        out = self.both(s)
        self.assertEqual([rc for rc, _ in out], [2, 2, 2, 2, 2])

    def test_thumb(self):
        def s(r):
            r.file("v/not-a-video.mp4", "plain text")
            p = r.p("v/not-a-video.mp4")
            uri = "file://" + urllib.parse.quote(str(p), safe="/!$&'()*+,;=:@~")
            digest = hashlib.md5(uri.encode()).hexdigest()
            cached = r.p("home/.cache/thumbnails/normal") / f"{digest}.png"
            res = [r.run("thumb", {"path": str(p)}), r.run("thumb", {"path": str(r.p("v/missing")), "size": 64}),
                   r.run("thumb", {"path": "rel"}), r.run("thumb", {"path": str(p), "size": "x"})]
            cached.parent.mkdir(parents=True, exist_ok=True)
            cached.write_bytes(b"png")
            os.utime(cached, (BASE_MTIME * 2, BASE_MTIME * 2))
            res += [r.run("thumb", {"path": str(p)}), r.run("thumb", {"path": str(p), "size": 128.9})]
            self.assertEqual(res[-2][1][-1]["result"], str(cached), r.kind)  # md5 of the URI is right
            self.assertEqual(res[-1][1][-1]["result"], str(cached), r.kind)
            return res
        self.both(s)

    # ---- cancellation
    def _big(self, r, size_mib=384):
        r.dir("src")
        with open(r.p("src/big.bin"), "wb") as fp:
            block = os.urandom(1 << 20)
            for _ in range(size_mib):
                fp.write(block)
        r.dir("dst")

    def test_cancel_copy_leaves_no_partial(self):
        # the interrupt lands at a different byte per implementation, so compare outcomes only
        for policy in ("keepboth", "overwrite"):
            with self.subTest(policy=policy):
                for kind in ("py", "rs"):
                    root = Path(self.tmp.name) / f"cancel-{policy}-{kind}"
                    root.mkdir()
                    r = Runner(kind, root, root, self.bin)
                    self._big(r)
                    if policy == "overwrite":
                        r.file("dst/big.bin", "ORIGINAL")
                    rc, events = r.run("copy", {"sources": [str(r.p("src/big.bin"))], "dest": str(r.p("dst")),
                                                "conflict": policy}, cancel_after_first=True)
                    done = events[-1]
                    self.assertEqual(rc, 0, kind)
                    self.assertTrue(done["cancelled"], (kind, done))
                    self.assertFalse(done["ok"], kind)
                    left = sorted(p.name for p in r.p("dst").iterdir())
                    self.assertEqual(left, ["big.bin"] if policy == "overwrite" else [], (kind, left))
                    if policy == "overwrite":
                        self.assertEqual(r.p("dst/big.bin").read_text(), "ORIGINAL")
                    shutil.rmtree(root)

    def test_cancel_cross_device_move_removes_new_partial_tree(self):
        for kind in ("py", "rs"):
            root = Path(self.tmp.name) / f"cmove-{kind}"
            shm = Path(self.shm_tmp.name) / f"cmove-{kind}"
            root.mkdir()
            shm.mkdir()
            r = Runner(kind, root, shm, self.bin)
            self._big(r, 256)
            r.dir("src/tree")
            os.rename(r.p("src/big.bin"), r.p("src/tree/big.bin"))
            rc, events = r.run("move", {"sources": [str(r.p("src/tree"))], "dest": str(shm)}, cancel_after_first=True)
            done = events[-1]
            self.assertTrue(done["cancelled"], (kind, done))
            self.assertEqual(list(shm.iterdir()), [], kind)
            self.assertTrue(r.p("src/tree/big.bin").exists(), kind)
            shutil.rmtree(root)
            shutil.rmtree(shm)


if __name__ == "__main__":
    unittest.main(verbosity=1)
