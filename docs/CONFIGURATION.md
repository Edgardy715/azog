# Configuration & IPC

Crucible is the settings application. It edits a session draft through `Config.update`; `discard` restores the loaded document and `save` persists it. Close or save your draft before editing the file externally.

## Locations

| Purpose | Default |
| --- | --- |
| User settings | `~/.config/azog/shell.json` |
| Generated palette | `~/.cache/matugen/palette.json` |
| Wallpaper library | `~/Wallpapers` |
| Native Qt module | `~/.local/share/azog/qml/Wpscan` |
| Installer state / backups | `~/.local/state/azog` |

XDG roots are supported by the installer. Some optional legacy helpers still assume conventional HOME paths; custom-XDG runtime coverage remains a release test. The `isla` names remain compatibility symlinks to Azog directories because internal helpers still use them. Do not delete these links independently.

`AZOG_CONFIG=/absolute/path/shell.json azog` overrides the settings file; `ISLA_CONFIG` remains a fallback for existing scripts. File precedence is `AZOG_CONFIG`, then `ISLA_CONFIG`, then the default. The file is optional: validated defaults work without it.

## Start small

```json
{
  "version": 1,
  "appearance": {
    "barLayout": "compact",
    "workspaceStyle": "dots",
    "workspaceFlashStyle": "orbit",
    "fontFamily": "Google Sans Flex",
    "reduceMotion": false,
    "reduceTransparency": false
  },
  "paths": { "wallpaperDir": "~/Wallpapers" }
}
```

See [`bar/shell.json.example`](../bar/shell.json.example) for a larger example. [`bar/Singletons/Settings.js`](../bar/Singletons/Settings.js) is authoritative for supported fields, ranges, defaults and availability. Prefer its runtime schema over a copied list that can drift. Unknown fields are retained; invalid supported fields are rejected.

## Hooks

Your own scripts can follow theme and wallpaper changes, lock, unlock and updates:
see [Hooks](HOOKS.md).

## Wallpaper per monitor and rotation

With more than one monitor, the picker's monitor button gives the monitor it is open
on a wallpaper of its own; what you apply then goes to that screen only, and the
colours keep following the shared wallpaper. Press it again to return the monitor to
the shared one. From a script: `azog wallpaper set <image> <monitor>` and
`azog wallpaper follow <monitor>`. Monitor wallpapers are kept in
`~/.cache/matugen/monitor-wallpapers.json` and restored at login.

```json
{ "wallpaper": { "rotate": true, "rotateMinutes": 30, "rotateOrder": "random" } }
```

`rotate` changes the shared wallpaper every `rotateMinutes` (1 to 1440), among the
wallpapers that fit the current theme: `random` or `sequence` (the picker's order).
`azog wallpaper next`, `prev` and `random` do the same once.

## Night Light

The Quick Controls tile appears when `hyprsunset` is on PATH. Azog uses the
existing daemon over IPC or starts its own process when needed.

| Key | Default | Accepted values |
| --- | --- | --- |
| `nightLight.mode` | `"manual"` | `"manual"` (Manual) or `"schedule"` (Horario) |
| `nightLight.enabled` | `false` | Boolean used in Manual mode |
| `nightLight.temperature` | `3800` | Integer from 1000 to 20000 K |
| `nightLight.start` | `"21:00"` | Local start time in 24-hour `HH:MM` |
| `nightLight.end` | `"07:00"` | Local end time in 24-hour `HH:MM` |

Set these keys in the `nightLight` object in `shell.json`. The schedule includes
the start minute and excludes the end minute, supports crossing midnight, and
stays off when both times match. The shell checks local time every 15 seconds.
Pressing the tile in Horario switches to Manual and reverses the scheduled
state. The tile saves changes immediately when the settings draft is clean.
If a draft is open with unsaved changes, save the draft to persist the toggle.

## Discover the running schema

```bash
azog config schema
azog config catalog
azog config get
azog config validate '{"appearance":{"reduceMotion":true}}'
azog config update '{"appearance":{"reduceMotion":true}}'
azog config discard
azog config reload
```

`validate` checks input, `update` changes the draft, `discard` drops it and `reload` reads disk again. After a successful update, `azog config save` writes the draft. Saving uses staged replacement and checks external changes; simultaneous independent writers are not protected by a global lock.

## Calendar agenda

```json
{
  "agenda": {
    "enabled": true,
    "paths": ["~/.local/share/vdirsyncer/calendars/*/*.ics", "~/.local/share/khal/calendars"],
    "leadMinutes": 10
  }
}
```

`enabled` defaults to `false` and `paths` to `[]`. Entries can be files, directories searched recursively, or glob patterns. Azog reads local `.ics` files about every three minutes using Python 3. Empty paths or missing files leave the calendar as usual. Khal and vdirsyncer are optional ways to supply files.

`leadMinutes` defaults to 10 and accepts whole minutes from 0 to 525600. Each occurrence can trigger one island notification. All-day events start at midnight in the calendar's configured time zone for reminders.

The agenda handles dates, floating times (system time zone), UTC, and IANA `TZID` values through system tzdata and `zdump`. Recurrence covers daily, weekly (including `BYDAY`), and monthly on the start day of the month, with `INTERVAL`, `COUNT`, `UNTIL`, and `EXDATE`. Custom `VTIMEZONE` definitions are ignored.

## Color & wallpaper

Cinnabar applies wallpapers through `paths.wallpaperApplyScript`. The installer links the default helper under the Hyprland scripts directory and makes the Matugen generator available. Palette generations are staged and published atomically; the shell consumes the canonical JSON while native templates are published together.

The generator may also update GTK color-mode settings and reload running desktop consumers. Review [`matugen/.config/matugen/README.md`](../matugen/.config/matugen/README.md) before integrating templates with other applications. Azog does not install your terminal or editor configuration.

## Screenshots

In the starter configuration, **Print** selects a region and **Shift+Print** captures the focused monitor. For custom bindings, use `qs -c azog ipc call azog screenshot region` or `qs -c azog ipc call azog screenshot screen`. 
For a region, Azog freezes the monitor with `grim` and opens its own selector over that still image: drag to choose, release to capture, Esc or right click to cancel. The crop is taken from the frozen image with ImageMagick, so what you see while selecting is what gets saved. Azog saves the PNG under `${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots/azog-<timestamp>.png` and copies it with `wl-copy`. The thumbnail flies into the island, which widens to confirm the copy with the image size and three actions: Edit (Satty when installed), Open and Delete. Clicking the thumbnail opens it. The island returns to rest after a few seconds unless the pointer is over it. In fullscreen, a notification confirms the copy instead. If copying fails, the notification includes the saved path.
## Settings backup

Crucible → Personalization → **Copia de ajustes** exports the portable settings (appearance, bar modules, regional language, devices, files, companion, activities, updates and the current wallpaper path) to `azog-settings-<date>.json`. Profile, `paths.*` and any section not listed in [`SettingsBackup.js`](../bar/Singletons/SettingsBackup.js) are never exported. The wallpaper image is not copied, only its path.

Import validates the file and applies the changes as a draft; save or discard it as usual. Unknown keys are skipped, and a wallpaper that does not exist on this machine is ignored with a notice. Invalid or unsupported files change nothing.
