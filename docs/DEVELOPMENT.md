# Development

Use an isolated checkout and temporary configuration. Do not aim fixtures at your personal settings or stop your running shell to execute a test suite.

## Fast checks

From the repository root, with Python 3.11+, Node.js, jq and ripgrep:

```bash
python3 scripts/test-install.py
python3 scripts/test-matugen.py
sh bar/tests/verify-config.sh
node bar/tests/palette.cjs
node bar/tests/media-source.cjs
node bar/tests/lyrics.cjs
python3 bar/scripts/test-hypr-binds.py
python3 bar/scripts/test-hypr-plugins.py
```

Installer tests use temporary HOME/XDG directories and mocked build commands. They verify deployment behavior, not a complete graphical session. The source checks run on CI. No real package upgrade, lock, reboot or logout belongs in CI.

## Native builds

```bash
./scripts/build-wpscan.sh
./install.sh --with-rust
```

The first command publishes Wpscan under `$XDG_DATA_HOME/azog/qml/Wpscan`
(default `~/.local/share/azog/qml/Wpscan`). Wpscan requires CMake, Ninja, a C++ compiler and Qt 6.10+ development modules matching your Quickshell runtime. Rust helpers use their committed Cargo lockfiles. Build products stay ignored.

## Runtime tests

The [runtime test catalog](../bar/TESTING.md) describes individual fixtures. Tests requiring Hyprland, PipeWire, D-Bus, NetworkManager or a virtual input device must run on a suitable Wayland session. Some historical comparison modes need baseline archives from the original dotfiles repository; those archives are deliberately not shipped in this distribution.

Run native fixtures serially when focus or compositor input is involved. Use `AZOG_CONFIG` with an absolute temporary path for isolation. Offscreen rendering cannot certify pointer capture, focus, blur, lock security, timing or physical display smoothness.

## Changes

Keep source changes focused. Preserve the schema/composition boundaries in [architecture](SHELL_ARCHITECTURE.md), exercise relevant failure paths and attach reproduction steps plus environment details to bug reports. Include native screenshots or recordings for visual changes, excluding private desktop content.

The standalone repository has a fresh history. The initial snapshot's provenance is recorded in [architecture](SHELL_ARCHITECTURE.md#source-provenance). Never commit generated caches, local configuration, credentials, compiled native modules or benchmark output.
