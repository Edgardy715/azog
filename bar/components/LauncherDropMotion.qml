import QtQuick
import "../Singletons"

// Launcher flight: the pill itself gathers into a drop, falls into place and
// opens there; on close it gathers again, rises and becomes the pill once more.
// It only decides the shape (dropMode) and the vertical offset; the
// dimensions are still animated by PillMorphMotion.
Item {
    id: root
    property real s: 1
    property bool open: false
    property bool reduceMotion: false
    // Distance from the resting top edge to the launcher's spot.
    property real landing: 0
    property real dropSize: 38
    property real pillW: 0
    property real pillH: 0
    // The middle media drop is absorbed before the pill hangs down.
    property bool holdAtTop: false

    // If the absorption stalls, the drop waits no more than 700 ms.
    property bool holdExpired: false
    Timer {
        interval: 700
        running: root.open && !root.down && root.holdAtTop && !root.holdExpired
        onTriggered: { root.holdExpired = true; root.sync() }
    }

    property bool down: false
    property real offset: 0
    property real velocity: 0
    readonly property real target: down ? landing : 0
    readonly property bool nearLanding: Math.abs(landing - offset) < 24 * s
    readonly property bool nearTop: offset < 14 * s
    // Going down, the drop leaves already gathered (the middle media drop melts first and the
    // pill must not widen toward it). Going up, it lifts off when the shape is
    // almost gathered, not when PillMorphMotion's spring runs out its tail:
    // waiting for dropSize + 6 left the drop sitting still ~170 ms in the center.
    readonly property bool isDrop: Math.max(pillW, pillH)
        <= (open ? dropSize + 6 * s : dropSize * 1.6)
    readonly property bool moving: Math.abs(target - offset) > 0.3 * s || Math.abs(velocity) > 5 * s
    // Open: drop until it touches its spot. Closed: drop until it is back at the top.
    // Imperative, not a binding: the pill reacts to dropMode and may write `down`
    // in the same stack (sync), and a re-entrant binding got frozen at true
    // (a settled drop that never opened). The last write always wins.
    property bool dropMode: false
    function updateMode() {
        dropMode = !reduceMotion && (open ? !(down && nearLanding) : (down || !nearTop))
    }
    onDownChanged: updateMode()
    onNearLandingChanged: updateMode()
    onNearTopChanged: updateMode()
    Component.onCompleted: updateMode()
    readonly property bool active: dropMode || down || offset > 0.5 * s || moving

    function sync() {
        if (reduceMotion) {
            down = open
            offset = target
            velocity = 0
            return
        }
        if (open && !down && isDrop && (!holdAtTop || holdExpired)) down = true
        else if (!open && down && isDrop) down = false
    }
    onOpenChanged: { if (!open) holdExpired = false; sync(); updateMode() }
    onIsDropChanged: sync()
    onHoldAtTopChanged: sync()
    onReduceMotionChanged: { sync(); updateMode() }
    onLandingChanged: if (reduceMotion) sync()

    // Spring with bounded driving acceleration: starts like a falling drop
    // (constant acceleration) and brakes without limit, overshooting ~2 px as it settles.
    readonly property real omega: 18
    readonly property real zeta: 0.8
    readonly property real maxAccel: (down ? 6500 : 5600) * s
    function step(dt) {
        dt = Math.min(dt / Math.max(0.05, Flags.motionScale), 0.1)
        const n = Math.max(1, Math.ceil(dt * 240))
        const h = dt / n
        let x = offset, v = velocity
        const t = target
        for (let i = 0; i < n; ++i) {
            let a = -omega * omega * (x - t) - 2 * zeta * omega * v
            if (a * v >= 0) a = Math.max(-maxAccel, Math.min(maxAccel, a))
            v += a * h
            x += v * h
        }
        if (Math.abs(x - t) < 0.3 * s && Math.abs(v) < 5 * s) { x = t; v = 0 }
        velocity = v
        offset = x
    }
    FrameAnimation {
        running: root.moving && !root.reduceMotion
        onTriggered: root.step(frameTime)
    }
}
