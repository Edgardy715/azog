<div align="center">

<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/brand/logo/png/readme/logo-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="assets/brand/logo/png/readme/logo-light.png">
  <img src="assets/brand/logo/png/readme/logo-card.png" alt="Azog" width="340">
</picture>

<br>

**A desktop in a liquid state.**

A Quickshell desktop shell for Hyprland, shaped by the way mercury moves.<br>
One bead. Connected surfaces. Color taken from your own wallpaper.

<br>

[![Status: pre-release](https://img.shields.io/badge/status-pre--release-cd715d?style=flat-square)](docs/RELEASE.md)
[![Hyprland · Wayland](https://img.shields.io/badge/Hyprland-Wayland-0e171d?style=flat-square)](docs/INSTALL.md)
[![Qt · QML](https://img.shields.io/badge/Qt-QML-0e171d?style=flat-square)](docs/SHELL_ARCHITECTURE.md)
[![License: MIT](https://img.shields.io/badge/license-MIT-0e171d?style=flat-square)](LICENSE)

[In motion](#in-motion) · [Elements](#elements) · [Install](#install) · [Configure](#configure) · [Architecture](#architecture) · [Docs](#documentation)

<br>

https://github.com/user-attachments/assets/b69e5545-840b-4077-ac89-4e35d90e9393

<sub>The 3-minute take: one recording, no cuts, with sound.</sub>

</div>

<br>

## The idea

*Azogue* is an old Spanish word for mercury: a liquid metal whose drops find each other and become one. Azog brings that behavior to the desktop. A single compact surface opens into controls, media and activities, and every part of the shell shares one language of shape, material and motion.

Hence the name and the mark: a drop merging into a bead. The shell is designed as one body rather than a collection of widgets.

> [!NOTE]
> **Azog is preparing its first standalone release.** The source and the installer are available in this private repository. Hardware coverage and release recordings are still on the [release checklist](docs/RELEASE.md).

## In motion

Short clips of what the video above skips, recorded live on a real desktop.

<img src="docs/media/gifs/wallpaper.gif" alt="Choosing a wallpaper in Cinnabar: the desktop and the palette change together">
<br><b>Wallpapers.</b> Pick one and the palette follows.

<table>
<tr>
<td width="50%" valign="top">
<img src="docs/media/gifs/notif.gif" alt="Notifications arriving as toasts, then the notification center">
<br><b>Notifications.</b> Toasts from the Bead, then a center to clear them.
</td>
<td width="50%" valign="top">
<img src="docs/media/gifs/actions.gif" alt="The launcher in actions mode after typing the greater-than sign">
<br><b>Actions.</b> Type <code>&gt;</code> in the launcher.
</td>
</tr>
<tr>
<td valign="top">
<img src="docs/media/gifs/shortcuts.gif" alt="The shortcuts overlay showing keybinds on a keyboard map">
<br><b>Shortcuts.</b> Every keybind on a keyboard map.
</td>
<td valign="top">
<img src="docs/media/gifs/perf.gif" alt="The performance center on its overview page">
<br><b>Performance.</b> CPU, memory, GPU, network and disk.
</td>
</tr>
</table>

<a id="elements"></a>

## The elements

<table>
<tr>
<td width="50%" valign="top">

#### Bead
**The desktop, condensed.**

The main pill gathers workspaces, status and live moments into one compact home. From it open the launcher, calendar, notifications, clipboard and quick controls. Compact or split layouts are set in Crucible.

<img src="docs/images/bead.webp" alt="The Bead with the quick settings open beneath it">

</td>
<td width="50%" valign="top">

#### Amalgam
**Motion with a common body.**

The liquid-body engine connects the shell’s shapes and reactions. Music, pointer and system events all move through the same material. Reduced-motion and reduced-transparency settings tune it down.

<img src="docs/images/amalgam.webp" alt="The media card open from the Bead, showing the current track and controls">

</td>
</tr>
<tr>
<td valign="top">

#### Crucible
**Refine your environment.**

The settings application covers appearance, modules, gestures, paths and preferences. Changes are kept as a session draft until you save or discard them. The same settings schema powers the IPC interface.

<img src="docs/images/crucible.webp" alt="Crucible, the settings application, on the Appearance page">

</td>
<td valign="top">

#### Cinnabar
**Color, extracted from your world.**

Choose a wallpaper and Matugen extracts its palette. Azog publishes complete palette generations and reloads its colors, so every surface stays tied to the image you chose.

<img src="docs/images/cinnabar.webp" alt="Cinnabar, the wallpaper picker, with the palette taken from the chosen image">

</td>
</tr>
</table>

## More than a bar

| Area | What lives here |
| :--- | :--- |
| **Workspace** | Workspace styles, app launcher, overview, shortcuts and multi-monitor routing |
| **Sound** | MPRIS media controls, artwork, lyrics, mixer and audio visualizations |
| **Everyday controls** | NetworkManager, brightness, power, Bluetooth and session controls |
| **Moments** | Notifications, calendar, clipboard, tracked activities and device events |
| **Tools** | File browser, recording surfaces, performance center and update interface |
| **Personalization** | Wallpaper palette, typography, scaling, material, layouts and motion |

Each feature depends on its system service or optional helper; see the [dependency and integration guide](docs/INSTALL.md). A feature being present in the interface does not guarantee it is supported on every machine.

<a id="install"></a>

## Install

**From a plain Arch Linux console to a finished desktop in four lines.** Log in as your normal user, connect to the network and run:

```bash
sudo pacman -S --needed git
git clone https://github.com/Edgardy715/azog.git
./azog/install.sh --full
sudo reboot
```

The installer shows what it will do, asks to continue and offers to reboot. At the login screen, sign in and Azog is ready: Hyprland, the Bead, a wallpaper with its own palette, a terminal, a browser, and network, Bluetooth and audio controls. Press **Super+S** for apps and **Super+K** for every shortcut. Expect 15–25 minutes, mostly downloads and compilation.

`--full` does five things:
- installs the official Arch packages;
- builds Azog’s native helpers;
- writes a starter Hyprland config with your keyboard layout (or, after a backup, adds Azog to your existing config);
- installs the SDDM login screen with Azog's theme;
- enables the system services Azog controls.

Already on Hyprland? `./install.sh --with-rust` installs only Azog and leaves your packages and config alone. Every option is covered in the [installation guide](docs/INSTALL.md).

While the repository is private, cloning requires access to it. Keep the checkout where you cloned it: the installation links to its source files.

<details>
<summary><strong>Daily commands</strong></summary>

```bash
azog                              # Start the shell (one instance)
azog setup                        # Open the first-run setup (azog preview tries it in a window)
azog launcher                     # Open a surface: launcher, wallpaper, settings, clipboard... (azog help)
azog reload                       # Reload the running shell
azog lock                         # Lock the session
./install.sh --check              # Check installed links and prerequisites
./scripts/update.sh --with-rust   # Update source and rebuild native helpers
./install.sh --uninstall          # Remove everything Azog added; keep packages and your settings
```

On an existing desktop, use `--session` (or add `pcall(require, "azog")` to your `hyprland.lua`). It autostarts Azog, its wallpaper daemon and clipboard history, and adds the Super+S launcher and the other [shortcuts](docs/INSTALL.md#session-integration). Run only one bar or notification service at a time so their surfaces don't compete.

</details>

<details>
<summary><strong>Why clone instead of downloading a ZIP?</strong></summary>

A Git checkout gives Azog’s update interface an upstream branch to check against. A ZIP works for a manual installation but has no update history. Native modules are built locally instead of being shipped as machine-specific binaries.

</details>

<a id="configure"></a>

## Configure

Open **Crucible** for the full settings interface. Settings live in `~/.config/azog/shell.json`, with an `isla` compatibility link for existing internal readers. `AZOG_CONFIG` selects an alternative file.

A small configuration is enough; omitted fields fall back to validated defaults:

```json
{
  "version": 1,
  "appearance": {
    "barLayout": "compact",
    "workspaceStyle": "dots",
    "reduceMotion": false
  }
}
```

Read and edit the running configuration over IPC:

```bash
azog config schema
azog config get
azog config update '{"appearance":{"reduceMotion":true}}'
azog config save
```

[Configuration reference →](docs/CONFIGURATION.md)

<a id="architecture"></a>

## Architecture

```text
azog/
├── bar/                  QML application, services, surfaces and regression fixtures
│   ├── Singletons/       Settings schema, configuration, theme and service adapters
│   ├── components/       Composable visual components
│   ├── body/             Amalgam liquid-body engine
│   ├── fluid/            Geometry, material and motion primitives
│   ├── settings/         Crucible settings application
│   ├── services/         Python bridges and native helper sources
│   ├── surfaces/         Feature presentation boundaries
│   ├── windows/          Window composition and monitor routing
│   └── tests/            Contract, integration and runtime checks
├── wpscan/               Qt wallpaper scanner source; compiled during installation
├── rust/                 Optional audio and clipboard accelerators
├── scripts/              Installation, updates, builds and verification
├── hypr/                 Shell integration helpers; no personal compositor config
├── matugen/              Palette generator and native templates
├── fish/                 Command entry points kept at their compatible paths
├── assets/               Brand identity, default wallpaper and bundled OFL fonts
├── docs/                 Installation, configuration, architecture and release guide
└── install.sh            Installation entry point
```

Services own external integrations; composition passes data to visual components. `Settings.js` owns defaults and validation, `Config` owns the draft and persistence, and `Flags` stays a read-only facade. Runtime paths were kept unchanged during extraction so imports and helper resolution remain stable.

[Architecture and extension rules →](docs/SHELL_ARCHITECTURE.md)

<a id="documentation"></a>

## Documentation

| I want to… | Start here |
| :--- | :--- |
| Install, update or remove Azog | [Installation](docs/INSTALL.md) |
| Change settings or automate the shell | [Configuration & IPC](docs/CONFIGURATION.md) |
| Understand the code | [Architecture](docs/SHELL_ARCHITECTURE.md) |
| Run checks or work on a feature | [Development](docs/DEVELOPMENT.md) |
| Know what is ready for launch | [Release checklist](docs/RELEASE.md) |
| Use the logo or the naming system | [Logo kit](assets/brand/logo/README.md) · [Brand](docs/BRAND.md) |
| Check bundled licenses | [Third-party notices](docs/THIRD_PARTY.md) |

## Logo

<img src="assets/brand/logo/png/azog-icon-180.png" alt="" width="56" align="left">

A small drop of mercury merging into a bigger one. It is drawn in a single flat color, so it can take any color from the palette.

Files and usage rules are in the [logo kit](assets/brand/logo/README.md): SVG and PNG versions for light and dark backgrounds, app icons, a favicon and a reveal animation.

<br clear="left">

## Release state

Azog was extracted from the shell in egaldidots into its own repository. This is a pre-release checkout with no stable-version compatibility promise yet. Hardware behavior, session security, portal integration and the first-boot experience still need validation on the intended system.

The feature gallery and the showcase video are done. The next milestone is a reproducible clean installation. The concrete gates are in the [release checklist](docs/RELEASE.md).

<br>

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/brand/logo/png/readme/mark-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="assets/brand/logo/png/readme/mark-light.png">
  <img src="assets/brand/logo/png/azog-icon-64.png" alt="" width="28">
</picture>

**Azog** · from *azogue*, mercury.

[MIT license](LICENSE) · [Dependency notices](docs/THIRD_PARTY.md)

</div>
