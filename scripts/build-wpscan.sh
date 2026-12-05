#!/usr/bin/env bash
# Build with the same system Qt used by Quickshell; CMake enforces Qt >= 6.10.
set -euo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
python3 "$repo/scripts/install.py" --validate-build-paths wpscan
build="$(mktemp -d "${TMPDIR:-/tmp}/azog-wpscan.XXXXXXXX")"
trap 'rm -rf -- "$build"' EXIT
cmake -S "$repo/wpscan" -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build "$build" --parallel 2
python3 "$repo/scripts/install.py" --validate-build-paths wpscan
python3 - "$build/Wpscan" "${XDG_DATA_HOME:-$HOME/.local/share}/azog/qml" <<'PY'
from pathlib import Path
import shutil
import sys
import tempfile

source, root = map(Path, sys.argv[1:])
if not (source / 'qmldir').is_file() or not list(source.glob('*.so')):
    raise SystemExit('Wpscan build did not produce qmldir and shared libraries')
root.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(prefix='.wpscan-', dir=root) as temporary:
    stage = Path(temporary)
    shutil.copytree(source, stage / 'new')
    target = root / 'Wpscan'
    if target.is_symlink():
        raise SystemExit(f'Refusing to replace a symlink: {target}')
    previous = target.exists()
    if previous:
        target.rename(stage / 'previous')
    try:
        (stage / 'new').rename(target)
    except OSError:
        if previous:
            (stage / 'previous').rename(target)
        raise
print(f'Installed {target}')
PY
