import QtQuick
import QtQuick.Shapes
import "../Singletons"

// A Poké Ball rolls to the desktop (one turn per slot, so it always rests upright) and, after a
// real switch, rocks on its base twice and clicks shut, like a capture (about 0.75 s).
Item {
    id: art
    required property Item rail
    required property Item lens
    readonly property real s: rail.s
    readonly property real cy: height / 2
    readonly property real d: 17 * s
    readonly property real headX: lens.x + lens.width / 2
    readonly property real position: (headX - rail.navWidth - rail.inset) / rail.slot + 0.5
    property real wobble: 0
    property real click: 0
    property bool capturePending: false

    Connections {
        target: art.rail
        // A click on the hovered desktop does not move the ball: capture at once.
        function onActiveIdChanged() {
            art.capturePending = false
            if (Flags.reduceMotion || !art.visible) return
            if (art.rail.lensAnimating) art.capturePending = true
            else capture.restart()
        }
        // Only where the switch landed; a stop under the pointer elsewhere drops it.
        function onLensAnimatingChanged() {
            if (art.rail.lensAnimating || !art.capturePending) return
            art.capturePending = false
            if (art.rail.hoverId === 0 || art.rail.hoverId === art.rail.activeId) capture.restart()
        }
    }
    onVisibleChanged: capturePending = false
    SequentialAnimation {
        id: capture
        PauseAnimation { duration: 60 }
        NumberAnimation { target: art; property: "wobble"; to: -17; duration: 120; easing.type: Easing.OutQuad }
        NumberAnimation { target: art; property: "wobble"; to: 12; duration: 160; easing.type: Easing.InOutQuad }
        NumberAnimation { target: art; property: "wobble"; to: 0; duration: 120; easing.type: Easing.InQuad }
        PauseAnimation { duration: 90 }
        NumberAnimation { target: art; property: "wobble"; to: 7; duration: 100; easing.type: Easing.OutQuad }
        NumberAnimation { target: art; property: "wobble"; to: 0; duration: 110; easing.type: Easing.InOutQuad }
        NumberAnimation { target: art; property: "click"; from: 1; to: 0; duration: 420; easing.type: Easing.OutCubic }
    }

    // Occupied desktops are tiny balls on a belt; empty ones are open slots.
    Repeater {
        model: art.rail.count
        Item {
            id: cell
            required property int index
            readonly property int wsId: index + 1
            readonly property var ws: art.rail.cellState(wsId)
            readonly property real cx: art.rail.cellCenter(wsId)
            readonly property real covered: Math.max(0, 1 - (Math.abs(cx - art.headX) - art.d * 0.35) / (art.d * 0.4))
            width: 7 * art.s; height: width
            x: cx - width / 2; y: art.cy - height / 2
            opacity: art.rail.cellExposure(wsId) * (1 - covered)
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                visible: !cell.ws.occupied
                color: "transparent"
                border.width: art.s
                border.color: Qt.alpha(Theme.foreground, 0.3)
            }
            Item {
                anchors.fill: parent
                visible: cell.ws.occupied
                opacity: cell.ws.urgent ? 1 : 0.78
                Rectangle { anchors.fill: parent; radius: width / 2; color: "#f2efee" }
                Item {
                    width: parent.width; height: parent.height / 2; clip: true
                    Rectangle { width: parent.width; height: parent.width; radius: width / 2; color: cell.ws.urgent ? Theme.accent : "#e3350d" }
                }
                Rectangle { anchors.centerIn: parent; width: parent.width; height: Math.max(1, 0.8 * art.s); color: "#1b1b1b" }
            }
        }
    }

    Item {
        id: base
        width: art.d; height: art.d
        x: art.headX - width / 2
        y: art.cy - height / 2
        transformOrigin: Item.Bottom
        rotation: art.wobble
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height - height / 2
            width: parent.width * 0.8; height: 2 * art.s; radius: height / 2
            color: Qt.rgba(0, 0, 0, 0.35)
        }
        Item {
            id: ball
            anchors.fill: parent
            rotation: (art.position - 1) * 360
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1
                    fillColor: "#e3350d"
                    startX: 0; startY: art.d / 2
                    PathArc { x: art.d; y: art.d / 2; radiusX: art.d / 2; radiusY: art.d / 2 }
                    PathLine { x: 0; y: art.d / 2 }
                }
                ShapePath {
                    strokeWidth: -1
                    fillColor: "#f4f2f1"
                    startX: art.d; startY: art.d / 2
                    PathArc { x: 0; y: art.d / 2; radiusX: art.d / 2; radiusY: art.d / 2 }
                    PathLine { x: art.d; y: art.d / 2 }
                }
            }
            Rectangle {
                anchors.centerIn: parent
                width: parent.width - art.s; height: 1.6 * art.s
                color: "#1b1b1b"
            }
            Rectangle {
                anchors.centerIn: parent
                width: 6.4 * art.s; height: width; radius: width / 2
                color: Qt.tint("#f4f2f1", Qt.rgba(1, 0.86, 0.4, art.click * 0.9))
                border.width: 1.3 * art.s
                border.color: "#1b1b1b"
                Rectangle {
                    anchors.centerIn: parent
                    width: 2.4 * art.s; height: width; radius: width / 2
                    color: "transparent"
                    border.width: Math.max(0.6, 0.6 * art.s)
                    border.color: Qt.alpha("#1b1b1b", 0.45)
                }
            }
        }
        // Outline and highlight sit outside the roll: the light does not spin with the ball.
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border.width: 1.2 * art.s
            border.color: "#1b1b1b"
        }
        Rectangle {
            x: parent.width * 0.22; y: parent.height * 0.14
            width: parent.width * 0.3; height: parent.height * 0.16
            radius: height / 2; rotation: -30
            color: Qt.rgba(1, 1, 1, 0.55)
        }
        // The click: a short ring off the button once the ball holds still.
        Rectangle {
            anchors.centerIn: parent
            width: art.d * (1.1 + 0.8 * (1 - art.click)); height: width; radius: width / 2
            visible: art.click > 0.01
            color: "transparent"
            border.width: art.s
            border.color: Qt.alpha("#ffe38a", art.click * 0.8)
        }
    }
}
