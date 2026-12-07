# Install Azog

## From a fresh Arch install (recommended)

Start from a plain Arch Linux console: a normal user with `sudo`, a working
network connection and nothing else. [`archinstall`](https://wiki.archlinux.org/title/Archinstall)
with the *Minimal* profile, *NetworkManager* and *PipeWire* is a good base.
Then type four lines:

```sh
sudo pacman -S --needed git
git clone https://github.com/Edgardy715/azog.git
./azog/install.sh --full
sudo reboot
```

The installer lists what it will do (and warns about NVIDIA, laptop, high-resolution
and virtual-machine setups) and asks before starting; at the end it offers to
reboot only when something changed that needs one (new kernel, login screen,
login shell or NetworkManager). After the reboot the SDDM login screen appears: sign in and
Hyprland and Azog start by themselves. Press **Super+S** for apps, **Super+K** to see every shortcut and
**Super+Return** for a terminal. The whole run takes about 15–25 minutes, mostly
downloads and compilation; `sudo` asks for your password once or twice.

`--full` does the following, and each part is also available on its own:

| Option | What it does |
| --- | --- |
| `--deps` | Updates the system and installs [`scripts/arch-packages.txt`](../scripts/arch-packages.txt) with `pacman` (official repositories only, including Kitty, Firefox and fonts). |
| `--with-rust` | Builds the native audio, Cava, clipboard, Files and performance helpers. |
| `--session` | Writes a starter `hyprland.lua` when you have none (or yours is empty or holds only Azog's line), using your console keyboard layout, or adds Azog to your existing one after a backup. Creates a Kitty config with palette colors and a `hypridle.conf` (lock after 10 minutes and before sleep, screens off after 15) if you have none, adds Files and Crucible to the app launcher (and hides the CMake and V4L2 developer tools pulled in as dependencies), copies the default wallpaper to `~/Wallpapers` and creates its palette, and starts Hyprland after login on tty1 (Bash or Zsh; added to your existing login profile, never through a symlink). |
| `--login-screen` | Installs the SDDM login screen with Azog's theme (colors and wallpaper follow your palette), enables it and preselects the Hyprland session. When it is on, the console autostart below is not written; if the login screen cannot be installed, the console autostart is used instead. |
| `--yes`, `-y` | Skips the confirmation and the reboot question (for scripts). |
| `--services` | Enables Bluetooth and power profiles now, and NetworkManager from the next boot. If `systemd-networkd`, `iwd` or `dhcpcd` manage the network, they are disabled at the same time, so the current connection keeps working until the reboot. |

`--session` adapts the starter files to the machine. On a laptop (a battery is
present) it locks after 5 minutes, turns the screen off after 10 and suspends
after 30, binds the lid switch so that closing the lid with an external display
turns only the built-in panel off (Super+Alt+D does the same by hand), and adds
the brightness keys when a backlight exists. On a desktop it locks after 10
minutes, turns the screen off after 15 and never suspends. An existing
`hyprland.lua` or `hypridle.conf` is not changed; add those lines yourself from
`hypr/azog-starter.lua` if you want them.

The installer never runs as root. Your existing files are kept: Hyprland's own
generated example config is the only file it replaces, because its Super+M binding
would exit the session. Backups go to `~/.local/state/azog/backups`.
The starter config is yours afterwards; `--uninstall` removes it only while it is
unchanged and puts back the file it replaced.

### Try it in a virtual machine

This path is tested end to end with the Arch ISO 2026.11.01 and `archinstall` 4.5
(UEFI, 2 CPUs, 4 GB of RAM, 25 GB disk, Latin American keyboard), with both a plain
`virtio-vga` display (software rendering) and `virtio-vga-gl` (3D acceleration).
In virt-manager or GNOME Boxes:

1. Create a VM from the Arch ISO with at least 4 GB of RAM, 20 GB of disk and a
   *Virtio* video device (enable 3D acceleration if your host offers it).
2. Boot the ISO, run `archinstall` and choose: profile *Minimal*, a user account
   with *sudo* rights, network *NetworkManager*, audio *PipeWire*.
3. Reboot into the new system, log in as your user and type the four lines above.
4. After the second reboot, sign in at the Azog login screen.

On that VM `--full` took 5 to 8 minutes on a fast connection and asked for the
`sudo` password once. The keyboard layout chosen in `archinstall` carries over to
the login screen and the desktop. A Wi-Fi laptop
needs the same steps: connect with `iwctl` on the ISO before `archinstall`, and
with `nmtui` after its reboot.

### If something goes wrong

| Symptom | Fix |
| --- | --- |
| `sudo is not installed` | As root: `pacman -S sudo`, then add your user to the `wheel` group and allow it with `EDITOR=nano visudo`. |
| "Login screen not installed" at the end | The desktop still starts from the console on tty1. Fix the reported cause and run `./azog/install.sh --login-screen`. |
| A download or build step fails | Run the same command again: every step is safe to repeat and skips what is already done. |
| The desktop looks plain (square corners, no animations) | Your `hyprland.lua` lacks the starter settings. Move it aside and run `./azog/install.sh --session`. |
| `pkexec` rejects a correct password (journal: `No session for cookie`) | Seen with polkit 128 on a plain Arch VM image without Azog, so it does not come from Azog. Use `sudo`, or check your polkit packages. |
| You want your old desktop back | `./azog/install.sh --uninstall`, then reboot. |

## Dependencies

Azog targets Arch Linux with Hyprland 0.55 or later (Lua configuration),
graphics drivers, a D-Bus session, PipeWire and WirePlumber. Wpscan is compiled
locally and requires **Qt 6.10 or later**, CMake, Ninja and a C++17 compiler.
Quickshell and Wpscan must use compatible system Qt libraries. Rebuild after a Qt
upgrade.

The package list lives in [`scripts/arch-packages.txt`](../scripts/arch-packages.txt).
Install it yourself instead of using `--deps` with:

```sh
grep -v '^#' scripts/arch-packages.txt | sudo pacman -Syu --needed -
```

The UI fonts Google Sans Flex and Rubik (SIL Open Font License) and the
Material Symbols Rounded icon font (Apache-2.0) are bundled and linked into
`$XDG_DATA_HOME/fonts/azog`. Azog provides its own
notifications and PolicyKit agent; stop competing notification daemons before
starting it. Bluetooth, networking, power and removable-drive controls need their
system services (see `--services`). Optional portal setup has additional
`python-dbus` and `python-gobject` requirements and is not installed automatically.

## Install on an existing desktop

From this checkout, without touching packages, services or your Hyprland config:

```sh
./install.sh --with-rust
export PATH="$HOME/.local/bin:$PATH"
azog
```

The default install checks essential command availability and builds Wpscan. It
does not change the wallpaper or generate a palette. To seed a palette explicitly:

```sh
./install.sh --wallpaper /absolute/path/to/image.jpg
```

This runs the existing palette generator with `--seed`: it writes Matugen palette
outputs/cache and GTK 3/4 dark-mode settings, without applying a live wallpaper
or reloading clients. These generated user settings are retained on uninstall.

## Session integration

Azog targets Hyprland 0.55 or later with a Lua configuration. The installer links
[`azog.lua`](../hypr/.config/hypr/azog.lua) to `$XDG_CONFIG_HOME/hypr/azog.lua`
and edits your config only with `--session` or `--full`. Otherwise enable it once
you have tested the shell, by adding this line to `hyprland.lua`:

```lua
pcall(require, "azog")
```

On the next Hyprland start it launches Azog, the `awww` wallpaper daemon (and
restores the wallpaper of the current palette) and the `cliphist` watchers used by
the clipboard surface. Window borders follow the wallpaper palette and the Bead
gets frosted-glass blur. It also adds these shortcuts:

| Keys | Action | Keys | Action |
| --- | --- | --- | --- |
| Super+S | Launcher | Super+I | Settings (Crucible) |
| Super+W | Wallpapers | Super+K | Shortcut explorer |
| Super+N | Notifications | Super+V | Clipboard |
| Super+U | Utilities | Super+M | Session |
| Super+C | Connectivity | Super+L | Lock |
| Super+A | Mixer | Super+E | Files |
| Alt+Tab | Recent windows | | |

Hold Alt and press Tab to cycle through recent windows in the Bead. Shift+Tab
cycles backward, releasing Alt focuses the selection, and Esc cancels.
Hyprland tracks Alt release even while the shell is loading. It resets the
shortcut submap on completion, cancellation or after eight seconds.

Remove from your own config any duplicate autostart of `awww-daemon`, `cliphist`
or another bar. To use different keys, copy `azog.lua` under another name, edit
it and require that file instead. Commands use absolute `~/.local/bin` paths, so
they do not depend on Hyprland's PATH. Crucible lists these live shortcuts
read-only; editing shortcuts from Crucible needs the egaldidots `binds.lua`
module. The starter config adds window basics: Super+Return terminal, Super+B
browser, Super+Q close, Super+F fullscreen, Super+T float, Super+1–0 workspaces,
Super+arrows focus and Super+Shift+Escape leaves Hyprland. Print selects a region
for a screenshot, and Shift+Print captures the focused monitor.

`azog.lua` starts `hypridle` when `hypridle.conf` exists. Without `--session`, write your own: its lock command can be `azog-lock`, and on Hyprland 0.55+ DPMS commands use `hyprctl dispatch 'hl.dsp.dpms({action="off"})'`. Azog's lock launcher falls back to `hyprlock` when needed; keep a working Hyprlock setup and PAM configuration.

## Rust helpers

For the full feature set, the README recommends the native helpers:

```sh
./install.sh --with-rust
```

This opt-in requires an existing Rust/Cargo toolchain. Cargo may fetch locked
crate dependencies. It builds the audio, Cava and clipboard accelerators, plus
`bar/services/files-helper` and `bar/services/perf-sampler`. The latter two
binaries remain in their checkout's `target/release` directories, where runtime
code expects them. Files mutations require the Files helper; build it before
using copy, move, trash, rename, mkdir and undo. To build just that helper:

```sh
cargo build --release --locked --manifest-path bar/services/files-helper/Cargo.toml
```

For a Python Files helper override, set `ISLA_FILES_HELPER` to the absolute path
of `bar/services/files_helper.py` in your checkout before starting Azog. Rust is
not required for the default shell installation.

## Existing configurations and migration

Close Azog/Isla before installing or migrating an existing account. All four XDG
roots are supported, including absolute custom `XDG_CONFIG_HOME`,
`XDG_CACHE_HOME`, `XDG_DATA_HOME` and `XDG_STATE_HOME`. Their defaults are the usual
locations under HOME. The command directory is always `~/.local/bin`.

If an `isla` directory exists without an `azog` directory in the same root, it is
moved to `azog`. Each root gets an exact `isla -> azog` compatibility link,
including a fresh config/cache installation. A foreign or broken symlink counts
as a conflict. Existing `azog` application directories and installation parent directories must
be real directories. Parent symlinks are refused, even with `--replace`, to avoid
changing another dotfiles checkout through a directory link. Native build output
parents and Cargo target trees are checked before installation changes anything;
the standalone build scripts apply the same checks. Symlinks inside those output
paths must be resolved manually; `--replace` does not override these guards.
When both real directories exist, resolve the contents manually or explicitly
back up the conflicting legacy directory with `--replace`.

The installer refuses conflicting paths before linking anything. To replace
those specific paths after reviewing them:

```sh
./install.sh --replace
```

Conflicts are moved into private, uniquely named directories under
`$XDG_STATE_HOME/azog/backups` (default `~/.local/state/azog/backups`). A JSON
manifest in the same application state directory records installed links and
backup locations. Link/backup intent is saved before mutation so interrupted
installs can be retried or uninstalled. Keep that manifest and the backups for uninstall/recovery.
Unrelated files in Matugen, Hyprland and Quickshell directories are retained.
The linked paths are:

- `$XDG_CONFIG_HOME/quickshell/azog`.
- `~/.local/bin/azog`, `azog-lock`, `azog-sudo-askpass`, `azog-files`,
  `azog-activity`, and the three legacy `isla*` launcher aliases.
- `$XDG_DATA_HOME/quickshell-lockscreen/lock.sh`.
- `$XDG_CONFIG_HOME/hypr/scripts/apply-wallpaper.sh` and `lock-mpris.py`.
- `$XDG_CONFIG_HOME/hypr/azog.lua` (inactive until required).
- `$XDG_DATA_HOME/fonts/azog` (bundled fonts).
- `$XDG_CONFIG_HOME/matugen/config.toml`, `generate.py` and the dedicated
  `templates` folder.
- The four `isla -> azog` compatibility links described above.

The Wpscan build is published under `$XDG_DATA_HOME/azog/qml/Wpscan`. Existing
built modules are replaced only after a successful build. A build or palette
failure returns an error; the completed links and manifest remain available for
a retry or uninstall. No shell/session process is restarted.

## The `azog` command

`azog` starts the shell and drives it while it runs, so shortcuts and scripts do not need Quickshell's long IPC syntax:

```sh
azog                       # start the shell (one instance)
azog setup                 # first-run setup on the focused monitor
azog preview               # the setup in a window; nothing is saved
azog launcher              # open or close a surface: launcher, wallpaper, notifs, utils,
                           # connectivity, mixer, shortcuts, clipboard, session, overview,
                           # media, calendar, settings
azog files ~/Documents     # file explorer; azog perf processes for the performance center
azog reload                # reload the running shell
azog lock                  # lock the session
azog theme set nord        # also: list, current, next
azog wallpaper next        # also: prev, random, current, list, set ~/Pictures/a.jpg
azog wallpaper set a.jpg DP-2   # that monitor only; azog wallpaper follow DP-2 undoes it
azog screenshot            # region (default) or screen
azog dnd toggle            # do not disturb: also on, off; azog notifs clear
azog session suspend       # also: lock, logout, hibernate, reboot, shutdown
azog snapshot              # snapper snapshot now (btrfs only)
azog migrate --status      # one-time fixes after an update
azog hook theme-set nord   # try one of your hooks (docs/HOOKS.md)
azog brightness up         # also: down, step 10
azog keepawake toggle      # also: on, off
azog config get            # settings over IPC: schema, catalog, validate, update, save
azog ipc <target> <fn>     # any IPC call
azog help
```

If you update from a checkout that linked the shell as `~/.config/quickshell/bar`, run `./install.sh --refresh` once: it links `~/.config/quickshell/azog` and removes the old link it created. Restart the shell afterwards (`azog`).

## Check, update and remove

```sh
./install.sh --check
./install.sh --refresh
./install.sh --uninstall
```

`--check` is read-only: it validates dependencies, exact link destinations and
presence of Wpscan's module metadata/shared libraries. It does not launch the UI,
verify a live session or test the plugin's Qt ABI. `--refresh` performs the normal
installation again, including Wpscan rebuilding, and is safe to repeat. Build
failures are returned to the caller.

Both the built-in shell updater and `./scripts/update.sh` fast-forward the Azog
checkout, rebuild Wpscan and refresh installed links. Existing Rust helpers are
rebuilt automatically; `--with-rust` also enables them on a base install. The UI
reloads the shell after a successful refresh. If building fails after pulling,
fix the reported cause and run `./install.sh --refresh --with-rust` to retry.

On a btrfs root with [snapper](https://wiki.archlinux.org/title/Snapper) set up,
`scripts/update.sh` (and so the built-in updater) first takes a snapshot of every
snapper config, described "Azog: before update from <revision>", when there is
something to pull. It uses the number cleanup algorithm, so snapper prunes old ones.
Without snapper or btrfs it does nothing. If snapper refuses your user, sudo asks
through Azog's password prompt; a snapshot that cannot be taken is a warning, not a
failure. `--no-snapshot` or `AZOG_SNAPSHOT=0` skips it. For package updates install
`snap-pac`, which snapshots every pacman transaction; the updater detects it.

After linking, an update runs the pending [numbered migrations](../migrations/README.md):
one-time fixes that carry an existing install forward (renamed settings, moved
folders). Each runs once, in order; a fresh install records them all as done. A failed
migration stops the ones after it and is reported at the end; fix the cause and run
`azog migrate`, or `azog migrate --skip NNNN` to pass over it. `azog migrate --status`
lists them.

Azog and personal dotfiles are separate repositories: the shell updater follows
the upstream of the checkout containing its resolved script, including when
`~/.config/quickshell/azog` is a symlink. It does not update the personal dotfiles
repository. Edits to tracked files or commits ahead of the upstream block the UI updater; untracked files
(notes, captures) do not.
A personal Hyprland config should call Azog through `~/.local/bin/azog` (`azog launcher`,
`azog lock`, `azog run scrolloverview-toggle.sh`, ...) and `~/.config/quickshell/azog/scripts/`,
never through the checkout path, so it keeps working wherever the checkout lives.
An older real `bar` directory still runs its old checkout until explicitly
migrated; preserve its changes and use the installer's backed-up replacement
flow before expecting it to follow Azog.
A ZIP has no Git upstream and must be updated manually.

`--skip-build` skips Wpscan building (and its presence check with `--check`). Use
it only when supplying a compatible Wpscan module yourself or testing links.
Azog imports Wpscan and needs a compatible module at runtime. `--help` lists all
options; `--rust` is an alias for `--with-rust`.

Uninstall removes only recorded links that still point to their installed
targets, then restores replaced files from backups. If you changed a link after
installation, it is retained and uninstall reports the path; move that replacement
aside and rerun uninstall to finish restoration. Pre-existing exact links that
the installer did not create are retained.

Uninstall also removes what `--session`, `--login-screen` and `--fish` added: the
starter Hyprland config, terminal profile, Kitty and idle configs, launcher entries,
the default wallpaper copy and the console autostart line, each only while it is
unchanged (an edited file is kept and reported). It restores the previous SDDM
theme, disables `sddm.service` and gives back your previous login shell. Installed
packages and system services (NetworkManager, Bluetooth) stay. Application data, caches, generated
palettes, compiled helpers and Wpscan are retained. Migrated directories remain
under `azog`; uninstall does not move user data back to `isla`.

Installer regression checks use a temporary HOME/XDG environment and command
mocks; they do not install into your session:

```sh
python3 scripts/test-install.py
```
