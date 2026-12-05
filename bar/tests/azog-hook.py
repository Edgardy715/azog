#!/usr/bin/env python3
"""azog-hook runs ~/.config/azog/hooks/<event> and <event>.d/*, detached, logged, never failing."""
import os
import subprocess
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HOOK = ROOT / "bar/scripts/azog-hook"


def write(path, body, mode=0o755):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(body)
    path.chmod(mode)


with tempfile.TemporaryDirectory() as tmp:
    tmp = Path(tmp)
    out = tmp / "out"
    env = dict(os.environ, HOME=str(tmp), XDG_CONFIG_HOME=str(tmp / "config"),
               XDG_STATE_HOME=str(tmp / "state"), OUT=str(out))
    env.pop("AZOG_HOOK_WAIT", None)

    def run(*args, **extra):
        return subprocess.run([str(HOOK), *args], env={**env, **extra}, text=True, capture_output=True)

    # No hooks folder: nothing to do, success.
    assert run("theme-set", "nord").returncode == 0
    assert not out.exists()

    hooks = tmp / "config/azog/hooks"
    write(hooks / "theme-set", '#!/bin/sh\necho "main $AZOG_HOOK $1" >> "$OUT"\n')
    write(hooks / "theme-set.d/20-second", '#!/bin/sh\necho "d20 $1" >> "$OUT"\n')
    write(hooks / "theme-set.d/10-first", '#!/bin/sh\necho "d10 $1" >> "$OUT"\n')
    write(hooks / "theme-set.d/notes.txt", "not executable", mode=0o644)
    write(hooks / "lock", '#!/bin/sh\necho "lock output"\nexit 3\n')

    result = run("theme-set", "nord", AZOG_HOOK_WAIT="1")
    assert result.returncode == 0, result.stderr
    assert out.read_text().splitlines() == ["main theme-set nord", "d10 nord", "d20 nord"], out.read_text()

    # A failing hook is logged, and still never fails the caller.
    assert run("lock", AZOG_HOOK_WAIT="1").returncode == 0
    log = (tmp / "state/azog/hooks.log").read_text()
    assert "lock output" in log and f"lock {hooks / 'lock'}" in log, log

    # Detached by default: the caller returns before a slow hook finishes.
    write(hooks / "unlock", '#!/bin/sh\nsleep 2\necho late >> "$OUT"\n')
    start = time.monotonic()
    assert run("unlock").returncode == 0
    assert time.monotonic() - start < 1.5
    assert "late" not in out.read_text()

    assert run("../escape").returncode == 2
    assert run().returncode == 2
print("PASS: azog-hook runs the event's hooks in order, detached, logged, and never fails the caller")
