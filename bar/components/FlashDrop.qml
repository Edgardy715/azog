import QtQuick
import QtQuick.Shapes
import "../Singletons"

// Drop and ripples: on every new number a drop falls, splashes two droplets and opens two
// rings beneath it, the same gesture as the Bead falling into place.
Item {
    id: root
    required property Item art
    readonly property real s: art.s
    readonly property real cx: width / 2
    readonly property real baseY: height / 2 + 8 * s
    readonly property color tone: Theme.accent
    property real fall: 1
    property real ripple: 1

    function play() { if (!Flags.reduceMotion) splash.restart() }
    // On first open the slot is still growing: hold the drop until it can be seen.
    property bool waiting: true
    Component.onCompleted: if (art.reveal > 0.9) { waiting = false; play() }
    Connections {
        target: root.art
        function onRevealChanged() { if (root.waiting && root.art.reveal > 0.9) { root.waiting = false; root.play() } }
    }
    Connections {
        target: root.art
        function onToTextChanged() { root.play() }
    }
    SequentialAnimation {
        id: splash
        PropertyAction { target: root; property: "fall"; value: 0 }
        PropertyAction { target: root; property: "ripple"; value: 0 }
        NumberAnimation { target: root; property: "fall"; to: 1; duration: 240; easing.type: Easing.InQuad }
        NumberAnimation { target: root; property: "ripple"; to: 1; duration: 760; easing.type: Easing.OutCubic }
    }

    Shape {
        width: 5 * root.s; height: 7 * root.s
        visible: root.fall < 1
        x: root.cx - width / 2
        y: -height + (root.baseY - 2 * root.s) * root.fall
        transform: Scale { origin.x: 2.5 * root.s; origin.y: 7 * root.s; yScale: 1 + 0.35 * root.fall }
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillColor: root.tone
            startX: 2.5 * root.s; startY: 0
            PathCubic { x: 5 * root.s; y: 4.5 * root.s; control1X: 3.2 * root.s; control1Y: 1.6 * root.s; control2X: 5 * root.s; control2Y: 3.2 * root.s }
            PathArc { x: 0; y: 4.5 * root.s; radiusX: 2.5 * root.s; radiusY: 2.5 * root.s }
            PathCubic { x: 2.5 * root.s; y: 0; control1X: 0; control1Y: 3.2 * root.s; control2X: 1.8 * root.s; control2Y: 1.6 * root.s }
        }
    }
    Repeater {
        model: 2
        Shape {
            id: ring
            required property int index
            readonly property real t: Math.max(0, Math.min(1, (root.ripple - index * 0.22) / (1 - index * 0.22)))
            anchors.fill: parent
            visible: root.ripple < 1 && t > 0
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Qt.alpha(root.tone, (1 - ring.t) * 0.8)
                strokeWidth: (1.4 - 0.5 * ring.t) * root.s
                fillColor: "transparent"
                PathAngleArc {
                    centerX: root.cx; centerY: root.baseY
                    radiusX: (3 + 13 * ring.t) * root.s; radiusY: radiusX * 0.3
                    startAngle: 0; sweepAngle: 360
                }
            }
        }
    }
    Repeater {
        model: 2
        Rectangle {
            required property int index
            readonly property real t: Math.min(1, root.ripple / 0.45)
            visible: root.ripple > 0 && root.ripple < 0.45
            width: 2 * root.s; height: width; radius: width / 2
            x: root.cx + (index ? 1 : -1) * (2 + 7 * t) * root.s - width / 2
            y: root.baseY - 10 * root.s * 4 * t * (1 - t) - height / 2
            color: root.tone
            opacity: 1 - t
        }
    }
}
