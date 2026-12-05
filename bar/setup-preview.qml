//@ pragma Env AZOG_SETUP_PREVIEW=1
import QtQuick
import Quickshell
import "welcome"

// The first-run setup in a window, for trying it out. Nothing is saved or applied:
//   qs -p ~/Projects/azog/bar/setup-preview.qml
ShellRoot {
    FloatingWindow {
        visible: true
        title: "Azog setup (preview)"
        implicitWidth: 1120; implicitHeight: 760
        color: "#0b1115"
        Setup { anchors.fill: parent; onFinished: Qt.quit() }
    }
}
