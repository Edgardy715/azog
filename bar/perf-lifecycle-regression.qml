import QtQuick
import QtTest
import Quickshell
import "surfaces"

ShellRoot {
    id: suite
    settings.watchFiles: false
    property int exitCode: 0
    Window {
        visible: true
        width: 1000; height: 700
        Loader {
            id: loader
            anchors.fill: parent
            asynchronous: true
            onLoaded: item.open = true
        }
        TestCase {
            name: "PerfLifecycle"
            when: true
            function test_interrupt() {
                try {
                    failOnWarning(/TypeError|ReferenceError|Cannot find member/)
                    loader.source = "surfaces/PerfSurface.qml"
                    tryCompare(loader, "status", Loader.Ready, 10000)
                    loader.source = ""
                    wait(20)
                    for (let i = 0; i < 120; ++i) {
                        loader.source = "surfaces/PerfSurface.qml"
                        wait(i % 60)
                        loader.source = ""
                        wait(1)
                    }
                    loader.source = "surfaces/PerfSurface.qml"
                    tryCompare(loader, "status", Loader.Ready, 10000)
                    wait(100)
                    loader.source = ""
                    wait(100)
                    console.log("PASS: interrupted asynchronous Perf creation and teardown")
                } catch (error) { console.error("FAIL:", error.message); suite.exitCode = 1 }
                finish.start()
            }
        }
    }
    Timer { id: finish; interval: 100; onTriggered: Qt.exit(exitCode) }
}
