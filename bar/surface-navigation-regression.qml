import QtQuick
import QtTest
import Quickshell
import "Singletons"
import "components"
import "windows"

// Production layer surface, disposable configuration, no activation of system actions.
ShellRoot {
    settings.watchFiles: false
    SurfaceRouter { id: router; focusedMonitorName: Quickshell.screens[0].name }
    BeadOverlay { id: overlay; router: router; modelData: Quickshell.screens[0] }
    FrameAnimation {
        running: checks.measuring
        onTriggered: checks.intervals.push(frameTime * 1000)
    }
    TestCase {
        id: checks
        parent: overlay.contentItem
        name: "SurfaceNavigation"
        when: Config.loaded && overlay.visible
        property bool finished: false
        property bool measuring: false
        property var intervals: []
        readonly property var names: ["calendar", "clipboard", "connectivity", "focus", "launcher",
            "media", "mixer", "notifs", "overview", "perf", "recording", "session", "settings",
            "shortcuts", "utils", "wallpaper"]
        function find(item, predicate) {
            if (!item) return null
            if (predicate(item)) return item
            for (const child of item.children || []) {
                const found = find(child, predicate)
                if (found) return found
            }
            return null
        }
        function shown(name) {
            if (router.openSurface !== name) return null
            if (name === "settings") return find(overlay.contentItem, item =>
                typeof item.showProfile === "function" && item.contentReady)
            if (name === "session") return find(overlay.contentItem, item =>
                String(item).startsWith("SessionSurface_") && item.active && item.morphCloseness > .99)
            if (name === "media" && !overlay.compact) {
                const media = overlay.mediaSurfaceItem
                return media && media.active && media.morphCloseness > .99 ? media : null
            }
            const pill = findChild(overlay.contentItem, "beadPill")
            const item = pill && pill.surfaceItem
            return item && item.active && item.morphCloseness > .99 ? item : null
        }
        function test_navigation() {
            try {
                for (const layout of ["split", "compact"]) for (const reduced of [false, true]) {
                    verify(Config.update({appearance:{barLayout:layout,reduceMotion:reduced}}).ok)
                    router.reduceMotion = reduced
                    tryCompare(overlay, "compact", layout === "compact", 6000)
                    for (const name of names) {
                        intervals = []; measuring = true
                        const start = Date.now()
                        router.toggleSurface("", name)
                        tryVerify(() => shown(name) !== null, 8000)
                        const elapsed = Date.now() - start
                        wait(100)
                        measuring = false
                        const samples = intervals.slice().sort((a,b) => a-b)
                        console.log("NAV_METRIC", JSON.stringify({surface:name,layout:layout,reduced:reduced,
                            readyMs:elapsed,frames:samples.length,p95DriverMs:samples.length ? samples[Math.floor((samples.length-1)*.95)] : null,
                            maxDriverMs:samples.length ? samples[samples.length-1] : null}))
                        keyClick(Qt.Key_Escape)
                        tryCompare(router, "openSurface", "", 6000)
                        tryCompare(overlay, "kbFocusWanted", false, 6000)
                        wait(reduced ? 30 : 650)
                    }
                    // Reverse order, interrupt every entry before its motion has settled.
                    for (let i = names.length - 1; i >= 0; --i) {
                        router.toggleSurface("", names[i]); wait(45)
                    }
                    router.toggleSurface("", "settings")
                    tryVerify(() => shown("settings") !== null, 8000)
                    keyClick(Qt.Key_Escape)
                    tryCompare(router, "openSurface", "", 6000)
                    tryCompare(overlay, "kbFocusWanted", false, 6000)
                    wait(650)
                }
                console.log("PASS: 16 surfaces open, materialize, Escape, release keyboard and survive reverse interrupted retargeting in split/compact and normal/reduced motion")
            } catch (error) { console.error("FAIL: surface navigation", router.openSurface, error.message) }
            measuring = false; finished = true
        }
    }
    Timer { interval: 100; running: checks.finished; onTriggered: Qt.quit() }
    Timer { interval: 240000; running: true; onTriggered: { console.error("FAIL: navigation timeout"); Qt.exit(1) } }
}
