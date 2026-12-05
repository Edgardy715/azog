pragma ComponentBehavior: Bound
import QtQuick
import "../Singletons"
import "TimelinePrint.js" as TimelinePrint

// Playback bar of the media panel. Two styles (Settings →
// appearance.mediaTimelineStyle) share this contract:
// - «silhouette»: a single line draws the song's shape; the played
//   part flows and pulses next to the head, the remaining part stays still.
// - «tide»: what remains are dots that turn into bars as the head
//   passes, with a crest ahead and waves backward on each bass hit.
// Both magnify the zone under the pointer like a loupe and show the time.
// The shape comes from TimelinePrint: what already played is drawn with the real energy
// of CAVA and the rest with a stable fingerprint of the title.
// The logical progress (displayedProgress) is always exact; only the visual
// head flows on jumps. Hidden, reduced or without mediaTransitions: everything
// resolves instantly, with no loupe or waves.
Item {
    id: root
    property color musicAccent: Theme.accent
    property real s: 1
    property bool active: false
    property bool playing: false
    property bool dragging: false
    property real progress: 0
    property real position: 0
    property real length: 0
    property string displayTime: ""
    property string style: "silhouette"
    // Song identity (title/artist) for its fingerprint.
    property string trackKey: ""
    // Bass 0..1 from CAVA and whether there is a real signal to record.
    property real energy: 0
    property bool energyValid: false
    property string fontFamily: Theme.fontMedia
    signal seekRequested(real position)
    signal dragStarted(real fraction)
    signal dragMoved(real fraction)
    signal dragCommitted(real fraction)
    signal dragCanceled()
    // For the styles: a physics frame, a bass hit and a released drag.
    signal frame(real dt)
    signal beat(real strength)
    signal released()

    readonly property real boundedProgress: isFinite(progress) ? Math.max(0, Math.min(1, progress)) : 0
    readonly property real displayedProgress: boundedProgress
    readonly property real trackInset: 9 * s
    readonly property real trackWidth: Math.max(1, width - 2 * trackInset)
    readonly property real cursorX: trackInset + trackWidth * displayedProgress
    // Wavelength of the silhouette; the phase goes through it 1.2 times per second.
    readonly property real wavelength: 6.5 * s
    readonly property bool handleShown: input.containsMouse || input.pressed || input.activeFocus
    readonly property bool pointing: input.containsMouse || pointerDown
    readonly property color ink: Qt.hsla(musicAccent.hslHue < 0 ? 0 : musicAccent.hslHue,
        Math.max(0.5, musicAccent.hslSaturation), Theme.dark ? 0.62 : 0.46, 1)
    readonly property color inkLight: Qt.hsla(musicAccent.hslHue < 0 ? 0 : musicAccent.hslHue,
        Math.max(0.45, musicAccent.hslSaturation * 0.9), Theme.dark ? 0.84 : 0.58, 1)
    // Ink of what remains to be played; the lock raises it over colored backgrounds.
    property color restInk: Qt.alpha(Theme.foreground, Theme.dark ? 0.34 : 0.36)
    readonly property color headInk: Theme.dark ? "#fffdf4" : Qt.darker(ink, 1.35)
    readonly property bool motionAllowed: enabled && active && visible && opacity > 0 && Flags.mediaTransitions && !Flags.reduceMotion
    readonly property bool moving: motionAllowed && playing && !dragging
    property real waveAmount: 0
    property real phaseOffset: 0
    property bool pointerDown: false
    // The focus ring only appears when arriving by keyboard, not after a click.
    property bool focusFromPointer: false

    // Visual head: flows toward cursorX with a spring (firm while dragging).
    property real headX: cursorX
    property real headV: 0
    // Loupe: amount 0..1 and center in item px.
    property real lens: 0
    property real lensV: 0
    property real lensX: cursorX
    property real lensXV: 0
    // Smoothed energy (fast attack, slow decay) for the pulse.
    property real pulse: 0
    property real lastEnergy: 0
    property real flowTime: 0
    property real lastKick: -1
    property int printRevision: 0
    property int printEpoch: 0
    readonly property real lensTarget: pointing && motionAllowed ? 1 : 0
    readonly property real lensFocus: pointerDown ? headX : Math.max(trackInset, Math.min(trackInset + trackWidth, input.mouseX))
    property bool visualBusy: false
    readonly property bool settled: Math.abs(headX - cursorX) < 0.05 && Math.abs(headV) < 2
        && Math.abs(lens - lensTarget) < 0.002 && Math.abs(lensV) < 0.01 && pulse < 0.003 && !visualBusy

    implicitHeight: 32 * s
    enabled: length > 0
    opacity: enabled ? 1 : 0.45

    function fractionAt(x) { return Math.max(0, Math.min(1, (x - trackInset) / trackWidth)) }
    function formatTime(seconds) {
        const t = Math.max(0, Math.round(seconds))
        const h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60, sec = t % 60
        const ss = (sec < 10 ? "0" : "") + sec
        return h > 0 ? h + ":" + (m < 10 ? "0" : "") + m + ":" + ss : m + ":" + ss
    }
    // Horizontal shift of the loupe in x (px). Monotonic: never crosses points.
    function lensShift(x) {
        const d = (x - lensX) / (46 * s)
        return lens * 16 * s * d * Math.exp(-0.9 * d * d)
    }
    // Gain of the loupe in x: 0 far away, 1 at the center.
    function lensGain(x) {
        const d = (x - lensX) / (40 * s)
        return lens * Math.exp(-d * d)
    }
    function printValues(n) { printRevision; printEpoch; return TimelinePrint.values(trackKey, n) }
    function cancelPointer() {
        if (!pointerDown && !dragging) return
        pointerDown = false
        if (dragging) dragCanceled()
    }
    function syncWave() {
        waveTransition.stop()
        if (!motionAllowed) { waveAmount = 0; return }
        const target = moving ? 1 : 0
        if (waveAmount === target) return
        waveTransition.from = waveAmount
        waveTransition.to = target
        waveTransition.start()
    }
    function settle() {
        headX = cursorX; headV = 0
        lens = 0; lensV = 0; lensX = cursorX; lensXV = 0
        pulse = 0
    }

    onDraggingChanged: if (!dragging && pointerDown) pointerDown = false
    onLengthChanged: cancelPointer()
    onActiveChanged: if (!active) cancelPointer()
    onVisibleChanged: if (!visible) cancelPointer()
    onEnabledChanged: if (!enabled) cancelPointer()
    onMotionAllowedChanged: { syncWave(); if (!motionAllowed) settle() }
    onMovingChanged: syncWave()
    onCursorXChanged: if (!motionAllowed) { headX = cursorX; headV = 0 }
    onTrackKeyChanged: printEpoch++
    Component.onCompleted: { syncWave(); settle() }
    NumberAnimation {
        id: waveTransition
        target: root; property: "waveAmount"
        duration: 400 * Motion.mult
        easing.type: Motion.easeStandard
    }
    AmbientSubscription {
        id: waveClock
        objectName: "swiftTimelineClock"
        running: root.moving
        onTriggered: dt => root.phaseOffset = (root.phaseOffset
            + root.wavelength * 1.2 * dt) % root.wavelength
    }
    FrameAnimation {
        id: flow
        objectName: "swiftTimelineFlow"
        running: root.motionAllowed && (root.moving || root.pointing || !root.settled)
        onTriggered: {
            const dt = Math.min(0.033, frameTime)
            root.flowTime += dt
            const scrub = root.pointerDown || root.dragging
            const n = 3, h = dt / n
            const k = scrub ? 1600 : 520, c = 2 * Math.sqrt(k) * (scrub ? 0.85 : 0.8)
            for (let i = 0; i < n; i++) {
                root.headV += (-k * (root.headX - root.cursorX) - c * root.headV) * h
                root.headX += root.headV * h
                root.lensV += (-220 * (root.lens - root.lensTarget) - 22.2 * root.lensV) * h
                root.lens += root.lensV * h
                root.lensXV += (-500 * (root.lensX - root.lensFocus) - 40.2 * root.lensXV) * h
                root.lensX += root.lensXV * h
            }
            const lo = root.trackInset, hi = root.trackInset + root.trackWidth
            if (root.headX < lo || root.headX > hi) { root.headX = Math.max(lo, Math.min(hi, root.headX)); root.headV = 0 }
            if (root.lens < 0.002 && root.lensTarget === 0) { root.lens = 0; root.lensV = 0; root.lensX = root.lensFocus; root.lensXV = 0 }
            if (!scrub && Math.abs(root.headX - root.cursorX) < 0.05 && Math.abs(root.headV) < 2) { root.headX = root.cursorX; root.headV = 0 }
            const e = root.moving && root.energyValid ? Math.max(0, Math.min(1, root.energy)) : 0
            root.pulse += (e - root.pulse) * (1 - Math.exp(-(e > root.pulse ? 40 : 7) * dt))
            if (root.pulse < 0.003 && e === 0) root.pulse = 0
            if (root.moving && e - root.lastEnergy > 0.1 && e > 0.3 && root.flowTime - root.lastKick > 0.22) {
                root.lastKick = root.flowTime
                root.beat(e)
            }
            root.lastEnergy = e
            if (root.moving && root.energyValid && root.trackKey) {
                TimelinePrint.record(root.trackKey, root.displayedProgress, root.energy)
                const r = TimelinePrint.revision(root.trackKey)
                if (r !== root.printRevision) root.printRevision = r
            }
            root.frame(dt)
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 8 * root.s
        color: "transparent"
        border.width: input.activeFocus && !root.focusFromPointer ? Theme.borderHairline : 0
        border.color: Theme.accent
    }
    // Public geometry: unplayed tail and played stretch (tests and accessibility).
    Item {
        objectName: "swiftTimelineTail"
        x: root.trackInset
        width: root.trackWidth
        height: parent.height
    }
    Item {
        objectName: "swiftTimelinePlayed"
        x: root.trackInset
        width: Math.max(0, root.headX - x)
        height: parent.height
    }
    Loader {
        id: visual
        objectName: "swiftTimelineVisual"
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 56 * root.s
        sourceComponent: root.style === "tide" ? tideStyle : silhouetteStyle
    }
    Component { id: silhouetteStyle; TimelineSilhouette { timeline: root } }
    Component { id: tideStyle; TimelineTide { timeline: root } }
    Binding { target: root; property: "visualBusy"; value: visual.item ? visual.item.busy : false }

    // Time bubble over the pointer when pointing or dragging.
    Rectangle {
        id: tip
        objectName: "swiftTimelineTip"
        readonly property bool shown: root.enabled && root.pointing
        readonly property real fraction: root.pointerDown ? root.displayedProgress : root.fractionAt(input.mouseX)
        readonly property real lift: visual.item ? visual.item.extent : 12 * root.s
        width: tipLabel.implicitWidth + 14 * root.s
        height: 20 * root.s
        radius: height / 2
        x: Math.max(0, Math.min(root.width - width, root.trackInset + root.trackWidth * fraction - width / 2))
        y: root.height / 2 - lift - height - 4 * root.s + (shown ? 0 : 4 * root.s)
        color: Theme.dark ? Qt.rgba(0.07, 0.07, 0.08, 0.88) : Qt.rgba(1, 1, 1, 0.94)
        border.width: Theme.borderHairline
        border.color: Qt.alpha(Theme.foreground, 0.1)
        opacity: shown ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standardSmall; easing.type: Motion.easeStandard } }
        Behavior on y { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standardSmall; easing.type: Motion.easeStandard } }
        Text {
            id: tipLabel
            anchors.centerIn: parent
            text: root.formatTime(tip.fraction * root.length)
            font.family: root.fontFamily
            font.pixelSize: 11.5 * root.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
            color: Theme.foreground
        }
    }
    MouseArea {
        id: input
        objectName: "mediaSeek"
        anchors.fill: parent
        anchors.topMargin: -6 * root.s
        anchors.bottomMargin: -6 * root.s
        enabled: root.enabled
        hoverEnabled: true
        activeFocusOnTab: true
        preventStealing: true
        Accessible.role: Accessible.Slider
        Accessible.name: I18n.tr("Posición de reproducción")
        Accessible.description: root.displayTime
        Accessible.onIncreaseAction: root.seekRequested(Math.min(root.length, root.position + 5))
        Accessible.onDecreaseAction: root.seekRequested(Math.max(0, root.position - 5))
        Keys.onLeftPressed: root.seekRequested(Math.max(0, root.position - 5))
        Keys.onRightPressed: root.seekRequested(Math.min(root.length, root.position + 5))
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Home) root.seekRequested(0)
            else if (event.key === Qt.Key_End) root.seekRequested(root.length)
            else return
            event.accepted = true
        }
        cursorShape: Qt.PointingHandCursor
        onActiveFocusChanged: if (!activeFocus) root.focusFromPointer = false
        onPressed: mouse => {
            root.focusFromPointer = true
            forceActiveFocus()
            root.pointerDown = true
            root.dragStarted(root.fractionAt(mouse.x))
        }
        onPositionChanged: mouse => {
            if (root.pointerDown) root.dragMoved(root.fractionAt(mouse.x))
        }
        onReleased: mouse => {
            if (!root.pointerDown) return
            root.pointerDown = false
            root.dragCommitted(root.fractionAt(mouse.x))
            if (root.motionAllowed) root.released()
        }
        onCanceled: root.cancelPointer()
    }
}
