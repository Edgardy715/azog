import QtQuick
import QtTest
import Quickshell
import "components"
import "Singletons"

ShellRoot {
    settings.watchFiles: false
    Window {
        id: scene
        visible: true
        width: 460; height: 110
        color: Theme.background
        Rectangle {
            anchors.centerIn: parent
            width: status.width + 36; height: status.coreH
            radius: height / 2
            color: Theme.cardTop
            BeadRestStatus {
                id: status
                anchors.centerIn: parent
                now: new Date(2026, 10, 15, 9, 41)
            }
        }
        FrameAnimation {
            id: sample
            property var intervals: []
            onTriggered: if (currentFrame > 1) intervals.push(frameTime * 1000)
        }
        TestCase {
            name: "WorkspaceFlash"
            when: scene.visible && Config.loaded
            function check(ok, message) {
                if (!ok) { console.error("FAIL:", message); throw new Error(message) }
            }
            function equal(actual, expected, message) {
                check(actual === expected, (message || "values match") + ": " + actual + " vs " + expected)
            }
            function capture(name) {
                const out = Quickshell.env("ISLA_TEST_OUTPUT")
                if (out) grabImage(scene.contentItem).save(out + "/" + name + ".png")
            }
            function test_flash() {
                try {
                    Config.update({appearance: {reduceMotion: false}})
                    const slot = status.children.find(item => item.hasOwnProperty("shown") && item.hasOwnProperty("number"))
                    const reel = slot.children[0].children.find(item => item.hasOwnProperty("rollDirection"))
                    const content = reel.parent
                    for (const scale of [1, 1.35]) {
                        status.s = scale
                        wait(50)
                        const base = status.implicitWidth
                        status.flashWorkspace(2)
                        wait(600)
                        equal(reel.shown, "2")
                        capture("workspace-open-" + scale)
                        status.flashWorkspace(5)
                        wait(30)
                        status.flashWorkspace(8)
                        status.flashWorkspace(6)
                        tryCompare(reel, "incoming", "6", 1500)
                        equal(reel.rollDirection, 1, "queued direction follows the displayed value, not a skipped workspace")
                        wait(500)
                        status.flashWorkspace(10)
                        wait(500)
                        check(reel.width >= reel.cellWidth * 2, "two digits fit their reel")
                        capture("workspace-two-digits-" + scale)
                        status.flashWorkspace(11)
                        wait(40)
                        check(reel.animating, "exercise closing during a number roll")
                        const fullWidth = slot.width
                        slot.shown = false
                        wait(50)
                        check(content.opacity > 0 && content.opacity < 1, "number fades before contraction")
                        equal(slot.width, fullWidth, "clock stays still while the digit leaves")
                        check(!reel.animating, "closing does not keep rolling a disappearing number")
                        capture("workspace-leaving-" + scale)
                        const opacity = content.opacity
                        status.flashWorkspace(3)
                        check(Math.abs(content.opacity - opacity) < 0.01, "reopening preserves current opacity")
                        wait(400)
                        slot.shown = false
                        wait(230)
                        check(slot.width > 0 && slot.width < fullWidth, "empty slot contracts smoothly")
                        equal(content.opacity, 0, "no digit is squeezed by the closing gap")
                        capture("workspace-contracting-" + scale)
                        const midWidth = slot.width
                        status.flashWorkspace(7)
                        equal(slot.width, midWidth, "interrupted contraction preserves width")
                        wait(550)
                        slot.shown = false
                        wait(50)
                        Config.update({appearance: {reduceMotion: true}})
                        tryCompare(slot, "width", 0)
                        check(!status.workspaceAnimating)
                        status.flashWorkspace(12)
                        equal(slot.width, 24 * scale)
                        equal(reel.shown, "12")
                        slot.shown = false
                        equal(slot.width, 0)
                        wait(50)
                        check(Math.abs(status.implicitWidth - base) < 0.01, "returns to the clock's original width")
                        Config.update({appearance: {reduceMotion: false}})
                    }
                    status.s = 1
                    for (const style of ["reel", "orbit", "wave", "deck"]) {
                        check(Config.update({appearance: {workspaceFlashStyle: style}}).ok, "select " + style)
                        status.flashWorkspace(2)
                        wait(550)
                        equal(slot.style, style)
                        const art = content.children.find(item => item.hasOwnProperty("sourceComponent"))
                        equal(!!art.item, style !== "reel", "only selected artwork loads")
                        if (art.item) check(art.item.item !== null, "art renders")
                        status.flashWorkspace(10)
                        for (let frame = 0; frame < 12; ++frame) {
                            capture(style + "-" + frame)
                            wait(26)
                        }
                        equal(reel.shown, "10")
                        if (Quickshell.env("ISLA_FLASH_TIMING") === "1") {
                            sample.intervals = []
                            sample.start()
                            for (let change = 0; change < 25; ++change) {
                                status.flashWorkspace(change % 2 ? 11 : 3)
                                wait(48)
                            }
                            sample.stop()
                            const times = sample.intervals.sort((a, b) => a - b)
                            check(times.length > 10, "frame clock sampled")
                            console.log("FRAME_INTERVAL_MS", style, times.length,
                                "median", times[Math.floor(times.length / 2)],
                                "p95", times[Math.floor(times.length * 0.95)], "max", times[times.length - 1])
                        }
                        status.flashWorkspace(3)
                        wait(50)
                        Config.update({appearance: {reduceMotion: true}})
                        equal(reel.shown, "3")
                        check(!reel.animating, "reduce motion stops active design")
                        slot.shown = false
                        equal(slot.width, 0)
                        check(!art.item, "art unloads while idle")
                        Config.update({appearance: {reduceMotion: false}})
                    }
                    console.log("PASS: four flash styles, numeric direction, two digits, staged contraction, reversal, scale and reduced motion")
                    Qt.quit()
                } catch (error) {
                    console.error("FAIL: workspace flash", error)
                    Qt.callLater(() => Qt.exit(1))
                }
            }
        }
    }
    Timer { running: true; interval: 30000; onTriggered: { console.error("FAIL: workspace flash timeout"); Qt.exit(1) } }
}
