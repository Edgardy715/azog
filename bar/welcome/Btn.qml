import QtQuick

// Pill button. primary = filled paper, otherwise a quiet text button.
Item {
    id: root
    property string label: ""
    property bool primary: true
    property bool showArrow: true
    property bool enabledBtn: true
    property bool kbFocus: false
    signal clicked()
    implicitWidth: row.implicitWidth + (primary ? 44 : 20)
    width: implicitWidth
    Behavior on width { NumberAnimation { duration: Tok.d(380); easing.type: Easing.OutCubic } }
    implicitHeight: 48
    opacity: enabledBtn ? 1 : 0.35
    Behavior on opacity { NumberAnimation { duration: Tok.d(200) } }

    Rectangle {
        id: face
        anchors.fill: parent
        radius: height / 2
        color: root.primary ? Tok.paper : "transparent"
        scale: ma.pressed ? 0.965 : 1
        Behavior on scale { NumberAnimation { duration: ma.pressed ? Tok.d(90) : Tok.d(420); easing.type: ma.pressed ? Easing.OutCubic : Easing.OutBack; easing.overshoot: 2.2 } }
        Rectangle { // hover wash
            anchors.fill: parent; radius: parent.radius
            color: root.primary ? Tok.bg : Tok.paper
            opacity: ma.containsMouse && root.enabledBtn ? (root.primary ? 0.07 : 0.07) : 0
            Behavior on opacity { NumberAnimation { duration: Tok.d(160) } }
        }
        Rectangle { // keyboard focus ring
            anchors.fill: parent; anchors.margins: -5; radius: height / 2
            color: "transparent"; border.width: 1.5; border.color: Tok.accent
            opacity: root.kbFocus ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Tok.d(140) } }
        }
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 10
            FadeText {
                id: lbl
                value: root.label
                font.pixelSize: 16; font.weight: Font.DemiBold
                color: root.primary ? Tok.bg : Tok.dim
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                visible: root.showArrow && root.primary
                text: "arrow_forward"; font.family: Tok.icons; font.pixelSize: 20
                color: Tok.bg
                anchors.verticalCenter: parent.verticalCenter
                transform: Translate { x: ma.containsMouse && root.enabledBtn ? 4 : 0; Behavior on x { NumberAnimation { duration: Tok.d(260); easing.type: Easing.OutCubic } } }
            }
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent; hoverEnabled: true
        cursorShape: root.enabledBtn ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (root.enabledBtn) root.clicked()
    }
}
