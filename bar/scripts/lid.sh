#!/bin/sh
# Lid switch: with an external display active, closing disables the built-in panel
# (its workspaces follow to the external one); opening re-applies saved display
# settings and brings those workspaces back. Without an external display, logind suspends.
log="${XDG_RUNTIME_DIR:-/tmp}/azog-lid.log"
echo "$(date +%T) $1 ${2:-bind}" >> "$log"
flag="${XDG_RUNTIME_DIR:-/tmp}/azog-lid-closed"
panel='^(eDP|LVDS|DSI)-'
restore() { python3 "$(dirname "$0")/display-settings.py" restore; }

case "$1" in
toggle)
    if [ -f "$flag" ]; then exec "$0" open toggle; else exec "$0" close toggle; fi ;;
close)
    [ -f "$flag" ] && exit 0
    ext=$(hyprctl -j monitors | jq "[.[]|select(.disabled==false and (.name|test(\"$panel\")|not))]|length")
    [ "$ext" -gt 0 ] || exit 0
    hyprctl -j workspaces | jq -r '.[]|"\(.id) \(.monitor)"' > "$flag"
    for n in $(hyprctl -j monitors all | jq -r ".[]|select(.name|test(\"$panel\"))|.name"); do
        hyprctl eval "hl.monitor({ output = \"$n\", disabled = true })" >/dev/null
    done ;;
open)
    saved=$(cat "$flag" 2>/dev/null)
    rm -f "$flag"
    restore
    sleep 0.6
    # Put every workspace back on the monitor it had before closing.
    # Moving a workspace onto the monitor it is already on reshuffles the others: skip those.
    echo "$saved" | while read -r id mon; do
        [ -n "$id" ] || continue
        cur=$(hyprctl -j workspaces | jq -r --argjson i "$id" '.[]|select(.id==$i)|.monitor')
        [ -n "$cur" ] && [ "$cur" != "$mon" ] &&
            hyprctl -j monitors | jq -e --arg m "$mon" '.[]|select(.name==$m)' >/dev/null &&
            hyprctl dispatch "hl.dsp.workspace.move({ id = $id, monitor = \"$mon\" })" >/dev/null
    done ;;
esac
