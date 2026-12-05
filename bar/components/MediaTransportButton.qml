pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "../Singletons"
import "../kit"

AbstractButton {
    id: root
    property string iconName: ""
    property string accessibleName: ""
    property real s: 1
    property real size: 44
    property real iconSize: 26
    property bool primary: false
    property color primaryColor: Theme.accent
    readonly property color effectivePrimaryColor: hovered ? Qt.lighter(primaryColor, 1.08) : primaryColor
    // The main button is a solid drop in the cover's color (saturated
    // so the palette's pastel doesn't wash out).
    readonly property color primaryTint: Qt.hsla(effectivePrimaryColor.hslHue < 0 ? 0 : effectivePrimaryColor.hslHue,
        Math.max(0.5, effectivePrimaryColor.hslSaturation), 0.6, 1)
    readonly property color primaryBody: primaryTint
    readonly property color primaryAlt: Qt.hsla(((effectivePrimaryColor.hslHue < 0 ? 0 : effectivePrimaryColor.hslHue) + 0.09) % 1,
        Math.max(0.55, effectivePrimaryColor.hslSaturation), 0.66, 1)
    readonly property real primaryLuminance: {
        const channels = [displayedPrimary.r, displayedPrimary.g, displayedPrimary.b].map(v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4))
        return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }
    property color displayedPrimary: primaryBody
    Behavior on displayedPrimary { ColorAnimation { duration: Motion.hover; easing.type: Motion.easeStandard } }
    readonly property color primaryInk: primaryLuminance > 0.179 ? "#000000" : "#ffffff"
    property bool active: false
    property bool playing: false
    property bool dim: false
    property bool motionEnabled: true
    readonly property bool moving: enabled && visible && opacity > 0 && motionEnabled && !Flags.reduceMotion && Flags.mediaTransitions
    property real morph: playing ? 1 : 0
    // Drop split: only while playing and with no pointer over it (on pointing it melts and shows the pause).
    // Peeking the pause: when the pointer enters while music plays the drop melts
    // and shows the pause. A click cancels it, so that pressing play shows it splitting
    // even though the pointer is still over it; you have to leave and re-enter to peek again.
    property bool peek: false
    onHoveredChanged: peek = hovered && playing
    onPressedChanged: if (pressed) peek = false
    readonly property real splitTarget: primary && playing && !peek && !visualFocus ? 1 : 0
    property real split: splitTarget
    // Splitting takes longer than melting: the drop opens calmly and gathers decisively.
    Behavior on split {
        enabled: root.moving
        NumberAnimation {
            duration: root.splitTarget > 0.5 ? 760 : 560
            easing.type: root.splitTarget > 0.5 ? Easing.OutCubic : Easing.InOutCubic
        }
    }
    property real angle: 0
    property real symbolScale: 1
    property bool ready: false
    Component.onCompleted: ready = true
    onIconNameChanged: if (ready && moving && !tidemarkGlyph) symbolPop.restart()
    NumberAnimation {
        id: symbolPop
        target: root; property: "symbolScale"; from: 0.8; to: 1
        duration: Motion.standard
        easing.type: Motion.easeStandard
    }
    implicitWidth: size * s
    implicitHeight: size * s
    enabled: !dim
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: accessibleName
    Accessible.role: Accessible.Button
    ToolTip.visible: hovered && accessibleName.length > 0
    ToolTip.text: accessibleName
    ToolTip.delay: 700
    onMovingChanged: if (!moving) { morphAnimation.complete(); symbolPop.complete() }
    Behavior on morph {
        enabled: root.moving
        NumberAnimation { id: morphAnimation; duration: Motion.emphasizedLarge; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecelCurve }
    }
    // Living surface: while playing, the drop breathes with two slow out-of-phase
    // waves (surface tension), it doesn't rotate. When paused it is a still sphere.
    AmbientSubscription {
        running: root.primary && root.playing && root.moving
        onTriggered: dt => root.angle = root.angle + dt * 120
    }
    InteractionMotion {
        id: response
        hovered: root.hovered
        focused: root.activeFocus
        pressed: root.down
        enabled: root.enabled
        extent: root.size
    }
    background: Item {
        scale: response.visualScale
        opacity: root.enabled ? 1 : 0.32
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            visible: !root.primary
            color: root.hovered || root.activeFocus ? Qt.alpha(Theme.foreground, 0.08) : "transparent"
            border.width: root.activeFocus ? Theme.borderHairline : 0
            border.color: Theme.accent
            Behavior on color { ColorAnimation { duration: Motion.hover } }
        }
        // Active state (shuffle, repeat): a cinnabar drop under the glyph.
        MercuryBead {
            objectName: "transportActiveBead"
            visible: !root.primary
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 3 * root.s
            width: (root.active ? 12 : 4) * root.s; height: 4 * root.s
            Behavior on width { enabled: !Flags.reduceMotion; SpringAnimation { spring: Motion.controlSpring; damping: Motion.controlDamping } }
            tint: root.primaryColor
            tintAmount: 1
            border.width: 0
            opacity: root.active ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.hover } }
        }
        // Play drop: a sphere when paused. When playing it splits into four
        // liquid columns that pulse like an equalizer; on pointing it melts
        // back and shows the pause. `split` drives the split, `angle` the pulse.
        ShaderEffect {
            id: drop
            objectName: "mediaMercuryDrop"
            anchors.fill: parent
            visible: root.primary && status !== ShaderEffect.Error
            readonly property real beat: root.angle * Math.PI / 180 * 3
            readonly property real amount: Math.max(0, Math.min(1, root.split))
            readonly property var bars: {
                const m = Math.min(width, height), count = 4
                const big = 0.44 * m, small = 0.068 * m, spacing = 0.2 * m
                const list = []
                for (let i = 0; i < count; ++i) {
                    // The columns fan out in a cascade from the center outward.
                    const k = Math.max(0, Math.min(1, root.split * 1.3 - 0.2 * (Math.abs(i - 1.5) - 0.5)))
                    // First it thins and elongates (still a drop), then opens into columns.
                    const er = Math.min(1, k / 0.55), shrink = er * er * (3 - 2 * er)
                    const eo = Math.max(0, (k - 0.12) / 0.88), e = eo * eo * (3 - 2 * eo)
                    // Pulse of each column: two out-of-phase sines, like an audio level.
                    const level = 0.65 * Math.abs(Math.sin(beat * (1 + 0.21 * i) + i * 1.7))
                        + 0.35 * (0.5 + 0.5 * Math.sin(beat * (1.9 - 0.27 * i) + i * 2.9))
                    const r = big + (small - big) * shrink
                    // It never leaves the button: the half height fits at the current radius.
                    const half = Math.min(0.46 * m - r, (0.1 * Math.sin(Math.PI * Math.min(1, k)) * (1 - e) + (0.03 + 0.15 * (root.moving ? level : 0.5)) * e) * m)
                    list.push(Qt.vector4d(width / 2 + (i - 1.5) * spacing * e, Math.max(0, half), r, 0))
                }
                return list
            }
            property size itemSize: Qt.size(width, height)
            property vector4d b0: bars[0]
            property vector4d b1: bars[1]
            property vector4d b2: bars[2]
            property vector4d b3: bars[3]
            // The union is sticky midway through the split (necks) and almost nil once settled.
            property real goo: Math.min(width, height) * (0.02 + 0.16 * Math.sin(Math.PI * Math.min(1, amount)))
            property color colorA: root.primaryAlt
            property color colorB: root.displayedPrimary
            fragmentShader: Qt.resolvedUrl("shaders/playdrops.frag.qsb")
        }
        // No shader (GPU without support): the usual flat sphere.
        Rectangle {
            anchors.fill: parent
            anchors.margins: parent.width * 0.04
            radius: width / 2
            visible: root.primary && drop.status === ShaderEffect.Error
            color: root.displayedPrimary
        }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            visible: root.primary && root.visualFocus
            color: "transparent"
            border.width: 1.5 * root.s
            border.color: Theme.foreground
        }
    }
    // Primary button play/pause: the Tidemark drop in place of the font glyph.
    readonly property bool tidemarkGlyph: primary && (iconName === "play_arrow" || iconName === "pause")
    contentItem: Item {
        opacity: root.enabled ? 1 : 0.32
        scale: response.visualScale * root.symbolScale
        MediaSymbol {
            anchors.fill: parent
            visible: !root.tidemarkGlyph
            iconName: root.iconName
            color: root.primary ? root.primaryInk : Theme.foreground
            Behavior on color { ColorAnimation { duration: Motion.hover; easing.type: Motion.easeStandard } }
            font.pixelSize: root.iconSize * root.s
        }
        PlayPauseGlyph {
            objectName: "mediaPlayPauseGlyph"
            anchors.centerIn: parent
            visible: root.tidemarkGlyph
            playing: root.playing
            animate: root.moving
            size: root.iconSize * root.s
            // Split into columns, the drop already says "playing": the glyph steps aside.
            opacity: Math.max(0, 1 - 2.2 * root.split)
            scale: 1 - 0.3 * Math.min(1, root.split)
            color: root.primaryInk
            Behavior on color { ColorAnimation { duration: Motion.hover; easing.type: Motion.easeStandard } }
        }
    }
    HoverHandler { cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
}
