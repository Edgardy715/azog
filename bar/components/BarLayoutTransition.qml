import QtQuick
import "../Singletons"

// A shared spring docks the rest row. Surfaces with a different host keep the handoff gate.
Item {
    id: root
    property bool requestedCompact: false
    property bool compact: requestedCompact
    property bool exitReady: false
    property bool settleReady: false
    property bool canDock: false
    property bool animateChanges: true
    property bool docking: false
    readonly property real integration: Math.max(0, Math.min(1, dock.value))
    // The outline gathers as the sides leave and expands as they approach the pill.
    readonly property real outlineIntegration: docking
        ? integration * integration * (2 - integration) : integration
    property int phase: 0
    readonly property bool active: phase !== 0
    property bool initialized: false
    // In a dock the same scene stays mounted, so the gates can advance immediately.
    // Surface handoffs still sample on separate ticks to let their hosts relayout.
    function advanceDock() {
        if (!docking) return
        if (phase === 1 && exitReady && compact !== requestedCompact) {
            compact = requestedCompact
            phase = 2
        }
        if (phase === 2 && settleReady && dock.settled) {
            phase = 0
            docking = false
        }
    }
    function retarget() {
        if (!initialized) return
        if (Flags.reduceMotion || !animateChanges) {
            compact = requestedCompact
            phase = 0
            docking = false
        } else if (requestedCompact === compact) {
            if (phase === 1) {
                phase = dock.settled ? 0 : 2
                if (!phase) docking = false
            }
        } else {
            if (!active) docking = canDock
            phase = 1
        }
        advanceDock()
    }
    onRequestedCompactChanged: retarget()
    onAnimateChangesChanged: retarget()
    onExitReadyChanged: advanceDock()
    onSettleReadyChanged: advanceDock()
    Connections {
        target: Flags
        function onReduceMotionChanged() { root.retarget() }
    }
    Component.onCompleted: {
        compact = requestedCompact
        initialized = true
    }
    SpringValue {
        id: dock
        active: root.docking && root.animateChanges
        target: root.compact ? 1 : 0
        spring: ({ omega: 24, zeta: 0.9, maxDrive: 32 })
        settleDistance: 0.0015
        settleSpeed: 0.04
        maxStep: 1 / 30
        onSettledChanged: if (settled) root.advanceDock()
    }
    Timer {
        interval: 16
        repeat: true
        running: root.active && !root.docking
        onTriggered: {
            if (root.phase === 1 && root.exitReady) {
                root.compact = root.requestedCompact
                root.phase = 2
            } else if (root.phase === 2 && root.settleReady && dock.settled) {
                root.phase = 0
                root.docking = false
            }
        }
    }
}
