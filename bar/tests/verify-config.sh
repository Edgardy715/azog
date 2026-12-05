#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
jq empty "$root/shell.json.example"
jq -e '
  .appearance
  | (.fontScale | type == "number")
  and (.spacingScale | type == "number")
  and (.radiusScale | type == "number")
  and (.motionScale | type == "number")
  and (.fontFamily | type == "string")
' "$root/shell.json.example" >/dev/null
if rg -n --glob '*.qml' --glob '!files-nav-regression.qml' '"/home/' "$root"; then
  echo 'Hardcoded user path in QML' >&2
  exit 1
fi
rg -qx 'singleton Config Config.qml' "$root/Singletons/qmldir"
test -f "$root/components/BeadNotification.qml"
test -f "$root/components/BeadRestStatus.qml"
test -f "$root/components/BeadMediaVisualizer.qml"
test -f "$root/components/BeadMediaCover.qml"
test -f "$root/components/BeadMediaMetadata.qml"

test -f "$root/components/BeadMediaSummary.qml"
node "$root/tests/settings.cjs"
node "$root/tests/surface-boundaries.cjs"
cd "$root/.."
node bar/tests/calculator.cjs
echo 'Isla configuration checks passed.'
