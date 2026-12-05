import QtQuick
import "../Singletons"

// Tidemark scalar spring: each change of `target` starts from the current
// position and velocity. No timers: the FrameAnimation only runs while it integrates.
// Hidden (`active` false) or with reduceMotion it resolves to the target without animating.
Item {
    id: root
    visible: false
    property real target: 0
    property real value: 0
    property real velocity: 0
    // Spring token (omega rad/s, zeta and optional maxDrive impulse limit).
    property var spring: Motion.strokeSpring.level
    property bool active: true
    // Tests advance the spring by hand with step(dt) to be deterministic.
    property bool manualStep: false
    readonly property bool settled: !integrating
    property bool integrating: false
    // Position where the spring settles: |x - target| and |v| below these thresholds.
    property real settleDistance: 0.0005
    property real settleSpeed: 0.01
    // Maximum step per frame (spring s). 2 recovers late frames; an opening that must not
    // jump on the first frame (window mapping) lowers it to ~1/30: the late frame brakes, it doesn't jump.
    property real maxStep: 2
    // Banded spring (Motion.surfaceSpring): if `spring` carries omegaFar/zetaFar/band, past the
    // target (band * travel, in the direction of the last retarget) it stiffens and damps, so
    // that it overshoots ~3 % like PillMorphMotion.accel. Without those fields the spring is the usual linear one.
    readonly property bool _banded: spring.omegaFar !== undefined && spring.band !== undefined
    property real _dir: 1
    property real _span: 1

    function snap(v) {
        value = v === undefined ? target : v
        velocity = 0
        integrating = false
    }
    // Instant push (volume cone, padlock click).
    function kick(v) {
        if (!active || Flags.reduceMotion) return
        velocity += v
        integrating = true
    }
    function retarget() {
        if (!active || Flags.reduceMotion) { snap(target); return }
        if (value !== target) { _dir = target > value ? 1 : -1; _span = Math.abs(target - value) }
        if (value !== target || velocity !== 0) integrating = true
    }
    // Stable substeps at 240 Hz; a late frame doesn't launch the spring.
    function step(dt) {
        if (!isFinite(dt) || dt <= 0) return
        dt = Math.min(dt / Math.max(0.1, Flags.motionScale), maxStep)
        const sp = spring, banded = _banded, maxDrive = sp.maxDrive
        let w = sp.omega, z = sp.zeta
        const n = Math.max(1, Math.ceil(dt * 240)), h = dt / n
        const band = banded ? Math.max(sp.band * _span, 1e-9) : 1
        let x = value, v = velocity
        for (let i = 0; i < n; ++i) {
            const e = x - target
            if (banded) {
                const b = Math.max(0, Math.min(1, e * _dir / band)), k = b * b * (3 - 2 * b)
                w = sp.omega + (sp.omegaFar - sp.omega) * k
                z = sp.zeta + (sp.zetaFar - sp.zeta) * k
            }
            let a = -w * w * e - 2 * z * w * v
            if (maxDrive !== undefined && a * v >= 0)
                a = Math.max(-maxDrive, Math.min(maxDrive, a))
            v += a * h
            x += v * h
        }
        if (Math.abs(x - target) < settleDistance && Math.abs(v) < settleSpeed) { x = target; v = 0 }
        velocity = v
        value = x
        if (x === target) integrating = false
    }
    onTargetChanged: retarget()
    onActiveChanged: if (!active) snap(target)
    Connections {
        target: Flags
        function onReduceMotionChanged() { if (Flags.reduceMotion) root.snap(root.target) }
    }
    FrameAnimation {
        running: root.integrating && root.active && !root.manualStep
        onTriggered: root.step(frameTime)
    }
}
