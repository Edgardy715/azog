import QtQuick

// Notification timing and surface suspension; no queue or rendering ownership.
QtObject {
    id: root
    property bool surfaceOpen: false
    property bool blocked: false
    property bool deferInformational: false
    // False when the notification buds as a droplet: the open surface stays.
    property bool suspendSurface: true
    property int collapseDuration: 0
    property int expandDuration: 0
    property int holdDuration: 0
    property int restoreDuration: 0
    property var activeNotif: null
    property bool notifAnimating: false
    property bool surfaceNotifSuspended: false
    property real surfaceReveal: 1
    signal advanceRequested(var notification)

    // ---- State machine: morph notif Bead ----
    // Cycle: rest -> collapse(circle) -> expand(notif pill) -> hold(1-2s) -> collapse(circle) -> return(rest)
    // The geometry keeps its velocity when the target changes (SmoothedAnimation).
    // The content gate uses morphCloseness: restContent opacity ~closeness to the rest target,
    // notifContent opacity ~closeness to the notif pill target (ONLY visible when close
    // to the final size — the content is never "cut" during the transformation).
    //
    // States: "idle" | "collapse-in" | "circle" | "expand" | "hold" | "collapse-out" | "return"
    property string notifState: "idle"

    property var popup: null
    onPopupChanged: syncPopup()
    onBlockedChanged: {
        if (!blocked) { syncPopup(); return }
        notifHoldIn.stop()
        notifExpandTimer.stop()
        notifHoldTimer.stop()
        notifCollapseOutTimer.stop()
        notifReturnTimer.stop()
        surfaceRestoreTimer.stop()
        activeNotif = null
        notifAnimating = false
        notifState = "idle"
        surfaceNotifSuspended = false
        surfaceReveal = 1
    }
    function syncPopup() {
        if (blocked) return
        // Reading or editing keeps its geometry; critical requests still interrupt.
        if (deferInformational && surfaceOpen && popup && !popup.isCritical && notifState === "idle") return
        if (popup) {
            // If a restore was pending and another notification comes in,
            // we keep the surface out until the whole sequence finishes.
            surfaceRestoreTimer.stop()
            // A new notif arrives (or the current one is reassigned). If we are idle
            // → normal cycle. If we are already showing another → force the exit and
            // promote this one (the pill finishes collapse-out and on returning to idle
            // the popup binding will re-evaluate; if root.advanceRequested() assigns the
            // next one, this same function will enter through the idle branch).
            // Bug #3: the previous branch ignored !popup during collapse-in/expand,
            // leaving the pill stuck at an intermediate size if the notif was closed.
            // Bug #4: the previous branch only acted if popup && idle, so a
            // notif that arrived while another was active sat waiting in the
            // queue with no visual feedback. Now: if popup changes and differs from the
            // active one (or there was none), we promote immediately.
            if (notifState === "idle") {
                root.activeNotif = popup
                root.notifAnimating = true
                root._notifToCircleIn()
            } else if (root.activeNotif !== popup) {
                // swap: finish the current one quickly and promote the new one
                root._notifToCircleOut()
            }
        } else if (!popup && notifState !== "idle") {
            // the notif expired or was closed — queue advance
            if (notifState === "hold" || notifState === "expand" || notifState === "collapse-in")
                root._notifToCircleOut()
            // if already in collapse-out/return, let it finish
        }
    }

    function _notifToCircleIn() {
        if (surfaceOpen && suspendSurface) {
            surfaceReveal = 0
            surfaceNotifSuspended = true
        }
        notifState = "collapse-in"
        // target = circle (continuous morph)
        // let it settle near the circle before expanding
        notifHoldIn.restart()
    }
    property Timer notifHoldInObject: Timer {
        id: notifHoldIn
        interval: root.collapseDuration
        repeat: false
        onTriggered: {
            if (root.notifState === "collapse-in") {
                root.notifState = "expand"
                // target = notif pill (morph from circle -> notif)
                notifExpandTimer.restart()
            }
        }
    }
    property Timer notifExpandTimerObject: Timer {
        id: notifExpandTimer
        interval: root.expandDuration
        repeat: false
        onTriggered: {
            if (root.notifState === "expand") {
                root.notifState = "hold"
                // hold 1-2s
                notifHoldTimer.restart()
            }
        }
    }
    property Timer notifHoldTimerObject: Timer {
        id: notifHoldTimer
        interval: root.holdDuration
        repeat: false
        onTriggered: {
            if (root.notifState === "hold") {
                root._notifToCircleOut()
            }
        }
    }
    function _notifToCircleOut() {
        surfaceRestoreTimer.stop()
        notifState = "collapse-out"
        // target = circle (morph from notif -> circle)
        notifCollapseOutTimer.restart()
    }
    property Timer notifCollapseOutTimerObject: Timer {
        id: notifCollapseOutTimer
        interval: root.collapseDuration
        repeat: false
        onTriggered: {
            if (root.notifState === "collapse-out") {
                root.notifState = "return"
                // target = rest (morph from circle -> rest)
                notifReturnTimer.restart()
            }
        }
    }
    property Timer notifReturnTimerObject: Timer {
        id: notifReturnTimer
        interval: root.expandDuration
        repeat: false
        onTriggered: {
            if (root.notifState === "return") {
                const completed = root.activeNotif
                root.notifState = "idle"
                root.notifAnimating = false
                root.activeNotif = null
                if (root.surfaceOpen) surfaceRestoreTimer.restart()
                // advance the queue — if there are more popups, the next one is assigned
                root.advanceRequested(completed)
                Qt.callLater(root.syncPopup)
            }
        }
    }
    property Timer surfaceRestoreTimerObject: Timer {
        id: surfaceRestoreTimer
        // The target first returns to the resting size and then to the surface.
        // We wait for that second morph to settle before revealing the
        // content to avoid any mixed frame.
        interval: root.restoreDuration
        repeat: false
        onTriggered: {
            if (root.notifAnimating || root.activeNotif || !root.surfaceOpen) return
            root.surfaceReveal = 0
            root.surfaceNotifSuspended = false
            root.surfaceReveal = 1
        }
    }

    onSurfaceOpenChanged: {
        if (blocked) return
        if (!surfaceOpen) {
            surfaceRestoreTimer.stop()
            surfaceNotifSuspended = false
            surfaceReveal = 1
            syncPopup()
        } else if (notifAnimating && suspendSurface) {
            surfaceReveal = 0
            surfaceNotifSuspended = true
        }
    }

}
