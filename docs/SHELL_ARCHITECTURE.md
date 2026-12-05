# Shell architecture

Azog is a QML application hosted by Quickshell, with Python process bridges, a Qt wallpaper scanner and optional Rust helpers. The standalone repository keeps runtime-relative paths from the original shell while separating its installation from personal desktop dotfiles.

## Composition

```mermaid
flowchart TD
    Boot[bar/shell.qml] --> Runtime[ShellRuntime]
    Runtime --> Router[SurfaceRouter]
    Runtime --> Windows[Per-monitor windows]
    Router --> Overlay[BeadOverlay]
    Windows --> Overlay
    Overlay --> Bead[Bead / Pill]
    Overlay --> Surfaces[Feature surfaces]
    Surfaces --> Views[Views and components]
    Schema[Settings.js] --> Config[Config]
    Config --> Flags[Read-only Flags]
    Config --> Views
    Services[Service adapters] --> Overlay
    Overlay --> Views
```

`bar/shell.qml` boots composition and IPC. `ShellRuntime` binds external integrations and per-monitor state. `SurfaceRouter` owns navigation and active-monitor decisions. `BeadOverlay` composes windows, input policy and feature surfaces. Visual leaves receive properties and emit signals; they do not independently discover MPRIS players or start CAVA.

## Contracts

| Layer | Responsibility |
| --- | --- |
| `Singletons/Settings.js` | Versioned defaults, validation and editor metadata |
| `Singletons/Config.qml` | File and IPC adapter; draft, update, discard and save |
| `Singletons/Flags.qml` | Read-only compatibility view of effective settings |
| `Singletons/Theme.qml` | Semantic visual tokens derived from the palette |
| `components/Pill.qml` and composition | Bead presentation and shared layout |
| `body/` | Amalgam body geometry and reactions |
| `fluid/` | Shared motion, geometry and material primitives |
| `surfaces/` | Feature presentation boundaries |
| `services/`, `scripts/` | External processes, protocols and system adapters |
| `settings/` | Crucible controls and settings navigation |

Geometry has shared authorities: `PillGeometry`, `SurfaceGeometry`, `PillMorphMotion` and `OverlayInputPolicy`. Keep hit regions, reservation, window geometry and visible transitions consistent. Do not fix one layer by duplicating constants in another.

## Persistence and integrations

Config format version 1 preserves unknown keys, validates known fields and supports partial documents. Save uses staged replacement and conflict detection, without a cross-process writer lock. Use `Config.update`, `discard` and `save`; leaf controls must not write configuration files directly.

The Matugen generator publishes complete, versioned palette generations through an atomic current link. `Config.paletteFile` and `IslaPalette` consume the canonical palette. Wallpaper changes share one apply helper across entry points.

Wpscan is a locally compiled Qt QML module. Build it against the installed Qt; do not commit developer-built shared objects. Optional Rust helpers accelerate selected backends; Python remains available for audio/clipboard. Files mutations use their own Rust helper and need its build. `rust/bridges` (`scripts/build-bridges.sh`, installed as `isla-bridges`) replaces the artwork-palette, theme-wallpaper and device-storage Python bridges; the `.sh` wrappers beside them run the binary when present and fall back to the Python scripts, which stay as the reference. `python3 bar/tests/bridges-rs.py` checks both behave the same.

## Why some names still say Isla

Azog is the public project. Bead, Amalgam, Crucible and Cinnabar are its brand vocabulary. QML types, IDs, helper protocols and some environment variables retain older names to preserve existing settings and test contracts. Renaming them is a separate migration, not a packaging prerequisite.

The `bar/`, `hypr/.config/hypr/scripts/`, `matugen/.config/matugen/` and command entry-point paths are retained because helper resolution uses them. No personal Hyprland, Fish, Neovim or Kitty configuration is installed.

## Working rules

1. Wire global services at composition and pass explicit data into components.
2. Add settings in the schema; keep validation and metadata together.
3. Keep external process ownership and cleanup explicit.
4. Test failure paths and interrupted motion, not only the settled state.
5. Treat offscreen checks as contract checks; validate input and visuals in native Wayland.

See [development](DEVELOPMENT.md), [configuration](CONFIGURATION.md), the [motion language](../bar/fluid/MOTION_LANGUAGE.md) and the [Amalgam notes](../bar/body/README.md).

## Source provenance

The initial standalone source snapshot comes from the Azog shell in `Edgardy715/egaldidots`, revision `047ce0a71290441b7d096b128e2699004bf62c8d`, including local fixes for Azog data/state compatibility and launcher paths. Personal dotfiles, historical benchmark archives and compiled wallpaper-scanner binaries are excluded. The MIT license remains with the source.
