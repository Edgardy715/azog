#!/bin/sh
set -eu

bar=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -m 700 "$work/runtime" "$work/bin"

cat > "$work/bin/hyprctl" <<'EOF'
#!/bin/sh
[ "$*" = 'clients -j' ] || exit 2
sleep 0.05
cat <<'JSON'
[
    {"address":"0x2","mapped":true,"focusHistoryID":1,"title":"Previous","class":"kitty"},
    {"address":"0x1","mapped":true,"focusHistoryID":0,"title":"Current"},
    {"address":"0x3","mapped":true,"focusHistoryID":2},
    {"address":"0x4","mapped":true,"focusHistoryID":3},
    {"address":"0x5","mapped":true,"focusHistoryID":4},
    {"address":"0x6","mapped":true,"focusHistoryID":5},
    {"address":"0x7","mapped":true,"focusHistoryID":6},
    {"address":"0x8","mapped":true,"focusHistoryID":7},
    {"address":"0x9","mapped":true,"focusHistoryID":8,"title":"Last"},
    {"address":"0xaa","mapped":true,"hidden":true,"focusHistoryID":2}
]
JSON
EOF
chmod +x "$work/bin/hyprctl"

status=0
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE \
    XDG_RUNTIME_DIR="$work/runtime" XDG_CONFIG_HOME="$work/config" ISLA_CONFIG="$work/azog.json" \
    QT_QPA_PLATFORM=offscreen QT_QPA_PLATFORMTHEME=basic PATH="$work/bin:$PATH" \
    timeout 10s qs -p "$bar/window-switcher-regression.qml" > "$work/log" 2>&1 || status=$?
cat "$work/log"
[ "$status" -eq 0 ] && rg -q 'PASS: ordered switcher events' "$work/log"
