import QtQuick

// Selectable option. Hover raises the border; selection draws a ring and pops a check.
Item {
    id: root
    property bool selected: false
    property bool kbFocus: false
    default property alias content: inner.data
    signal activated()

    Rectangle {
        id: face
        anchors.fill: parent
        radius: 22
        color: root.selected ? Tok.surface2 : Tok.surface
        border.width: 1
        border.color: root.selected ? Tok.paper : (ma.containsMouse ? Tok.lineStrong : Tok.line)
        scale: ma.pressed ? 0.985 : 1
        Behavior on color { ColorAnimation { duration: Tok.d(220) } }
        Behavior on border.color { ColorAnimation { duration: Tok.d(220) } }
        Behavior on scale { NumberAnimation { duration: ma.pressed ? Tok.d(90) : Tok.d(480); easing.type: ma.pressed ? Easing.OutCubic : Easing.OutBack; easing.overshoot: 1.8 } }
        transform: Translate { y: ma.containsMouse && !ma.pressed ? -2 : 0; Behavior on y { NumberAnimation { duration: Tok.d(260); easing.type: Easing.OutCubic } } }
        Rectangle { // keyboard focus ring
            anchors.fill: parent; anchors.margins: -5; radius: parent.radius + 5
            color: "transparent"; border.width: 1.5; border.color: Tok.accent
            opacity: root.kbFocus ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Tok.d(140) } }
        }
        Item { id: inner; anchors.fill: parent }
        Item { // check badge
            width: 26; height: 26
            anchors { top: parent.top; right: parent.right; margins: 14 }
            scale: root.selected ? 1 : 0
            opacity: root.selected ? 1 : 0
            Behavior on scale { NumberAnimation { duration: Tok.d(460); easing.type: Easing.OutBack; easing.overshoot: 2.6 } }
            Behavior on opacity { NumberAnimation { duration: Tok.d(160) } }
            Rectangle { anchors.fill: parent; radius: 13; color: Tok.paper }
            Text { anchors.centerIn: parent; text: "check"; font.family: Tok.icons; font.pixelSize: 18; color: Tok.bg }
        }
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.activated() }
}
