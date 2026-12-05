import QtQuick
import Quickshell
import "components"
import "Singletons"

// ISLA_CONFIG=/tmp/isla-flash.json QT_QPA_PLATFORM=offscreen quickshell -p azog/workspace-flash-art-regression.qml
// Every clock-side flash style opens on desktop 3, rolls to 5 and to 9 (past the dice and the
// dragon balls) and closes. ISLA_FLASH_STYLES limits the run; ISLA_TEST_OUTPUT saves frames.
ShellRoot {
    id: test
    readonly property var all: ["reel", "orbit", "wave", "deck", "dragon", "dice", "drop", "portal", "hyperspace", "coin"]
    readonly property var styles: (Quickshell.env("ISLA_FLASH_STYLES") || "").length
        ? Quickshell.env("ISLA_FLASH_STYLES").split(",") : all
    readonly property string out: Quickshell.env("ISLA_TEST_OUTPUT") || ""
    // [workspace or 0 to only capture, delay before this line in ms, frame tag]
    readonly property var script: [
        [3, 0, ""], [0, 60, "a-0060"], [0, 120, "a-0180"], [0, 200, "a-0380"], [0, 300, "a-0680"],
        [5, 300, ""], [0, 40, "b-0040"], [0, 40, "b-0080"], [0, 40, "b-0120"], [0, 50, "b-0170"], [0, 80, "b-0250"], [0, 400, "b-0650"],
        [9, 500, ""], [0, 120, "c-0120"], [0, 700, "c-0820"]
    ]
    property int styleIndex: 0
    property int line: 0
    function check(ok, message) { if (!ok) { console.error("FAIL:", message); Qt.exit(1) } }

    FloatingWindow {
        visible: true
        implicitWidth: 260; implicitHeight: 70
        color: Theme.background
        Rectangle {
            id: stage
            anchors.fill: parent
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
        }
    }
    Timer {
        id: driver
        interval: 300; running: Config.loaded
        onTriggered: test.step()
    }
    function step() {
        if (line === 0) {
            check(Config.update({ appearance: { workspaceFlashStyle: styles[styleIndex], reduceMotion: false } }).ok,
                "style accepted: " + styles[styleIndex])
        }
        if (line < script.length) {
            const [workspace, , tag] = script[line]
            if (workspace > 0) status.flashWorkspace(workspace)
            if (tag && out) {
                const name = out + "/" + styles[styleIndex] + "-" + tag + ".png"
                stage.grabToImage(result => result.saveToFile(name))
            }
            line++
            // The last grab needs a moment to reach disk before the next style or exit.
            driver.interval = Math.max(1, line < script.length ? script[line][1] : 300)
            driver.restart()
            return
        }
        check(status.workspaceAnimating, "flash still visible before its hold ends: " + styles[styleIndex])
        if (styleIndex + 1 < styles.length) {
            styleIndex++
            line = 0
            driver.interval = 2200
            driver.restart()
            return
        }
        console.log("PASS: clock-side flash styles render through open, roll and two-digit jump:", styles.join(", "))
        Qt.exit(0)
    }
}
