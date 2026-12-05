import QtQuick
import "../Singletons"

// Tidemark level arc around a glyph: volume (VolumeGlyph with mute),
// microphone or brightness (fixed icon). The arc grows with a head and follows the value with a
// spring; the glyph changes state by stroke, not by swap. Pure presentation.
Item {
    id: root
    // "volume" | "mic" | "brightness"
    property string kind: "volume"
    property real level: 0
    property bool muted: false
    property string iconName: ""
    property color color: Theme.accent
    property real diameter: 20
    readonly property real shown: arc.shown
    implicitWidth: diameter
    implicitHeight: diameter
    Accessible.ignored: true

    LevelStroke {
        id: arc
        anchors.fill: parent
        shape: "arc"
        value: root.muted ? 0 : root.level
        head: false
        color: root.color
        lineWidth: Math.max(1.5, root.diameter * Theme.strokeRing * 1.4)
    }
    VolumeGlyph {
        anchors.centerIn: parent
        size: root.diameter * 0.54
        visible: root.kind === "volume"
        level: root.level
        muted: root.muted
        color: root.color
    }
    MaterialIcon {
        anchors.centerIn: parent
        visible: root.kind !== "volume"
        iconName: root.iconName
        color: root.color
        font.pixelSize: root.diameter * 0.54
    }
}
