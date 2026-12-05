#!/usr/bin/env bash
# Takes a snapper snapshot of every snapper config (root, home, ...) so an update can be undone.
# Does nothing, successfully, when snapper is missing, / is not btrfs or snapper has no config.
#   scripts/snapshot.sh [description]
# Prints "==> <config>: <number>" for each snapshot taken (the same line snap-pac prints).
# A snapshot that cannot be taken is a warning, never a failure: the update still goes ahead.
set -uo pipefail
description="${1:-Azog}"

if [[ "${AZOG_SNAPSHOT:-1}" == 0 ]]; then
    echo "snapshot: skipped (AZOG_SNAPSHOT=0)"; exit 0
fi
command -v snapper >/dev/null || exit 0
[[ "$(findmnt -no FSTYPE / 2>/dev/null)" == btrfs ]] || exit 0

# Root needs nothing; a user in the config's ALLOW_USERS needs nothing either. Otherwise sudo,
# through Azog's password pill when there is no terminal to ask in.
as_root() {
    if (( EUID == 0 )); then "$@"; return; fi
    if [[ -t 0 ]]; then sudo "$@"; return; fi
    local askpass
    for askpass in "${SUDO_ASKPASS:-}" "$HOME/.local/bin/azog-sudo-askpass"; do
        if [[ -n "$askpass" && -x "$askpass" ]]; then SUDO_ASKPASS="$askpass" sudo -A "$@"; return; fi
    done
    sudo -n "$@"
}

snap() { snapper "$@" 2>/dev/null || as_root snapper "$@"; }

configs="$(snap --csvout --no-headers list-configs --columns config)" || {
    echo "snapshot: could not read the snapper configs; continuing without a snapshot" >&2; exit 0
}
[[ -n "$configs" ]] || exit 0

while IFS= read -r config; do
    [[ -n "$config" ]] || continue
    if number="$(snap -c "$config" create --cleanup-algorithm number --print-number \
            --description "$description")"; then
        echo "==> $config: $number"
    else
        echo "snapshot: snapper could not snapshot '$config'; continuing" >&2
    fi
done <<< "$configs"
exit 0
