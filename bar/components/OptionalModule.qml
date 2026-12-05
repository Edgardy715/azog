import QtQuick
import "../Singletons"

// Keep content alive through exit; Loader owns its lifetime afterwards.
Loader {
    id: root
    property bool requested: true
    property bool presented: true
    property bool animateChanges: true
    property real s: 1
    property bool inputAllowed: true
    readonly property bool eligible: requested && presented && status === Loader.Ready
    readonly property bool interactive: eligible && inputAllowed && (!folding || exposure === 1)
    property real exposure: 0
    // Extra recession owned by the composition (a surface holds attention); multiplies exposure.
    property real depth: 1
    // Outer modules fold around their edge facing the Bead; nested controls keep their reveal.
    property int foldDirection: 0
    property int foldSide: 0
    readonly property bool folding: foldSide !== 0
    readonly property real fold: Flags.reduceMotion || !animateChanges ? 0 : 1 - Math.max(0, Math.min(1, exposure))
    readonly property real crease: fold * (2 - fold)
    readonly property real dissolve: Math.max(0, Math.min(1, (fold - 0.12) / 0.75))
    property bool entering: false
    function retarget() {
        const destination = eligible ? 1 : 0
        if (!animateChanges || Flags.reduceMotion) {
            reveal.stop()
            foldReveal.stop()
            exposure = destination
        } else if (folding) {
            reveal.stop()
            exposure = destination
        } else {
            reveal.stop()
            if (exposure === destination) return
            entering = destination === 1
            reveal.from = exposure
            reveal.to = destination
            reveal.start()
        }
    }
    onAnimateChangesChanged: retarget()
    onEligibleChanged: retarget()
    onPresentedChanged: {
        if (!folding && exposure !== 0) foldSide = foldDirection
        retarget()
    }
    onExposureChanged: if (exposure === 1) foldSide = 0
    Connections {
        target: Flags
        function onReduceMotionChanged() { root.retarget() }
    }
    active: requested || exposure > 0
    enabled: interactive
    visible: opacity > 0
    opacity: (folding && animateChanges && !Flags.reduceMotion
        ? 1 - dissolve * dissolve * (3 - 2 * dissolve) : exposure) * depth
    // Composite the module as one group while translucent: per-item opacity would let the rail
    // glass show through its own selector. Padded so outer shadows are kept, not clipped.
    layer.enabled: visible && opacity < 0.999
    layer.sourceRect: Qt.rect(-12 * s, -12 * s, width + 24 * s, height + 24 * s)
    scale: 1 - (folding ? 0.20 : 0.06) * fold
    transformOrigin: Item.Top
    transform: [
        Rotation {
            origin.x: root.foldSide > 0 ? root.width : 0
            origin.y: root.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: root.foldSide * 48 * root.crease
        },
        Translate {
            x: root.foldSide * 62 * root.s * root.crease
            y: !root.folding ? -6 * root.s * root.fold
                : -root.s * (3 * root.crease + 13 * Math.pow(root.dissolve, 3))
        }
    ]
    SmoothedAnimation {
        id: foldReveal
        velocity: -1
        duration: root.eligible ? Motion.emphasized : Motion.standardSmall
        reversingMode: SmoothedAnimation.Eased
    }
    NumberAnimation {
        id: reveal
        target: root
        property: "exposure"
        to: 0
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.entering ? Motion.emphasizedDecelCurve : Motion.emphasizedAccelCurve
        duration: root.entering ? Motion.emphasized : Motion.fast
    }
    Behavior on exposure {
        enabled: root.folding && root.animateChanges && !Flags.reduceMotion
        animation: foldReveal
    }
}
