#!/usr/bin/env python3
"""Private PipeWire/Pulse/WirePlumber policy checks and snapshot benchmark.

Never uses host audio: temporary runtime, config/state/cache, private session bus,
and WirePlumber policy profile (no hardware monitors). Requires local audio CLIs.
"""

import argparse
import json
import os
import select
import statistics
import subprocess
import sys
import tempfile
import time
import types
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def check_bridge(env, d, pactl):
    bindir = Path(d) / "bin"
    bindir.mkdir()
    calls = Path(d) / "calls"
    wrapper = bindir / "pactl"
    wrapper.write_text(
        "#!/usr/bin/python\nimport os,sys\nwith open("
        + repr(str(calls))
        + ',"a") as f:f.write(" ".join(sys.argv[1:])+"\\n")\nos.execv("/usr/bin/pactl",["pactl",*sys.argv[1:]])\n'
    )
    wrapper.chmod(0o755)
    bridge = subprocess.Popen(
        [sys.executable, str(ROOT / "bar/services/audio_bridge.py")],
        env={**env, "PATH": str(bindir) + ":" + env["PATH"]},
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    buffer = b""

    def message():
        nonlocal buffer
        deadline = time.monotonic() + 5
        while b"\n" not in buffer:
            ready, _, _ = select.select(
                [bridge.stdout], [], [], max(0, deadline - time.monotonic())
            )
            assert ready, "bridge message timeout"
            data = os.read(bridge.stdout.fileno(), 65536)
            assert data, "bridge stdout closed"
            buffer += data
        line, buffer = buffer.split(b"\n", 1)
        return json.loads(line)

    def snapshot():
        while True:
            msg = message()
            assert msg["type"] != "error", msg
            if msg["type"] == "snapshot":
                return msg

    def counts():
        lines = calls.read_text().splitlines()
        return lines.count("-f json list"), lines.count("-f json info")

    try:
        snapshot()
        time.sleep(0.1)
        pactl("set-sink-volume", "azog_two", "54%")
        snapshot()
        print("COLD volume query counts", counts())
        before = counts()
        pactl("set-sink-volume", "azog_two", "55%")
        state = snapshot()
        assert counts() == (before[0] + 1, before[1]), (before, counts())
        assert (
            next(row for row in state["outputs"] if row["name"] == "azog_two")["volume"]
            == 0.55
        )
        print("PASS warm external volume updates with list only", counts())
        before = counts()
        pactl("set-default-sink", "azog_one")
        pactl("set-sink-volume", "azog_two", "56%")
        state = snapshot()
        assert state["defaultOutput"] == "azog_one", state["defaultOutput"]
        assert (
            next(row for row in state["outputs"] if row["name"] == "azog_two")["volume"]
            == 0.56
        )
        assert counts() == (before[0] + 1, before[1] + 1), (before, counts())
        print("PASS external default change invalidates info", counts())
        module = pactl(
            "load-module", "module-null-sink", "sink_name=azog_three"
        ).strip()
        state = snapshot()
        assert any(row["name"] == "azog_three" for row in state["outputs"])
        pactl("unload-module", module)
        state = snapshot()
        assert all(row["name"] != "azog_three" for row in state["outputs"])
        print("PASS topology create/remove remains fresh", counts())
        playback = subprocess.Popen(
            [
                "pacat",
                "--playback",
                "--raw",
                "--device=azog_one",
                "--property=application.name=AzogPrivateCheck",
            ],
            env=env,
            stdin=subprocess.PIPE,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
        )
        try:
            playback.stdin.write(bytes(3840))
            playback.stdin.flush()
            state = snapshot()
            stream = next(
                row for row in state["playback"] if row["appName"] == "AzogPrivateCheck"
            )
            before = counts()
            pactl("set-sink-input-volume", stream["id"], "40%")
            state = snapshot()
            assert (
                next(row for row in state["playback"] if row["id"] == stream["id"])[
                    "volume"
                ]
                == 0.4
            )
            assert counts() == (before[0] + 1, before[1]), (before, counts())
        finally:
            playback.terminate()
            playback.wait(timeout=3)
            playback.stdin.close()
            playback.stderr.close()
        state = snapshot()
        assert all(row["appName"] != "AzogPrivateCheck" for row in state["playback"])
        print("PASS playback create/change/remove", counts())
        before = counts()
        bridge.stdin.write(b'{"action":"refresh"}\n')
        bridge.stdin.flush()
        state = snapshot()
        assert counts() == (before[0] + 1, before[1] + 1), (before, counts())
        target = next(row for row in state["outputs"] if row["name"] == "azog_two")
        bridge.stdin.write(
            (
                json.dumps(
                    {
                        "action": "setDefault",
                        "args": {"kind": "output", "id": target["id"]},
                    }
                )
                + "\n"
            ).encode()
        )
        bridge.stdin.flush()
        state = snapshot()
        assert state["defaultOutput"] == "azog_two", state["defaultOutput"]
        print("PASS explicit refresh and bridge default mutation", counts())
    finally:
        bridge.stdin.close()
        bridge.wait(timeout=3)
        assert bridge.returncode == 0, bridge.stderr.read()
        bridge.stdout.close()
        bridge.stderr.close()
    sys.path.insert(0, str(ROOT / "bar/services"))
    old = types.ModuleType("old_bridge")
    original = subprocess.run(
        ["git", "show", BASELINE + ":bar/services/audio_bridge.py"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=True,
    ).stdout
    exec(compile(original, "baseline-audio.py", "exec"), old.__dict__)
    current = types.ModuleType("current_bridge")
    exec(
        compile(
            (ROOT / "bar/services/audio_bridge.py").read_text(),
            "current-audio.py",
            "exec",
        ),
        current.__dict__,
    )
    for module in [old, current]:
        module.command = lambda args: pactl(*args)
    cache = {}
    current.snapshot(cache)
    old_state = old.snapshot()
    assert old_state == current.snapshot(cache)
    for label, snapshot in [
        ("baseline", old.snapshot),
        ("current-warm", lambda: current.snapshot(cache)),
    ]:
        samples = []
        for _ in range(30):
            start = time.perf_counter()
            snapshot()
            samples.append((time.perf_counter() - start) * 1000)
        print(
            "SNAPSHOT",
            label,
            "median_ms",
            round(statistics.median(samples), 3),
            "n",
            len(samples),
        )


def main():
    if os.environ.get("AZOG_AUDIO_PRIVATE_BUS") != "1":
        result = subprocess.run(
            ["dbus-run-session", "--", sys.executable, __file__, *sys.argv[1:]],
            env={**os.environ, "AZOG_AUDIO_PRIVATE_BUS": "1"},
        )
        raise SystemExit(result.returncode)
    with tempfile.TemporaryDirectory(prefix="azog-audio-private-") as directory:
        env = {
            key: value
            for key, value in os.environ.items()
            if not key.startswith(("PIPEWIRE_", "PULSE_", "WIREPLUMBER_", "WP_"))
        }
        env.update(
            XDG_RUNTIME_DIR=directory,
            PIPEWIRE_RUNTIME_DIR=directory,
            PIPEWIRE_REMOTE="pipewire-0",
            PULSE_SERVER="unix:" + directory + "/pulse/native",
            XDG_CONFIG_HOME=directory + "/config",
            XDG_STATE_HOME=directory + "/state",
            XDG_CACHE_HOME=directory + "/cache",
        )
        processes, logs = [], []

        def start(arguments):
            log = open(Path(directory) / (arguments[0] + ".log"), "w+")
            logs.append(log)
            process = subprocess.Popen(arguments, env=env, stdout=log, stderr=log)
            processes.append(process)

        def wait_for_socket(name):
            deadline = time.monotonic() + 5
            while not (Path(directory) / name).exists():
                assert time.monotonic() < deadline, "Private socket missing: " + name
                time.sleep(0.01)

        def pactl(*arguments):
            return subprocess.run(
                ["/usr/bin/pactl", *arguments],
                env=env,
                capture_output=True,
                text=True,
                check=True,
                timeout=5,
            ).stdout

        try:
            start(["pipewire"])
            wait_for_socket("pipewire-0")
            start(["pipewire-pulse"])
            wait_for_socket("pulse/native")
            start(["wireplumber", "--profile=policy"])
            for name in ("one", "two"):
                pactl("load-module", "module-null-sink", "sink_name=azog_" + name)
            deadline = time.monotonic() + 5
            while json.loads(pactl("-f", "json", "info")).get(
                "default_sink_name"
            ) not in ("azog_one", "azog_two"):
                assert time.monotonic() < deadline, "Private default policy unavailable"
                time.sleep(0.02)
            pactl("set-default-sink", "azog_two")
            for query in ("list", "info"):
                samples = []
                for _ in range(30):
                    began = time.perf_counter()
                    data = pactl("-f", "json", query)
                    samples.append((time.perf_counter() - began) * 1000)
                print(
                    query,
                    "median_ms",
                    round(statistics.median(samples), 3),
                    "bytes",
                    len(data),
                )
            check_bridge(env, directory, pactl)
        finally:
            for process in reversed(processes):
                process.terminate()
                try:
                    process.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()
            for log in logs:
                log.close()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--baseline", default="fa6ec9c", help="Git revision before optimization"
    )
    BASELINE = parser.parse_args().baseline
    main()
