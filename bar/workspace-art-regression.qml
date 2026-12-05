import QtQuick
import Quickshell
import "components"
import "Singletons"

// QT_QPA_PLATFORM=offscreen quickshell -p bar/workspace-art-regression.qml
// ISLA_ART_STYLES=mercury,snake limits the run; ISLA_TEST_OUTPUT=/dir saves a contact
// sheet per style (rows: rest, mid-travel and settled, for a 1 -> 4 -> 2 -> 6 -> 1 run).
// After each settle every visible piece of the art must sit inside the rail's glass.
ShellRoot {
    id: test
    readonly property var all: ["numbers", "dots", "bars", "capsules", "pacman", "mercury", "pokeball",
        "snake", "mario", "hearts", "sharingan", "constellation"]
    readonly property var styles: (Quickshell.env("ISLA_ART_STYLES") || "").length
        ? Quickshell.env("ISLA_ART_STYLES").split(",") : all
    readonly property string out: Quickshell.env("ISLA_TEST_OUTPUT") || ""
    // Frame offsets (ms) captured after each switch.
    readonly property var frames: [0, 60, 120, 200, 320, 700, 1300]
    property int styleIndex: 0
    property int frame: 0
    property int phase: 0
    function check(ok, message) { if (!ok) { console.error("FAIL:", message); Qt.exit(1) } }
    function find(item, name) {
        if (item.objectName === name) return item
        for (const child of item.children) { const match = find(child, name); if (match) return match }
        return null
    }
    // Pieces wider than the rail are full-size containers; only what they hold is checked.
    function strays(item, out) {
        for (const child of item.children) {
            if (!child.visible || child.opacity < 0.05) continue
            if (child.width > 0 && child.width < rail.width - 1) {
                const left = child.mapToItem(rail, 0, 0).x, right = child.mapToItem(rail, child.width, 0).x
                if (Math.min(left, right) < rail.navWidth - 0.5 || Math.max(left, right) > rail.width + 0.5)
                    out.push(Math.round(left) + ".." + Math.round(right))
            }
            strays(child, out)
        }
        return out
    }
    function checkBounds() {
        const art = find(rail, "workspaceArt")
        if (!art || !art.item) return
        const out = strays(art.item, [])
        check(out.length === 0, rail.style + " draws outside the glass on desktop " + rail.activeId
            + " (glass " + rail.navWidth + ".." + Math.round(rail.width) + "): " + out.join(", "))
    }

    FloatingWindow {
        id: window
        visible: true
        implicitWidth: 420; implicitHeight: 64
        color: Theme.background
        Rectangle {
            id: stage
            anchors.fill: parent
            color: Theme.background
            TopWorkspaceRail {
                id: rail
                x: 16; y: 8
                availableWidth: 380
                count: 6
                activeId: 1
                style: test.styles[test.styleIndex]
                occupied: ({ 1: { occupied: true }, 2: { occupied: true }, 4: { occupied: true },
                    5: { occupied: true, urgent: true } })
            }
        }
    }
    function grab(tag) {
        if (!out) return
        stage.grabToImage(result => result.saveToFile(out + "/" + rail.style + "-" + tag + ".png"))
    }
    Timer {
        id: driver
        interval: 400; running: true
        onTriggered: test.step()
    }
    function schedule(ms) { driver.interval = Math.max(1, ms); driver.restart() }
    function step() {
        const targets = [4, 2, 6, 1]
        if (phase === 0) {
            check(rail.visible, "rail fits: " + rail.style)
            checkBounds()
            grab("0-rest")
            phase = -1
            schedule(150)
            return
        }
        if (phase === -1) {
            phase = 1; frame = 0
            rail.activeId = targets[0]
            schedule(1)
            return
        }
        const target = targets[phase - 1]
        if (frame < frames.length) {
            grab(phase + "-" + String(frames[frame]).padStart(4, "0"))
            // The last grab needs a moment to reach disk before the scene changes.
            const next = frame + 1 < frames.length ? frames[frame + 1] - frames[frame] : 300
            frame++
            schedule(next)
            return
        }
        checkBounds()
        if (phase < targets.length) {
            phase++; frame = 0
            rail.activeId = targets[phase - 1]
            schedule(1)
            return
        }
        check(rail.activeId === 1, "rail ended on 1")
        if (styleIndex + 1 < styles.length) {
            styleIndex++
            phase = 0; rail.activeId = 1
            schedule(500)
            return
        }
        console.log("PASS: workspace rail styles render and settle:", styles.join(", "))
        Qt.exit(0)
    }
}
