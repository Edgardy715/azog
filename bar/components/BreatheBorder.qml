import QtQuick
import "../Singletons"

/**
 * Isla · BreatheBorder. Glow ring that "breathes" (replaces the ~12 copies
 * of the SequentialAnimation InOutSine + Pause pattern in Media/Overview/NotifCard/
 * Wallpaper): an accent border that pulses between alphaMin and alphaMax.
 *
 * Props:
 *   color    — glow color (default accent)
 *   width    — border width in scaled px
 *   alphaMin — base alpha (quiet)
 *   alphaMax — peak alpha
 *   period   — duration of the full cycle (up+down) in ms
 *   pause    — pause in the "high" state before going back (ms)
 *   running  — gate (true by default; pauses with reduce-motion)
 */
Rectangle {
    id: root

    property color glowColor: Theme.accent
    property real width_: 2 * s
    property real alphaMin: 0.10
    property real alphaMax: 0.45
    property int period: 2000
    property int pause: Math.round(800 * Motion.mult)
    property bool running: true
    property real s: 1

    anchors.fill: parent
    radius: parent ? parent.radius : 0
    color: "transparent"
    border.width: root.width_
    border.color: Qt.alpha(root.glowColor, root.alphaMin)

    SequentialAnimation on border.color {
        id: anim
        objectName: "breatheAnimation"
        running: root.running && root.visible && !Flags.reduceMotion
        loops: Animation.Infinite
        ColorAnimation {
            to: Qt.alpha(root.glowColor, root.alphaMax)
            duration: Math.round(root.period / 2)
            easing.type: Motion.easeBreathe
        }
        ColorAnimation {
            to: Qt.alpha(root.glowColor, root.alphaMin)
            duration: Math.round(root.period / 2)
            easing.type: Motion.easeBreathe
        }
        PauseAnimation { duration: root.pause }
    }
}
