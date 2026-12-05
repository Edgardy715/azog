import QtQuick
import Quickshell
import Quickshell.Wayland
import "../welcome"

// First-run setup on one monitor: full screen, above the Bead and the bar,
// with the keyboard until it finishes. It fades out onto the desktop.
PanelWindow {
    id: root
    signal done()

    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell.setup"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    Setup {
        anchors.fill: parent
        onFinished: root.done()
    }
}
