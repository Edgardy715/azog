import QtQuick
import "../Singletons"

// A HintKbd that can also be clicked, for people who reach for the mouse.
HintKbd {
    id: root
    signal clicked()
    opacity: area.containsMouse ? 1 : 0.85
    Behavior on opacity { NumberAnimation { duration: Motion.hover } }
    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -6 * root.s
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
