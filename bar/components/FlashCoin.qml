import QtQuick
import "../Singletons"

// Coin: it pops up spinning on its axis and settles face-on with the desktop number; a switch
// flips it again (two turns) and the new number is on the face it lands on.
Item {
    id: root
    required property Item art
    readonly property real s: art.s
    readonly property real d: 20 * s
    readonly property real t: art.travel
    readonly property bool rolling: t > 0
    readonly property real eased: 1 - Math.pow(1 - t, 3)
    readonly property real phi: rolling ? art.direction * 4 * Math.PI * eased : 3 * Math.PI * (1 - art.reveal)
    readonly property real facing: Math.cos(phi)
    readonly property real hop: rolling ? -7 * s * art.beat : 7 * s * (1 - art.reveal)
    // Swap at three half-turns, while the slotted back faces us: the digit never jumps face-on.
    readonly property string value: rolling && eased > 0.75 ? art.toText : art.fromText

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height / 2 + root.d / 2 + root.s
        width: root.d * 0.7 * (1 - 0.35 * Math.abs(root.hop) / (7 * root.s)); height: 2 * root.s; radius: height / 2
        color: Qt.rgba(0, 0, 0, 0.32 * art.reveal)
    }
    Item {
        id: coin
        width: root.d; height: root.d
        x: (parent.width - width) / 2
        y: (parent.height - height) / 2 + root.hop
        transform: Scale { origin.x: root.d / 2; xScale: Math.max(0.07, Math.abs(root.facing)) }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            gradient: Gradient {
                GradientStop { position: 0; color: "#ffe78c" }
                GradientStop { position: 0.55; color: "#f4b623" }
                GradientStop { position: 1; color: "#c4850b" }
            }
            border.width: 1.2 * root.s
            border.color: "#8f5e05"
        }
        Rectangle {
            anchors.centerIn: parent
            width: parent.width - 5 * root.s; height: width; radius: width / 2
            color: "transparent"
            border.width: Math.max(0.7, 0.8 * root.s)
            border.color: Qt.alpha("#8f5e05", 0.55)
        }
        Text {
            anchors.centerIn: parent
            visible: root.facing >= 0
            text: root.value
            color: "#6e4703"
            style: Text.Raised
            styleColor: Qt.alpha("#fff0b8", 0.8)
            font.family: Theme.fontDisplay
            font.pixelSize: 11 * root.s
            font.weight: Font.Bold
        }
        // The reverse is the classic slot.
        Rectangle {
            anchors.centerIn: parent
            visible: root.facing < 0
            width: 2.6 * root.s; height: root.d * 0.46; radius: width / 2
            color: "#9c6a06"
        }
        // Darkens as it turns edge-on.
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "#7a4f04"
            opacity: (1 - Math.abs(root.facing)) * 0.55
        }
        Rectangle {
            x: parent.width * 0.22; y: parent.height * 0.14
            width: parent.width * 0.26; height: parent.height * 0.13
            radius: height / 2; rotation: -32
            color: Qt.rgba(1, 1, 1, 0.65)
        }
    }
}
