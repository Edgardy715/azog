import QtQuick
import QtQuick.Shapes
import "../Singletons"

// Sharingan: the eye travels with the lens and its three tomoe spin up with the eye's speed,
// then coast to a stop. It is still at rest: nothing redraws while you are not switching.
Item {
    id: art
    required property Item rail
    required property Item lens
    readonly property real s: rail.s
    readonly property real cy: height / 2
    readonly property real d: 20 * s
    readonly property real headX: lens.x + lens.width / 2
    readonly property color red: "#c3161f"
    readonly property color ink: "#140707"
    property real spin: 0
    property real spinSpeed: 0
    property real flare: 0
    // Arrival lock: a 120 degree snap. With three tomoe it ends where it began, so it resets freely.
    property real lock: 0

    Connections {
        target: art.rail
        function onActiveIdChanged() {
            if (Flags.reduceMotion) return
            // Fold an interrupted snap into the spin so restarting it does not jump.
            art.spin = (art.spin + art.lock) % 360
            art.lock = 0
            art.spinSpeed = Math.max(art.spinSpeed, 520)
            arrive.restart()
        }
    }
    FrameAnimation {
        running: art.visible && !Flags.reduceMotion && (Math.abs(art.lens.velocityX) > 5 || art.spinSpeed > 3)
        onTriggered: {
            const dt = Math.min(0.033, frameTime)
            const want = Math.min(1500, Math.abs(art.lens.velocityX) * 3.4)
            // Spins up quickly, coasts down slowly.
            const rate = want > art.spinSpeed ? 14 : 2.6
            art.spinSpeed += (want - art.spinSpeed) * Math.min(1, rate * dt)
            if (art.spinSpeed < 3 && want === 0) art.spinSpeed = 0
            art.spin = (art.spin + art.spinSpeed * dt) % 360
        }
    }
    SequentialAnimation {
        id: arrive
        PauseAnimation { duration: 140 }
        ParallelAnimation {
            NumberAnimation { target: art; property: "lock"; from: 0; to: 120; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
            SequentialAnimation {
                NumberAnimation { target: art; property: "flare"; from: 0; to: 1; duration: 90; easing.type: Easing.OutQuad }
                NumberAnimation { target: art; property: "flare"; to: 0; duration: 380; easing.type: Easing.OutCubic }
            }
        }
        PropertyAction { target: art; property: "lock"; value: 0 }
    }

    Repeater {
        model: art.rail.count
        Rectangle {
            required property int index
            readonly property int wsId: index + 1
            readonly property var ws: art.rail.cellState(wsId)
            readonly property real cx: art.rail.cellCenter(wsId)
            readonly property real covered: Math.max(0, 1 - (Math.abs(cx - art.headX) - art.d * 0.3) / (art.d * 0.4))
            width: (ws.occupied ? 5.5 : 4.5) * art.s; height: width; radius: width / 2
            x: cx - width / 2; y: art.cy - height / 2
            color: ws.occupied ? art.red : "transparent"
            border.width: ws.occupied ? 0 : Math.max(1, art.s)
            border.color: Qt.alpha(Theme.foreground, 0.4)
            opacity: art.rail.cellExposure(wsId) * (1 - covered) * (ws.urgent ? 1 : ws.occupied ? 0.8 : 0.6)
        }
    }

    Item {
        id: eye
        width: art.d; height: art.d
        x: art.headX - width / 2; y: art.cy - height / 2
        scale: 1 + 0.14 * art.flare
        Rectangle {
            anchors.centerIn: parent
            width: parent.width + 6 * art.s * art.flare; height: width; radius: width / 2
            visible: art.flare > 0.01
            color: Qt.alpha(art.red, 0.35 * art.flare)
        }
        Rectangle {
            anchors.fill: parent; radius: width / 2
            gradient: Gradient {
                GradientStop { position: 0; color: "#e0262e" }
                GradientStop { position: 1; color: "#9e0d15" }
            }
            border.width: 1.2 * art.s; border.color: art.ink
        }
        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.6; height: width; radius: width / 2
            color: "transparent"
            border.width: Math.max(0.7, 0.8 * art.s); border.color: Qt.alpha(art.ink, 0.35)
        }
        Item {
            anchors.fill: parent
            rotation: art.spin + art.lock
            Repeater {
                model: 3
                Item {
                    id: tomoe
                    required property int index
                    // Head on the ring, tail a crescent trailing against the spin.
                    readonly property real c: eye.width / 2
                    readonly property real ring: eye.width * 0.3
                    readonly property real head: 2.3 * art.s
                    readonly property real tipAngle: -150 * Math.PI / 180
                    anchors.fill: parent
                    rotation: index * 120
                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeWidth: -1
                            fillColor: art.ink
                            startX: tomoe.c; startY: tomoe.c - tomoe.ring - tomoe.head
                            PathArc {
                                x: tomoe.c + tomoe.ring * Math.cos(tomoe.tipAngle)
                                y: tomoe.c + tomoe.ring * Math.sin(tomoe.tipAngle)
                                radiusX: tomoe.ring + tomoe.head; radiusY: radiusX
                                direction: PathArc.Counterclockwise
                            }
                            PathArc {
                                x: tomoe.c; y: tomoe.c - tomoe.ring + tomoe.head
                                radiusX: tomoe.ring * 0.8; radiusY: radiusX
                                direction: PathArc.Clockwise
                            }
                        }
                    }
                    Rectangle {
                        width: tomoe.head * 2; height: width; radius: width / 2
                        x: tomoe.c - tomoe.head; y: tomoe.c - tomoe.ring - tomoe.head
                        color: art.ink
                    }
                }
            }
        }
        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.2; height: width; radius: width / 2
            color: art.ink
        }
        Rectangle {
            x: parent.width * 0.2; y: parent.height * 0.12
            width: parent.width * 0.16; height: parent.height * 0.09
            radius: height / 2; rotation: -30
            color: Qt.rgba(1, 1, 1, 0.45)
        }
    }
}
