#!/usr/bin/env bash
# Carries the clock format chosen in Azog's first-run setup to the places that keep
# their own clock: the Starship prompt, the Neovim statusline (the copies the
# installer wrote) and the login screen. Only Azog's own default lines are touched.
# usage: apply-clock.sh 12|24
set -u
case "${1:-}" in
    12) from_s="'%H:%M'"; to_s="'%-I:%M %p'"; from_n='os.date("%H:%M")'; to_n='os.date("%-I:%M %p")' ;;
    24) from_s="'%-I:%M %p'"; to_s="'%H:%M'"; from_n='os.date("%-I:%M %p")'; to_n='os.date("%H:%M")' ;;
    *) echo "usage: $0 12|24" >&2; exit 2 ;;
esac
config="${XDG_CONFIG_HOME:-$HOME/.config}"

swap() {  # file old new: replace one exact string, keep the file otherwise as is
    [[ -f $1 && ! -L $1 ]] || return 0
    python3 - "$@" <<'PY'
import sys
path, old, new = sys.argv[1:4]
text = open(path, encoding="utf-8").read()
if old in text:
    open(path, "w", encoding="utf-8").write(text.replace(old, new))
PY
}
swap "$config/starship.toml" "time_format = $from_s" "time_format = $to_s"
swap "$config/nvim/lua/plugins/statusline.lua" "$from_n" "$to_n"

# The login screen reads it from Azog's settings when it syncs.
here="$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
bash "$here/../../sddm/sync.sh" || true
