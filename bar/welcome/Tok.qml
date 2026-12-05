pragma Singleton
import QtQuick
import Quickshell
import "../Singletons"

// Setup tokens: the Azog brand neutrals (assets/brand/logo/README.md), so the
// first run looks the same whatever palette the wallpaper produces. Durations
// follow the shell's motion settings (reduce motion, motion scale).
Singleton {
    function d(ms) { return Math.round(ms * Motion.mult) }

    readonly property color bg: "#0b1115"
    readonly property color surface: "#141c22"
    readonly property color surface2: "#1b262d"
    readonly property color paper: "#eef1f2"
    readonly property color accent: "#cd715d"
    readonly property color dim: Qt.rgba(0.933, 0.945, 0.949, 0.62)
    readonly property color faint: Qt.rgba(0.933, 0.945, 0.949, 0.38)
    readonly property color line: Qt.rgba(0.933, 0.945, 0.949, 0.10)
    readonly property color lineStrong: Qt.rgba(0.933, 0.945, 0.949, 0.26)

    readonly property string font: "Google Sans Flex"
    readonly property string icons: "Material Symbols Rounded"

    readonly property var outQuint: [0.22, 1, 0.36, 1, 1, 1]
}
