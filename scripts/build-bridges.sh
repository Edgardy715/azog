#!/bin/sh
set -eu
repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python3 "$repo/scripts/install.py" --validate-build-paths bridges
cargo=$(command -v cargo || true)
if [ -z "$cargo" ] && [ -x "$HOME/.local/share/isla/cargo/bin/cargo" ]; then
    cargo="$HOME/.local/share/isla/cargo/bin/cargo"
    export CARGO_HOME="$HOME/.local/share/isla/cargo"
    export RUSTUP_HOME="$HOME/.local/share/isla/rustup"
fi
[ -n "$cargo" ] || { echo 'Rust toolchain unavailable; the Python bridges remain available.' >&2; exit 1; }
export CARGO_TARGET_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/azog/bridges-build"
"$cargo" build --manifest-path "$repo/rust/bridges/Cargo.toml" --release --locked
destination="${XDG_DATA_HOME:-$HOME/.local/share}/azog/bin"
python3 "$repo/scripts/install.py" --validate-build-paths bridges
mkdir -p -- "$destination"
temporary=$(mktemp "$destination/.bridges.XXXXXX")
trap 'rm -f -- "$temporary"' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
install -m 755 "$CARGO_TARGET_DIR/release/isla-bridges" "$temporary"
mv -f -- "$temporary" "$destination/isla-bridges"
printf 'Installed %s/isla-bridges\n' "$destination"
