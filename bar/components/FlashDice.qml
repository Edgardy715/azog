import QtQuick
import "../Singletons"

// A die: it drops in tumbling, and each switch throws it again. While it tumbles the faces
// flicker past; it lands squashed on the face of the new desktop (pips for 1-6, digits beyond).
Item {
    id: root
    required property Item art
    readonly property real s: art.s
    readonly property real size: 18 * s
    readonly property real t: art.travel
    readonly property bool rolling: t > 0
    readonly property real landed: 1 - Math.pow(1 - t, 3)
    readonly property int target: parseInt(rolling ? art.toText : art.fromText)
    // Faces flicker while airborne, never repeating the target too early.
    readonly property int flicker: (Math.floor(t * 9) * 5 + target) % 6 + 1
    readonly property int face: rolling && t < 0.7 ? (flicker === target ? flicker % 6 + 1 : flicker) : target
    readonly property bool pips: face >= 1 && face <= 6
    readonly property var layouts: [
        [],
        [[0, 0]],
        [[-1, -1], [1, 1]],
        [[-1, -1], [0, 0], [1, 1]],
        [[-1, -1], [1, -1], [-1, 1], [1, 1]],
        [[-1, -1], [1, -1], [0, 0], [-1, 1], [1, 1]],
        [[-1, -1], [1, -1], [-1, 0], [1, 0], [-1, 1], [1, 1]]
    ]
    // Landing squash in the last fifth of the throw.
    readonly property real squash: Math.sin(Math.PI * Math.max(0, Math.min(1, (t - 0.78) / 0.22)))

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height / 2 + root.size / 2 + 1 * root.s
        width: root.size * (0.8 - 0.3 * art.beat); height: 2 * root.s; radius: height / 2
        color: Qt.rgba(0, 0, 0, 0.35 * art.reveal)
    }
    Item {
        id: die
        width: root.size; height: root.size
        x: (parent.width - width) / 2
        y: (parent.height - height) / 2 - 6 * root.s * art.beat - 9 * root.s * Math.pow(1 - art.reveal, 2)
        rotation: art.direction * 360 * root.landed - 150 * (1 - art.reveal)
        transform: Scale {
            origin.x: die.width / 2; origin.y: die.height
            xScale: (1 - 0.2 * Math.abs(Math.sin(2 * Math.PI * root.t))) * (1 + 0.1 * root.squash)
            yScale: 1 - 0.12 * root.squash
        }
        Rectangle {
            anchors.fill: parent
            radius: 4.2 * root.s
            gradient: Gradient {
                GradientStop { position: 0; color: "#fbf7f2" }
                GradientStop { position: 1; color: "#d8cdc4" }
            }
            border.width: Math.max(1, 0.8 * root.s)
            border.color: Qt.rgba(0, 0, 0, 0.35)
        }
        Repeater {
            model: root.pips ? root.layouts[root.face] : []
            Rectangle {
                required property var modelData
                readonly property bool ace: root.face === 1
                width: (ace ? 5.4 : 3.2) * root.s; height: width; radius: width / 2
                x: die.width / 2 + modelData[0] * die.width * 0.27 - width / 2
                y: die.height / 2 + modelData[1] * die.height * 0.27 - height / 2
                color: ace ? "#d7261e" : "#2a1e1e"
            }
        }
        Text {
            anchors.centerIn: parent
            visible: !root.pips
            text: String(root.face)
            color: "#2a1e1e"
            font.family: Theme.fontDisplay
            font.pixelSize: 11 * root.s
            font.weight: Font.Bold
        }
    }
}
