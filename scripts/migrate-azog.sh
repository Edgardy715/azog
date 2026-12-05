#!/usr/bin/env bash
# Moves Azog's per-user directories from their old Isla names (isla -> azog) and
# leaves the old name as a symlink, so anything still reading it keeps working.
# Idempotent. Close the shell first: its watchers would otherwise follow the move.
#   scripts/migrate-azog.sh [--dry-run]
set -euo pipefail
dry=0
case "${1:-}" in
    "") ;;
    --dry-run) dry=1 ;;
    *) echo "usage: migrate-azog.sh [--dry-run]" >&2; exit 2 ;;
esac
run() { if (( dry )); then echo "would: $*"; else "$@"; fi; }
status=0
moved=moved; link=link; (( dry )) && { moved="would move"; link="would link"; }
# Config, cache, data and state. The old name stays as a link, so readers that still
# use ~/.local/share/isla or ~/.local/state/isla keep working; the installer writes to azog.
for root in "${XDG_CONFIG_HOME:-$HOME/.config}" "${XDG_CACHE_HOME:-$HOME/.cache}" \
            "${XDG_DATA_HOME:-$HOME/.local/share}" "${XDG_STATE_HOME:-$HOME/.local/state}"; do
    old="$root/isla"; new="$root/azog"
    if [[ -L $old ]]; then echo "ok    $old is already a link"; continue; fi
    if [[ -e $old && -e $new ]]; then
        echo "WARN  $new exists next to a real $old; merge by hand" >&2; status=1; continue
    fi
    if [[ -e $old ]]; then
        run mv -- "$old" "$new"; run ln -s -- azog "$old"; echo "$moved $old -> $new"
    elif [[ -e $new ]]; then
        run ln -s -- azog "$old"; echo "$link $old -> azog"
    elif [[ $root == "${XDG_DATA_HOME:-$HOME/.local/share}" || $root == "${XDG_STATE_HOME:-$HOME/.local/state}" ]]; then
        run mkdir -p -- "$new"; run ln -s -- azog "$old"; echo "$link $old -> azog"
    else
        echo "skip  $root: nothing to migrate"
    fi
done
exit "$status"
