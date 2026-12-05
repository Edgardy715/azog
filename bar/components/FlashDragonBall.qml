import QtQuick
import QtQuick.Shapes
import "../Singletons"

// Dragon Ball: desktops 1-7 are the matching ball, stars in their usual layouts; higher desktops
// show the number on the ball. A switch spins the ball under a fixed light and the stars swap
// while they face away.
Item {
    id: root
    required property Item art
    readonly property real s: art.s
    readonly property real d: 22 * s
    readonly property real t: art.travel
    readonly property real eased: t < 0.5 ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2
    readonly property string value: t > 0.5 ? art.toText : art.fromText
    readonly property int count: parseInt(value)
    readonly property bool starred: count >= 1 && count <= 7
    readonly property real starSize: (count <= 3 ? 5.8 : count <= 5 ? 5 : 4) * s
    readonly property var layouts: [
        [],
        [[0, 0]],
        [[-0.45, -0.32], [0.45, 0.32]],
        [[0, -0.56], [-0.55, 0.38], [0.55, 0.38]],
        [[-0.48, -0.48], [0.48, -0.48], [-0.48, 0.48], [0.48, 0.48]],
        [[0, -0.62], [0.59, -0.19], [0.36, 0.5], [-0.36, 0.5], [-0.59, -0.19]],
        [[0, -0.7], [0.67, -0.22], [0.41, 0.57], [-0.41, 0.57], [-0.67, -0.22], [0, 0]],
        [[0, -0.72], [0.62, -0.36], [0.62, 0.36], [0, 0.72], [-0.62, 0.36], [-0.62, -0.36], [0, 0]]
    ]
    function starPath(r) {
        const points = []
        for (let i = 0; i <= 10; i++) {
            const a = -Math.PI / 2 + i * Math.PI / 5
            const k = i % 2 ? r * 0.44 : r
            points.push(Qt.point(r + k * Math.cos(a), r + k * Math.sin(a)))
        }
        return points
    }

    Item {
        id: ball
        width: root.d; height: root.d
        anchors.centerIn: parent
        scale: (1 - 0.1 * art.beat) * (0.55 + 0.45 * art.reveal)
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Qt.alpha("#7a3205", 0.75)
                strokeWidth: 0.8 * root.s
                fillGradient: RadialGradient {
                    centerX: root.d * 0.4; centerY: root.d * 0.34; centerRadius: root.d * 0.72
                    focalX: root.d * 0.36; focalY: root.d * 0.3
                    GradientStop { position: 0; color: "#ffe9ad" }
                    GradientStop { position: 0.3; color: "#ffb73d" }
                    GradientStop { position: 0.75; color: "#ec7a12" }
                    GradientStop { position: 1; color: "#b5520a" }
                }
                startX: 0; startY: root.d / 2
                PathArc { x: root.d; y: root.d / 2; radiusX: root.d / 2; radiusY: root.d / 2 }
                PathArc { x: 0; y: root.d / 2; radiusX: root.d / 2; radiusY: root.d / 2 }
            }
        }
        // What spins: the stars (or the number). The light and the glass stay put.
        Item {
            anchors.fill: parent
            rotation: art.direction * 360 * root.eased - 120 * (1 - art.reveal)
            opacity: Math.abs(Math.cos(Math.PI * root.t))
            Repeater {
                model: root.starred ? root.layouts[root.count] : []
                Shape {
                    required property var modelData
                    width: root.starSize; height: width
                    x: root.d / 2 + modelData[0] * root.d * 0.32 - width / 2
                    y: root.d / 2 + modelData[1] * root.d * 0.32 - height / 2
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: -1
                        fillColor: "#d9261c"
                        PathPolyline { path: root.starPath(root.starSize / 2) }
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                visible: !root.starred
                text: root.value
                color: "#8a1c0c"
                font.family: Theme.fontDisplay
                font.pixelSize: 11 * root.s
                font.weight: Font.Bold
            }
        }
        Rectangle {
            x: parent.width * 0.2; y: parent.height * 0.13
            width: parent.width * 0.3; height: parent.height * 0.17
            radius: height / 2; rotation: -32
            color: Qt.rgba(1, 1, 1, 0.7)
        }
        Rectangle {
            x: parent.width * 0.62; y: parent.height * 0.7
            width: parent.width * 0.12; height: width; radius: width / 2
            color: Qt.rgba(1, 1, 1, 0.28)
        }
    }
}
