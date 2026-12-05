#!/bin/sh
# Show the Azog profile photo (paths.userAvatar in shell.json, default ~/.face) on the SDDM
# login screen. SDDM cannot read inside $HOME, so a 256x256 copy goes to its faces directory.
set -eu
cfg="${XDG_CONFIG_HOME:-$HOME/.config}/azog/shell.json"
src=$(jq -r '.paths.userAvatar // empty' "$cfg" 2>/dev/null || true)
[ -n "$src" ] || src="$HOME/.face"
[ -f "$src" ] || { echo "avatar not found: $src" >&2; exit 1; }
out="${XDG_CACHE_HOME:-$HOME/.cache}/azog/$(id -un).face.icon"
mkdir -p "$(dirname "$out")"
magick "$src" -auto-orient -resize 256x256^ -gravity center -extent 256x256 PNG:"$out"
sudo install -Dm644 "$out" "/usr/share/sddm/faces/$(id -un).face.icon"
echo "installed /usr/share/sddm/faces/$(id -un).face.icon"
