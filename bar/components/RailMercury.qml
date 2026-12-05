import QtQuick
import QtQuick.Shapes
import "../Singletons"

// Liquid drop: the head rides the lens spring, the tail is a looser spring behind it. While they
// separate a neck pinches between them and snaps; the tail then lands back into the head.
Item {
    id: art
    required property Item rail
    required property Item lens
    readonly property real s: rail.s
    readonly property real cy: height / 2
    readonly property real r: 6 * s
    readonly property real headX: lens.x + lens.width / 2
    property real tailX: 0
    property real tailV: 0
    readonly property real gap: Math.abs(headX - tailX)
    // 1 while joined; falls to 0 as the tail lags about four radii, where the neck snaps.
    readonly property real neck: Math.max(0, 1 - Math.max(0, gap - r * 0.6) / (4 * r))
    readonly property real headR: r * (1 - 0.14 * (1 - neck))
    readonly property real tailR: r * (0.42 + 0.4 * neck)
    readonly property real stretch: Math.min(0.32, Math.abs(lens.velocityX) / 1500)
    readonly property color metal: Qt.tint("#dfe3ea", Qt.alpha(Theme.accent, 0.42))

    Component.onCompleted: tailX = headX
    onHeadXChanged: if (Flags.reduceMotion || rail.docking || !visible) { tailX = headX; tailV = 0 }
    Connections {
        target: Flags
        function onReduceMotionChanged() { if (Flags.reduceMotion) { art.tailX = art.headX; art.tailV = 0 } }
    }

    FrameAnimation {
        running: art.visible && !Flags.reduceMotion
            && (Math.abs(art.tailX - art.headX) > 0.3 || Math.abs(art.tailV) > 4)
        onTriggered: {
            const dt = Math.min(0.033, frameTime)
            // Under-damped (zeta ~0.45): the tail overshoots and wobbles back into the head.
            art.tailV += (210 * (art.headX - art.tailX) - 13 * art.tailV) * dt
            art.tailX += art.tailV * dt
            // The overshoot of a long jump must not throw the droplet off the glass.
            const low = art.rail.navWidth + art.r, high = art.rail.width - art.r
            if (art.tailX < low || art.tailX > high) {
                art.tailX = Math.max(low, Math.min(high, art.tailX))
                art.tailV = 0
            }
            if (Math.abs(art.tailX - art.headX) < 0.3 && Math.abs(art.tailV) < 4) {
                art.tailX = art.headX
                art.tailV = 0
            }
        }
    }

    Repeater {
        model: art.rail.count
        Rectangle {
            required property int index
            readonly property int wsId: index + 1
            readonly property var ws: art.rail.cellState(wsId)
            readonly property real cx: art.rail.cellCenter(wsId)
            // Dots are swallowed by the drop as it passes over them.
            readonly property real swallowed: Math.max(0, 1 - (Math.min(Math.abs(cx - art.headX), Math.abs(cx - art.tailX)) - art.r * 0.4) / art.r)
            width: (ws.occupied ? 5 : 4) * art.s
            height: width
            radius: width / 2
            x: cx - width / 2
            y: art.cy - height / 2
            color: ws.urgent ? Theme.accent : Theme.foreground
            opacity: art.rail.cellExposure(wsId) * (1 - swallowed)
                * (ws.urgent ? 0.95 : ws.occupied ? 0.6 : 0.24)
            Behavior on width { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standardSmall } }
        }
    }

    Shape {
        anchors.fill: parent
        visible: art.neck > 0.04 && art.gap > 0.5
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            id: neckPath
            readonly property real n: Math.max(0.5 * art.s, Math.min(art.headR, art.tailR) * art.neck)
            readonly property real reach: (art.headX - art.tailX) * 0.42
            strokeWidth: -1
            fillColor: art.metal
            startX: art.tailX; startY: art.cy - art.tailR
            PathCubic {
                x: art.headX; y: art.cy - art.headR
                control1X: art.tailX + neckPath.reach; control1Y: art.cy - neckPath.n
                control2X: art.headX - neckPath.reach; control2Y: art.cy - neckPath.n
            }
            PathLine { x: art.headX; y: art.cy + art.headR }
            PathCubic {
                x: art.tailX; y: art.cy + art.tailR
                control1X: art.headX - neckPath.reach; control1Y: art.cy + neckPath.n
                control2X: art.tailX + neckPath.reach; control2Y: art.cy + neckPath.n
            }
            PathLine { x: art.tailX; y: art.cy - art.tailR }
        }
    }
    Rectangle {
        width: art.tailR * 2; height: width; radius: width / 2
        x: art.tailX - art.tailR; y: art.cy - art.tailR
        color: art.metal
    }
    Rectangle {
        id: head
        width: art.headR * 2; height: width; radius: width / 2
        x: art.headX - art.headR; y: art.cy - art.headR
        color: art.metal
        transform: Scale {
            origin.x: head.width / 2; origin.y: head.height / 2
            xScale: 1 + art.stretch; yScale: 1 - art.stretch * 0.45
        }
        // Specular highlight: a fixed light source, so it never rolls with the drop.
        Rectangle {
            x: parent.width * 0.2; y: parent.height * 0.16
            width: parent.width * 0.38; height: parent.height * 0.24
            radius: height / 2
            rotation: -24
            color: Qt.rgba(1, 1, 1, 0.75)
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.72
            width: parent.width * 0.5; height: Math.max(1, art.s)
            radius: height / 2
            color: Qt.rgba(0, 0, 0, 0.18)
        }
    }
}
