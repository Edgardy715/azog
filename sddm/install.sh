#!/usr/bin/env bash
# Installs the Azog SDDM theme with the current Matugen palette, wallpaper and font.
# Run as your normal user; sudo is used only to copy into /usr/share and /etc.
#   sddm/install.sh              install or refresh (rerun after changing wallpaper)
#   sddm/install.sh --uninstall  restore the previous theme and remove Azog's
#   --root DIR                   install under DIR instead of / (tests; no sudo)
set -euo pipefail

src="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/isla"
root=/
mode=install
while (( $# )); do
    case "$1" in
        --uninstall) mode=uninstall ;;
        --root) root="${2:?--root needs a directory}"; shift ;;
        *) printf 'usage: %s [--uninstall] [--root DIR]\n' "$0" >&2; exit 2 ;;
    esac
    shift
done
die() { printf 'isla sddm: %s\n' "$*" >&2; exit 1; }
(( EUID != 0 )) || die "run as your normal user, not with sudo"

theme_dir="${root%/}/usr/share/sddm/themes/isla"
conf="${root%/}/etc/sddm.conf"
# User-owned copy of the wallpaper and colours that sddm/sync.sh refreshes after
# each wallpaper change; the theme reads it through theme.conf.user and live/.
live="${root%/}/var/lib/isla-sddm"
as_root=(sudo)
[[ "$root" != / ]] && as_root=()

# Rewrites [Theme] Current= in sddm.conf, keeping every other line as it was.
set_current() {
    python3 - "$1" "$2" <<'EOF'
import sys
path, theme = sys.argv[1], sys.argv[2]
try:
    lines = open(path).read().splitlines()
except FileNotFoundError:
    lines = []
out, section, done = [], None, False
for line in lines:
    s = line.strip()
    if s.startswith("[") and s.endswith("]"):
        if section == "Theme" and not done:
            out.append("Current=" + theme); done = True
        section = s[1:-1]
    elif section == "Theme" and s.startswith("Current="):
        if not done:
            out.append("Current=" + theme); done = True
        continue
    out.append(line)
if not done:
    if section != "Theme":
        if out and out[-1].strip():
            out.append("")
        out.append("[Theme]")
    out.append("Current=" + theme)
sys.stdout.write("\n".join(out) + "\n")
EOF
}
current_theme() {
    [[ -r "$conf" ]] || return 0
    awk -F= '/^\[/{t=($0=="[Theme]")} t&&$1=="Current"{v=$2} END{print v}' "$conf"
}

stage="$(mktemp -d)"
trap 'rm -rf -- "$stage"' EXIT

if [[ $mode == uninstall ]]; then
    [[ -d "$theme_dir" ]] || die "Azog theme is not installed"
    previous="$(cat "$theme_dir/previous-theme" 2>/dev/null || true)"
    [[ $previous =~ ^[A-Za-z0-9._-]+$ && $previous != isla ]] || previous=""
    if [[ "$(current_theme)" == isla ]]; then
        if [[ -n $previous ]]; then
            set_current "$conf" "$previous" > "$stage/sddm.conf"
            "${as_root[@]}" install -m644 "$stage/sddm.conf" "$conf"
        else
            # No recorded theme: drop Current= so SDDM uses its default.
            grep -v '^Current=isla$' "$conf" > "$stage/sddm.conf" || true
            "${as_root[@]}" install -m644 "$stage/sddm.conf" "$conf"
        fi
    fi
    "${as_root[@]}" rm -rf -- "$theme_dir" "$live"
    printf 'Azog SDDM theme removed; login theme: %s\n' "${previous:-SDDM default}"
    exit 0
fi

command -v python3 >/dev/null || die "python3 is required"
[[ -f "$src/Main.qml" ]] || die "theme source not found at $src"
mkdir -p "$stage/isla/components" "$stage/isla/shaders" "$stage/isla/Singletons"
cp "$src/Main.qml" "$src/metadata.desktop" "$stage/isla/"

# The greeter uses the lockscreen's own components, so the login screen moves
# like the lock. They only need Theme/Flags/Motion, which Singletons/ provides;
# Motion is Azog's own file without the Quickshell import.
repo="$(dirname -- "$src")/.."
for f in InteractionMotion SpringValue MaterialIcon AnimatedSymbol ConfirmationIndicator \
         InputPlaceholder InputCaret LockGlyph ErrorShake MotionButton; do
    cp "$repo/bar/components/$f.qml" "$stage/isla/components/"
done
cp "$repo/bar/components/AnimatedIconData.js" "$repo/bar/lockscreen/LockButton.qml" "$stage/isla/components/"
cp "$repo/bar/lockscreen/shaders/drops.frag.qsb" "$stage/isla/shaders/"
cp "$src/Singletons/qmldir" "$src/Singletons/Flags.qml" "$src/Singletons/Theme.qml" "$stage/isla/Singletons/"
sed -e '/^import Quickshell$/d' -e 's/^Singleton {/QtObject {/' \
    "$repo/bar/Singletons/Motion.qml" > "$stage/isla/Singletons/Motion.qml"
grep -q '^QtObject {' "$stage/isla/Singletons/Motion.qml" || die "unexpected Motion.qml layout"

palette="${XDG_CACHE_HOME:-$HOME/.cache}/matugen/palette.json"
# Only colours, a locale and file names reach theme.conf; nothing from the user's
# home is read by the greeter itself.
python3 "$(dirname -- "$src")/theme-colors.py" "$palette" "$stage/isla" "" > "$stage/isla/theme.conf"

font="$(fc-match -f '%{file}' 'Inter:weight=500' 2>/dev/null || true)"
if [[ -f "$font" && "$(fc-query -f '%{family[0]}\n' "$font" 2>/dev/null | head -1)" == Inter ]]; then
    cp "$font" "$stage/isla/Inter.ttf"
    echo "font=Inter.ttf" >> "$stage/isla/theme.conf"
fi
icons="$(fc-match -f '%{file}' 'Material Symbols Rounded' 2>/dev/null || true)"
if [[ -f "$icons" && "$(fc-query -f '%{family[0]}\n' "$icons" 2>/dev/null | head -1)" == "Material Symbols Rounded" ]]; then
    cp "$icons" "$stage/isla/MaterialSymbols.ttf"
    echo "iconFont=MaterialSymbols.ttf" >> "$stage/isla/theme.conf"
else
    printf 'isla sddm: Material Symbols Rounded not found; some icons will show as text\n' >&2
fi
locale="${LANG:-}"; locale="${locale%%.*}"
[[ $locale =~ ^[a-z]{2}(_[A-Z]{2})?$ ]] || locale=en_US
printf 'locale=%s\n' "$locale" >> "$stage/isla/theme.conf"
# Azog's own motion, text-size and clock preferences, validated like Settings.js.
python3 - "${AZOG_CONFIG:-${ISLA_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/isla/shell.json}}" <<'EOF' >> "$stage/isla/theme.conf"
import json, sys
try:
    a = json.load(open(sys.argv[1])).get("appearance", {})
except Exception:
    a = {}
if not isinstance(a, dict):
    a = {}
def flag(k, d):
    v = a.get(k)
    return v if isinstance(v, bool) else d
def num(k, d, lo, hi):
    v = a.get(k)
    return min(hi, max(lo, v)) if isinstance(v, (int, float)) and not isinstance(v, bool) else d
print("reduceMotion=" + str(flag("reduceMotion", False)).lower())
print("clock12h=" + str(flag("time12h", True)).lower())
print("motionScale=%g" % num("motionScale", 1, 0.25, 2))
print("fontScale=%g" % num("fontScale", 1, 0.75, 1.75))
EOF

previous="$(current_theme)"
[[ $previous == isla ]] && previous="$(cat "$theme_dir/previous-theme" 2>/dev/null || true)"
[[ $previous =~ ^[A-Za-z0-9._-]+$ ]] && printf '%s\n' "$previous" > "$stage/isla/previous-theme"

set_current "$conf" isla > "$stage/sddm.conf"

# Replace the theme as a whole so stale files (an old wallpaper) do not linger.
"${as_root[@]}" rm -rf -- "$theme_dir"
"${as_root[@]}" install -d -m755 "$theme_dir"
(cd "$stage/isla" && find . -mindepth 1 -type d) | while read -r d; do
    "${as_root[@]}" install -d -m755 "$theme_dir/$d"
done
(cd "$stage/isla" && find . -type f) | while read -r f; do
    "${as_root[@]}" install -m644 "$stage/isla/$f" "$theme_dir/$f"
done
"${as_root[@]}" ln -s -- "$live" "$theme_dir/live"
"${as_root[@]}" ln -s -- "$live/theme.conf.user" "$theme_dir/theme.conf.user"
"${as_root[@]}" install -d -m755 -o "$(id -un)" -g "$(id -gn)" "$live"
ISLA_SDDM_LIVE="$live" bash "$(dirname -- "$src")/sync.sh"
"${as_root[@]}" install -d -m755 "$(dirname -- "$conf")"
"${as_root[@]}" install -m644 "$stage/sddm.conf" "$conf"
printf 'Azog SDDM theme installed (previous: %s). Preview: sddm-greeter-qt6 --test-mode --theme %s\n' \
    "${previous:-none}" "$theme_dir"
