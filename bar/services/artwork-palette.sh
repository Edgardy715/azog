#!/bin/sh
# exec keeps Quickshell as the direct owner of either backend.
set -eu
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
native="${XDG_DATA_HOME:-$HOME/.local/share}/isla/bin/isla-bridges"
if [ -x "$native" ]; then
    exec "$native" artwork-palette "$@"
fi
exec python3 "$here/artwork_palette.py" "$@"
