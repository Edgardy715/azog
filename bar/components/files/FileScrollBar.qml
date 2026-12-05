import QtQuick
import QtQuick.Controls.Basic
import "../../Singletons"

ScrollBar {
    id: root
    policy: ScrollBar.AsNeeded
    visible: size < 1
    minimumSize: 0.08
    implicitWidth: 10
    padding: 2
    contentItem: Rectangle {
        implicitWidth: 6
        radius: 3
        color: Qt.alpha(Theme.foreground, root.pressed ? 0.5 : root.hovered ? 0.38 : 0.22)
    }
    background: Item {}
}
