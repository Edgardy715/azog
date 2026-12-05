#!/usr/bin/env python3
"""Recover from corrupt and stalled helpers using disposable offscreen processes."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[2]
failed = False
for mode, delay in (("json", 2800), ("null", 2800), ("shape", 2800), ("nested", 2800), ("stall", 6500), ("always", 7800)):
    with tempfile.TemporaryDirectory(prefix="isla-protocol-") as tmp:
        base = Path(tmp)
        helper = base / "helper.py"
        helper.write_text('''import json, pathlib, sys, time
state = pathlib.Path(__file__).with_suffix('.started')
first = MODE == 'always' or not state.exists()
state.touch()
for line in sys.stdin:
    req = json.loads(line)
    if first:
        mode = MODE
        if mode == 'stall': time.sleep(60)
        else: print({'json': '{broken', 'always': '{broken', 'null': 'null', 'shape': '{"op":"sample"}', 'nested': '{"op":"sample","cpu":{},"net":{},"disk":{},"gpus":[null]}'}[mode], flush=True)
    else:
        print(json.dumps(dict(op='sample', seq=req['seq'], cpu=dict(total=1), mem=dict(used=1,total=2), net=dict(rx=0,tx=0), disk=dict(read=0,write=0), procs=[],gpus=[])), flush=True)
'''.replace("MODE", repr(mode)))
        fixture = base / "main.qml"
        fixture.write_text('''import QtQuick
import Quickshell
import IMPORT
ShellRoot {
    PerfSampler { id: sampler; active: true; interval: 50; helperBinary: "/nonexistent"; helperPath: HELPER }
    Timer { interval: DELAY; running: true; onTriggered: {
        const ok = "MODE" === "always"
            ? sampler.samples === 0 && sampler._restarts === 3 && sampler._seq === 4 && !sampler.inFlight
            : sampler.samples > 0 && sampler.latest !== null && sampler.error === "" && sampler.cpuHistory.length <= 60
        sampler.active = false
        console.log((ok ? "PASS: " : "FAIL: ") + "protocol MODE recovered samples=" + sampler.samples + " error=" + sampler.error)
    } }
    Timer { interval: END; running: true; onTriggered: {
        if (sampler.inFlight) console.log("FAIL: inactive request remains")
        Qt.quit()
    } }
}
'''.replace("IMPORT", json.dumps((root / "bar/components/perf").as_uri()))
            .replace("HELPER", json.dumps(str(helper))).replace("DELAY", str(delay))
            .replace("END", str(delay + 300)).replace("MODE", mode))
        result = subprocess.run([sys.executable, str(root / "bar/tests/activity-qml.py"), str(fixture)])
        failed |= result.returncode != 0
raise SystemExit(int(failed))
