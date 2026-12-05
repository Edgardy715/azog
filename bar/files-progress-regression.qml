import QtQuick
import Quickshell
import "components/files"
import "Singletons"

// Run: ISLA_CONFIG=$(mktemp -u).json QT_QPA_PLATFORM=offscreen qs -p bar/files-progress-regression.qml
// OperationProgress (status-bar progress of file operations): the reveal delay, the indeterminate
// segment before the first measurement, the spring-driven fill (monotonic, no jump), the check
// that confirms a finished copy, the quiet rename and cancel. Logic only (values and end states),
// not visual QA. Any failed check prints "FAIL:" and exits non-zero.
ShellRoot {
    id: suite
    settings.watchFiles: false
    property int failures: 0
    property int cancels: 0
    property var samples: []
    function check(cond, msg) { if (!cond) { failures++; console.error("FAIL: " + msg) } return cond }

    FloatingWindow {
        implicitWidth: 460; implicitHeight: 60
        visible: true
        OperationProgress {
            id: bar
            x: 20; y: 17; width: 420; height: 26
            operation: "copy"
            holdMs: 400
            onCancelRequested: suite.cancels++
        }
    }
    Timer { interval: 16; repeat: true; running: true; onTriggered: suite.samples.push(bar.fill) }
    Timer {
        interval: 25; repeat: true; running: true
        property int t: 0
        onTriggered: {
            t += 25
            if (t === 25) bar.busy = true
            if (t === 75) suite.check(bar.phase === "idle", "hidden during the reveal delay")
            if (t === 400) {
                suite.check(bar.phase === "working" && bar.indeterminate, "indeterminate before the first measurement")
                suite.check(bar.visible, "bar visible once revealed")
                suite.samples = []
                bar.progress = 0.5
            }
            if (t === 1200) {
                suite.check(!bar.indeterminate, "determinate after the first measurement")
                let jump = 0, back = 0
                for (let i = 1; i < suite.samples.length; ++i) {
                    jump = Math.max(jump, suite.samples[i] - suite.samples[i - 1])
                    back = Math.max(back, suite.samples[i - 1] - suite.samples[i])
                }
                suite.check(jump < 0.15 && back < 0.001, "fill follows the spring (max step " + jump.toFixed(3) + ", back " + back.toFixed(4) + ")")
                suite.check(Math.abs(bar.fill - 0.5) < 0.01, "fill settles at the progress: " + bar.fill)
                bar.requestCancel(); bar.requestCancel()
                suite.check(suite.cancels === 1 && bar.cancelling, "cancel is emitted once")
                bar.progress = 1; bar.busy = false; bar.finish("copy", false)
                suite.check(bar.phase === "idle", "a failed job just hides the bar")
            }
            if (t === 1500) { bar.busy = true; bar.progress = 0 }
            if (t === 1900) { bar.progress = 1; bar.busy = false; bar.finish("copy", true); suite.check(bar.phase === "done", "a finished copy shows the check") }
            if (t === 2000) suite.check(bar.opacity > 0.9, "check is visible while held")
            if (t === 2700) suite.check(bar.phase === "idle", "check hides after the hold")
            if (t === 2725) { bar.busy = true; bar.progress = 0.3 }
            if (t === 2900) { bar.requestCancel(); suite.check(bar.cancelling, "cancelling set") }
            if (t === 2925) { bar.finish("copy", false); suite.check(!bar.cancelling, "cancel flag clears when the job ends with more queued"); bar.busy = false; bar.finish("copy", false) }
            if (t === 3000) { bar.operation = "rename"; bar.busy = true }
            if (t === 3050) { bar.busy = false; bar.finish("rename", true); suite.check(bar.phase === "idle", "a rename never shows the bar") }
            if (t === 3100) { bar.operation = "copy"; bar.busy = true; bar.busy = false; bar.finish("copy", true); suite.check(bar.phase === "done", "a copy faster than the reveal delay still confirms") }
            if (t === 3250) {
                console.log(suite.failures === 0 ? "PASS: files progress (reveal delay, indeterminate, spring fill, check, quiet rename, cancel)" : "FAIL: files progress")
                Qt.exit(suite.failures === 0 ? 0 : 1)
            }
        }
    }
}
