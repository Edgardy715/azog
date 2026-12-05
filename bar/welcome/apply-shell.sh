#!/usr/bin/env bash
# Makes the shell picked in Azog's first-run setup the one Kitty opens (right away)
# and the login shell (through polkit, so Azog's password prompt asks for it).
# usage: apply-shell.sh fish|zsh
set -u
case "${1:-}" in fish|zsh) ;; *) echo "usage: $0 fish|zsh" >&2; exit 2 ;; esac
path="$(command -v "$1")" || { echo "$1 is not installed" >&2; exit 1; }
config="${XDG_CONFIG_HOME:-$HOME/.config}"

# Kitty: only the config the Azog installer wrote is changed.
kitty="$config/kitty/kitty.conf"
if [[ -f $kitty && ! -L $kitty ]] && grep -q '^# Written by the Azog installer' "$kitty"; then
    python3 - "$kitty" "$path" <<'PY'
import re, sys
file, shell = sys.argv[1:3]
text = open(file, encoding="utf-8").read()
line = f"shell {shell}\n"
text = re.sub(r"(?m)^shell .*\n", line, text) if re.search(r"(?m)^shell ", text) else text + line
open(file, "w", encoding="utf-8").write(text)
PY
    pkill -USR1 -x kitty 2>/dev/null
fi

user="$(id -un)"
[[ "$(getent passwd "$user" | cut -d: -f7)" == "$path" ]] && exit 0
grep -qxF "$path" /etc/shells || { echo "$path is not in /etc/shells" >&2; exit 1; }
# pkexec refuses to run once its parent is gone, so it stays a child of this script.
pkexec /usr/bin/usermod --shell "$path" "$user"
