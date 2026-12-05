import QtQuick
import QtQuick.Shapes
import "../Singletons"

// Tidemark radio (wifi / bluetooth). Wi-Fi: the waves are drawn in order from
// the dot on turn-on and erased from the outside in on turn-off, and a bar is
// drawn over them. Bluetooth: the rune dims and the same bar strikes it through.
// Pure presentation: `on` arrives as a property; the spring keeps position and
// velocity if reversed midway, and when hidden or with reduceMotion it resolves at the end.
Item {
    id: root
    property string kind: "wifi"      // "wifi" | "bluetooth"
    property bool on: true
    property color color: Theme.accent
    property real size: 24
    readonly property bool exposed: visible && (!Window.window || Window.window.visible)
    readonly property bool wifi: kind === "wifi"
    readonly property real d: Math.max(0, Math.min(1.06, draw.value))
    readonly property real off: 1 - Math.max(0, Math.min(1, draw.value))
    implicitWidth: size
    implicitHeight: size

    SpringValue {
        id: draw
        target: root.on ? 1 : 0
        active: root.exposed
        spring: Motion.strokeSpring.radio
        Component.onCompleted: snap()
    }

    // Wave i (0 = the one closest to the dot): stepped in order within the same spring.
    // Each wave reaches 1 exactly when d = 1 (the spring's bounce is visible) and lights up after the previous one.
    function waveExtent(i) { const k = i * Motion.strokeRadioStep; return Math.max(0, Math.min(1.06, (root.d - k) / (1 - k))) }
    // Switching radio (wifi <-> bluetooth) in the same instance is not turning on or off.
    onKindChanged: Qt.callLater(draw.snap)
    readonly property var radii: [4.5, 8.5, 12.5]
    readonly property real barExtent: Math.max(0, Math.min(1, root.off * Motion.strokeBarGain))

    Item {
        width: 24; height: 24
        anchors.centerIn: parent
        scale: Math.min(root.width, root.height) / 24
        Repeater {
            model: root.wifi ? [0, 1, 2] : []
            delegate: Shape {
                id: arcWave
                required property int modelData
                readonly property real e: root.waveExtent(modelData)
                width: 24; height: 24
                visible: e >= 0.04
                opacity: Math.min(1, e * 2.2)
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: root.color; strokeWidth: 2; fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: 12; centerY: 19
                        radiusX: root.radii[arcWave.modelData]; radiusY: radiusX
                        startAngle: -90 - 45 * Math.min(1.06, arcWave.e); sweepAngle: 90 * Math.min(1.06, arcWave.e)
                        moveToStart: true
                    }
                }
            }
        }
        // Wifi dot: always present, it is the origin of the waves.
        Shape {
            width: 24; height: 24
            visible: root.wifi
            opacity: 1 - 0.45 * root.off
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: root.color; strokeWidth: 2.6; fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                startX: 12; startY: 19
                PathLine { x: 12; y: 19.01 }
            }
        }
        // Bluetooth rune.
        Shape {
            width: 24; height: 24
            visible: !root.wifi
            opacity: 1 - 0.5 * root.off
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: root.color; strokeWidth: 2; fillColor: "transparent"
                capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                PathPolyline { path: [Qt.point(7, 8), Qt.point(17, 16), Qt.point(12, 20), Qt.point(12, 4), Qt.point(17, 8), Qt.point(7, 16)] }
            }
        }
        // Off bar: drawn from the top corner to the bottom one.
        Shape {
            objectName: "radioBar"
            width: 24; height: 24
            visible: root.barExtent > 0.01
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: root.color; strokeWidth: 2; fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                trim.end: root.barExtent
                startX: 4; startY: 4
                PathLine { x: 20; y: 20 }
            }
        }
    }
}
