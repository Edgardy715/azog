import QtQuick
import QtTest
import Quickshell
import "components/files"

ShellRoot {
    settings.watchFiles: false
    Window {
        id: window
        visible: true
        width: 400
        height: 300
        FilesView { id: view; anchors.fill: parent; active: false }
        TestCase {
            property int reached: 0
            name: "FilesDragLifecycle"
            when: window.visible
            function test_cancelled_grab_cannot_consume_new_drag() {
                const oldRequest = view._dragGeneration
                view.cancelDrag()
                // A second grab is pending when the first asynchronous grab returns.
                view._dragPaths = ["/fixture/new.txt"]
                view._dragPending = true
                view._beginDrag("", oldRequest)
                verify(view._dragPending, "old grab must not consume the new request")
                compare(view._dragPaths[0], "/fixture/new.txt")
                view.cancelDrag()
                verify(!view.dragging && !view._dragPending)
                reached++
            }
            function test_hidden_view_ignores_late_grab() {
                const request = view._dragGeneration
                view._dragPending = true
                view._dragPaths = ["/fixture/old.txt"]
                view.cancelDrag()
                view._beginDrag("", request)
                verify(!view.dragging && !view._dragPending)
                reached++
            }
            function cleanupTestCase() {
                if (reached !== 2) {
                    console.error("FAIL: old grab consumed a new drag or cancellation failed", reached, "/2")
                    Qt.exit(1)
                } else console.log("PASS: file drag lifecycle")
            }
        }
    }
}
