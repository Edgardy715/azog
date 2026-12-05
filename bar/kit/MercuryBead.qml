import QtQuick
import "../Singletons"

// Kit drop: flat, solid surface, no gradients or highlights.
// The character comes from the motion (it stretches, squashes), not the material.
Rectangle {
    id: bead
    property color tint: Theme.accent
    // 0 neutral (white), 1 full accent.
    property real tintAmount: 0
    // Compatibility: there is no reflection any more; the property is kept.
    property real glint: 1
    radius: Math.min(width, height) / 2
    // Matugen accents tend to be pastel: the tone is saturated so it reads.
    readonly property color ink: Qt.hsla(tint.hslHue < 0 ? 0 : tint.hslHue, Math.max(0.55, tint.hslSaturation), Theme.dark ? 0.66 : 0.5, 1)
    // Second tone of the live fill: the accent shifted around the colour wheel.
    readonly property color inkAlt: Qt.hsla(((tint.hslHue < 0 ? 0 : tint.hslHue) + 0.09) % 1, Math.max(0.6, tint.hslSaturation), Theme.dark ? 0.7 : 0.55, 1)
    readonly property color body: Qt.tint(Theme.dark ? "#f5f5f7" : "#ffffff", Qt.alpha(ink, Math.max(0, Math.min(1, tintAmount))))
    color: body
    border.width: Theme.dark ? 0 : 1
    border.color: Qt.alpha("#000000", 0.10)
}
