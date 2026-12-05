import QtQuick
import "../Singletons"

// One owner for retargetable dimensions, content exposure and notification breath.
Item {
    id: root
    property real s: 1
    property real targetW: 0
    property real targetH: 0
    property real targetRadius: 0
    property real restW: 0
    property real coreH: 38
    property bool surfaceOpen: false
    property string surfaceName: ""
    property bool workspaceAnimating: false
    property bool notifAnimating: false
    property bool notifHolding: false
    property bool reduceMotion: false
    property bool layoutDocking: false
    property int morphDuration: 0
    property int notifCollapseDuration: 0
    readonly property int duration: notifAnimating ? notifCollapseDuration : morphDuration

    // ---- geometry: physical spring for surfaces; SmoothedAnimation for the rest ----
    // Opening, changing and closing surfaces integrate a retargetable spring that keeps
    // velocity (Motion.surfaceSpring). Notifications, the workspace notice and
    // reduced motion keep their previous path (Behavior + SmoothedAnimation).
    property var spring: Motion.surfaceSpring
    readonly property real clampedW: Math.min(targetW, 2000 * s)
    readonly property real clampedH: Math.min(targetH, 2000 * s)
    property real springW: clampedW
    property real springH: clampedH
    property real velW: 0
    property real velH: 0
    property bool integrating: false
    property bool grabbed: false
    property bool gestureSpring: false
    property real grabW: 0
    property real grabH: 0
    property real grabRadius: 0
    property real grabProgress: 0
    property bool handoffPending: false
    property bool pullRevealing: false
    onIntegratingChanged: if (!integrating && !grabbed) { pullRevealing = false; gestureSpring = false }
    function grab() {
        if (grabbed) return
        const w = width, h = height, r = radius
        springW = w; springH = h
        grabW = w; grabH = h; grabRadius = r
        grabProgress = surfaceGrowth
        grabbed = true
        integrating = false
        handoffPending = false
    }
    function release(vw, vh, gesture) {
        springW = grabW; springH = grabH
        velW = reduceMotion ? 0 : vw
        velH = reduceMotion ? 0 : vh
        pullRevealing = gesture !== false
        handoffPending = gesture !== false && !reduceMotion
        grabbed = false
        integrating = !reduceMotion && (springW !== clampedW || springH !== clampedH || velW !== 0 || velH !== 0)
        if (reduceMotion) { springW = clampedW; springH = clampedH }
        if (!integrating) { handoffPending = false; pullRevealing = false; gestureSpring = false }
    }
    // Latched direction of the last retarget (sign of the travel); closeness uses it
    // so as not to penalize overshoot.
    property int dirW: 1
    property int dirH: 1
    property real spanW: 1
    property real spanH: 1
    property var paramsW: spring.open.w
    property var paramsH: spring.open.h
    // The type (open/resize/close) is decided on the first step after the retarget, when
    // the targets and the surface state have all been evaluated.
    property bool kindDirtyW: false
    property bool kindDirtyH: false
    property string kindW: "open"
    property string kindH: "open"
    property real latchedW: clampedW
    property real latchedH: clampedH
    // Height decides whether the spring is in charge: the workspace notice only changes the width.
    readonly property bool springOn: !reduceMotion && (!notifAnimating || gestureSpring)
        && (surfaceOpen || integrating || !layoutDocking && (targetH > coreH + 1 || springH > coreH + 1))
    // Settings → Motion changes it to try out a speed without saving it.
    property real timeScale: Math.max(0.05, Flags.motionScale)

    width: grabbed ? grabW : springOn ? springW : clampedW
    height: grabbed ? grabH : springOn ? springH : clampedH
    property real radius: grabbed ? grabRadius : targetRadius
    Behavior on width {
        enabled: !root.grabbed && !root.reduceMotion && !root.springOn && !root.layoutDocking
            && (!root.workspaceAnimating || root.surfaceOpen || root.notifAnimating)
        SmoothedAnimation { duration: root.duration; velocity: -1 }
    }
    Behavior on height {
        enabled: !root.grabbed && !root.reduceMotion && !root.springOn && !root.layoutDocking
        SmoothedAnimation { duration: root.duration; velocity: -1 }
    }
    Behavior on radius {
        enabled: !root.grabbed && !root.reduceMotion && (!root.layoutDocking || root.surfaceOpen || root.integrating)
        SmoothedAnimation { duration: root.duration; velocity: -1 }
    }
    // Outside the spring, the spring follows the real value to take over without a jump.
    onWidthChanged: if (!springOn && !grabbed && (reduceMotion || notifAnimating || !surfaceOpen && clampedH <= coreH + 1)) { springW = width; velW = 0 }
    onHeightChanged: if (!springOn && !grabbed && (reduceMotion || notifAnimating || !surfaceOpen && clampedH <= coreH + 1)) { springH = height; velH = 0 }

    function atRest(w, h) { return Math.abs(w - restW) < 1 && Math.abs(h - coreH) < 1 }
    function kindFor() {
        if (atRest(targetW, targetH)) return "close"
        if (surfaceOpen && contentHeld) return "resize"
        return "open"
    }
    // Sets start/direction/parameters of the segment; current position and velocity are kept.
    function retarget() {
        var changed = false
        if (clampedW !== latchedW) {
            latchedW = clampedW
            var dw = clampedW - width
            dirW = dw >= 0 ? 1 : -1
            spanW = Math.max(Math.abs(dw), 8 * s)
            kindDirtyW = true
            changed = true
        }
        if (clampedH !== latchedH) {
            latchedH = clampedH
            var dh = clampedH - height
            dirH = dh >= 0 ? 1 : -1
            spanH = Math.max(Math.abs(dh), 8 * s)
            kindDirtyH = true
            changed = true
        }
        if (changed && springOn && !grabbed && !integrating) integrating = true
    }
    function accel(x, v, target, p, dir, span) {
        var e = x - target
        var band = Math.max(p.band * span, s)
        var b = Math.max(0, Math.min(1, e * dir / band))
        var k = b * b * (3 - 2 * b)
        var w = p.omega + (p.omegaFar - p.omega) * k
        var z = p.zeta + (p.zetaFar - p.zeta) * k
        return -w * w * e - 2 * z * w * v
    }
    // Recovers late frames with stable substeps. Two seconds of spring
    // time are enough to settle the current profiles and bound a long suspension.
    function step(dt) {
        if (grabbed || !isFinite(dt) || dt <= 0) return
        // The first published frame continues the measured trajectory. Subsequent
        // frames use the unchanged surface spring and its normal integration.
        if (handoffPending) {
            handoffPending = false
            springW += velW * Math.min(dt, 2)
            springH += velH * Math.min(dt, 2)
            return
        }
        dt = Math.min(dt / timeScale, 2)
        if (kindDirtyW) { kindW = kindFor(); paramsW = spring[kindW].w; kindDirtyW = false }
        if (kindDirtyH) { kindH = kindFor(); paramsH = spring[kindH].h; kindDirtyH = false }
        var n = Math.max(1, Math.ceil(dt * 240))
        var h = dt / n
        var tw = clampedW, th = clampedH
        var x = springW, y = springH, vx = velW, vy = velH
        for (var i = 0; i < n; ++i) {
            vx += accel(x, vx, tw, paramsW, dirW, spanW) * h
            x += vx * h
            vy += accel(y, vy, th, paramsH, dirH, spanH) * h
            y += vy * h
        }
        var d = Motion.surfaceSettleDistance * s, sp = Motion.surfaceSettleSpeed * s
        if (Math.abs(x - tw) < d && Math.abs(vx) < sp) { x = tw; vx = 0 }
        if (Math.abs(y - th) < d && Math.abs(vy) < sp) { y = th; vy = 0 }
        // Publishes only the frame's state, not every integrator substep.
        velW = vx; velH = vy; springW = x; springH = y
        if (springW === tw && springH === th) integrating = false
    }
    // Tests advance the spring by hand with step(dt) to be deterministic.
    property bool manualStep: false
    FrameAnimation {
        running: root.integrating && !root.grabbed && root.springOn && !root.manualStep
        onTriggered: root.step(frameTime)
    }
    onClampedWChanged: retarget()
    onClampedHChanged: retarget()
    onSpringOnChanged: if (springOn && !grabbed) {
        retarget()
        if (springW !== clampedW || springH !== clampedH) integrating = true
    }
    // Once at rest the spring no longer drives; if the handoff is lost, it never stays halfway.
    onReduceMotionChanged: if (reduceMotion) { integrating = false; springW = clampedW; springH = clampedH; velW = 0; velH = 0 }

    // Overshooting the target counts as arrived: the resting content must not fade
    // from a recoil of less than ~1 % of the spring.
    readonly property real closeness: {
        var dw = Math.max(0.0001, targetW)
        var dh = Math.max(0.0001, targetH)
        var ew = (width - targetW) * dirW > 0 ? 0 : Math.abs(width - targetW)
        var eh = (height - targetH) * dirH > 0 ? 0 : Math.abs(height - targetH)
        var d = Math.max(ew / dw, eh / dh)
        return Math.max(0, 1 - d)
    }
    // Return of the resting content: measures the error against the spring's travel, not
    // against the target size (a 42 px height left the clock out until the last
    // pixels of the bounce, ~170 ms of empty pill). Enters in the last 28 % of the travel.
    readonly property real restReturn: {
        if (!springOn) return Math.pow(closeness, 1.2)
        var ew = (width - targetW) * dirW > 0 ? 0 : Math.abs(width - targetW)
        var eh = (height - targetH) * dirH > 0 ? 0 : Math.abs(height - targetH)
        var d = Math.max(ew / Math.max(spanW, 1), eh / Math.max(spanH, 1))
        return Math.max(0, Math.min(1, (1 - d - 0.72) / 0.28))
    }
    property real lastSurfaceW: 0
    property real lastSurfaceH: 0
    onTargetWChanged: {
        if (surfaceOpen) lastSurfaceW = targetW
        releaseHoldAtRest()
    }
    onTargetHChanged: {
        if (surfaceOpen) lastSurfaceH = targetH
        releaseHoldAtRest()
    }
    // Return with the surface still open (phase 2 of the launcher close): a
    // reopening in that window must expose the content again by
    // growth, not opaque inside the resting pill.
    function releaseHoldAtRest() {
        if (contentHeld && Math.abs(targetW - restW) < 1 && Math.abs(targetH - coreH) < 1)
            contentHeld = false
    }
    readonly property real surfaceGrowth: Math.max(0, Math.min(1, Math.min(
        Math.abs(lastSurfaceW - restW) < 1 ? 1 : (width - restW) / (lastSurfaceW - restW),
        Math.abs(lastSurfaceH - coreH) < 1 ? 1 : (height - coreH) / (lastSurfaceH - coreH))))
    // Opening reveals between 12 % and 40 % of the growth (Motion.openContent*); closing (target = rest) withdraws
    // the content earlier, between 90 % and 60 %, so it doesn't cross the shrinking pill.
    readonly property bool closingToRest: !notifAnimating && atRest(targetW, targetH)
    readonly property real growthProgress: closingToRest
        ? Math.max(0, Math.min(1, (surfaceGrowth - Motion.closeContentFull)
                                  / (Motion.closeContentStart - Motion.closeContentFull)))
        : Math.max(0, Math.min(1, (surfaceGrowth - Motion.openContentStart) / Motion.openContentSpan))
    // Once revealed, the content doesn't hide again just because the same
    // surface changes size (e.g. launcher results while typing):
    // surfaceGrowth is measured against the new target and dropped to almost 0, turning off
    // the search field for ~200 ms. Closing, changing surface or a
    // notification go back to exposure by growth.
    property bool contentHeld: false
    readonly property real contentProgress: grabbed ? grabProgress : pullRevealing ? surfaceGrowth : contentHeld ? 1 : growthProgress
    function holdContentIfRevealed() {
        if (!grabbed && surfaceOpen && !notifAnimating && growthProgress >= 0.999) contentHeld = true
    }
    onGrowthProgressChanged: holdContentIfRevealed()
    // Opening may be evaluated after the new target (same origin in the binding):
    // without this the growth measure ends up against 0 and the content doesn't show up.
    onSurfaceOpenChanged: {
        if (!surfaceOpen) { contentHeld = false; return }
        if (!atRest(targetW, targetH)) { lastSurfaceW = targetW; lastSurfaceH = targetH }
    }
    // After evaluating the new targets: a change whose growth is already
    // complete emits no progress change and would be left without retention.
    onSurfaceNameChanged: {
        contentHeld = false
        Qt.callLater(holdContentIfRevealed)
    }
    onNotifAnimatingChanged: if (notifAnimating) contentHeld = false
        else Qt.callLater(holdContentIfRevealed)

    property real breath: 0
    SequentialAnimation on breath {
        running: !root.reduceMotion && root.notifHolding
        loops: Animation.Infinite
        NumberAnimation { from: 0; to: 1; duration: 1400; easing.type: Motion.easeBreathe }
        NumberAnimation { from: 1; to: 0; duration: 1400; easing.type: Motion.easeBreathe }
    }
    // Continuous enter/exit of the hold: without it the border showed up at 0.20,
    // vanished from ~0.38 and the radius jumped 2*s when collapse-out started.
    property real holdLevel: notifHolding ? 1 : 0
    Behavior on holdLevel {
        enabled: !root.reduceMotion
        NumberAnimation { duration: root.notifCollapseDuration; easing.type: Motion.easeBreathe }
    }
    readonly property real breathLevel: breath * holdLevel
    readonly property real breathRadius: breathLevel * 2 * s
    readonly property real breathGlow: holdLevel * (0.12 + breath * 0.18)
}
