#!/usr/bin/env bash
# Update the source checkout, then rebuild its local native module and links.
set -euo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
git -C "$repo" rev-parse --git-dir >/dev/null 2>&1 || { echo 'Azog was installed as a package: update it with your package manager, then run azog-install --refresh --with-rust.' >&2; exit 1; }
[[ -z "$(git -C "$repo" status --porcelain --untracked-files=no)" ]] || { echo 'Commit or stash local changes before updating.' >&2; exit 1; }
# Keep installed native helpers in step with their source without requiring Rust on a base install.
data_root="${XDG_DATA_HOME:-$HOME/.local/share}"
data="$data_root/azog"
if [[ ! -e "$data" && ! -L "$data" && -d "$data_root/isla" && ! -L "$data_root/isla" ]]; then
    data="$data_root/isla"
fi
for artifact in "$data/lib/libisla_audio_peak.so" "$data/bin/isla-cava-stream" \
    "$data/bin/isla-clipboard-list" \
    "$repo/bar/services/files-helper/target/release/azog-files-helper" \
    "$repo/bar/services/perf-sampler/target/release/azog-perf-sampler"; do
    if [[ -f "$artifact" ]]; then
        set -- --with-rust "$@"
        break
    fi
done
# --no-snapshot (or AZOG_SNAPSHOT=0) skips the snapper snapshot taken before a real update.
snapshot=1
for arg in "$@"; do [[ "$arg" == --no-snapshot ]] && snapshot=0; done
args=()
for arg in "$@"; do [[ "$arg" == --no-snapshot ]] || args+=("$arg"); done
set -- "${args[@]}"
# Snapshot only when there is something to pull, so a no-op update leaves no snapshot behind.
if (( snapshot )) && git -C "$repo" fetch --quiet 2>/dev/null \
        && [[ "$(git -C "$repo" rev-parse HEAD)" != "$(git -C "$repo" rev-parse '@{u}' 2>/dev/null)" ]]; then
    "$repo/scripts/snapshot.sh" "Azog: before update from $(git -C "$repo" rev-parse --short HEAD)"
fi
git -C "$repo" pull --ff-only --no-rebase
"$repo/install.sh" --refresh "$@"
# Waits for the hook: the updater runs in a systemd unit that would end a detached one.
AZOG_HOOK_WAIT=1 "$repo/bar/scripts/azog-hook" post-update
