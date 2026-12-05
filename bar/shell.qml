//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1
//@ pragma DefaultEnv QS_DROP_EXPENSIVE_FONTS=1
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
//@ pragma DefaultEnv QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
import QtQuick
import Quickshell
import Quickshell.Io
import "Singletons"
import "components"
import "windows"
import "components/perf"

/**
 * Isla · shell. Port of Ricelin `pill/shell.qml`: two `PanelWindow`s per
 * monitor (Variants over Quickshell.screens):
 *
 *  - `reserve`: empty strip that only reserves struts (exclusionMode Normal,
 *    exclusiveZone = pill height at rest, aboveWindows, mask = empty Region
 *    = click-through). Tiled windows never sit over the pill.
 *  - `overlay`: transparent full-screen, WlrLayer.Overlay, exclusionMode
 *    Ignore, namespace "quickshell.azog"; anchors the single top-centre Pill and
 *    routes input with a tri-state mask:
 *        monFullscreen ? hiddenRegion : (modal ? fullRegion : pillRegion)
 *    rest → only the pill captures clicks (the rest goes to windows); surface
 *    open → whole layer + backdrop-dismiss; fullscreen → click-through + pill
 *    retracted.
 *
 * `IpcHandler { target: "azog" }` exposes clock/mixer/media/calendar/peek/hide
 * for keybinds. An empty monitor resolves to the focused one. ShellRuntime integrates
 * the desktop services with the router.
 */
ShellRoot {
    id: root

    // Bursts of `azog reload` are merged into a single reload (QA-10).
    Timer {
        id: reloadDebounce
        interval: 400
        onTriggered: Quickshell.reload(false)
    }

    settings.watchFiles: true
    Connections {
        target: SystemUpdates
        function onShellUpdated() { reloadDebounce.restart() }
    }
    Component.onCompleted: {
        Activities.initialize()
        Themes.reconcile()
    }

    SurfaceRouter {
        id: navigation
        mediaAvailable: Players.has
    }

    ShellRuntime { router: navigation }

    Connections {
        target: Screenshot
        // The captured monitor's island presents the capture; if it is hidden
        // (fullscreen) or asking for a password, a normal notice is enough.
        function onOfferRequested(monitor: string, path: string, message: string) {
            const window = monitorWindows.instances.find(item => item.modelData.name === monitor)
            const busy = navigation.openMon === monitor && navigation.openSurface === "auth"
            if (window && !window.overlay.monFullscreen && !busy) navigation.present(monitor, "capture")
            else Notifs.postLocal(message, path, [], "")
        }
    }

    // First run: the setup (language, wallpaper, clock) comes first, then the
    // welcome tour. Each is shown once per user; `azog setup` and
    // `azog welcome` replay them.
    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"
    readonly property string welcomeMarker: stateHome + "/isla/welcome-seen"
    readonly property string setupMarker: stateHome + "/azog/setup-done"
    property bool firstRun: false
    property bool setupFirstRun: false
    property var welcomeScreen: null
    property var setupScreen: null
    readonly property var pickingScreen: Quickshell.screens.find(screen => screen.name === Screenshot.pickingMonitor) || null
    function focusedScreen() {
        return Quickshell.screens.find(screen => screen.name === navigation.focusedMonitorName) || DisplaySettings.primaryScreen || null
    }
    function startWelcome() {
        if (welcomeScreen || setupScreen) return false
        welcomeScreen = focusedScreen()
        return welcomeScreen !== null
    }
    function startSetup() {
        if (setupScreen || welcomeScreen) return false
        setupScreen = focusedScreen()
        return setupScreen !== null
    }
    function markDone(path) {
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"${1%/*}\" && : > \"$1\"", "sh", path])
    }
    FileView {
        path: root.welcomeMarker
        printErrors: false
        onLoadFailed: root.firstRun = true
    }
    FileView {
        path: root.firstRun ? root.setupMarker : ""
        printErrors: false
        onLoaded: welcomeDelay.start()
        onLoadFailed: setupDelay.start()
    }
    Timer { id: setupDelay; interval: 600; onTriggered: root.setupFirstRun = root.startSetup() }
    // Let the Bead settle before the welcome takes the stage.
    Timer { id: welcomeDelay; interval: 1500; onTriggered: root.startWelcome() }
    LazyLoader {
        active: root.setupScreen !== null
        SetupWindow {
            screen: root.setupScreen
            onDone: {
                root.markDone(root.setupMarker)
                root.setupScreen = null
                if (root.setupFirstRun) welcomeDelay.start()
                root.setupFirstRun = false
            }
        }
    }
    LazyLoader {
        active: Screenshot.picking && root.pickingScreen !== null
        RegionPicker { screen: root.pickingScreen }
    }
    LazyLoader {
        active: root.welcomeScreen !== null
        WelcomeWindow {
            router: navigation
            screen: root.welcomeScreen
            onDone: {
                root.markDone(root.welcomeMarker)
                root.welcomeScreen = null
            }
        }
    }

    // The explorer lives in its own process: scripts/isla-files -> files-app.qml.
    /** Performance center: qs -c azog ipc call perf open [overview|processes|shell]. */
    PerfIpc { router: navigation }

    IpcHandler {
        target: "azog"
        function pull(target: string): bool {
            for (let i = 0; i < monitorWindows.instances.length; i++) {
                const monitor = monitorWindows.instances[i]
                if (monitor.modelData.name === navigation.focusedMonitorName)
                    return monitor.overlay.togglePull(target)
            }
            return false
        }
        function bodyOpen(): bool {
            const monitor = navigation.focusedMonitorName || (DisplaySettings.primaryScreen ? DisplaySettings.primaryScreen.name : "")
            navigation.fileActivationRequested(monitor)
            return true
        }
        function bodyFile(path: string): bool {
            if (!Config.appearance.personality || !Config.appearance.bodyMessenger || !path.startsWith("/")) return false
            const monitor = navigation.focusedMonitorName || (DisplaySettings.primaryScreen ? DisplaySettings.primaryScreen.name : "")
            navigation.fileOffered(monitor, path)
            return true
        }
        function screenshot(mode: string): bool {
            const screen = root.focusedScreen()
            return Screenshot.capture(mode, screen ? screen.name : "")
        }
        function settings(): bool { navigation.toggleSurface("", "settings"); return true; }
        /** Explorer as a pill surface. Empty `path` = last folder; absolute = opens there. */
        function files(path: string): bool {
            if (path.length && path.charAt(0) !== "/") return false
            const open = navigation.openSurface === "files"
            const elsewhere = open && navigation.focusedMonitorName && navigation.openMon !== navigation.focusedMonitorName
            FilesCenter.request(path)
            if (!(open && !elsewhere && path.length)) navigation.toggleSurface("", "files")
            return true
        }
        function clock(mon: string): bool     { navigation.toggleSurface(mon, "calendar"); return true; }
        function calendar(mon: string): bool   { navigation.toggleSurface(mon, "calendar"); return true; }
        function mixer(mon: string): bool      { navigation.toggleSurface(mon, "mixer"); return true; }
        function media(mon: string): bool { navigation.toggleSurface(mon, "media"); return true; }
        function focus(mon: string): bool { navigation.toggleSurface(mon, "focus"); return true; }
        function recording(mon: string): bool { navigation.toggleSurface(mon, "recording"); return true; }
        function workspaces(mon: string): bool { navigation.toggleSurface(mon, "workspaces"); return true; }
        function notifs(mon: string): bool   { navigation.toggleSurface(mon, "notifs"); return true; }
        function wallpaper(mon: string): bool { navigation.toggleSurface(mon, "wallpaper"); return true; }
        function launcher(mon: string): bool { navigation.toggleSurface(mon, "launcher"); return true; }
        /** System menu: the launcher opened with «>» (Super+Alt+Space). */
        function menu(mon: string): bool {
            SystemMenu.pendingQuery = SystemMenu.prefix
            navigation.toggleSurface(mon, "launcher")
            return true
        }
        /** Clipboard history (cliphist). Super+V by default. */
        function clipboard(mon: string): bool { navigation.toggleSurface(mon, "clipboard"); return true; }
        function shortcuts(mon: string): bool { navigation.toggleSurface(mon, "shortcuts"); return true; }
        /** Utilities (KeepAwake + Brightness + QuickToggles). Super+U by default. */
        function utils(mon: string): bool { navigation.toggleSurface(mon, "utils"); return true; }
        /** Connectivity panel: Wi-Fi + full Bluetooth. */
        function connectivity(mon: string): bool { navigation.toggleSurface(mon, "connectivity"); return true; }
        /** Session menu: logout/shutdown/reboot/lock. Super+M opens the panel. */
        function session(mon: string): bool { navigation.toggleSurface(mon, "session"); return true; }
        /** Replays the first-run welcome on the focused monitor. */
        function welcome(): bool { return root.startWelcome() }
        /** Opens the first-run setup (language, wallpaper, clock) on the focused monitor. */
        function setup(): bool { return root.startSetup() }
        function peek(mon: string): bool       { navigation.peek(mon); return true; }
        function hide(): bool                  { navigation.close(); return true; }
        /** Opens any surface by name — a door for scripting. */
        function page(mon: string, name: string): bool {
            // "audio" is the public name of the mixer.
            const surface = name === "audio" ? "mixer" : name
            const known = ["calendar", "clipboard", "connectivity", "focus", "launcher", "media",
                           "mixer", "notifs", "overview", "recording", "perf", "session", "settings", "shortcuts", "files",
                           "utils", "wallpaper", "workspaces", "appearance"]
            if (known.indexOf(surface) < 0) return false
            navigation.toggleSurface(mon, surface)
            return true
        }
        /** Overview (Windows-style alt+tab): pill surface with live mini-windows
         *  + keyboard navigation. Toggle with `qs -c azog ipc call azog
         *  overview ""` (Super+Shift+Tab). While open the overlay takes Exclusive
         *  keyboard focus → Tab/arrows cycle windows, Enter focuses, Esc exits. */
        function overview(mon: string): bool { navigation.toggleSurface(mon, "overview"); return true; }
        /** Reloads the Matugen colors after a wallpaper change.
         *  Invoked by the setWallpaper script via:
         *  qs -c azog ipc call azog reloadColors */
        function reloadColors(): bool { IslaPalette.forceReload(); return true; }
        function paletteStatus(): string {
            return JSON.stringify({loaded:IslaPalette.loaded, error:IslaPalette.error,
                wallpaper:IslaPalette.wallpaper, primary:String(IslaPalette.accent),
                surface:String(IslaPalette.background), file:Config.paletteFile})
        }
        /** Quickshell reload keeping the native resource handover.
         *  qs -c azog ipc call azog reload */
        function reload(): bool { reloadDebounce.restart(); return true; }
    }

    // Reserve follows the layout committed by this monitor's overlay.
    Variants {
        id: monitorWindows
        model: Quickshell.screens
        Scope {
            id: monitor
            required property var modelData
            readonly property alias overlay: monitorOverlay
            LazyLoader {
                active: Wallpapers.applying && !Flags.reduceMotion && monitorOverlay.contentItem.GraphicsInfo.api !== GraphicsInfo.Software
                WallpaperRippleWindow { screen: monitor.modelData }
            }
            BeadReserve { modelData: monitor.modelData; compact: monitorOverlay.compact }
            BeadOverlay { id: monitorOverlay; modelData: monitor.modelData; router: navigation }
        }
    }
}
