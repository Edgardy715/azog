pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Quickshell
import "components"
import "Singletons"

ShellRoot {
    settings.watchFiles: false

    Window {
        id: window
        width: SurfaceGeometry.switcherSurface.width
        height: SurfaceGeometry.switcherSurface.height
        visible: true

        PillSurfaceHost {
            id: host
            open: WindowSwitcher.visible
            surface: open ? "switcher" : ""
            scaleFactor: 1
            morphCloseness: open ? 1 : 0
            morphRadius: 16
            surfaceRadius: 16
            screenName: "switcher-test"
            bgColor: "black"
        }

        OverlayInputPolicy {
            id: inputPolicy
            surface: host.surface
        }

        SignalSpy { id: opened; target: WindowSwitcher; signalName: "opened" }
        SignalSpy { id: closed; target: WindowSwitcher; signalName: "closed" }
        SignalSpy { id: focused; target: WindowSwitcher; signalName: "focusRequested" }

        TestCase {
            name: "WindowSwitcher"
            when: window.visible

            function action(value) {
                WindowSwitcher.handleEvent("custom", "azog-switcher:" + value, "switcher-test")
            }

            function test_orderedEventsAndSurface() {
                try {
                    exerciseSwitcher()
                } catch (error) {
                    console.error("FAIL: window switcher", error, error.stack)
                    Qt.exit(1)
                }
            }

            function exerciseSwitcher() {
                action("begin")
                action("commit")
                WindowSwitcher.handleEvent("submap", "", "")
                tryCompare(focused, "count", 1)
                compare(focused.signalArguments[0][0], "0x2")
                compare(opened.count, 0)

                action("begin")
                tryCompare(opened, "count", 1)
                tryVerify(() => host.loadedItem !== null)
                const title = findChild(host.loadedItem, "switcherTitle")
                const strip = findChild(host.loadedItem, "switcherStrip")
                compare(title.text, "Previous")
                compare(strip.count, 9)
                compare(strip.currentIndex, 1)
                compare(strip.contentX, strip.originX)
                compare(strip.visibleSlots, 7)
                compare(inputPolicy.requestedFocus, false)
                action("next")
                compare(title.text, I18n.tr("Ventana sin título"))
                action("previous")
                action("previous")
                compare(title.text, "Current")
                action("previous")
                tryCompare(strip, "currentIndex", 8)
                tryVerify(() => strip.contentX > 0)
                compare(title.text, "Last")
                action("next")
                tryCompare(strip, "currentIndex", 0)
                action("cancel")
                compare(closed.count, 1)
                compare(focused.count, 1)

                action("begin")
                action("cancel")
                action("begin")
                action("next")
                tryCompare(opened, "count", 2)
                compare(WindowSwitcher.selected.address, "0x3")
                WindowSwitcher.handleEvent("submap", "other", "")
                compare(closed.count, 2)
                action("commit")
                compare(focused.count, 1)
                console.log("PASS: ordered switcher events, compact strip, cancel, focus and stale query")
                Qt.quit()
            }
        }
    }
}
