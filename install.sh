#!/usr/bin/env bash
set -euo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# A fresh Arch base system has no Python yet; the installer itself needs it.
if ! command -v python3 >/dev/null && command -v pacman >/dev/null; then
    command -v sudo >/dev/null || { echo 'sudo is not installed. As root: pacman -S sudo, then allow your user in /etc/sudoers (wheel group).' >&2; exit 1; }
    echo 'Installing Python for the Azog installer (sudo may ask for your password).'
    sudo pacman -Syu --needed --noconfirm python
fi
exec python3 "$repo/scripts/install.py" "$@"
