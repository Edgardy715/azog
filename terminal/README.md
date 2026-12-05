# Azog · terminal

Azog profile for an existing setup: the official header with Matugen colors and four data rows,
Starship with Matugen colors, and a LazyVim dashboard with Spanish-language actions.
It includes the full Neovim configuration (LazyVim with its plugins and `lazy-lock.json`).

## Files

| Source | Destination relative to `$XDG_CONFIG_HOME` (default `~/.config`) |
| --- | --- |
| `fish/config.fish`, `fish/functions/fastfetch.fish` | same names |
| `fastfetch/config.jsonc`, `fastfetch/header.jsonc`, `fastfetch/azog-header.png`, `fastfetch/azog-header.svg`, `fastfetch/theme.py` | same names |
| `starship.toml`, `starship/matugen.py` | same names |
| `nvim/` (full configuration) | `nvim/` |

`./install.sh --full` (or `--session`) copies the profile only where nothing exists yet,
and `--fish` makes it the login shell. If you copy it by hand, back up the destinations first. Fish keeps the existing aliases and
askpass integration; it needs the Azog shell for graphical sudo. The
CachyOS base is optional. Starship, bat and eza come from the original
setup; the dashboard requires LazyVim/Snacks and the bar requires
`config.isla_palette`, which is kept as an internal contract.

Fastfetch (five rows: system, desktop, memory with percentage, uptime, battery; the rows appear in a ~30 ms cascade, and `AZOG_REDUCED_MOTION=1` prints them all at once) shows the official v2 symbol and wordmark as a
transparent image tinted with Matugen's `primary`, with the user name below and four aligned data rows. The welcome
screen appears when you open a local interactive Fish session; it does not appear over SSH. `fastfetch` also
works when run manually. The Neovim dashboard keeps the block-character symbol;
to regenerate it: `python terminal/scripts/logo.py` (requires ImageMagick).
Neovim keeps the f/n/r/g/c/l/x/q keys. In Kitty the dashboard symbol is the official logo as a real image
(`primary` color, redrawn on resize; `vim.g.azog_text_logo = true` forces the
block-character symbol). Outside Kitty the block-character symbol fades in over
~0.5 s towards `primary`; the status line adds macro recording, a search
counter and LSP servers; `mini.animate` smooths scrolling and windows (110 ms).
`vim.g.azog_reduced_motion = true` turns these animations off. Starship adds
git added/deleted lines (`+n -n`), icons for `~/Projects` and `~/.config`,
and a lock when sudo has valid credentials.

To check the profile without activating the files:

```sh
fish --no-execute terminal/fish/config.fish
AZOG_TERMINAL_ROOT="$PWD/terminal" nvim --headless -u NONE -i NONE -l terminal/tests/check.lua
STARSHIP_CONFIG="$PWD/terminal/starship.toml" starship prompt
fastfetch --config terminal/fastfetch/config.jsonc
```

After applying it, open a new terminal and a new Neovim. You don't need to restart
the desktop. Fish regenerates the Starship palette on startup.

The header requires the Kitty graphics protocol. Its vector source is
`fastfetch/azog-header.svg`, built from the official v2 outlines. To regenerate it:

```sh
magick -background none terminal/fastfetch/azog-header.svg terminal/fastfetch/azog-header.png
```

The Fish function composes the header and the data rows; when given arguments it passes them straight
to the executable. Both profiles set
`display.pipe=false` to keep graphics and colors when Kitty launches it.
`theme.py` reads `$XDG_CACHE_HOME/matugen/palette.json` on every run without
arguments and generates the profile in `$XDG_CACHE_HOME/fastfetch/azog` (default
`~/.cache`). It uses `primary` for the image, `on_surface_variant` for the user name and
keys, and `on_surface` for values. It requires Python and ImageMagick, and only rasterizes
when the source or the palette changes. If that fails, it reports on stderr and uses the base
profile with a white image and terminal colors. Text uses ANSI `white` and
Kitty's default color, so it follows the live palette, including in scrollback.
The graphic uses a Kitty virtual placement with a stable ID and Unicode placeholders
(you see the official outlines, not character art). `--display` prints
the header and `--refresh` replaces only the image without moving the cursor.
The `matugen_sync_signal` notice updates Fish, Starship and the existing graphic;
the generator must use `fish -c`, because `--no-config` prevents persisting the universal
variable in the current Fish. Kitty reloads the palette via SIGUSR1.
After installing this version, open a new terminal once; images
printed by the previous method do not support this update.

Test: `python terminal/tests/fastfetch-theme.py`. It checks two palettes, the
PNG pixels, the cache, transparent margins, ANSI output, the refresh protocol without
cursor movement, and rejection of invalid colors. `scripts/test-matugen.py`
includes a test with a real Fish that checks the notice persists.
