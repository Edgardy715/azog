import QtQuick
import "../Singletons"

// Hyperspace: on a jump the stars stretch into streaks flowing against the direction of travel;
// the old number is pulled away and the new one shoots in from ahead and brakes hard at the centre.
Item {
    id: root
    required property Item art
    readonly property real s: art.s
    readonly property real t: art.travel
    readonly property bool rolling: t > 0
    readonly property int dir: rolling ? art.direction : 1
    // Jump intensity: peaks mid-roll; on entry the warp drops as the slot opens.
    readonly property real warp: rolling ? Math.sin(Math.PI * t) : 1 - art.reveal
    readonly property real progress: rolling ? t : 1 - art.reveal
    readonly property color starlight: Qt.tint("#eaf1ff", Qt.alpha(Theme.accent, 0.25))
    readonly property real span: width / 2 + 10 * s
    function expoOut(x) { return x >= 1 ? 1 : 1 - Math.pow(2, -10 * x) }
    clip: true

    Repeater {
        model: 9
        Rectangle {
            required property int index
            readonly property real lane: 0.16 + 0.68 * ((index * 37) % 9) / 8
            readonly property real start: ((index * 53) % 17) / 17
            readonly property real pace: 0.6 + (index % 3) * 0.35
            readonly property real len: (1.4 + 18 * root.warp * pace) * root.s
            readonly property real travelled: start - root.dir * root.progress * 1.6 * pace
            readonly property real px: (travelled - Math.floor(travelled)) * (root.width + len) - len
            x: px
            y: lane * root.height
            width: len; height: Math.max(1, 0.9 * root.s); radius: height / 2
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: root.dir > 0 ? root.starlight : "transparent" }
                GradientStop { position: 1; color: root.dir > 0 ? "transparent" : root.starlight }
            }
            // Nothing at rest: streaks only exist while warping.
            opacity: Math.min(1, root.warp * 4) * (0.15 + 0.45 * root.warp) * art.reveal
        }
    }
    Text {
        id: leaving
        // Gone by 35 % of the jump, before the new number reaches the centre.
        readonly property real k: Math.pow(Math.min(1, root.t / 0.35), 2)
        visible: root.rolling && k < 0.99
        anchors.verticalCenter: parent.verticalCenter
        x: (root.width - width) / 2 - root.dir * k * root.span
        transform: Scale { origin.x: leaving.width / 2; xScale: 1 + 1.4 * leaving.k }
        opacity: 1 - k
        text: art.fromText
        color: Theme.accent
        font.family: Theme.fontDisplay
        font.pixelSize: 15 * root.s
        font.weight: Font.DemiBold
    }
    Text {
        id: arriving
        readonly property real k: root.expoOut(root.rolling ? Math.max(0, (root.t - 0.25) / 0.75) : art.reveal)
        anchors.verticalCenter: parent.verticalCenter
        x: (root.width - width) / 2 + root.dir * (1 - k) * root.span
        transform: Scale { origin.x: arriving.width / 2; xScale: 1 + 1.4 * (1 - arriving.k) }
        text: root.rolling ? art.toText : art.fromText
        color: Theme.accent
        font.family: Theme.fontDisplay
        font.pixelSize: 15 * root.s
        font.weight: Font.DemiBold
    }
}
