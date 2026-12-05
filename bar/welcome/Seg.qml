import QtQuick

// Two-way segmented control. The thumb glides; labels under it are drawn dark
// through a moving clip, so the label colour splits exactly at the thumb edge.
Item {
    id: root
    property var labels: ["", ""]
    property int index: 0
    signal picked(int i)
    implicitWidth: 300; implicitHeight: 52
    readonly property real segW: (width - 8) / 2

    component Labels: Repeater {
        id: rep
        property color ink: Tok.dim
        model: 2
        Item {
            x: 4 + index * root.segW; y: 4; width: root.segW; height: root.height - 8
            FadeText { anchors.centerIn: parent; value: root.labels[index]; font.pixelSize: 16; font.weight: Font.DemiBold; color: rep.ink }
        }
    }

    Rectangle { anchors.fill: parent; radius: height / 2; color: Tok.surface; border.width: 1; border.color: Tok.line }
    Labels { ink: Tok.dim }
    Rectangle {
        id: thumb
        y: 4; height: parent.height - 8; width: root.segW
        radius: height / 2; color: Tok.paper
        x: 4 + root.index * width
        clip: true
        scale: pressArea.pressed ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: Tok.d(220); easing.type: Easing.OutCubic } }
        Behavior on x { NumberAnimation { duration: Tok.d(520); easing.type: Easing.OutBack; easing.overshoot: 0.9 } }
        Item { x: -thumb.x; y: -thumb.y; width: root.width; height: root.height; Labels { ink: Tok.bg } }
    }
    MouseArea {
        id: pressArea
        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
        onClicked: (m) => root.picked(m.x < width / 2 ? 0 : 1)
    }
}
