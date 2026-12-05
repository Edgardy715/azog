import QtQuick
import QtTest
import Quickshell
import "Singletons"
import "components"

ShellRoot {
    id: root
    settings.watchFiles: false
    property int exitCode: 1
    Timer { id: finish; interval: 100; onTriggered: Qt.exit(root.exitCode) }
    Window {
        id: win
        width: 640; height: 400; visible: true
        // The island view with the latest capture, as CaptureSurface mounts it.
        CaptureView {
            id: view
            width: 400; height: 56
            contentReady: true
            path: Screenshot.lastPath
            pixelSize: Screenshot.lastSize
        }
        SignalSpy { id: offered; target: Screenshot; signalName: "offerRequested" }
        SignalSpy { id: opened; target: view; signalName: "openRequested" }
        SignalSpy { id: edited; target: view; signalName: "editRequested" }
        SignalSpy { id: deleted; target: view; signalName: "deleteRequested" }
        TestCase {
            name: "Screenshot"
            when: win.visible
            function test_capture() {
                const scenario = Quickshell.env("SCREENSHOT_SCENARIO")
                const mode = scenario === "screen" ? "screen" : "region"
                const success = scenario === "region" || scenario === "screen"
                const cancelled = scenario === "cancel"
                // The region freezes the monitor and waits for the selector; these failures happen when freezing.
                const freezeFails = ["grim-error", "empty-png", "missing-grim", "missing-python", "missing-helper"].indexOf(scenario) >= 0
                tryCompare(Config, "loaded", true)
                verify(!Screenshot.busy)
                verify(!Screenshot.capture("invalid", "TEST-1"))
                verify(!Screenshot.busy)
                verify(Screenshot.capture(mode, "TEST-1"))
                verify(Screenshot.busy)
                verify(!Screenshot.capture(mode, "TEST-1"), "duplicate capture rejected")
                if (mode === "region" && !freezeFails) {
                    tryCompare(Screenshot, "picking", true, 5000)
                    compare(Screenshot.pickingMonitor, "TEST-1")
                    verify(Screenshot.frozenPath.indexOf("/azog-freeze-") >= 0)
                    if (cancelled) {
                        Screenshot.cancelSelection()
                        verify(!Screenshot.picking)
                    } else {
                        Screenshot.finishSelection(0, 0, 1, 1)
                        // The selector stays open during the flight until it releases it.
                        verify(Screenshot.flying && Screenshot.picking)
                        compare(Screenshot.lastSize, Qt.size(1, 1))
                        Screenshot.releasePicker()
                        verify(!Screenshot.flying && !Screenshot.picking)
                    }
                }
                tryCompare(Screenshot, "busy", false, 5000)
                verify(!Screenshot.picking)
                compare(offered.count, success ? 1 : 0)
                compare(Notifs.list.length, success || cancelled ? 0 : 1)
                if (!success && !cancelled) {
                    const partial = scenario === "copy-error" || scenario === "missing-wl-copy"
                    compare(Notifs.list[0].summary, partial ? "Captura guardada, pero no se pudo copiar" : "No se pudo realizar la captura")
                    verify(Notifs.list[0].body.length > 0)
                    if (partial) verify(Notifs.list[0].body.indexOf("/Screenshots/azog-") >= 0)
                }
                if (success) {
                    const path = offered.signalArguments[0][1]
                    compare(offered.signalArguments[0][0], "TEST-1")
                    compare(offered.signalArguments[0][2], "Captura copiada")
                    verify(/\/Screenshots\/azog-\d{8}-\d{6}-\d{6}\.png$/.test(path), path)
                    compare(Screenshot.lastPath, path)
                    compare(findChild(view, "captureTitle").text, "Captura copiada")
                    for (const [name, spy] of [["captureEdit", edited], ["captureOpen", opened], ["captureDelete", deleted]]) {
                        const button = findChild(view, name)
                        mouseClick(button, button.width / 2, button.height / 2)
                        compare(spy.count, 1, name)
                    }
                    const thumb = findChild(view, "captureThumbnail")
                    mouseClick(thumb, thumb.width / 2, thumb.height / 2)
                    compare(opened.count, 2)
                } else compare(Screenshot.lastPath, "")
                root.exitCode = 0
            }
            function cleanupTestCase() {
                if (root.exitCode === 0) console.info("PASS: Screenshot " + Quickshell.env("SCREENSHOT_SCENARIO"))
                finish.start()
            }
        }
    }
}
