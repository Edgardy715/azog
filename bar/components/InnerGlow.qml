import QtQuick
import Qt5Compat.GraphicalEffects
import "../Singletons"

Item {
    id: root
    property color glowColor: Theme.accent
    property real focusX: 0.26
    property real focusY: 0.82
    // Off holds the current phase: the glow rests where it is and resumes from there.
    property bool drifting: true
    visible: opacity > 0.005
    property real driftPhase: 0
    readonly property real driftX: Flags.reduceMotion ? 0 : Math.sin(driftPhase) * 0.06
    readonly property real driftY: Flags.reduceMotion ? 0 : (Math.cos(driftPhase) - 1) * 0.02

    // Drift covers ~5 px/s across a soft gradient: 12 Hz is enough and it's
    // invisible. A FrameAnimation forced the window to redraw at the monitor
    // rate (240 Hz) while the pill was at rest: ~20% CPU in render.
    AmbientSubscription {
        clock: GlowClock
        running: root.drifting && root.visible && root.opacity > 0.005 && root.width > 0 && root.height > 0 && !Flags.reduceMotion
        onTriggered: dt => root.driftPhase = (root.driftPhase
            + dt * 1000 * Math.PI * 2 / (Motion.breathe * 4)) % (Math.PI * 2)
    }

    RadialGradient {
        anchors.fill: parent
        horizontalOffset: (root.focusX + root.driftX - 0.5) * width
        verticalOffset: (root.focusY + root.driftY - 0.5) * height
        horizontalRadius: Math.min(width * 0.34, height * 1.4)
        verticalRadius: Math.min(height * 0.55, width * 0.28)
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(root.glowColor, 0.38) }
            GradientStop { position: 0.45; color: Qt.alpha(root.glowColor, 0.12) }
            GradientStop { position: 1; color: "transparent" }
        }
    }
}
