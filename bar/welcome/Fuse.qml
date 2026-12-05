import QtQuick

// Two beads of mercury that meet and fuse into the Azog mark.
// Timeline (ms after play): the sphere settles (120-820), a drop condenses
// beside it (420-940) and is drawn in (600-1200). Surface tension builds while
// it arrives, a thread joins the two and widens into the neck (1020-1740),
// the drop wobbles once, and the outline morphs into the exact v2 mark
// (1500-2120). Every property is continuous in value and speed: each stage
// starts from rest or hands over its velocity, so nothing snaps.
ShaderEffect {
    id: root
    property color color: Tok.paper
    property size size: Qt.size(width, height)
    property real gap: 2.35    // centre distance, in units of R
    property real squash: 0
    property real grow: 0
    property real bead: 0      // sphere entrance, 0..1 (drives scale and opacity)
    property real pre: 0       // surface tension before contact, 0..1
    property real neck: 0      // neck width, 0..1 of the final mark
    property real morph: 0     // 0 = metaball, 1 = exact mark outline
    readonly property real k: neck > 0 ? kForNeck(neck) : kTable[0] * pre
    property var markSdf: sdf
    signal settled()
    fragmentShader: "fuse.frag.qsb"
    blending: true
    scale: 0.82 + 0.18 * bead
    // smoothstep, so the fade lands with zero speed instead of stopping at a corner
    // the floor keeps the item in the scene graph from the first frame, so the
    // shader pipeline and the SDF texture are ready before the entrance starts
    opacity: { const x = Math.max(0, Math.min(1, bead * 1.4)); return Math.max(0.004, x * x * (3 - 2 * x)) }

    // Signed distance field of the v2 mark (assets/brand/logo outline),
    // generated offline: 512 px over 256 path units, +-16 units in 8 bits.
    Image { id: sdf; source: "mark-sdf.png"; visible: false; smooth: true; mipmap: false }

    // Smoothing that gives each neck width, sampled offline from the same
    // field (gap 1.46 R, drop 0.42 R). The neck opens at k ≈ 0.078 and then
    // widens like sqrt(k), so animating k directly makes it pop. Animating the
    // width and looking k up keeps it continuous.
    readonly property var kTable: [0.0784, 0.0812, 0.0826, 0.0839, 0.0857, 0.0889, 0.0927, 0.0972,
        0.1024, 0.1083, 0.1150, 0.1224, 0.1303, 0.1389, 0.1482, 0.1583, 0.1690, 0.1802, 0.1923,
        0.2049, 0.2181, 0.2320, 0.2465, 0.2617, 0.2775, 0.2939, 0.3109, 0.3286, 0.3468, 0.3658,
        0.3853, 0.4055, 0.4263, 0.4479, 0.4701, 0.4929, 0.5166, 0.5410, 0.5663, 0.5926, 0.6200]
    function kForNeck(n) {
        const x = Math.max(0, Math.min(1, n)) * (kTable.length - 1)
        const i = Math.min(kTable.length - 2, Math.floor(x))
        return kTable[i] + (kTable[i + 1] - kTable[i]) * (x - i)
    }

    function play() { fuseAnim.restart() }

    SequentialAnimation {
        id: fuseAnim
        ScriptAction { script: { root.gap = 2.35; root.squash = 0; root.grow = 0; root.bead = 0; root.pre = 0; root.neck = 0; root.morph = 0 } }
        PauseAnimation { duration: Tok.d(120) }
        ParallelAnimation {
            NumberAnimation { target: root; property: "bead"; to: 1; duration: Tok.d(700); easing.type: Easing.OutBack; easing.overshoot: 1.4 }
            SequentialAnimation {
                PauseAnimation { duration: Tok.d(300) }
                NumberAnimation { target: root; property: "grow"; to: 1; duration: Tok.d(520); easing.type: Easing.OutBack; easing.overshoot: 1.6 }
            }
            SequentialAnimation {
                PauseAnimation { duration: Tok.d(480) }
                ParallelAnimation {
                    // drawn in, gathering speed; it presses slightly into the sphere and
                    // eases back (the curve overshoots), so it never stops dead at contact
                    NumberAnimation { target: root; property: "gap"; to: 1.46; duration: Tok.d(680); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.55, 0, 0.35, 1.12, 1, 1] }
                    // tension builds to the exact onset value, then the neck takes over at rest
                    NumberAnimation { target: root; property: "pre"; to: 1; duration: Tok.d(420); easing.type: Easing.InOutSine }
                    SequentialAnimation {
                        // starts while the drop is still arriving, so its growth
                        // picks up exactly as the approach slows: no stop between
                        PauseAnimation { duration: Tok.d(440) }
                        NumberAnimation { target: root; property: "neck"; to: 1; duration: Tok.d(780); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.3, 0.1, 0.2, 1, 1, 1] }
                    }
                    SequentialAnimation {
                        PauseAnimation { duration: Tok.d(700) }
                        NumberAnimation { target: root; property: "squash"; to: 0.35; duration: Tok.d(220); easing.type: Easing.InOutSine }
                        NumberAnimation { target: root; property: "squash"; to: -0.14; duration: Tok.d(260); easing.type: Easing.InOutSine }
                        NumberAnimation { target: root; property: "squash"; to: 0; duration: Tok.d(280); easing.type: Easing.InOutSine }
                    }
                    SequentialAnimation {
                        PauseAnimation { duration: Tok.d(860) }
                        NumberAnimation { target: root; property: "morph"; to: 1; duration: Tok.d(640); easing.type: Easing.InOutSine }
                    }
                }
            }
        }
        ScriptAction { script: root.settled() }
    }
}
