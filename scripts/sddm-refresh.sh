#!/bin/sh
# SDDM X11 greeter: run the distribution's Xsetup, then raise every connected output to the
# highest refresh rate available at its preferred resolution (xrandr --auto stops at 60 Hz).
# Use -n to print the xrandr commands instead of running them.
dry=; [ "$1" = "-n" ] && dry=echo

base=/usr/share/sddm/scripts/Xsetup
[ -z "$dry" ] && [ -x "$base" ] && "$base"

xrandr --query | awk '
    /^[^ ]+ (connected|disconnected)/ { out = ($2 == "connected") ? $1 : ""; res = ""; best = 0; next }
    out != "" && /^ +[0-9]+x[0-9]+/ {
        if (res == "") res = $1
        if ($1 != res) next
        for (i = 2; i <= NF; i++) { r = $i; gsub(/[*+]/, "", r); if (r + 0 > best + 0) best = r }
        rate[out] = best; mode[out] = res
    }
    END { for (o in rate) print o, mode[o], rate[o] }
' | while read -r out mode rate; do
    $dry xrandr --output "$out" --mode "$mode" --rate "$rate"
done
