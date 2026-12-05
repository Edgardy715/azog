import QtQuick
import QtQuick.Shapes
import "../Singletons"

// Constellation: desktops are stars, occupied ones joined by faint lines. A switch is a shooting
// star that follows the lens along the figure and lights the destination with a short burst.
Item {
    id: art
    required property Item rail
    required property Item lens
    readonly property real s: rail.s
    readonly property real cy: height / 2
    // The Big Dipper, handle to bowl (Alkaid ... Dubhe), repeating past seven desktops.
    readonly property var lift: [-2, -5, -3, -1, 5, 5, -2]
    readonly property real headX: lens.x + lens.width / 2
    readonly property real position: (headX - rail.navWidth - rail.inset) / rail.slot + 0.5
    readonly property real speed: Math.abs(lens.velocityX)
    readonly property color starlight: Qt.tint("#fff8f2", Qt.alpha(Theme.accent, 0.22))
    property real burst: 0

    function starY(id) { return cy + lift[(id - 1) % lift.length] * s }
    function pathY(p) {
        const a = Math.max(1, Math.min(rail.count, Math.floor(p)))
        const b = Math.max(1, Math.min(rail.count, a + 1))
        const t = Math.max(0, Math.min(1, p - a))
        return starY(a) + (starY(b) - starY(a)) * t
    }

    Connections {
        target: art.rail
        function onActiveIdChanged() {
            art.pendingBurst = false
            if (Flags.reduceMotion || !art.visible) return
            if (art.rail.lensAnimating) art.pendingBurst = true
            else flash.restart()
        }
        function onLensAnimatingChanged() {
            if (art.rail.lensAnimating || !art.pendingBurst) return
            art.pendingBurst = false
            if (art.rail.hoverId === 0 || art.rail.hoverId === art.rail.activeId) flash.restart()
        }
    }
    onVisibleChanged: pendingBurst = false
    property bool pendingBurst: false
    NumberAnimation { id: flash; target: art; property: "burst"; from: 1; to: 0; duration: 620; easing.type: Easing.OutCubic }

    // Lines between neighbouring occupied stars.
    Repeater {
        model: Math.max(0, art.rail.count - 1)
        Rectangle {
            required property int index
            readonly property int a: index + 1
            readonly property real x1: art.rail.cellCenter(a)
            readonly property real y1: art.starY(a)
            readonly property real x2: art.rail.cellCenter(a + 1)
            readonly property real y2: art.starY(a + 1)
            readonly property bool joined: art.rail.cellState(a).occupied && art.rail.cellState(a + 1).occupied
            x: x1; y: y1 - height / 2
            width: Math.hypot(x2 - x1, y2 - y1); height: Math.max(1, 0.8 * art.s)
            transformOrigin: Item.Left
            rotation: Math.atan2(y2 - y1, x2 - x1) * 180 / Math.PI
            color: art.starlight
            opacity: (joined ? 0.45 : 0) * Math.min(art.rail.cellExposure(a), art.rail.cellExposure(a + 1))
            Behavior on opacity { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standard } }
        }
    }

    Repeater {
        model: art.rail.count
        Item {
            id: star
            required property int index
            readonly property int wsId: index + 1
            readonly property var ws: art.rail.cellState(wsId)
            readonly property bool active: art.rail.activeId === wsId
            readonly property real glow: Math.max(0, 1 - Math.abs(art.position - wsId) * 1.6)
            width: 14 * art.s; height: width
            x: art.rail.cellCenter(wsId) - width / 2
            y: art.starY(wsId) - height / 2
            opacity: art.rail.cellExposure(wsId)
            Rectangle {
                anchors.centerIn: parent
                width: (star.ws.occupied ? 3.2 : 2.2) * art.s; height: width; radius: width / 2
                color: star.ws.urgent ? Theme.accent : art.starlight
                opacity: star.active ? 0 : Math.max(star.ws.urgent ? 1 : star.ws.occupied ? 0.75 : 0.32, star.glow)
            }
            // Four-point sparkle for the current desktop.
            Shape {
                anchors.centerIn: parent
                width: 12 * art.s; height: width
                visible: star.active || scale > 0.05
                scale: star.active ? 1 + 0.8 * art.burst : 0
                rotation: 45 * art.burst
                Behavior on scale { enabled: !Flags.reduceMotion && !flash.running; NumberAnimation { duration: Motion.standardSmall; easing.type: Easing.OutBack } }
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    id: sparkle
                    readonly property real c: 6 * art.s
                    strokeWidth: -1
                    fillColor: art.starlight
                    startX: sparkle.c; startY: 0
                    PathQuad { x: 2 * sparkle.c; y: sparkle.c; controlX: sparkle.c * 1.12; controlY: sparkle.c * 0.88 }
                    PathQuad { x: sparkle.c; y: 2 * sparkle.c; controlX: sparkle.c * 1.12; controlY: sparkle.c * 1.12 }
                    PathQuad { x: 0; y: sparkle.c; controlX: sparkle.c * 0.88; controlY: sparkle.c * 1.12 }
                    PathQuad { x: sparkle.c; y: 0; controlX: sparkle.c * 0.88; controlY: sparkle.c * 0.88 }
                }
            }
            Rectangle {
                anchors.centerIn: parent
                visible: star.active && art.burst > 0.01
                width: (6 + 16 * (1 - art.burst)) * art.s; height: width; radius: width / 2
                color: "transparent"
                border.width: Math.max(1, art.s)
                border.color: Qt.alpha(art.starlight, art.burst * 0.7)
            }
        }
    }

    // Shooting star: a bright head with a tail whose length follows the speed.
    Item {
        visible: art.speed > 30 && !Flags.reduceMotion
        opacity: Math.min(1, (art.speed - 30) / 160)
        x: art.headX
        y: art.pathY(art.position)
        Rectangle {
            readonly property real len: Math.min(46, art.speed * 0.07) * art.s
            width: len; height: 1.6 * art.s; radius: height / 2
            x: art.lens.velocityX > 0 ? -len : 0
            y: -height / 2
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: art.lens.velocityX > 0 ? "transparent" : art.starlight }
                GradientStop { position: 1; color: art.lens.velocityX > 0 ? art.starlight : "transparent" }
            }
        }
        Rectangle {
            width: 3.6 * art.s; height: width; radius: width / 2
            x: -width / 2; y: -height / 2
            color: "white"
        }
    }
}
