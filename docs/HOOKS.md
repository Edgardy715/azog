# Hooks

Hooks let your own scripts follow what Azog does: retheme another app when the theme
changes, sync a wallpaper elsewhere, pause something when the session locks.

Put an executable file named after the event in `~/.config/azog/hooks/`, or several in
`~/.config/azog/hooks/<event>.d/` (they run in name order, after the plain file).

| Event | Arguments | When |
| --- | --- | --- |
| `theme-set` | theme ID, or `dynamic` | the palette switched to another theme |
| `wallpaper-set` | absolute path of the image, then the monitor when only one changed | a new wallpaper was applied |
| `lock` | | the lock screen is up |
| `unlock` | | the session was unlocked |
| `post-update` | | `azog update` (or the built-in updater) finished |

Each hook runs detached with `AZOG_HOOK=<event>` in its environment, so a slow hook
never delays the lock screen or a wallpaper change (`post-update` is the exception: it
is waited for). Output goes to `~/.local/state/azog/hooks.log`. A missing or failing
hook never stops Azog.

`azog hook <event> [args...]` runs a hook now and waits for it, to try it out.

## Examples

```bash
mkdir -p ~/.config/azog/hooks
```

`~/.config/azog/hooks/theme-set`: follow the theme in a terminal that is not themed by Azog.

```bash
#!/usr/bin/env bash
notify-send "Azog" "Theme: $1"
```

`~/.config/azog/hooks/lock`: pause music when the session locks.

```bash
#!/usr/bin/env bash
playerctl --all-players pause
```

`~/.config/azog/hooks/wallpaper-set`: keep a copy for the login screen of another tool.

```bash
#!/usr/bin/env bash
cp -- "$1" ~/.cache/current-wallpaper
```

Remember `chmod +x` on each hook.
