pragma ComponentBehavior: Bound
import QtQuick
import "../Singletons"

// SwiftMediaTimeline «Silhouette» style: the song's shape drawn by
// a single line (shader) with a capsule as the head. Pure presentation: state
// and input live in `timeline`.
Item {
    id: view
    required property Item timeline
    readonly property real s: timeline.s
    readonly property int samples: 96
    readonly property real maxAmplitude: 10 * s
    // Occupied half-height, to place the time bubble above it.
    readonly property real extent: 19 * s + 3 * s * timeline.lens
    readonly property bool busy: Math.abs(amp - ampTarget) > 0.002 || Math.abs(ampV) > 0.01 || swell > 0.003
    // Amplitude of the played stretch: 1 while playing; paused it settles to 0.45 with a bounce.
    readonly property real ampTarget: timeline.playing ? 1 : 0.45
    property real amp: ampTarget
    property real ampV: 0
    // Brief swell next to the head when a drag is released.
    property real swell: 0
    property var current: timeline.printValues(samples)
    property var previous: current
    property real songMix: 1

    function snap() { amp = ampTarget; ampV = 0; swell = 0; songMix = 1; previous = current }
    onAmpTargetChanged: if (!timeline.motionAllowed) { amp = ampTarget; ampV = 0 }
    Connections {
        target: view.timeline
        function onFrame(dt) {
            const n = 3, h = dt / n
            for (let i = 0; i < n; i++) {
                view.ampV += (-120 * (view.amp - view.ampTarget) - 12 * view.ampV) * h
                view.amp += view.ampV * h
            }
            view.swell *= Math.exp(-3 * dt)
            if (view.swell < 0.003) view.swell = 0
        }
        function onReleased() { view.swell = 1 }
        function onMotionAllowedChanged() { if (!view.timeline.motionAllowed) view.snap() }
        function onPrintEpochChanged() {
            const next = view.timeline.printValues(view.samples)
            if (view.timeline.motionAllowed) {
                view.previous = view.current
                view.current = next
                songSwap.restart()
            } else {
                view.current = next
                view.snap()
            }
        }
        function onPrintRevisionChanged() { view.current = view.timeline.printValues(view.samples) }
    }
    NumberAnimation {
        id: songSwap
        target: view; property: "songMix"; from: 0; to: 1
        duration: Motion.emphasizedLarge * 1.4
        easing.type: Easing.Linear
        onStopped: view.previous = view.current
    }

    // Envelopes as N×1 textures (red channel).
    Row {
        id: envNewRow
        Repeater {
            model: view.samples
            Rectangle { required property int index; width: 1; height: 1; color: Qt.rgba(view.current[index] || 0, 0, 0, 1) }
        }
    }
    Row {
        id: envOldRow
        Repeater {
            model: view.samples
            Rectangle { required property int index; width: 1; height: 1; color: Qt.rgba(view.previous[index] || 0, 0, 0, 1) }
        }
    }
    ShaderEffectSource { id: envNewTex; sourceItem: envNewRow; hideSource: true; smooth: true; textureSize: Qt.size(view.samples, 1) }
    ShaderEffectSource { id: envOldTex; sourceItem: envOldRow; hideSource: true; smooth: true; textureSize: Qt.size(view.samples, 1) }

    ShaderEffect {
        objectName: "swiftTimelineSilhouette"
        anchors.fill: parent
        visible: view.timeline.enabled
        readonly property real live: view.timeline.waveAmount * (0.55 + 0.6 * view.timeline.pulse) + 0.8 * view.swell
        readonly property vector2d itemSize: Qt.vector2d(width, height)
        readonly property vector4d track: Qt.vector4d(view.timeline.trackInset, view.timeline.trackInset + view.timeline.trackWidth,
            view.timeline.headX, view.s)
        readonly property vector4d wave: Qt.vector4d(view.timeline.wavelength, view.timeline.phaseOffset, view.maxAmplitude, view.songMix)
        readonly property vector4d amps: Qt.vector4d(view.amp, 0.55, live, 0)
        readonly property vector4d lensInfo: Qt.vector4d(view.timeline.lensX, view.timeline.lens, 0, 0)
        readonly property vector4d widths: Qt.vector4d(1.8 * view.s, 1.5 * view.s, 0, 0)
        readonly property color colorA: view.timeline.inkLight
        readonly property color colorB: view.timeline.ink
        readonly property color colorRest: view.timeline.restInk
        readonly property variant envNew: envNewTex
        readonly property variant envOld: envOldTex
        fragmentShader: Qt.resolvedUrl("shaders/silhouette-timeline.frag.qsb")
    }
    Rectangle {
        objectName: "swiftTimelineThumb"
        readonly property real hx: view.timeline.headX + view.timeline.lensShift(view.timeline.headX)
        width: (3 + (view.timeline.handleShown ? 1 : 0)) * view.s
        height: (30 + 6 * view.timeline.lens + (view.timeline.pointerDown ? 4 : 0)) * view.s
        radius: width / 2
        x: hx - width / 2
        anchors.verticalCenter: parent.verticalCenter
        color: view.timeline.headInk
        opacity: view.timeline.enabled ? 1 : 0
        Behavior on width { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standardSmall; easing.type: Motion.easeStandard } }
        Behavior on height { enabled: !Flags.reduceMotion; SpringAnimation { spring: Motion.controlSpring; damping: Motion.controlDamping } }
    }
}
