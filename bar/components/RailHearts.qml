import QtQuick
import QtQuick.Shapes
import "../Singletons"

// Heart containers: occupied (and current) desktops are full hearts that refill and drain a
// quarter at a time; the current heart beats twice on arrival; an urgent one blinks like low health.
Item {
    id: art
    required property Item rail
    required property Item lens
    readonly property real s: rail.s
    readonly property real cy: height / 2
    readonly property real size: 13 * s
    readonly property string heart: "M8 14 C8 14 0.8 9.4 0.8 4.9 C0.8 2.6 2.6 0.8 4.8 0.8 C6.2 0.8 7.4 1.6 8 2.7 C8.6 1.6 9.8 0.8 11.2 0.8 C13.4 0.8 15.2 2.6 15.2 4.9 C15.2 9.4 8 14 8 14 Z"

    component HeartShape: Shape {
        id: shape
        property color fill: "transparent"
        property color stroke: "transparent"
        property real strokeW: 0
        width: 16; height: 15
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: shape.fill
            strokeColor: shape.stroke
            strokeWidth: shape.strokeW
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: art.heart }
        }
    }

    Repeater {
        model: art.rail.count
        Item {
            id: cell
            required property int index
            readonly property int wsId: index + 1
            readonly property var ws: art.rail.cellState(wsId)
            readonly property bool active: art.rail.activeId === wsId
            readonly property bool hovered: art.rail.hoverId === wsId
            property real level: ws.occupied || active ? 1 : 0
            Behavior on level { enabled: !Flags.reduceMotion; NumberAnimation { duration: 360 } }
            // Quarters, filled clockwise from the bottom-left like the containers in the games.
            readonly property int quarters: Math.round(level * 4)
            property real beat: 0
            property bool ready: false
            Component.onCompleted: ready = true
            onActiveChanged: if (active && ready && !Flags.reduceMotion) beats.restart()

            x: art.rail.cellCenter(wsId) - 8
            y: art.cy - 7.5
            width: 16; height: 15
            opacity: art.rail.cellExposure(wsId) * (ws.urgent && !active ? blink.value : 1)
            scale: art.size / 16 * (active ? 1.12 : hovered ? 1.04 : 0.92) * (1 + 0.16 * beat)
            Behavior on scale { enabled: !Flags.reduceMotion && !beats.running; NumberAnimation { duration: Motion.standardSmall; easing.type: Easing.OutBack } }

            SequentialAnimation {
                id: beats
                loops: 2
                NumberAnimation { target: cell; property: "beat"; to: 1; duration: 90; easing.type: Easing.OutQuad }
                NumberAnimation { target: cell; property: "beat"; to: 0.15; duration: 110; easing.type: Easing.InQuad }
                NumberAnimation { target: cell; property: "beat"; to: 0.7; duration: 80; easing.type: Easing.OutQuad }
                NumberAnimation { target: cell; property: "beat"; to: 0; duration: 220; easing.type: Easing.InOutQuad }
                PauseAnimation { duration: 160 }
            }

            HeartShape {
                fill: Qt.alpha(Theme.background, 0.6)
                stroke: cell.ws.urgent ? Theme.accent : Qt.alpha(Theme.foreground, 0.5)
                strokeW: 1.4
            }
            Repeater {
                // Bottom-left, top-left, top-right, bottom-right.
                model: 4
                Item {
                    required property int index
                    readonly property bool east: index >= 2
                    readonly property bool south: index === 0 || index === 3
                    visible: index < cell.quarters
                    x: east ? 8 : 0; y: south ? 7.5 : 0
                    width: 8; height: 7.5
                    clip: true
                    HeartShape {
                        x: parent.east ? -8 : 0; y: parent.south ? -7.5 : 0
                        fill: "#e5383b"
                    }
                }
            }
            // Gloss on filled hearts.
            Rectangle {
                visible: cell.quarters >= 2
                x: 3; y: 2.6; width: 3.2; height: 2.2; radius: 1.1
                rotation: -30
                color: Qt.rgba(1, 1, 1, 0.6)
            }
        }
    }
    QtObject {
        id: blink
        property real value: 1
    }
    readonly property bool anyUrgent: {
        for (const id in rail.occupied) if (rail.occupied[id]?.urgent) return true
        return false
    }
    // Low-health blink when a desktop turns urgent: a few pulses, then it stays outlined in accent.
    onAnyUrgentChanged: if (anyUrgent && visible && !Flags.reduceMotion) urgentBlink.restart()
    SequentialAnimation {
        id: urgentBlink
        loops: 4
        onRunningChanged: if (!running) blink.value = 1
        NumberAnimation { target: blink; property: "value"; to: 0.3; duration: 260; easing.type: Easing.InQuad }
        NumberAnimation { target: blink; property: "value"; to: 1; duration: 260; easing.type: Easing.OutQuad }
        PauseAnimation { duration: 380 }
    }
}
