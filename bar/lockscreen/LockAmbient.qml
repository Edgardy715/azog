pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../components"
import "../Singletons"

// Portada: the cover art, blurred and huge, becomes the lock background.
// Two layers rotate slowly in opposite directions; when the song changes the new one
// fades over the previous one. A dark veil, a vignette and grain keep the
// colour from looking like a template gradient. The central light beats with the bass.
Item {
    id: root
    property string artUrl: ""
    property color glow: Theme.accent
    property real pulse: 0
    property bool playing: false
    // 0..1: darkens the field more (pause, typing the password).
    property real dim: 0
    readonly property bool motionAllowed: visible && opacity > 0.01 && !Flags.reduceMotion
    clip: true

    property string shownArt: ""
    property string previousArt: ""
    property real swap: 1
    property real drift: 0
    function take(url) {
        if (url === shownArt) return
        previousArt = shownArt
        shownArt = url
        if (Flags.reduceMotion || !previousArt) { swapAnim.stop(); swap = 1; return }
        swapAnim.restart()
    }
    onArtUrlChanged: if (artUrl) take(artUrl)
    Component.onCompleted: if (artUrl) take(artUrl)
    NumberAnimation { id: swapAnim; target: root; property: "swap"; from: 0; to: 1; duration: Motion.emphasizedLarge * 2.6; easing.type: Easing.InOutSine }

    // Drift runs at the ambient rate, not the monitor's.
    AmbientSubscription {
        running: root.motionAllowed && root.playing
        onTriggered: dt => root.drift = (root.drift + dt) % 3600
    }

    Rectangle { anchors.fill: parent; color: "#05070a" }
    component Layer: Item {
        id: layer
        property string source: ""
        property real turn: 0
        property real size: 0
        width: 192; height: 192
        x: (root.width - width) / 2; y: (root.height - height) / 2
        scale: size / width
        rotation: turn
        layer.enabled: true
        layer.smooth: true
        layer.effect: MultiEffect { blurEnabled: true; blurMax: 32; blur: 1; saturation: 0.35 }
        Image {
            anchors.fill: parent
            source: layer.source
            sourceSize: Qt.size(96, 96)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
        }
    }
    component Field: Item {
        id: field
        property string source: ""
        anchors.fill: parent
        visible: opacity > 0.004 && source !== ""
        readonly property real extent: Math.hypot(root.width, root.height) * 1.25
        Layer { source: field.source; size: field.extent; turn: root.drift * 2.9 }
        Layer {
            source: field.source
            opacity: 0.6
            size: field.extent * 0.9
            turn: 115 - root.drift * 4.6
            transform: Translate { x: Math.sin(root.drift * 0.3) * 120; y: Math.cos(root.drift * 0.23) * 80 }
        }
    }
    Field { source: root.previousArt; opacity: root.swap < 1 ? 1 : 0 }
    Field { source: root.shownArt; opacity: root.swap }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0.024, 0.031, 0.04, 0.42 + 0.22 * root.dim) }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: root.width / 2; centerY: root.height * 0.46
                centerRadius: Math.max(root.width, root.height) * 0.72
                focalX: centerX; focalY: centerY
                GradientStop { position: 0.25; color: "transparent" }
                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.55) }
            }
            PathRectangle { width: root.width; height: root.height }
        }
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: root.width / 2; centerY: root.height * 0.46
                centerRadius: Math.min(root.width, root.height) * 0.62
                focalX: centerX; focalY: centerY
                GradientStop { position: 0; color: Qt.alpha(root.glow, (0.08 + 0.09 * root.pulse) * (1 - root.dim * 0.6)) }
                GradientStop { position: 1; color: "transparent" }
            }
            PathRectangle { width: root.width; height: root.height }
        }
    }
    Image {
        anchors.fill: parent
        source: Qt.resolvedUrl("grain.png")
        fillMode: Image.Tile
        smooth: false
        opacity: 0.4
    }
}
