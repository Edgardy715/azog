#!/bin/sh
set -eu
settings_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
brand_dir=$(CDPATH= cd -- "$settings_dir/../../assets/brand/logo" && pwd)
apps_dir=${XDG_DATA_HOME:-$HOME/.local/share}/applications
mkdir -p "$apps_dir"
cat > "$apps_dir/azog-settings.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Azog Settings
Name[es]=Ajustes de Azog
Comment=Personaliza Azog
Exec="$settings_dir/open.sh"
Icon=$brand_dir/azog-icon.svg
Terminal=false
Categories=Settings;DesktopSettings;
StartupNotify=false
DESKTOP
