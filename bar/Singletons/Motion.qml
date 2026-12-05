pragma Singleton
import QtQuick
import QtQuick.Window
import Quickshell

/** Duration and easing tokens based on Ricelin and the Material 3/Apple curves.
 * `mult` applies reduce-motion; `staggerIndex(i)` staggers list entrances.
 */
Singleton {
    id: root

    readonly property real mult: (Flags.reduceMotion ? 0.28 : 1) * Flags.motionScale

    readonly property real pullThreshold: 6
    readonly property real pullFling: 0.35 // px/ms at scale 1
    readonly property int pullSampleWindow: 80
    readonly property int pullScrollTimeout: 120
    readonly property real pullOverdrag: 40
    readonly property real pullUnderdrag: 10

    // durations (ms)
    readonly property int fast:       Math.round(140 * mult)
    readonly property int standard:   Math.round(250 * mult)
    readonly property int morph:      Math.round(420 * mult)
    // Two-phase launcher close (results -> search box, search box -> pill):
    // ~370 ms in total instead of ~670 ms (P1-2 of the 2026-10-30 visual QA).
    // Surface swap: the outgoing content withdraws in 90 ms (the incoming one is already
    // revealed with the growth, see openContentStart).
    readonly property int crossfadeOut: Math.round(90 * mult)
    readonly property int launcherCloseResults: Math.round(120 * mult)
    readonly property int launcherCloseReturn:  Math.round(250 * mult)
    readonly property int shapeshift: Math.round(820 * mult)
    readonly property int glide:      Math.round(260 * mult)
    readonly property int heat:       Math.round(1100 * mult)
    readonly property int pulse:      Math.round(420 * mult)
    readonly property int spinner:    Math.round(1000 * mult)   // busy spinner, one turn
    readonly property int breathe:    Math.round(3000 * mult)   // "living things breathe" (echo of waybar 3.4s)

    // ── durations by role (Material 3 / caelestia) ──
    readonly property int standardSmall:  Math.round(200 * mult)  // buttons, chips
    readonly property int standardLarge:  Math.round(400 * mult)  // panels, cards
    readonly property int emphasized:     Math.round(350 * mult)  // notifs, surfaces
    readonly property int emphasizedLarge: Math.round(500 * mult) // surface morph

    // easings (Easing enums for the shapes without bezier)
    readonly property int easeStandard: Easing.OutCubic
    readonly property int easeMorph:    Easing.BezierSpline
    readonly property int easeInOut:    Easing.InOutCubic
    readonly property int easeBreathe:  Easing.InOutSine  // loops that breathe or pulse

    // cubic-bezier as [p1x,p1y, p2x,p2y, 1,1] (QML BezierSpline format, 3 pts)
    // morphCurve: cubic-bezier(0.25, 1, 0.25, 1) — Apple-like, quick settle without bounce
    readonly property var morphCurve:  [0.25, 1, 0.25, 1, 1, 1]
    readonly property var bounceCurve: [0.2, 1.05, 0.35, 1.05, 1, 1]   // hypr bounceIn, minimal overshoot
    readonly property var slingCurve:  [0.35, -0.25, 0.15, 1.1, 1, 1] // hypr slingShot, softer
    readonly property var softFluid:   [0.2, 1, 0.2, 1, 1, 1]          // hypr softFluid
    // easeOut: cubic-bezier(0.25, 1, 0.5, 1) — natural settle, no bounce
    readonly property var easeOut:     [0.25, 1, 0.5, 1, 1, 1]

    // ── emphasized curves (Material 3 / Apple) ──
    // Enter: cubic-bezier(0.05, 0.7, 0.1, 1.0) — fast start, long landing.
    readonly property var emphasizedDecelCurve: [0.05, 0.7, 0.1, 1.0, 1, 1]
    // Exit: cubic-bezier(0.3, 0.0, 0.8, 0.15) — accelerates outward.
    readonly property var emphasizedAccelCurve: [0.3, 0.0, 0.8, 0.15, 1, 1]
    // Standard decel/accel: cubic-bezier(0, 0, 0, 1) and (0.3, 0, 1, 1).
    readonly property var standardDecelCurve: [0, 0, 0, 1, 1, 1]
    readonly property var standardAccelCurve: [0.3, 0, 1, 1, 1, 1]

    // Shared control grammar. Reduced motion keeps color feedback, no travel.
    readonly property int hover: Math.round(120 * mult)
    readonly property int press: Math.round(70 * mult)
    readonly property int iconGesture: Flags.reduceMotion ? 0 : Math.round(650 * Flags.motionScale)
    readonly property int iconSwap: Flags.reduceMotion ? 0 : Math.round(190 * mult)
    readonly property real iconLift: Flags.reduceMotion ? 0 : 1.5
    readonly property real iconEmphasisSubtle: 0.025
    readonly property real iconEmphasis: 0.045
    readonly property real iconEmphasisStrong: 0.065
    readonly property real labelTravel: Flags.reduceMotion ? 0 : 1
    readonly property real gripScale: 1.08
    readonly property real iconTravel: Flags.reduceMotion ? 0 : 2
    readonly property real pressScaleSmall: 0.96
    readonly property real pressScale: 0.975
    readonly property real pressScaleExpressive: 0.965
    readonly property real controlSpring: Math.min(5, 4 / Flags.motionScale)
    readonly property real controlDamping: 0.35

    // radii
    readonly property real rSmall: 7
    readonly property real rTile:  13

    // ---- entrance stagger (surfaces) ----
    // per-element delay in ms. `staggerIndex(i)` for the Timer/delegate.
    readonly property int staggerStep: Math.round(36 * mult)
    readonly property int staggerMax:  Math.round(360 * mult)   // total stagger cap
    function stagger(i) { return Math.min(root.staggerMax, Math.round((i || 0) * root.staggerStep)) }

    // ---- Spring physics for the Bead morph (notifs) ----
    // Fixed mass 1.0 (QML SpringAnimation uses an implicit mass). damping/stiffness
    // tuned for a visible spring with 2-3 oscillations before settling.
    // reduce-motion (mult < 1) → damping goes up, stiffness goes down = quick settling.
    readonly property real springMass: 1.0
    readonly property real springDamping: Flags.reduceMotion ? 28 : 15
    readonly property real springStiffness: Flags.reduceMotion ? 480 : 420
    readonly property real springVelocity: 0

    // ---- Surface materialization: physical spring on the geometry ----
    // Integrated by PillMorphMotion (omega in rad/s, zeta dimensionless). Beyond the
    // target (omegaFar/zetaFar, smooth blend over `band` * travel) the spring
    // stiffens: it overshoots ~3 % and settles in ~600 ms, which a constant zeta
    // can't achieve. Height is somewhat softer than width (t90 ~40 ms later).
    // open = rest/other surface -> surface; resize = same surface changes size;
    // close = back to rest (width without overshoot, height with < 0.5 % recoil).
    // Notification and the workspace notice don't use this spring.
    readonly property var surfaceSpring: ({
        "open": {
            "w": { "omega": 9.0, "zeta": 0.60, "omegaFar": 20, "zetaFar": 1.0, "band": 0.005 },
            "h": { "omega": 7.8, "zeta": 0.60, "omegaFar": 20, "zetaFar": 1.0, "band": 0.005 }
        },
        "resize": {
            "w": { "omega": 15, "zeta": 1.0, "omegaFar": 15, "zetaFar": 1.0, "band": 0.005 },
            "h": { "omega": 15, "zeta": 1.0, "omegaFar": 15, "zetaFar": 1.0, "band": 0.005 }
        },
        "close": {
            "w": { "omega": 17, "zeta": 1.0, "omegaFar": 17, "zetaFar": 1.0, "band": 0.005 },
            "h": { "omega": 17, "zeta": 0.85, "omegaFar": 24, "zetaFar": 1.0, "band": 0.005 }
        }
    })
    // Content that materializes (PillSurfaceHost): scale, blur and offset
    // depend on p = content progress; the layer only exists while p < 1.
    readonly property real materializeScale: 0.96        // entrance: 0.96 -> 1
    readonly property real materializeRetireScale: 0.97  // exit between surfaces: 1 -> 0.97
    readonly property real materializeBlur: 0.4          // fraction of blurMax at the start
    readonly property real materializeBlurMax: 32
    readonly property real materializeBlurMaxLarge: 14   // wallpaper/settings: the layer costs more
    readonly property real materializeLargeArea: 480000  // px^2 at scale 1
    readonly property real materializeTravel: 6          // px at scale 1, downward -> 0
    readonly property real restScale: 0.96               // rest content on return
    // Opening: the content arrives with the shape. It is revealed between openContentStart and
    // openContentStart + openContentSpan of the growth (previously 45 %..80 %, which left
    // an empty glass for 100-250 ms). P1-1 of the 2026-10-30 visual QA.
    readonly property real openContentStart: 0.12
    readonly property real openContentSpan: 0.28
    // Closing: the content leaves fully with the growth in closeFull..closeStart.
    readonly property real closeContentStart: 0.9
    readonly property real closeContentFull: 0.6
    // Settling: within this margin (px * s) and at this speed (px/s * s) the target is pinned.
    readonly property real surfaceSettleDistance: 0.3
    readonly property real surfaceSettleSpeed: 8

    // ---- Apps are born from the island (docs/apps-nacen-2026-11-06) ----
    // A single 2D spring carries the icon's droplet from the island to the window; a
    // retarget (provisional target -> real rectangle) keeps position and velocity.
    readonly property var launchFlight: ({ "omega": Flags.reduceMotion ? 28 : 12, "zeta": 0.9 })
    // Arrival: the droplet widens to the window rectangle and fades out. Hard cap
    // of 200 ms (< 220 ms of maximum coverage) even if motionScale is large.
    readonly property int launchFade: Math.min(200, Math.round(180 * mult))
    readonly property int launchCoverMax: 220
    // Real (unscaled) time a window waits before going back to the island.
    readonly property int launchWait: 6000
    // After the matching openwindow, the geometry must resolve within this window.
    readonly property int launchGeometryWait: 1500
    // Absorption when returning to the island or to the workspace indicator.
    readonly property int launchAbsorb: Math.round(140 * mult)
    // Micro-droplet the neck leaves behind when it breaks (rule 4).
    readonly property int launchResidue: Math.round(200 * mult)

    // Key durations of the notif cycle (for timers/hold, NOT for the spring animation)
    // P1-5 (QA 10-30): collapse 350->160 and expansion 350->260 ms; the title reads at ~420 ms.
    readonly property int notifCollapse:  Math.round(160 * mult)   // pill -> circle
    readonly property int notifExpand:    Math.round(260 * mult)   // circle -> notif pill
    // The hold is reading time, not movement: reduceMotion and motionScale
    // must not shorten it (with reduceMotion it ended up at ~420 ms).
    readonly property int notifHoldMin:   1000  // minimum hold
    readonly property int notifHoldMax:   2000  // maximum hold

    // ---- Tidemark: stroke language (docs/plan-trazo-pill-2026-10-30.md) ----
    // Drawing uses `standard`, erasing `fast`; the step between pieces is the one
    // AnimatedSymbol already used. The springs (omega rad/s, zeta) are integrated by SpringValue
    // and keep position and velocity when the target changes. Values from the approved
    // preview docs/previews/tidemark-lenguaje.html.
    readonly property int strokeDraw: standard
    readonly property int strokeErase: fast
    readonly property real strokeRadioStep: 0.2             // each wifi wave lights up 0.2 of the travel after the previous one
    readonly property int strokeWaveStagger: Math.round(45 * mult)  // delay between volume waves
    readonly property int strokeTideHold: Flags.reduceMotion ? 0 : Math.round(700 * Flags.motionScale)  // the tide mark waits before dropping
    readonly property real strokeHeadScale: 1.25            // head radius = stroke * this
    readonly property real strokeBoltFillStart: 0.6         // the bolt's fill comes in when the stroke is this much drawn
    readonly property real strokeBarGain: 1.4               // the radio's off bar arrives before the wave finishes going out
    readonly property real strokeCrossFade: 1.6             // the plus's vertical stroke fades out before the check closes
    readonly property real strokeSeatShift: 0.6             // how far the padlock arc drops with the "clack" (glyph units)
    readonly property real strokeGlow: 0.85                 // intensity of the single glow on resolve
    readonly property var strokeSpring: ({
        "wave":  { "omega": 17, "zeta": 0.62 },   // volume wave: radius + opening
        "cone":  { "omega": 30, "zeta": 0.45 },   // the cone compresses when pushed
        "mute":  { "omega": 20, "zeta": 0.75 },   // center wave -> strike-through bar
        "level": { "omega": 26, "zeta": 1.0 },    // level follows the value without overshoot
        "tide":  { "omega": 4,  "zeta": 1.0 },    // tide mark: drops slowly
        "split": { "omega": 19, "zeta": 0.68 },   // play <-> pause: the droplet splits
        "lift":  { "omega": 18, "zeta": 0.60 },   // padlock: the arc rises
        "swing": { "omega": 15, "zeta": 0.70 },   // padlock: the arc turns
        "seat":  { "omega": 34, "zeta": 0.40 },   // padlock: body clack
        "hole":  { "omega": 22, "zeta": 0.80 },   // padlock: the keyhole becomes a dot
        "morph": { "omega": 20, "zeta": 0.80 },   // plus <-> check, bolt, radio waves
        "radio": { "omega": 17, "zeta": 0.65 }    // wifi / bluetooth: waves and off bar
    })
    // File explorer selection box: follows the pointer with a short elastic lag.
    // Explorer quick look: grows from the element (zeta 0.78: ~2-3 % overshoot, settled ~600 ms,
    // without surfaceSpring.open's band) and returns without overshoot.
    readonly property var quickLookSpring: ({
        "open": { "omega": 9.0, "zeta": 0.78 },
        "close": { "omega": 14, "zeta": 1.0 }
    })
    readonly property var rubberBandSpring: ({ "omega": 30, "zeta": 0.8 })
    // Explorer: when navigating, the new content enters offset by at most `filesNavTravel` px with
    // a fade (critical springs: it moves, doesn't bounce). If the listing is still loading, the entrance waits
    // at most `filesNavHold` ms (real time) in its initial pose. The selection highlight
    // slides between elements and the breadcrumbs resettle with springs with no visible overshoot.
    readonly property real filesNavTravel: 24
    readonly property int filesNavHold: 200
    readonly property var filesNavSpring: ({
        "offset": { "omega": 20, "zeta": 1.0 },
        "fade": { "omega": 24, "zeta": 1.0 }
    })
    readonly property var filesHighlightSpring: ({ "omega": 26, "zeta": 0.9 })
    readonly property var filesCrumbSpring: ({ "omega": 22, "zeta": 1.0 })
    // Operation progress bar: critical and slow, so the helper's coarse events don't jump.
    readonly property var filesProgressSpring: ({ "omega": 14, "zeta": 1.0 })
    // Initial velocity (spring units/s) of the pushes with `kick`.
    readonly property var strokeKick: ({
        "cone": 9,     // the volume cone compresses when a wave turns on
        "seat": -14    // the padlock body "clacks" on closing
    })
}
