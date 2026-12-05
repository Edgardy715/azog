pragma ComponentBehavior: Bound
import QtQuick
import "../Singletons"

// SwiftMediaTimeline «Tide» style: what's left to play is dots that
// turn into bars as the head passes; a crest runs ahead and each bass
// hit sends a wave backwards. The magnifier opens and enlarges the bars under
// the pointer like the Dock. Paused, the bars settle. Pure presentation:
// state and input live in `timeline`.
Item {
    id: view
    required property Item timeline
    readonly property real s: timeline.s
    readonly property real barWidth: 3 * s
    readonly property real gap: 3.4 * s
    readonly property int count: Math.max(1, Math.floor((timeline.trackWidth + gap) / (barWidth + gap)))
    readonly property real originX: timeline.trackInset + (timeline.trackWidth - (count * (barWidth + gap) - gap)) / 2
    readonly property real extent: 22 * s
    property bool busy: false
    property var base: timeline.printValues(count)
    // Per-bar heights and velocities (px), and live waves {x, t0, amp, both}.
    property var heights: []
    property var speeds: []
    property var waves: []
    property real dim: timeline.playing ? 0 : 1
    property real dimV: 0
    property real clock: 0
    property int tick: 0

    function barX(i) { return originX + i * (barWidth + gap) }
    function target(i) {
        const t = timeline, x = barX(i) + barWidth / 2, hx = t.headX
        const played = x < hx
        const v = base[i] || 0.14
        const crest = Math.exp(-Math.pow((x - (hx + 4 * s)) / (9 * s), 2))
        let h = played ? v * 20 * s * (1 - 0.55 * dim) : (3 + 3 * v) * s
        h += (3 + t.waveAmount * (6 + 5 * t.pulse)) * s * crest
        for (const w of waves) {
            const age = clock - w.t0, d = 260 * s * age
            let near = x < w.x ? Math.exp(-Math.pow((x - (w.x - d)) / (10 * s), 2)) : 0
            if (w.both && x >= w.x) near = Math.exp(-Math.pow((x - (w.x + d)) / (10 * s), 2))
            h += w.amp * s * Math.exp(-2.4 * age) * near
        }
        const g = t.lens * Math.exp(-Math.pow((x - t.lensX) / (30 * s), 2))
        return Math.max(3 * s, h * (1 + 0.55 * g) + (played ? 0 : 6 * s * g))
    }
    // No motion: each bar goes straight to its height.
    function snap() {
        const h = [], v = []
        waves = []
        dim = timeline.playing ? 0 : 1; dimV = 0
        for (let i = 0; i < count; i++) { h.push(target(i)); v.push(0) }
        heights = h; speeds = v; busy = false; tick++
    }
    function step(dt) {
        clock += dt
        const n = 2, sub = dt / n
        const dimTarget = timeline.playing ? 0 : 1
        for (let k = 0; k < n; k++) { dimV += (-90 * (dim - dimTarget) - 17 * dimV) * sub; dim += dimV * sub }
        if (waves.length && clock - waves[0].t0 > 1.2) waves = waves.filter(w => clock - w.t0 <= 1.2)
        const h = heights, v = speeds
        let moving = Math.abs(dim - dimTarget) > 0.002 || waves.length > 0
        for (let i = 0; i < count; i++) {
            if (h[i] === undefined) { h[i] = target(i); v[i] = 0 }
            const goal = target(i)
            for (let k = 0; k < n; k++) { v[i] += (-230 * (h[i] - goal) - 9.7 * v[i]) * sub; h[i] += v[i] * sub }
            if (Math.abs(h[i] - goal) > 0.05 || Math.abs(v[i]) > 0.5) moving = true
        }
        busy = moving
        tick++
    }

    onCountChanged: snap()
    onBaseChanged: if (!timeline.motionAllowed) snap()
    Component.onCompleted: snap()
    Connections {
        target: view.timeline
        function onFrame(dt) { view.step(dt) }
        function onBeat(strength) { view.waves = view.waves.concat([{ x: view.timeline.headX, t0: view.clock, amp: 4, both: false }]) }
        function onReleased() { view.waves = view.waves.concat([{ x: view.timeline.headX, t0: view.clock, amp: 9, both: true }]) }
        function onMotionAllowedChanged() { if (!view.timeline.motionAllowed) view.snap() }
        function onCursorXChanged() { if (!view.timeline.motionAllowed) view.snap() }
        function onPlayingChanged() { if (!view.timeline.motionAllowed) view.snap() }
        function onPrintEpochChanged() {
            view.base = view.timeline.printValues(view.count)
            // The new song enters as a wave from left to right.
            if (view.timeline.motionAllowed)
                for (let i = 0; i < view.count; i++) view.speeds[i] = (view.speeds[i] || 0) - 160 * view.s * Math.max(0, 1 - i / view.count)
        }
        function onPrintRevisionChanged() { view.base = view.timeline.printValues(view.count) }
    }

    Repeater {
        objectName: "swiftTimelineBars"
        model: view.count
        Rectangle {
            required property int index
            readonly property real cx: view.barX(index) + view.barWidth / 2
            readonly property real g: view.timeline.lens * Math.exp(-Math.pow((cx - view.timeline.lensX) / (30 * view.s), 2))
            // The magnifier pushes neighbouring bars aside (same displacement as the silhouette);
            // at the ends it yields so bars don't leave the track.
            readonly property real edge: Math.max(0, Math.min(1, (cx - view.timeline.trackInset) / (24 * view.s),
                (view.timeline.trackInset + view.timeline.trackWidth - cx) / (24 * view.s)))
            readonly property real spread: { view.timeline.lens; view.timeline.lensX; return 1.6 * edge * view.timeline.lensShift(cx) }
            readonly property bool played: cx < view.timeline.headX
            width: view.barWidth * (1 + 0.35 * g)
            height: { view.tick; return Math.max(3 * view.s, view.heights[index] || 0) }
            radius: width / 2
            x: cx + spread - width / 2
            y: (view.height - height) / 2
            color: played ? Qt.tint(view.timeline.inkLight, Qt.alpha(view.timeline.ink, Math.min(1, cx / Math.max(1, view.width))))
                : view.timeline.restInk
        }
    }
}
