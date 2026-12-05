# Runtime test catalog

Historical benchmark reports and baseline archives mentioned below live in the original egaldidots repository. They are not bundled in Azog. For the maintained standalone gate, see [development](../docs/DEVELOPMENT.md).

Run commands from the repository root. Python tests that write configuration
use temporary directories; do not point test fixtures at your personal settings.

## Configuration and data

`python bar/tests/launcher-media-clearance.py` (Wayland) closes the launcher
with an isolated MPRIS fixture playing, on the production BeadOverlay, for long
and short visits and under reduced motion. Per frame it asserts that the
unjoined media droplet never overlaps the returning pill and that the pill never
widens after the droplet buds (not even from a launcher-width blip at the
handoff). QtTest failures are not printed under `qs -p`: the runner requires the
final PASS marker.

Settings integration verifies defaults, the removed `pet` workspace style falling back
to the default, temporary persistence/discard and the real editor.

```sh
sh bar/tests/verify-config.sh
node bar/tests/media-source.cjs
node bar/tests/lyrics.cjs
python bar/tests/settings-integration.py
python bar/tests/hyprland-settings.py
python3 bar/scripts/test-hypr-plugins.py
python3 bar/scripts/test-hypr-binds.py
python bar/tests/nmcli-service.py
python bar/tests/brightness-service.py
```

### Recent window switcher (isolated)

```sh
node bar/tests/window-switcher.cjs
sh bar/tests/window-switcher-regression.sh
```

The Node test checks MRU ordering, hidden and untitled windows, empty and single
lists, and wraparound. The offscreen test substitutes `hyprctl` and uses a private
runtime directory. It loads the switcher through the Bead's surface host and
checks quick Alt release, reverse cycling, cancellation and stale client results.

### Displays (isolated)

```sh
python bar/tests/display-settings.py
python bar/tests/displays-ui.py
/usr/lib/qt6/bin/qmllint -I bar bar/Singletons/DisplaySettings.qml bar/settings/DisplaysPage.qml bar/settings/DisplayArrangement.qml bar/settings/EdotsWindow.qml bar/tests/displays-regression.qml
```

`display-settings.py` uses a fake `hyprctl`, temporary configuration and a real
15-second deadline. It checks monitor reads, live preview, mode validation,
last-active protection, rollback (including bridge death), atomic persistence,
hotplug and the internal-panel policy. Mirror coverage includes applying/removing,
self/cycle rejection, inactive or disconnected sources, source-disable rejection,
source-first restore, missing-source fallback, preservation of an internal mirror
source under the laptop policy, and JSON validation/persistence. It also rejects
a saved/preview merged cycle and checks partial rollback after a detach failure.
The fake compositor rejects transient mirror cycles and inactive mirror sources. `displays-ui.py` runs
`tests/displays-regression.qml` offscreen with an injected controller and isolated
Config. It checks the list, canvas/list selection, pointer drag, edge snapping,
confirmation, keep/revert, removal, unavailable state and Settings search. Mirror
checks cover the translated selector, active-source choices, dimmed stacking,
chain/cycle-safe geometry and blocked pointer/keyboard movement.
It also connects the production `DisplaySettings` singleton to the Python bridge
with fake `hyprctl`, checking preview, countdown, save and rollback end to end.
Set `ISLA_TEST_OUTPUT=/tmp/azog-displays-images` to keep the desktop/narrow captures.
No test changes real monitor configuration.

Primary display coverage checks version-1 JSON without `primary`, external-first
resolution (eDP/LVDS/DSI are internal), inactive/disconnected fallback, immediate
`setPrimary` validation and persistence, preservation through preview/save/revert,
and restore with and without `--focus`. QML checks the marked, disabled primary
action, keyboard selection and canvas label; the production bridge test verifies
immediate persistence without starting a preview.

`primary` is a top-level connector name in the existing version-1 document.
Restore resolves it after applying monitor settings and enables one cached
workspace-1 rule, reusing handles on repeated hotplug calls. Only the
`hyprland.start` hook passes `--focus`; reload/hotplug do not request focus.
Installed `/usr/share/hypr/stubs/hl.meta.lua` declares
`HL.WorkspaceRuleSpec.default`, `workspace` and `monitor`, plus
`HL.WorkspaceRule.set_enabled`. Focus uses `hl.dispatch(hl.dsp.focus(...))`.

Validation (2026-11-18, `feat/displays-primary`): bridge, offscreen UI/production
integration, `sh bar/tests/verify-config.sh`, Hyprland settings and
`timeout 90 quickshell -p azog/overlay-input-policy-regression.qml` PASS. The last
two ran with the private runtime/offscreen environment below. Direct Qt 6
`qmllint` also included `bar/shell.qml`, `bar/components/ShellRuntime.qml` and
`bar/windows/BeadOverlay.qml`: no errors or new warnings against the pre-change
baseline. A local Lua double verified repeated primary changes reuse two handles
and enable only the selected rule. Desktop/narrow primary captures were inspected.
Real session startup, compositor rule application and physical monitors were not
tested; no live-session commands or personal configuration writes were performed.

For a sandbox without a writable session runtime, run the Hyprland settings test
with a private runtime directory and offscreen rendering:

```sh
mkdir -p /tmp/azog-hypr-runtime
chmod 700 /tmp/azog-hypr-runtime
XDG_RUNTIME_DIR=/tmp/azog-hypr-runtime QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QPA_PLATFORMTHEME=basic DISPLAY= python bar/tests/hyprland-settings.py
```

The local monitor reference (`~/.agents/skills/hyprland/references/monitors.md`)
declares `mirror` as a string with an empty default and demonstrates
`hl.monitor({ ..., mirror = "DP-2" })`. Installed Hyprland 0.57.2 metadata
(`/usr/share/hypr/stubs/hl.meta.lua`, `HL.MonitorSpec`) declares the string field;
`/usr/include/hyprland/src/config/shared/monitor/MonitorRule.hpp` initializes
`m_mirrorOf` to `""`. The bridge sends `mirror = ""` to remove mirroring,
through the existing preview/15-second confirmation flow. No real compositor
mutation is part of these tests.

Validation (2026-11-18, `feat/displays-mirror`): display bridge and offscreen UI
suites PASS; `sh bar/tests/verify-config.sh` PASS; Hyprland settings suite PASS
with the private runtime above. Direct Qt 6 `qmllint` reports no errors in either
HEAD or the modified files; existing import, unqualified-access and layout
warnings remain (the `/usr/bin/qmllint` launcher returned 255 without diagnostics,
so `/usr/lib/qt6/bin/qmllint` was used). Mirror, selector and narrow screenshots
were inspected offscreen. Hardware output/mode acceptance remains unverified.

The runtime transport uses `hyprctl eval` with `hl.monitor` for Lua-configured
Hyprland (see [monitor documentation](https://wiki.hypr.land/configuring/core/monitors/)
and [hyprctl documentation](https://wiki.hypr.land/configuring/advanced-configuration/using-hyprctl/)).
`azog.lua` restores `~/.config/azog/monitors.json` on startup/reload/hotplug through
the same helper. Confirmed connector overrides take precedence over the eDP
fallback; the last remaining output stays enabled. IPC reports active VRR,
so an existing fullscreen-only VRR policy cannot be inferred; untouched VRR
settings are preserved. Hardware mode acceptance and physical output recovery
still require a separate real-monitor check.

The configuration gate includes settings validation, component boundaries and
the calculator parser. The integration test runs the QML settings service and
checks IPC, reloads, conflicts and atomic saves.

## Performance and process lifetime

`python bar/tests/settings-navigation-performance.py --rounds 2 --output
/tmp/settings-navigation.json` (one line) alternates isolated Wayland copies of
the current and frozen baseline Edots navigation. It records driver intervals
and private Config call counters; these are not physical display FPS. The
`--baseline-lazy-check` mode verifies that the old row creates hidden editors.
Run controls/UX Wayland fixtures serially to avoid focus interference.

```sh
python bar/tests/sample-process.py --self-test
python bar/tests/session-soak.py --self-test
python bar/tests/cava-stream.py
python bar/tests/cava-envelope.py
python bar/tests/cava-backend.py
ISLA_CAVA_RUST_BINARY="$HOME/.local/share/isla/bin/isla-cava-stream" python bar/tests/cava-rust-lifecycle.py
python bar/tests/nmcli-lifetime.py
python bar/tests/audio-lifetime.py
QT_QPA_PLATFORM=wayland python bar/tests/qml-performance.py --output /tmp/isla-qml-performance
python bar/tests/wallpaper-scanner-async.py --build /tmp/isla-wpscan-test
ISLA_WPSCAN_BUILD=/tmp/isla-wpscan-test python bar/tests/wallpaper-scanner.py
```

`rolling-elastic-regression.qml` covers RollingNumber (direction follows the value,
queued rolls burst, `immediate` is 1:1, reduced motion is static) and the rubber band
of `Slider` and `AudioFader` (value clamps, stretch is bounded, spring returns).

The Cava envelope and discovery tests use synthetic data and fake producers;
they never capture personal audio. `nmcli-lifetime.py` checks graceful quit,
SIGTERM, hot reload and monitor restart using fake NetworkManager commands.
`desktop-status-audio-rebind-regression.qml` tests observer replacement with
mock devices. `desktop-status-capslock-regression.qml` drives Caps Lock
from fake sysfs LEDs (discovery, OR across keyboards, removal, hyprctl fallback). The native scanner test checks stale scans, coalescing, reentry
and destruction while work is active.

`wallpaper-scan-benchmark.py --build /tmp/isla-wpscan-test` measures call latency,
completion and a QML heartbeat with temporary caches. `sample-process.py --pid
PID --seconds 30 --output /tmp/process.json` reads Linux CPU/RSS/PSS plus
Pss_Anon/Pss_File/Swap/SwapPss (zram swaps cold pages out, so PSS alone falls).
`session-soak.py` also logs `pss_with_swap_kib` and live descendants
(`live_children*`, `tree_cpu_percent`): `child_cpu_ticks` only sees reaped children. For a real
audio-server discovery comparison, `cava-discovery-performance.py --before
/path/to/baseline/cava_stream.py --output /tmp/cava.json` uses an unresolved test
identity and performs read-only queries. Animation-driver/heartbeat intervals
are not display FPS. See `docs/performance-2026-10-21/REPORT.md` for evidence and
the exact baseline source archive.

The hybrid backend's QML caller, exec ownership, fallback and atomic install
are checked by `cava-backend.py` using fake producers. Rust unit tests and clippy
run in `rust/cava-stream` with `cargo test --locked` and
`cargo clippy --locked --all-targets -- -D warnings`. Run the same discovery and
capture regression against the installed helper with `ISLA_CAVA_TEST_BINARY=
/absolute/path/to/isla-cava-stream python bar/tests/cava-stream.py` (one line).
`cava-rust-lifecycle.py` tests forced death, blocked snapshots and stdout using
fake processes. `cava-hybrid-performance.py --rust /absolute/path/to/helper
--seconds 12 --rounds 2 --output /tmp/cava-hybrid.json` compares Python/Rust with
real CAVA and a private inaudible null sink, then removes its stream/module and
checks unchanged defaults. It excludes the shared audio server and tone producer
from process-tree CPU/PSS. See `docs/rust-cava-2026-10-21/REPORT.md`.

The optional peak reducer keeps the Python bridge and its envelope. Build with
`sh scripts/build-audio-peak.sh`. Run `cargo test --locked` and
`cargo clippy --locked --all-targets -- -D warnings` in `rust/audio-peak`.
`python bar/tests/audio-peak.py --library /absolute/path/libisla_audio_peak.so`
checks exact baseline/native/fallback parity including fragmented PCM and
non-finite values. `python bar/tests/audio-peak-install.py` checks atomic install
and preservation after build/copy failures using a fake compiler.
`python bar/tests/audio-peak-qml.py --library /absolute/path/libisla_audio_peak.so`
checks the real QML controller with a private silent monitor, both native and
fallback, including close/reopen and child cleanup. This is offscreen integration,
not visual QA. `audio-lifetime.py` uses fake audio commands to test stdin EOF,
TERM/KILL, a blocked query and subscription EOF, without accessing host audio.
`python bar/tests/audio-peak-performance.py --library /absolute/path/libisla_audio_peak.so
--seconds 12 --rounds 4 --output /tmp/audio-peak.json` (one line) measures complete
feed calls and the real bridge with two private, inaudible meters. It verifies
the loaded library, attack/release, EOF/TERM child cleanup and unchanged defaults.
CPU/PSS excludes the shared server and tone producer; this is not a whole-shell
benchmark. See `docs/rust-audio-peak-2026-10-21/REPORT.md`.

## Installer and authentication

The saved clipboard reader can be built with `sh scripts/build-clipboard-list.sh`.
`python bar/tests/clipboard-list.py --binary /absolute/path/isla-clipboard-list`
checks metadata parity, private permissions, Python flock compatibility,
cancelled reads, BrokenPipe and JSON compatibility via exec fallback.
`python bar/tests/clipboard-list-backend.py` checks launcher exec/argv and atomic
build/copy failures using fake binaries. Run `bash bar/tests/clipboard-library-regression.sh`
with the native binary installed to cover the full QML controller with fake
cliphist/wl-copy and a temporary library. It must also pass when the binary is
absent. `python bar/tests/clipboard-list-performance.py --binary /absolute/path/isla-clipboard-list
--output /tmp/clipboard-list.json` (one line) alternates CLI and QML read requests
over private 0/100/1000-entry libraries, with separate sampled memory runs.
QML times measure data readiness, not presentation or screen FPS.

```sh
python scripts/test-install.py
python bar/tests/nvidia-launcher.py
lua bar/tests/workspace-motion.lua
python scripts/test-scrolloverview-loader.py
python bar/tests/lockscreen-launcher.py
python bar/tests/auth-backend.py
python bar/tests/auth-bridge.py
python bar/tests/auth-transport.py
python bar/tests/session-logout.py
bash bar/tests/clipboard-regression.sh
python bar/tests/clipboard-library.py
bash bar/tests/clipboard-library-regression.sh
bash bar/tests/clipboard-workflow-regression.sh
```

Recovery tests require Python, GNU Stow and ripgrep. They use temporary homes,
real Stow, and simulated package managers and desktop commands. Authentication
tests use isolated agents, sockets and processes.

## QML fixtures

`bar/*-regression.qml` contains focused checks for layout, routing, input and
motion. Run an individual fixture with a temporary configuration:

```sh
ISLA_CONFIG=/tmp/isla-motion-test.json QT_QPA_PLATFORM=offscreen \
  quickshell -p azog/motion-regression.qml
```

`bar/companion-continuity-regression.qml` checks spring trajectory across
30/60/144/240 Hz, delayed frames, capture/reopen, geometric neck pinching,
continuous return edges and switching reduced motion during a transition.

Pill motion edge cases (offscreen unless noted):
`content-hold-regression.qml` keeps content while the same surface resizes;
`surface-swap-close-regression.qml` closes during a pending swap without the
previous surface reappearing; `notification-breath-regression.qml` checks the
continuous breath and that the reading hold is unscaled;
`fullscreen-hide-regression.qml` (Wayland) checks that the pill and drops share
one fullscreen withdrawal and that reduced motion resolves it directly.

`bar/settings-navigation-regression.qml` checks atomic page selection, hidden
composition rows, font editors only on font fields, resize, search, drafts,
rapid retargeting and reduced motion. Run on Wayland with a temporary ISLA_CONFIG.
Its FrameAnimation intervals are driver samples, not display FPS; measure alone.

`bar/settings-async-regression.qml` checks cold asynchronous editor loading,
cancel/reopen while loading, retention and reduced motion on Wayland.

`bar/lockscreen-performance-regression.qml` runs twelve opening/closing
transitions in a regular preview window and checks that each settles. With
`ISLA_LOCK_WALLPAPER` set to a local wallpaper it reports animation-driver frame
intervals; these are not display presentation FPS. Use a temporary `ISLA_CONFIG`
and Wayland. The fixture never acquires the session lock or authenticates.

`bar/lockscreen-filmstrip.qml` is visual QA for the whole lock choreography
(secure → rest → access → typing → error → retype → success → return to the
desktop). Its verify steps call `attemptUnlock()`, so they show the liquid beads
gathering into the submit drop, the drain on error and the swell on success. It saves half-size frames every `ISLA_LOCK_FRAME_MS` (40 ms) to
`ISLA_LOCK_CAPTURE_DIR` and logs when `exitFinished` fires. Pass a desktop
capture as `ISLA_LOCK_SNAPSHOT` (for example `grim -t ppm /tmp/desk.ppm`) to see
the snapshot blur and the return to the desktop; `ISLA_LOCK_WIDE=1` opens it
fullscreen. It never acquires the lock or starts PAM. Frames come from the scene
graph, so judge continuity, not FPS. The same snapshot works in the regular
preview: `QS_LOCK_PREVIEW=1 QS_LOCK_PREVIEW_SNAPSHOT=/tmp/desk.ppm quickshell -p azog/lockscreen.qml`.

Use Wayland for fixtures involving layer surfaces, focus or native keyboard
input. Some fixtures need a driver script or simulated service; check their
setup before running them directly.

```sh
python bar/tests/settings-surface-switch.py
python bar/tests/settings-media-routing.py
python bar/tests/settings-ux.py
python bar/tests/hyprland-settings-ui.py
python bar/tests/shortcut-explorer-ui.py
python bar/tests/overlay-native-input.py
python bar/tests/desktop-integration.py
```

These tests need a running Wayland session. Offscreen checks do not establish
visual quality or compositor input behavior.

`desktop-integration.py` uses a disposable application and temporary configuration,
data/state and askpass socket. It checks actual typing after Escape on 14 panels,
nested settings search, workspace confirmation, actual compositor fullscreen and
DesktopEntry launch/focus with both normal and reduced motion. Run it alone:
other native fixtures can capture its keyboard. It restores the previous active
window and never authenticates or changes the user's workspaces or wallpaper.

## Service and interaction regressions

`nmcli-service.py` runs a fake nmcli: refresh bursts serialize, callbacks survive
failures/reentry, and completed command objects are destroyed. `brightness-service.py`
uses fake sysfs and hyprctl commands and a fake Hyprland event source: slider
bursts, accumulated steps, fallback denial and stale reads never change hardware
or invoke polkit. It also checks disabled/absent internal panels (`panelActive`
and `available` false, writes rejected), hotplug updates, and one/two active
monitors (including eDP, LVDS and DSI names). `quick-controls-regression.qml`
checks the hidden/disabled slider with a false mock panelActive, and the
“Pantalla integrada” label with two active screens versus “Brillo” with one.
It also checks the Night Light tile action, details and hidden state with mocked
availability. Run it with an isolated config and the basic Qt theme.

```sh
AZOG_CONFIG="$(mktemp -d)/shell.json" QT_QPA_PLATFORM=offscreen QT_QPA_PLATFORMTHEME=basic qs -p bar/quick-controls-regression.qml
```

`node bar/tests/night-light.cjs` checks local schedule boundaries, midnight
crossing, equal times and settings validation.

`launcher-pending-regression.qml` checks pending-result activation, hidden searches
and reopening. `clipboard-preview-jobs-regression.qml` checks simultaneous preview
completion and cache retention; the library regression also checks long unsaved
history text after library refresh. `breathe-border-regression.qml` checks hidden
and reduced-motion animation gates, including agile speed. Use temporary ISLA_CONFIG.

`QT_QPA_PLATFORM=wayland python bar/tests/wallpaper-source.py` loads a filename
with spaces, #, ?, percent and Unicode in overview and lockscreen preview windows.
It uses a temporary config/cache, applies no wallpaper and acquires no session lock.
Optional ISLA_TEST_OUTPUT saves mock-only screenshots.

## Manual checks

Direct recording: `python bar/tests/gpu-recording.py` uses fake recorder
executables and temporary output; never captures the desktop. It checks owned
process start, pause, stop/finalization, invalid input, errors and EOF cleanup.
`recording-view-regression.qml` checks audio toggles, native controls and
morph/hidden/reduced. `recording-integration-regression.qml` tests tabs, countdown
cancellation on tab, route and close, pill recording/pause/unknown and saved
feedback with injected snapshots and observation disabled. Use temporary
`ISLA_CONFIG`; optional `ISLA_TEST_OUTPUT` captures mock-only states.
`recording-drop-regression.qml` runs on Wayland with injected states and no
backend. It checks the left droplet, music on the right, click routing, normal
and reduced absorption/interruption, split/compact center alignment, fullscreen,
session/settings and narrow-space fallback. `overlay-input-policy-regression.qml`
checks reflected recording bounds without grabbing desktop-wide idle input.
Real capture additionally needs the ScreenCast picker and a working GPU encoder.

`surface-materialize-regression.qml` covers the surface spring and materialization: open
overshoot 2.5-4 % and settling, resize <= 0.5 %, close <= 1.2 %, retarget with position and
velocity equality, notification and workspace paths unchanged, reduced motion direct, and the
host's scale/blur layer (retired at p=1, A to B at 0.97, blur limit on large surfaces).
`PillMorphMotion.manualStep` drives `step(dt)` deterministically. Run with a temporary
`ISLA_CONFIG`: `QT_QPA_PLATFORM=offscreen quickshell -p azog/surface-materialize-regression.qml`.
Visual capture: `docs/surface-materialize-2026-10-25/capture.py <before|after> <dir>` (Wayland,
grim) and `sheets.py`.
`focus-session-regression.qml` checks deadlines, suspend, pause/resume milliseconds,
single completion, choosing the next duration, custom minutes and keyboard input.
`notification-attention-regression.qml` and `notification-priority-regression.qml`
check informational deferral, critical/auth priority, expiry and consuming the
displayed notification by identity. Give notification fixtures a temporary
`XDG_STATE_HOME` as well as `ISLA_CONFIG` to isolate their queue storage.

- Open and close each panel; Escape and clicking outside should return to rest.
- Switch panels during a transition and check that the latest request wins.
- Toggle split/compact layouts and modules, including reduced motion.
- Check keyboard focus, Tab navigation, disabled controls and large text.
- Play, pause and change tracks; check metadata, timeline and lyrics.
- Save settings, restart Isla and check that the saved values return.
- Check both connected monitors when available.

Test real locking, PAM, Wi-Fi and power actions separately. Simulated tests do
not verify those operations on your hardware.

`bar/lockscreen-power-regression.qml` runs the energy popup in a regular Wayland
preview window. It checks entrance, interrupted close/reopen, focus restoration,
confirmation, large text and reduced motion. Power actions emit fixture signals
only. Run with a temporary `ISLA_CONFIG`; `ISLA_LOCK_CAPTURE_DIR` saves captures.

Matugen migration checks:

```sh
python scripts/test-matugen.py
node bar/tests/palette.cjs
node bar/tests/settings.cjs
```

`bar/matugen-palette-regression.qml` accepts `ISLA_PALETTE_FIXTURES` with real Matugen dark/light palettes and `ISLA_TEST_OUTPUT` for Wayland captures. Use a temporary ISLA_CONFIG.

`python bar/tests/matugen-reload.py` verifies the production IPC command against a real isolated Quickshell instance and two atomic palette swaps; requires Matugen and Quickshell. It never changes the live wallpaper.

### Fixed themes

From the worktree root, extract a local reference and run the suite.

```sh
base=$(mktemp -d)
git archive origin/main | tar -x -C "$base"
python scripts/test-fixed-themes.py --baseline "$base" --qml --output /tmp/azog-temas-capturas
```

The suite compares Dinámico (Dynamic) byte for byte against `origin/main`, in light and dark.
It checks the outputs of the 12 themes, persistence, the transition and the
wallpaper flow. It uses the local Matugen and ImageMagick, a test catalog and a
mocked `curl`. `--qml` adds the two Quickshell scenes in offscreen mode
with a temporary `ISLA_CONFIG` and XDG directories. Each scene must print
`PASS:`. `--output` saves screenshots through `ISLA_TEST_OUTPUT`.

To record the full shell, start the test compositor with its own
`XDG_RUNTIME_DIR` and use that instance's `WAYLAND_DISPLAY` and Hyprland
signature. In that session, run the following from the worktree.

```sh
testenv=$(mktemp -d)
mkdir -p "$testenv/home/Wallpapers" "$testenv/config/hypr/scripts"
ln -s "$PWD/matugen/.config/matugen" "$testenv/config/matugen"
ln -s "$PWD/hypr/.config/hypr/scripts/apply-wallpaper.sh" "$testenv/config/hypr/scripts/apply-wallpaper.sh"
cp assets/wallpapers/azog-mercury.jpg "$testenv/home/Wallpapers/"
env -u AZOG_CONFIG -u DBUS_SESSION_BUS_ADDRESS \
  HOME="$testenv/home" ISLA_CONFIG="$testenv/shell.json" \
  XDG_CONFIG_HOME="$testenv/config" XDG_CACHE_HOME="$testenv/cache" \
  XDG_DATA_HOME="$testenv/data" XDG_STATE_HOME="$testenv/state" \
  QT_QPA_PLATFORM=wayland qs -p "$PWD/bar/shell.qml"
```

In Settings (Ajustes), open **Tienda de temas** (theme store) next to **Personalización** (Personalization). Apply a
theme with focus on a card at the end of the list and check that the position,
the focus and the wallpaper counter are preserved. Compare the mini bar with the one in
Personalización in a narrow window. With Mercury as the wallpaper, apply Nord
or Rosé Pine and open **Elegir fondo del tema** (choose theme wallpaper) to check the filter. Use
the arrow keys, Enter and Esc in the picker and check the contrast with Catppuccin
Latte. The catalogs are read from `bar/themes/wallpapers/` and the real download
requires access to their servers.

### Wallpaper audit regressions

`bar/wallpaper-view-regression.qml` exercises an isolated model, rapid preview
retargeting, busy/error/current states, partial-apply retry, reopen, contrast,
large type and reduced motion. `bar/wallpaper-surface-regression.qml` renders
both bar layouts and motion modes against the real library without applying a
wallpaper. Pass a temporary `ISLA_CONFIG`; `ISLA_TEST_OUTPUT` saves PNG evidence.
`bar/wallpaper-pipeline-regression.qml` covers model URLs, cache revisions and
stale requests. Require their explicit PASS lines, not only exit zero.

`python bar/tests/wallpaper-scanner.py` builds a temporary plugin and tests source
replacement and corrupt thumbnails offscreen. Set `ISLA_WPSCAN_BUILD` to an
existing build/import root to reuse a compiled plugin. `python scripts/test-matugen.py`
uses isolated fake binaries for transaction, partial failures and reduced-motion
commands; it never changes the live wallpaper.

`bar/wallpaper-apply-feedback-regression.qml` renders the loading→green/check
confirmation and validates error, reduced motion and suppression. Use temporary
`ISLA_CONFIG` and optional `ISLA_TEST_OUTPUT` for captures. `python
bar/tests/wallpaper-apply-protocol.py` runs the real QML Process/stdout protocol
with an isolated fake applicator, including partial failure and retry on reopen;
it never changes the desktop wallpaper. The production marker is emitted only
after generator preflight; confirmation follows publication/reload and the planned
transition window.

## Audio

```sh
python bar/tests/audio-backend.py
python bar/tests/audio-discovery-policy.py
python bar/tests/audio-meter-timing.py
ISLA_CONFIG=/tmp/isla-audio.json QT_QPA_PLATFORM=offscreen quickshell -p azog/mixer-surface-regression.qml
QT_QPA_PLATFORM=offscreen quickshell -p azog/audio-controller-regression.qml
QT_QPA_PLATFORM=offscreen quickshell -p azog/audio-playback-regression.qml
python bar/tests/audio-live.py
```

The backend suite uses fake servers. The controller fixture reads real audio and
starts/stops meters without changing volume. The playback fixture uses fake MPRIS
players to check pause/resume, retaining resume after a stream disappears,
capability changes and ambiguous app matches; it also loads the production adapter.
Playback controls use MPRIS instead of disconnecting streams; apps without pause
support retain mute. The opt-in live test creates two
private null sinks, plays inaudible data and records only their monitors; it
checks volume, channels, mute, routing, signal peaks and stopping playback/capture
through libpulse (pactl has no kill-stream commands), removes all its nodes,
and verifies the user's default devices remain unchanged. Hardware profiles,
ports and digital passthrough are covered by command fixtures, not mutated on
the user's hardware. `ISLA_AUDIO_SHOTS` captures the view fixture on Wayland.

`bar/audio-apps-live-regression.qml` reads live streams without forwarding actions.
Set `ISLA_AUDIO_EXPECT_APPS=Spotify,Discord` to require those running applications;
`ISLA_AUDIO_SHOTS` captures playback, Hardware and large text on Wayland.
The meter timing test uses a private antiphase stereo tone and checks attack,
absence of false silence and release; it does not measure display FPS.

`bar/neon-regression.qml` renders the shared luminous material, media progress,
workspace selection, controls and OSD in a regular Wayland window. Checks zero
intensity and reduced-motion visibility; writes `/tmp/isla-neon-preview.png`.
Run with a temporary `ISLA_CONFIG`. The image has an opaque backdrop for alpha QA.

`bar/confirmation-indicator-regression.qml` checks the shared neon loading arc,
progressive success/error strokes, retry, interruption, hidden pause and reduced
motion. Use temporary `ISLA_CONFIG`; runs in a regular window without auth/network
actions. Wallpaper confirmation capture uses `ISLA_TEST_OUTPUT`.

`bar/stroke-language-regression.qml` (Tidemark) checks stroke tokens, `SpringValue`
(final state, interruption keeping velocity, reduced motion, hidden = still) and
`LevelStroke` (spring-followed level, tide mark hold/fall, head only while growing).
A failed `compare`/`verify` aborts silently in this harness, so it prints PASS only if
every function reaches its end. Use a temporary `ISLA_CONFIG`; offscreen is not visual QA.

CAVA: `ISLA_CONFIG=/tmp/isla-cava-test.json ISLA_TEST_OUTPUT=/tmp QT_QPA_PLATFORM=offscreen quickshell -p azog/cava-response-regression.qml`
checks the parser, grouping, refresh independence and the drop when the signal is lost. For
screenshots use Wayland; the fixture signal is deterministic, not a musical measurement.

`python bar/tests/cava-stream.py` checks isolated selection, a real sink, absence/ambiguity and normal/parent-death cleanup. Adding `ISLA_CAVA_LIVE=1` to the CAVA fixture checks the path with the real player playing, without changing playback or routes.

`ISLA_CONFIG=/tmp/isla-cava-centered-test.json QT_QPA_PLATFORM=offscreen quickshell -p azog/cava-center-regression.qml` walks 120 heights at scale 1/1.25 and requires a fixed axis on the 5 bars; it can also run on Wayland.

### Clipboard interaction

`bar/clipboard-interaction-regression.qml` checks stationary-pointer/arrow
selection, stable preview geometry, rapid navigation through scrolling,
selection/highlight after model updates, collection editor focus/errors and
reduced motion. Run with `QT_QPA_PLATFORM=wayland` for native input validation;
`ISLA_TEST_OUTPUT` optionally saves screenshots and `ISLA_CLIPBOARD_IMAGE` can
point to a fixture image URL. It never reads or writes the desktop clipboard.
The library regression script uses private temporary data and mocked clipboard
commands, including exact saved image/text copy after history wipe and reload.

`bar/tests/clipboard-workflow-regression.sh` exercises the actual `Pill` host
with temporary clipboard commands/data, not just the standalone view. It checks
100-line text previews, wheel/pointer behavior inside the preview, a frozen
entry target, create/select collection by mouse and keyboard, save/confirmation,
full text and scroll after save, duplicate-name failure and editor cancellation,
remove from Saved, exact copy, motion reversal and reduced motion mid-transition.
Set `QT_QPA_PLATFORM=wayland` for native rendering and `ISLA_TEST_OUTPUT` to save
screenshots. No desktop clipboard/history is modified.

`bar/clipboard-design-regression.qml` covers the clipboard redesign at large
font1.5/600px, long collection navigation with animated scroll, section reversal,
destination Escape focus, empty/loading states, light theme and reduced motion.
Run with a temporary ISLA_CONFIG, QT_QPA_PLATFORM=wayland and optional
ISLA_CLIPBOARD_IMAGE fixture URL / ISLA_TEST_OUTPUT screenshot directory.
`clipboard-workflow-regression.sh` also checks quick save opens the contextual
organizer without decoding a full preview, and preserves exact copy/persistence.

## Media artwork and material continuity

`python bar/tests/media-presentation.py` checks retained artwork during real delayed
HTTP loads from a local server, stale-response cancellation, shared panel/ambient
progress, stable two-line metadata, missing/error art, hidden state, disabled
transitions and reduced motion. It uses temporary ISLA_CONFIG and synthetic SVG
art; it never controls playback. Set QT_QPA_PLATFORM=wayland and ISLA_TEST_OUTPUT
to an existing directory for native initial/intermediate/final/material captures.

`python bar/tests/settings-media-routing.py` injects a mock player into a temporary
copy. It also checks shared artwork and its retention during panel closure in
split/compact with normal/reduced motion; do not run its QML fixture directly.
`settings-controls-regression.qml` covers selected-row menu anchoring on/off and
keyboard navigation. Run native focus tests sequentially to avoid focus contention.
The settings integration test saves/discards the three visual options in an
isolated configuration.

## Swiftify-inspired media motion

`bar/swiftify-media-regression.qml` checks playback cover/button retargeting,
lyrics wave/seek/keyboard/capability guards, manual browsing, large seeks, new
lyrics before their first timestamp, reduced/disabled transitions and hidden state.
Use a temporary `ISLA_CONFIG`; run offscreen for invariants and Wayland for input
and captures (`ISLA_TEST_OUTPUT` points to an existing directory).

`bar/media-ambient-regression.qml` checks the low-resolution artwork field,
shared crossfade, retained phase, pause/resume and hidden/settled/reduced guards.
Neither fixture changes personal playback. See `docs/swiftify-2026-10-17/REPORT.md`.

Player redesign (2026-10-17): `python bar/tests/lyrics-backend.py` serves private
LRCLIB-like HTTP responses and exercises exact/loose/search fallback, ranking,
stale responses, close/reopen, transient failures and recoverable/exhausted timeouts.
The opt-in `ISLA_LYRICS_TEST_CASE=live quickshell -p azog/lyrics-controller-regression.qml`
queries LRCLIB for the fixed public test metadata; it does not control playback.
Always use temporary `ISLA_CONFIG`. `bar/media-layout-regression.qml` checks the
new right-column timeline and controls at three font scales; `swiftify-media`
also checks bundled icon family/native button input and loading/error copy.
Evidence: `docs/swiftify-2026-10-17/redesign/REPORT.md`.

Refinement2026-10-17: `swiftify-media-regression.qml` also checks48radial bands,
zero/moderate/full audio excursions, active/outgoing lyric glow, following after
3.2s of manual inactivity and reopening. `swift-media-timeline-regression.qml`
checks the Swiftify-inspired timeline pointer/keyboard/state contract.
`media-clock-regression.qml` checks sparse position notifications, pause, external
seek, playback rate and reopen. Opt-in `ISLA_MEDIA_CLOCK_CASE=live` samples Spotify
MPRIS without controlling playback. Use temporary ISLA_CONFIG for all fixtures.

Artwork colors: `python bar/tests/artwork-palette.py` checks the isolated helper
and real local/HTTP extraction. `bar/media-palette-regression.qml` checks shared
accent/fade, latest source, error/empty fallback and reduced motion. Use temporary
ISLA_CONFIG and ISLA_TEST_OUTPUT for native captures. MediaPalette extraction is
once per artwork URL, cached, and does not alter Matugen or personal playback.

Media fixes2026-10-18: `python bar/tests/media-palette-recovery.py` checks actual
HTTP cancellation, bounded retries and watchdog with an isolated cache/config.
`swift-media-timeline-regression.qml` now requires exact immediate progress for
small/large seeks and natural advances, obsolete-drag cancellation, unsupported
length clock stop and correct neutral endpoints. `media-palette-regression.qml`
checks the main button's palette color and the interior neon field as well.

## Compact layout audit

`bar/compact-bead-regression.qml` also checks cover-only narrow layout, readable
short metadata, font scaling, oversized workspace rail width recovery, selection
inside workspace cells, keyboard/whole-row pointer activation, rapid panel
retargeting and reduced motion enabled during a morph. Always use temporary
ISLA_CONFIG. `ISLA_COMPACT_SHOTS` saves fixture captures; optional
`ISLA_COMPACT_FRAMES=1` samples two calendar open/close cycles and logs elapsed
times and geometry. These are irregular Wayland-rendered scene samples, not
presentation FPS or a complete compositor recording.

Compact media follow-up: `compact-bead-regression.qml` checks the compact
progress ring, paused external seek and unknown duration. `cava-center-regression.qml`
also checks shared small-CAVA neon activation by audio energy, pause/reduced
shutdown and preserves five-bar centering at scales1/1.25. Optional
ISLA_TEST_OUTPUT saves native fixture images.

`bar/rest-media-transition-regression.qml` checks the opt-in compact/split rest
choreography: retained/latest artwork, metadata crossfade, same-album track
changes, stable cover geometry, rapid replacement, hidden/reopen, reduced motion
and disabled transitions. Use temporary ISLA_CONFIG; QT_QPA_PLATFORM=wayland
and ISLA_TEST_OUTPUT for native fixture captures. No personal playback changes.

## Connectivity redesign

`bar/connectivity-design-regression.qml` checks mock Wi-Fi/Bluetooth actions,
mode retargeting, disabled/empty states, source1.5 text, credential states and
reduced reopening. Tab/Shift+Tab must reveal Bluetooth actions without manual
scroll. Use temporary `ISLA_CONFIG`, Wayland for native input/rendering and
optional `ISLA_TEST_OUTPUT` for screenshots. No radio changes are made.

`bar/connectivity-host-regression.qml` checks the actual pill host geometry,
split/compact rest heights, interrupted reopening, unload and reduced motion.
It reads existing connectivity services but never invokes their actions.

`bar/wallpaper-media-header-regression.qml` checks music at the wallpaper body's
actual inset width, UI/font scales, narrow and no-player states. Optional
`ISLA_TEST_OUTPUT` saves native fixture screenshots. `bar/media-dock-surfaces-regression.qml`
forces a fixture companion present and verifies absorption before wallpaper,
overview and launcher, then close/release in normal/reduced motion. Use temporary
ISLA_CONFIG and Wayland; neither changes wallpaper or personal playback.

`bar/workspace-width-regression.qml` checks 5→6 growth through intermediate widths,
selection bounds, rapid reversal, split/integrated styles and reduced/hidden/
disabled animation. Use temporary ISLA_CONFIG and Wayland for native captures
(`ISLA_TEST_OUTPUT`). No real workspace switches.

## Design fixes: elapsed time and early input

`bar/frame-time-regression.qml` advances the production spring manually at
144/60/30/20/10 Hz, motion scales 0.25/1/2, isolated late frames, retarget,
suspension, invalid intervals and reduced motion. It checks elapsed-time
consistency and bounded settling; it does not measure compositor FPS.

`bar/launcher-focus-regression.qml` uses the production Pill in a Wayland Window:
focus within 120 ms after field load, typing without clicking, closing without
reclaiming focus, cancelled close, unload and reduced motion. Run serially with
other native focus fixtures and temporary ISLA_CONFIG. Its Window does
not certify layer-shell keyboard policy.

`bar/calendar-design-regression.qml` checks translated Spanish source dates,
forecast weekdays, month titles, targets at scales 0.8/1/1.25, mouse navigation
across year boundaries and Return/Space. Run with en_US and es_DO process locales
to catch accidental dependence on the ambient date locale. Require explicit PASS
and no FAIL in every log, not just exit 0.

### Calendar agenda

`node bar/tests/agenda.cjs` checks the ICS parser with synthetic events. The
offscreen regression covers file and glob loading, selected-day rows and dots,
and one island notification per occurrence. Require an explicit `PASS: agenda offscreen`.

```sh
tmp=$(mktemp -d)
mkdir -m 700 "$tmp/run" "$tmp/state" "$tmp/cache"
printf '{}\n' > "$tmp/shell.json"
env -u WAYLAND_DISPLAY AZOG_CONFIG="$tmp/shell.json" XDG_RUNTIME_DIR="$tmp/run" \
  XDG_STATE_HOME="$tmp/state" XDG_CACHE_HOME="$tmp/cache" QT_QPA_PLATFORM=offscreen \
  QT_QPA_PLATFORMTHEME=basic qs -p bar/agenda-regression.qml
```

## Material readability and active ink

`bar/material-accessibility-regression.qml` checks reduced transparency, stored
glass alpha preservation/restoration, discard, split/compact and a 175% editor.
Use temporary ISLA_CONFIG; Wayland is required for native inspection.
ISLA_PALETTE_FIXTURES accepts `docs/design-accessibility-2026-10-26/palettes.json`,
ISLA_PALETTE_INDEX selects its palette and ISLA_CAPTURE_HOLD_MS keeps the native
window available after PASS for grim. Offscreen is not visual QA.

`bar/matugen-palette-regression.qml` checks 426 active intensities across those
six palettes. It checks semantic pairs and the best available active ink on
four gradient faces; it does not certify a 4.5 ratio at every intensity or on
arbitrary transparent backgrounds. Measurements and native captures are in
`docs/design-accessibility-2026-10-26/REPORT.md`. Settings integration also tests
reduceTransparency save/discard; settings UX checks Appearance without search.

## System updates portal

- `python bar/tests/system-updates.py`: isolated backend tests with fake PATH
  and temporary Git remotes, including two repositories connected by a symlink,
  refresh failures and rebuilding existing/legacy native helpers; no real installations.
- `python bar/tests/updates-service.py`: mocked bridge/notifier, partial errors,
  persistent notification dedupe across two processes, action and launch feedback.
  Also verifies install guards, malformed output/process failure, preserved results
  and recovery, plus a shell reload signal only after successful refresh. Offscreen
  logic test, not visual QA.
- `ISLA_TEST_OUTPUT=/tmp/isla-updates-qa python bar/tests/updates-ui.py`: native
  Wayland, injected controller, navigation/search/actions, dirty shell protection,
  unavailable Flatpak, busy state, 1000×700/640×560 and font scales 1/1.75.
  Normal motion covers intermediate package disclosure, rapid reversal/navigation,
  reduced motion enabled mid-flight and hidden page/window settling; activity
  must stop while hidden or reduced. Captures are samples, not FPS measurements.
- `python bar/tests/settings-integration.py`: includes update preference save/discard.

Read-only live check: `qs -p azog ipc call updates check`, then `... updates state`.
`... updates open` opens the portal. Never run install/launch for automated tests;
updates require the user's deliberate action and native terminal confirmation.

`python bar/tests/updates-notice.py` exercises the real Notifs singleton on a
private D-Bus session with temporary state: DND, open center, saved notice and
working local action after process restart. It never sends notices to the user bus.

## Body

Isolated demo: `quickshell -p azog/body-demo.qml` (1–5 mood, M music, B breathing,
R reduce motion, Esc quit). Restart after recompiling the shader:
`(cd bar/body/shaders && /usr/lib/qt6/bin/qsb --qt6 -o body.frag.qsb body.frag)`.

- `node bar/tests/body-brain.cjs`
- `ISLA_CONFIG=/tmp/isla-body-test.json QT_QPA_PLATFORM=offscreen quickshell -p azog/body-regression.qml`
- To check ShaderEffect with a real offscreen renderer:
  `ISLA_CONFIG=/tmp/isla-body-test-gl.json QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl quickshell -p azog/body-regression.qml`
- `/usr/lib/qt6/bin/qmllint bar/body/*.qml bar/body-demo.qml bar/body-regression.qml`

Software offscreen skips the shader; it is not equivalent to visual QA. Wayland screenshots,
Timer count and limits: `docs/cuerpo-fase1-2026-10-30/REPORT.md`.

### Body · messenger drop (Phase 2)

- `node bar/tests/body-drop.cjs`: states, interruptions, neck/residue, capture, reduce and dt.
- `ISLA_CONFIG=/tmp/isla-drop-test.json QT_QPA_PLATFORM=offscreen quickshell -p azog/body-drop-regression.qml`
- Shader: add `QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl` to the command above.
- Demo: G release/call, D deliver; dragging `captura.png` arms the pickup.
- Wayland evidence and limits: `docs/cuerpo-fase2-2026-10-30/REPORT.md`.

### Body · real pill (Phase 3)

- `ISLA_CONFIG=/tmp/isla-body-pill.json QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl quickshell -p azog/body-pill-regression.qml`
- Repeat without graphics variables for Wayland. Offscreen software checks the fallback.
- Geometry, material on open/close/interrupt, Fluid, compact/scale,
  inactivity under pointer/width changes, reduced motion/transparency.
- Require `PASS: BodyPill` and no `FAIL:`; QtTest can leave exit=0 on failure.
- A recompiled shader requires restarting the instance (reload keeps the qsb cache).
- Evidence and scope: `docs/cuerpo-fase3-2026-10-30/REPORT.md`.

### Body · events and files (Phase 4)

- `node bar/tests/body-file.cjs`: local paths and literal argv.
- `python bar/tests/body-messenger.py`: fake opener, click/keyboard, suspension, pending file and reduceMotion.
- `ISLA_CONFIG=/tmp/isla-events.json QT_QPA_PLATFORM=offscreen quickshell -p azog/body-events-regression.qml`
- BodyPill includes local clock, focus, music and options. Repeat on Wayland.
- Screenshots saved when Satty closes and Recording.saved offer the file to the focused monitor.
- Activation for a keyboard shortcut: `qs ipc -p ~/.config/quickshell/azog/shell.qml call azog bodyOpen`.
  It only runs if there is a saved, available file; it doesn't set up a global shortcut.
- One pending file per monitor. A new screenshot can replace another screenshot's thumbnail. If another kind of file is pending, it is kept and the screenshot is confirmed with a notice.
- Evidence and limits: `docs/cuerpo-fase4-2026-10-30/REPORT.md`.

### Island screenshots

- `python3 bar/tests/screenshot.py` checks the PNG name, the XDG path and the selection crop fitted to the image.
- `env -u WAYLAND_DISPLAY python3 bar/tests/screenshot-integration.py` starts Quickshell offscreen with temporary HOME and XDG, a disconnected session bus and mocked tools in PATH. It checks monitor freezing, the picker, the crop, the saved and copied bytes, the thumbnail, the pickup with and without motion, the fallback notice, cancellation and errors. It requires one PASS per scenario.
- Excluding the island from the captured pixels requires a visual check with a Wayland compositor.

## Water W1 · single opt-in glass (2026-10-31)

Use a nonexistent temporary ISLA_CONFIG: the fixture checks the false default,
rejection of non-boolean values, and enables waterBody without saving configuration.

```sh
ISLA_CONFIG=/tmp/isla-water-test.json QT_QPA_PLATFORM=wayland qs -p azog/water-body-regression.qml
ISLA_CONFIG=/tmp/isla-water-test-gl.json QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl qs -p azog/water-body-regression.qml
node bar/tests/body-brain.cjs
(cd bar/body/shaders && /usr/lib/qt6/bin/qsb --qt6 -o body.frag.qsb body.frag)
/usr/lib/qt6/bin/qmllint bar/body/PillBody.qml bar/body/BodyShader.qml bar/body/BodyEngine.qml bar/components/PillMaterial.qml bar/Pill.qml bar/water-body-regression.qml
```

Require an explicit PASS and no FAIL. In software it only checks the fallback,
geometry/uniform wiring and the deterministic clock: it does **not** test compilation,
cache or real exposure. In RHI it checks constant exposure when opening/closing
launcher/media/calendar/utils, capture geometry, material shadow without FBO,
still cache, a real shader error, reduced motion and interruption. The fixture
doesn't test pixels or GPU cost. Restart qs after recompiling the qsb.

Also compare body-pill, frame-time, pill-geometry, pill-composition,
pill-interface, content-hold, surface-swap-close and surface-materialize with
waterBody=false. The isolated run of this phase is in
`docs/agua-w1-2026-10-31/BASELINE.md` and `REPORT.md`.
`docs/agua-w1-2026-10-31/BASELINE.md` y `REPORT.md`.

In the real Wayland session, record `pgrep -ax qs` (shell `qs -d`), idle GPU,
still launcher and morph; sample-process.py provides CPU/PSS. gpu-recording.py tests
the recorder with a fake backend, it doesn't measure GPU utilization. qml-performance.py measures
its composition fixture, not physical FPS; frame-time-regression is deterministic.
Capture before/after idle, launcher, media, calendar, notification and both
themes, plus ≥6 frames idle→launcher, using the Wayland method described above.
Don't confuse offscreen with QA. The W1 environment doesn't allow Wayland sockets or GPU;
the outer shadow, cache invalidation in pixels and performance remain pending.


### Water W1 · fix R1 (2026-10-31)

Replaces the earlier description of the fixture's scope: it now checks in
software preserved decorations, six still frames, direct rendering with no
layer, rest spring continuity and renderInputs null without cache. Its RHI
branch adds grabImage of the shader: shadow independent of outsideOpacity, peak
≤0.14 and proportional to shadowExposure, no shadow at rest, and spatial
dithering in the cheap interior too. It checks the cache's physical alignment and
that bodyBreath keeps sourceItem=null without toggling capture/layer.

Repeat the earlier W1 commands with a new ISLA_CONFIG. Require both R1 PASS lines
and the final PASS for the backend, with no FAIL. Software doesn't run the
pixel assertions, production breathing or a real ShaderEffectSource.
The outer shadow is already implemented; its look and the absence of a second plate
remain **unverified** until captured on Wayland with the real compositor.

### Water W3 · shared drop field (2026-10-31)

From the root, without touching the real shell. Each launch is a new process
to invalidate the cached qsb. Don't save Config from the fixtures.

```sh
(cd bar/body/shaders && /usr/lib/qt6/bin/qsb --qt6 -o body.frag.qsb body.frag)
task_dir=$(mktemp -d /tmp/agua-w3-XXXXXX)
mkdir -m 700 "$task_dir/runtime" "$task_dir/cache"
export ISLA_CONFIG="$task_dir/missing.json"
export XDG_RUNTIME_DIR="$task_dir/runtime" XDG_CACHE_HOME="$task_dir/cache"
export QT_QPA_PLATFORM=offscreen QT_QPA_PLATFORMTHEME=
for test in water-body water-drop body-pill body frame-time pill-geometry pill-composition content-hold surface-swap-close surface-materialize; do
    timeout -k 5 90 quickshell -p "bar/$test-regression.qml"
done
rg -l 'FluidCompanion|FluidNeck|FluidMediaCompanion' bar/*regression*.qml
# Also run the fixtures listed by rg that aren't in the loop above.
QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl timeout -k 5 90 quickshell -p azog/water-body-regression.qml
QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl timeout -k 5 90 quickshell -p azog/water-drop-regression.qml
node bar/tests/body-brain.cjs
/usr/lib/qt6/bin/qmllint bar/body/PillBody.qml bar/body/BodyShader.qml bar/components/FluidCompanion.qml bar/Pill.qml bar/windows/BeadOverlay.qml bar/water-drop-regression.qml
```

Require an explicit PASS, no FAIL and exit 0. W3 uses faked availability
in software to verify that both Loaders are empty and the clipping layer is
off; it then connects the real renderer to check its fallback. It doesn't present
that faked availability as compilation, rendering or a real shader failure.
The open→close→open reversal keeps geometry (<=1 px) and velocity when
retargeting. The ordinary displacement at 60 Hz is recorded separately; a full
physical travel is not required to advance only 1 px per frame.

In RHI, grabImage crosses the neck at y=80, x=150..205 of the fixture: it requires fill
in the gap and an adjacent Rec.709 luminance jump <=32 units out of 255.
The limit allows gradient/lens and dithering; it detects an abrupt seam, it doesn't
certify the whole outline or temporal continuity. It also checks a still
cache, invalidation by geometry and the Loader after a real shader error.

Local result: 17 fixtures PASS; settings-async doesn't load PanelWindow in
offscreen. RHI doesn't create an OpenGL context. Real cache, pixels, GPU/PSS and Wayland QA
remain pending native QA. Report: docs/agua-w3-2026-10-31/REPORT.md.


## Water W4 · decorations (2026-10-31)

Use a nonexistent ISLA_CONFIG and temporary runtime/cache directories (runtime
with mode 0700); don't restart the production shell because of the qsb cache.

```sh
(cd bar/body/shaders && /usr/lib/qt6/bin/qsb --qt6 -o body.frag.qsb body.frag)
ISLA_CONFIG=/tmp/agua-w4-nonexistent.json XDG_RUNTIME_DIR=/tmp/agua-w4-runtime XDG_CACHE_HOME=/tmp/agua-w4-cache QT_QPA_PLATFORM=offscreen timeout 90 quickshell -p azog/water-decor-regression.qml
```

Repeat for water-body, water-drop and the fixtures returned by
`rg -l "PillMaterial|FluidCompanion" bar/*regression*.qml`; also run
`node bar/tests/body-brain.cjs` and qmllint on the touched QML files.
Repeat water-body/water-drop with `QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl`.
WaterDecor validates the real unloading of the decorative tree, fallback, drop
reception, artwork preservation when closing/reversing, spring continuity and rest.
The RHI branch adds artwork pixels and a real shader error. Offscreen software doesn't
test the shader or seams; RHI without a context isn't a visual PASS either.
Results and failures reproduced on W3: `docs/agua-w4-2026-10-31/REPORT.md`.


## Gestures F1 · open and close by pulling the pill (2026-11-06)

From the root, with the configuration initially nonexistent and isolated directories:

```bash
gesture_test_dir=$(mktemp -d /tmp/isla-gestos-f1.XXXXXX)
mkdir -m 700 "$gesture_test_dir/runtime"
QT_QPA_PLATFORM=offscreen QT_QPA_PLATFORMTHEME= \
  ISLA_CONFIG="$gesture_test_dir/shell.json" \
  XDG_RUNTIME_DIR="$gesture_test_dir/runtime" \
  XDG_CACHE_HOME="$gesture_test_dir/cache" \
  XDG_STATE_HOME="$gesture_test_dir/state" \
  timeout 90 quickshell -p azog/pull-gesture-regression.qml
```

The test uses real QtTest press/move/release on Pill and `manualStep` on
the production PillMorphMotion. It checks threshold and direction, 1:1
tracking, width/radius and the elastic band shared with Slider, an 80 ms velocity
regression, fling, short return, extrapolated first frame, close, and capture of a
spring that is opening or closing. It also checks an external close during the gesture,
list scroll away from the stop, end after 120 ms of silence, reduceMotion,
deactivation, final content size, and rest with no integrator, gesture timer
or content layer. It saves the settings in the temporary ISLA_CONFIG,
checks the JSON and discard, and loads Edots > Movimiento (Motion) in Spanish and English,
including its search. Don't use the usual configuration file for this test.

`gestures.enabled` turns the gestures on; `gestures.pullTarget` accepts auto, utils,
media, notifs and calendar. Auto picks media only if a player is available and
shown; otherwise it picks utils. An open surface is grabbed from its free
margins or the SurfaceHeader text; controls keep their input.
The stepped wheel doesn't start gestures. A touchpad can close from a list
when it is at the very top; text fields and faders keep their input.
WheelHandler.active ends the native phases and a single-shot Timer
covers devices with no phase end. The optional three-finger IPC is left out
of this implementation; Hyprland has not been modified.

Also run surface-materialize, content-hold, frame-time, compact-bead,
overlay-native-input, notification-breath and all the files returned by:

```bash
rg -l 'PillMorphMotion|SurfaceRouter|BeadOverlay' bar/*regression*.qml
```

Use a new temporary directory per test. Before/after comparison, offscreen
backend limits and specific files: `docs/gestos-f1-2026-11-06/REPORT.md`.

Wayland QA pending (offscreen doesn't replace it): in compact/split,
auto/utils/media/notifs/calendar and different monitor scales, drag past
the pill's initial region, reverse and grab it again. Check
that motion continues outside the rest mask thanks to the implicit grab
and that on release normal input is restored. The rest mask/input policy
keeps the previous code; it isn't widened to full screen on press.
Test scroll with native phases and a 120 ms pause; scrolled lists must
keep their scroll. Test headers, sliders, buttons, text, backgrounds, hover,
peek, Escape, click outside, BodyMessenger and file DnD. Review the continuity
of radius, materialization and velocity with a visual capture. This phase doesn't restart
or manipulate the real shell.

## Gestures F1 · fix 1 (2026-11-06)

This section replaces the earlier omission of the IPC and specifies the input
policy. While a pointer candidate/active is in progress and isn't scrolling,
the focus and mask mode from before the press are kept. The pill region
uses the real and target geometry, including overstretch. Releasing open
enables Exclusive/full and Escape immediately; releasing closed restores the pill.
Scroll keeps its normal policy. The content keeps its final layout,
stays hidden until progress/space 0.6 and is revealed toward 0.95; when closing it
is withdrawn first. WheelEvent.inverted normalizes the touchpad's physical deltas.

With the same isolation described above and a new directory per fixture,
also run:

```bash
timeout 90 quickshell -p azog/overlay-input-policy-regression.qml
timeout 90 quickshell -p azog/rolling-elastic-regression.qml
```

The first test keeps focus/mask when opening and closing during the press,
checks the overstretched region and keyboard/Escape recovery on release.
The second checks the shared JS function (asymptote, initial slope and
symmetry), plus the clamp, stretch and return of Slider and AudioFader.
pull-gesture-regression checks those changes on Pill with QtTest events,
already-loaded content, inverted and non-inverted deltas, and IPC routes.

IPC available on the azog target: `pull(auto|utils|media|notifs|calendar)`
toggles the surface on the focused monitor with the normal spring. Auto uses media
if it is available and shown; otherwise utils. Examples for native QA
(not run against the real shell):

```bash
qs -c azog ipc call azog pull auto
qs -c azog ipc call azog pull calendar
```

Example for Hyprland with hyprlang configuration, per the
[versioned wiki](https://wiki.hypr.land/0.52.0/Configuring/Gestures/):

```ini
gesture = 3, down, dispatcher, exec, qs -c azog ipc call azog pull auto
```

Equivalent for Lua configuration, per the
[current wiki](https://wiki.hypr.land/configuring/core/binds/gestures/):

```lua
hl.gesture({ fingers = 3, direction = "down", action = function()
    hl.exec_cmd("qs -c azog ipc call azog pull auto")
end })
```

These are documentation examples: the user's configuration has not been edited.
This compositor gesture fires the toggle on release; it doesn't send 1:1 deltas.
Wayland QA must repeat the slow drag outside the initial
region, overstretch, close with no residual capture, Escape/keyboard after
release, content in both directions, touchpad with/without natural scrolling, and IPC
with the focused monitor. The native Python test now uses focus instead of the removed
Appearance. Offscreen doesn't verify the grab of a layer surface.

## Gestures F2 · drops and notifications (2026-11-06)

`drop-gesture-regression.qml` tests the real engines with press/move/release,
manual steps and QtTest mouse events: notification up/horizontal/down,
velocity, text leaving before the container, pause and resume of the real
expiry, priority of the touched notification, tracking and breaking of
media, micro-drop and restoration when the track/player changes, protected drops,
budding on the four routes, and rest with no active clock. It includes reduced motion,
disabled gestures, setting changes during a dismissal, and router rejection.

From the root, use a new environment per fixture; the configuration file
must not exist at the start:

```bash
gesture_check() {
    local gesture_dir
    gesture_dir="$(mktemp -d /tmp/isla-gestos-f2.XXXXXX)"
    mkdir -p "$gesture_dir/runtime" "$gesture_dir/cache" "$gesture_dir/state"
    chmod 700 "$gesture_dir/runtime"
    QT_QPA_PLATFORM=offscreen QT_QPA_PLATFORMTHEME= \
      ISLA_CONFIG="$gesture_dir/config.json" \
      XDG_RUNTIME_DIR="$gesture_dir/runtime" \
      XDG_CACHE_HOME="$gesture_dir/cache" \
      XDG_STATE_HOME="$gesture_dir/state" \
      timeout 90 quickshell -p "$1"
}
gesture_check bar/drop-gesture-regression.qml
for fixture in $(rg -l 'FluidCompanion|BeadNotification|Notifs' bar/*regression*.qml); do
    if [ "$fixture" != bar/drop-gesture-regression.qml ]; then
        gesture_check "$fixture"
    fi
done
gesture_check bar/pull-gesture-regression.qml
```

Check both the exit code and the PASS/FAIL markers. The F2 baseline
already fails in `interaction-surfaces` (Workspaces removed), `updates-service`
(FAIL marker even with exit=0) and `settings-async` (no PanelWindow backend in
offscreen); their results are kept after F2. Details and evidence in
`docs/gestos-f2-2026-11-06/REPORT.md`.

For Wayland QA, check capture outside the initial
region, stable focus/mask while dragging, click/hover, and the visual continuity
of neck, bud and micro-drop. `bar/tests/vpointer.py` is reserved for
that QA; this fixture doesn't run it, restart the shell or modify Hyprland.


## Activities · 2026-11-06

From the root, the runner creates a temporary HOME, nonexistent configuration, runtime, cache and
state per fixture. It removes WAYLAND_DISPLAY, HYPRLAND_INSTANCE_SIGNATURE
and DBUS_SESSION_BUS_ADDRESS; it never queries the real shell. It checks the FAIL
markers as well as the exit code (some older fixtures end with 0 after failing).

```bash
python -I bar/tests/activity-qml.py
python -I bar/tests/activity-cli.py
python -I bar/tests/activity-fish-button.py
fish -n bar/scripts/fish/isla.fish
/usr/lib/qt6/bin/qmllint bar/Singletons/Activities.qml \
  bar/components/ActivityDropContent.qml bar/components/FluidRecordingCompanion.qml \
  bar/components/ActivityView.qml bar/components/PillPullGesture.qml \
  bar/Singletons/Notifs.qml bar/Singletons/SystemUpdates.qml \
  bar/windows/BeadOverlay.qml bar/shell.qml bar/settings/EdotsWindow.qml \
  bar/settings/SettingsPage.qml bar/settings/FishIntegration.qml \
  bar/activities-regression.qml bar/tests/activity-fish-button.qml
```

`activity-qml.py` accepts additional fixture paths. To repeat the comparison
of drops, notifications, pull/drop and settings:

```bash
python -I bar/tests/activity-qml.py \
  bar/centered-companion-regression.qml bar/companion-continuity-regression.qml \
  bar/drop-gesture-regression.qml bar/interaction-surfaces-regression.qml \
  bar/notification-attention-regression.qml bar/notification-drop-regression.qml \
  bar/notification-priority-regression.qml bar/notification-routing-regression.qml \
  bar/notifs-surface-regression.qml bar/pull-gesture-regression.qml \
  bar/session-companion-regression.qml bar/settings-async-regression.qml \
  bar/settings-companion-regression.qml bar/updates-notice-regression.qml \
  bar/updates-service-regression.qml bar/water-decor-regression.qml \
  bar/water-drop-regression.qml
```

The baseline before and after activities matches: 14 PASS; `interaction-surfaces` (Workspaces),
`settings-async` (PanelWindow offscreen) and
`updates-service` (compare) already fail. Don't assume PASS from exit=0.

The new test covers validation, bursts, priority, eight entries, IPC methods,
controlled expiry, QObject notifications, SystemUpdates, the shared list,
drop gesture, auto target, swell/ErrorShake, reduced motion, bilingual Edots
and rest. The runner also tries the SocketServer only in its temporary runtime;
if it can't listen, it shows BLOCKED. The CLI uses a mock socket and also
tries a real AF_UNIX: EPERM produces an explicit SKIP. In this sandbox both binds
are blocked; the IPC methods are tested directly, without calling `qs ipc`
against a real instance. The fish buttons do run their real component and processes,
and verify creating/removing the link in a temporary HOME.

Rest: the 34 ms publisher and the single expiry are one-shot; they don't run without
entries. The listener waits for system events, with no polling. Content with no
activity hides ConfirmationIndicator (no arc or layer), and the springs and the
drop engine stop when settled. With a stable indeterminate activity,
only the existing arc animates; the hidden list doesn't animate indicators. Duration in
the list uses a 1 s clock only while that page is open and there are processes
running; it stops when closing, changing page or when the last process ends.
Offscreen doesn't test pixels, materials or capturing a layer surface. Wayland QA
must include coexistence with recording/focus and reabsorption.
The API, evidence and handoff are in `docs/actividades-2026-11-06/REPORT.md`.

## Device moments (dispositivos-2026-11-06)

`device-moments-regression.qml` (~25 s, real times of the one-shot Timers)
covers with simulated data: `devices.*` settings, Bluetooth (connection, hover that
pauses 3.5 s, batteries, disconnection, low battery once per connection), power
(2 s, plug/unplug), USB (monitor lines, open, eject with a simulated
`runner` and errors), privacy (400 ms hysteresis, names, brief
link) and queue/priority (open surface, fullscreen, DND, gesture,
notification, expiry). Run with a nonexistent ISLA_CONFIG and temporary XDG_*:
`python /tmp/gestos-f1-validate.py <fase> bar/device-moments-regression.qml`.
Not tested offscreen: BeadOverlay wiring (no PanelWindow backend),
live Bluetooth/UPower/Pipewire/udisks sources, real hover/click, pixels.
Rest: only one-shot Timers while there is a moment or privacy
transition; the only new process is `scripts/isla-device-storage`
(`udisksctl monitor`, only with `devices.storage`). Monitor self-check:
`python3 bar/scripts/isla-device-storage --self-test`. Details in
`docs/dispositivos-2026-11-06/REPORT.md`.

## Apps are born from the island (launch-flight-regression)

`bar/launch-flight-regression.qml` tests the flight engine (`components/LaunchFlight.qml`
+ `LaunchFlight.js`) with `manualStep`, simulated `openwindow` / `activewindowv2` events and an
injected geometry provider: it doesn't touch Hyprland or launch apps. It covers class matching,
zero delay (order `controller.launch` -> `Apps.announceLaunch` by text), the sequence
bud -> break with residue -> flight -> retarget (position ±1·s, velocity ±10 %) -> arrival,
coverage <= 220 ms, 6 s with no window, existing window, hidden workspace, another monitor,
reduceMotion / setting off / fullscreen, and rest with no scene. The wiring of
`BeadOverlay` can't be instantiated offscreen: it is only checked by text and `qmllint`.
Run: `python /tmp/gestos-f1-validate.py <fase> bar/launch-flight-regression.qml`
(nonexistent ISLA_CONFIG). Real Wayland QA (neck, glass, `decoration:rounding`) is still pending.

## water-reactive-regression (living material)
Numeric rules (tint <= 12 % and contrast with extreme covers in dark/light/real themes, ripple
proportional/bounded/unstacked, bass envelope 40/220 ms and +-8 %) plus live PillBody: ripple ~450 ms,
0 frames at rest/pause/settled tint, spring crossfade without overshoot, ~1.2 s relaxation, fallbacks
(reduceMotion, waterBody=false, broken shader, software) and OSD wiring in `Pill`.
Run: `python /tmp/gestos-f1-validate.py <fase> bar/water-reactive-regression.qml` (and with
`QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl` for the live branch; in software only the pure
rules and the fallbacks run). Offscreen is not visual QA; Wayland QA of the highlight, tint and ring is missing.

App flight (isolated scene, no apps launched): `ISLA_CONFIG=$T/shell.json ISLA_STAGE_OUT=$T QT_QPA_PLATFORM=offscreen quickshell -p azog/launch-flight-stage.qml`
saves `stage-<ms>-<fase>.png` frames. Offscreen is good for reviewing shape and trajectory; it is not Wayland QA.

## files-integration-regression + files-ipc (file explorer, composition)
`ISLA_CONFIG=$(mktemp -u).json QT_QPA_PLATFORM=offscreen qs -p azog/files-integration-regression.qml` mounts `FilesView`
on a fixture in mktemp (trash isolated with `XDG_DATA_HOME`, stub opener): history (Alt+←/→, Backspace),
opening a file with spaces and `#` (a single argv to the opener), conflict dialog (Omitir/Mantener ambos/Reemplazar, i.e. skip/keep both/replace, and Esc),
trash + Ctrl+Z, context menu, new folder/rename, link to `Config.files` (Ctrl+H, list/grid view),
folder deleted under the view (fallback + notice), notice for items that can't be shown, and Ctrl+W. It refuses to run if
`ISLA_CONFIG` isn't in /tmp (it saves settings). `python bar/tests/files-ipc.py` starts an isolated `bar/files-test-host.qml`
and checks `ipc call files open|toggle|close` (relative/nonexistent = false, a file opens its folder, toggle x2 with no windows).
Offscreen is logic, not visual QA: floating window, glass, size/centering (windowrule) and `xdg-open` are left for Wayland QA.

## File explorer: full suite (2026-11-07)
Every QML is launched with `ISLA_CONFIG=$(mktemp -u).json QT_QPA_PLATFORM=offscreen timeout 300 qs -p azog/<name>.qml`
(never with the real HOME) and ends with `PASS:` in the log. The Python ones don't need a shell.

| Test | Covers |
| --- | --- |
| `file-ops-regression.qml` | `FileOps` queue (FIFO, copy/move/trash/rename, undo, cancel, conflicts, thumbnails outside the queue); 13 scenarios. Can give a false red when the machine is heavily loaded (fixed timeout) |
| `files-model-regression.qml` | `PathUtil` and `FilesModel`: empty folder, 20000 files, broken symlink, filter, hidden files, odd names, `pathLost` |
| `files-progress-regression.qml` | `OperationProgress` (operations bar): appearance delay, indeterminate segment, spring fill without jumps, check when a copy finishes, silent rename, cancel once. Logic, not visual QA |
| `files-views-regression.qml` | selection by path (click/Ctrl/Shift/keyboard/band), list and grid, reordering, thumbnails with `thumbResolver`, 20k = 41 delegates |
| `files-nav-regression.qml` | breadcrumbs, path editing/validation, XDG places, `lsblk` drives, malformed JSON, sidebar |
| `files-integration-regression.qml` | `FilesView` composition (see the previous section) |
| `files-interaction-regression.qml` | QuickLook (origin/return/content/reduceMotion), search while typing, payload and drag threshold, internal/external drops, band; 10 tests |
| `files-motion-regression.qml` | monotonic opening, directional entry, interrupted navigation, sliding highlight, breadcrumb/thumbnail fade, hidden window, reduceMotion, interruption toward 20k; 10 tests |
| `python3 bar/tests/files-helper.py` | `services/files_helper.py` (NDJSON): listing, copy/move/trash/restore, conflicts, thumbnails; 35 unittest tests |
| `python3 bar/tests/files-helper-rs.py` | Python/Rust parity of `azog-files-helper` (23 cases: events, exit codes and resulting tree; requires `cargo build --release` in `bar/services/files-helper`; `cargo test --release` there runs 5 unit tests) |
| `files-chooser-regression.qml` | `FilesView` in picker mode: open, multiple, folder, save, double click; 10 checks. `python3 bar/tests/azog-portal.py`: D-Bus service helpers |
| `python3 bar/tests/files-settings.py` | defaults, validation and round trip of the `files` section |
| `python3 bar/tests/files-ipc.py` | IPC `files open|toggle|close` with an isolated `bar/files-test-host.qml` |
| `python3 bar/tests/files-performance.py` | 20000 files offscreen: cold open, scroll (p50/p95), navigation, RSS, per-type profile; writes JSON to /tmp. A measurement, not visual QA |

Offscreen is not visual or Wayland QA: real dragging, outgoing DnD, multi-monitor, cold open via `FilesWindow`
and Hyprland windowrules are left for manual QA.


## Performance center (2026-11-13)

| Test | Covers |
| --- | --- |
| `python3 bar/tests/perf-sampler.py` | `services/perf_sampler.py` with /proc fixtures: CPU/memory/network/disk, missing reads = `null` (never 0), ordering with 0.5 % buckets, shell tree and helpers, PID reuse guard (`pid:start`), no privilege escalation, exit on stdin close; 41 checks |
| `python3 bar/tests/perf-sampler-reliability.py` | Python and compiled Rust: pidfd opened before validating identity, process that exits during validation, 2 s NVIDIA timeout, and probe cleanup on EOF/TERM/KILL/parent death; 18 checks with disposable processes |
| `python3 bar/tests/perf-sampler-protocol.py` | Fake offscreen helper: broken JSON, null, incomplete response, invalid inner elements, blocking and persistent failure; recovery and a maximum of three restarts |
| `python3 bar/tests/perf-center-qml.py` | isolated offscreen `bar/perf-center-regression.qml`: model mirror without reinserting, histories capped at 60 with gaps, selection by key after reordering/disappearing, risk derived from the tree (shell/session/helper, foreign and kthreads blocked), real TERM on a disposable `sleep` after confirming, expired key rejected, sampler lifecycle with `PerfSurface` (page requested via IPC, remembers the tab) |

Offscreen is not visual QA. Real window: `qs -c azog ipc call perf open processes|overview|shell` and `... perf close`.

## Reliability recovery · 2026-11-13

`python3 bar/tests/activity-qml.py bar/files-drag-lifecycle-regression.qml`
checks cancelled asynchronous drag captures cannot consume a newer request.
`python3 bar/tests/files-helper.py` includes cancellation of a real stalled gio
stub and verifies that the child is reaped and the source remains intact.

`bar/tests/surface-audit.py` now runs offscreen with private runtime/HOME and
D-Bus. It rejects files-interaction and surface-navigation: native DnD and
PanelWindow tests belong in a disposable compositor. Do not point them at the
working desktop. Isolated Sway execution and limitations are recorded in
`docs/surface-audit-2026-11-13/recovery-lab/REPORT.md`; this is not a GPU benchmark
or proof that the historical Hyprland crash is fixed.

## Azog identity

`python bar/tests/activity-qml.py bar/workspace-flash-regression.qml` checks the
workspace number beside the clock: queued numeric direction, two-digit width,
fade before contraction, closing mid-roll, reopening without width/opacity jumps,
two UI scales, all four indicator styles, and reduced motion during exit.
Set `ISLA_FLASH_TIMING=1` without captures to sample Qt frame intervals during
25 rapid switches per style. The fixture reports the median, p95 and maximum. `surface-audit.py --output DIR
workspace-flash` saves sampled opening, two-digit, leaving and contracting images.
These samples check layout; they do not measure desktop frame pacing.

`ISLA_CONFIG=/tmp/isla-flash.json QT_QPA_PLATFORM=offscreen quickshell -p
bar/workspace-flash-art-regression.qml` opens every clock-side flash style on 3,
rolls to 5 and to 9 (past the die and the dragon balls); `ISLA_FLASH_STYLES`
limits the styles and `ISLA_TEST_OUTPUT` saves the frames.
`QT_QPA_PLATFORM=offscreen quickshell -p azog/workspace-art-regression.qml` does
the same for the workspace rail styles with a 1 → 4 → 2 jump (`ISLA_ART_STYLES`,
`ISLA_TEST_OUTPUT`). Both check that every style renders and settles, and the rail
run fails if any piece of a style is drawn outside the glass after settling
(including the first frame on desktop 1); judge the motion from the saved frames.
`ISLA_CONFIG=/tmp/isla-art-edge.json QT_QPA_PLATFORM=offscreen quickshell -p
bar/workspace-art-edge-regression.qml` covers the edge cases found in review:
Snake when motion is reduced mid-trip, Poké Ball and Constellation after a click
on the hovered desktop (and no late replay), the Mercury droplet on a 10-desktop
jump, the coin changing digit only on its back, the die never showing its
landing face early, and the drop waiting for the slot to open.

```sh
python bar/tests/surface-audit.py --output /tmp/azog-brand brand-identity
```

Isolated offscreen fixture: kit v2 outlines at 16/24/32 px, lockup with a light test
palette and a dark palette, mark in Settings normal/compact, and lock screen.
It checks that the launcher logo yields space to media and narrow headers,
and that the lock screen signature is hidden on screens shorter than 600 px.

## First-run welcome

```sh
python bar/tests/surface-audit.py --output /tmp/azog-welcome welcome
```

Offscreen fixture for `WelcomeScene`: the drop merging with the Bead, lockup and
greeting, the logo returning to the Bead, initial step with Enter, a step that
completes when the real surface is opened and closed, another surface that doesn't complete it,
summary, exit that releases the keyboard, Esc during the intro and reduced
motion. It saves screenshots of each phase. Keyboard focus between layers, real
shortcuts and the `$XDG_STATE_HOME/isla/welcome-seen` marker are only
validated in a Hyprland session (test VM); `qs -c azog ipc call azog
welcome` replays it.
It doesn't run PAM or use the active graphical session.

`python bar/tests/activity-qml.py bar/workspace-position-regression.qml` exercises
workspace flashes in the complete Pill with TopBarModules, split/compact layouts,
scales 1/1.35 and reduced motion. It checks subpixel centering, persistent body
and drop state, expressive offset/velocity and wake after an inactive resize.
`surface-audit.py --output DIR workspace-position` retains 64 ms samples from
16 ms geometry checks, including contraction/reopening. Offscreen images do not
validate the native glass material or display frame pacing.

`node bar/tests/settings-backup.cjs` checks the export whitelist, the export→import round trip, corrupt files and unsupported versions. `bar/settings-backup-regression.qml` (isolated `AZOG_CONFIG`, run like the other offscreen fixtures) checks that importing creates a draft that discard reverts, and that invalid files or pending field edits change nothing.
