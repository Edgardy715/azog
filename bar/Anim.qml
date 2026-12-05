import QtQuick
import "Singletons"

/**
 * Isla · Anim. Typed NumberAnimation with semantic types that map to
 * Motion.qml (durations + easings). Token system in the caelestia/Material style:
 * each type has ITS OWN curve: decelerated entrances (emphasizedDecel, the Apple/Material
 * signature), accelerated exits (emphasizedAccel), micro-interactions
 * with standardDecel.
 *
 * Usage:
 *   Behavior on opacity { Anim { type: Anim.FastEffects } }
 *   Behavior on width  { Anim { type: Anim.Morph } }
 */
NumberAnimation {
    enum Type {
        // Standard: generic enter/exit
        StandardSmall = 0,
        Standard,
        StandardLarge,
        StandardExtraLarge,
        // Emphasized: important movements (notifs, surfaces)
        EmphasizedSmall,
        Emphasized,
        EmphasizedLarge,
        EmphasizedExtraLarge,
        // Spatial: morphs, layout transitions
        FastSpatial,
        DefaultSpatial,
        SlowSpatial,
        // Effects: opacity, scale, brightness
        FastEffects,
        DefaultEffects,
        SlowEffects,
        // Isla-specific
        Morph,
        Glide,
        Fast,
        FastIn,        // fast decelerated entrance
        FastOut,       // fast accelerated exit
        EmphasizedIn,  // emphasized entrance
        EmphasizedOut  // emphasized exit
    }

    property int type: Anim.DefaultSpatial

    duration: {
        switch (type) {
        case Anim.StandardSmall:      return Motion.fast
        case Anim.Standard:           return Motion.standard
        case Anim.StandardLarge:      return Motion.standardLarge
        case Anim.StandardExtraLarge: return Motion.shapeshift
        case Anim.EmphasizedSmall:    return Motion.fast
        case Anim.Emphasized:         return Motion.emphasized
        case Anim.EmphasizedLarge:    return Motion.emphasizedLarge
        case Anim.EmphasizedExtraLarge: return Motion.shapeshift
        case Anim.FastSpatial:        return Motion.glide
        case Anim.DefaultSpatial:     return Motion.morph
        case Anim.SlowSpatial:        return Motion.shapeshift
        case Anim.FastEffects:        return Motion.fast
        case Anim.DefaultEffects:     return Motion.standard
        case Anim.SlowEffects:        return Motion.morph
        case Anim.Morph:              return Motion.morph
        case Anim.Glide:              return Motion.glide
        case Anim.Fast:               return Motion.fast
        case Anim.FastIn:             return Motion.fast
        case Anim.FastOut:            return Motion.fast
        case Anim.EmphasizedIn:       return Motion.emphasized
        case Anim.EmphasizedOut:      return Motion.emphasized
        default:                      return Motion.standard
        }
    }

    // bezier curve per type; null → use the plain easing.type
    readonly property var _bezier: {
        switch (type) {
        // spatial: smooth asymmetric morph
        case Anim.Morph:
            return Motion.morphCurve
        case Anim.Glide:
            return Motion.softFluid
        case Anim.FastSpatial:
            return Motion.emphasizedDecelCurve
        case Anim.DefaultSpatial:
            return Motion.emphasizedDecelCurve
        case Anim.SlowSpatial:
            return Motion.emphasizedDecelCurve
        // effects: decelerated entrance, accelerated exit
        case Anim.FastEffects:
            return Motion.emphasizedDecelCurve
        case Anim.DefaultEffects:
            return Motion.emphasizedDecelCurve
        case Anim.SlowEffects:
            return Motion.emphasizedDecelCurve
        // emphasized in/out, asymmetric
        case Anim.EmphasizedIn:
            return Motion.emphasizedDecelCurve
        case Anim.EmphasizedOut:
            return Motion.emphasizedAccelCurve
        case Anim.StandardSmall:
            return Motion.standardDecelCurve
        case Anim.FastIn:
            return Motion.standardDecelCurve
        case Anim.FastOut:
            return Motion.standardAccelCurve
        case Anim.Emphasized:
        case Anim.EmphasizedLarge:
        case Anim.EmphasizedExtraLarge:
            return Motion.emphasizedDecelCurve
        default:
            return Motion.easeOut
        }
    }
    on_BezierChanged: {
        if (_bezier) easing.bezierCurve = _bezier
    }
    Component.onCompleted: {
        if (_bezier) easing.bezierCurve = _bezier
    }

    easing.type: Motion.easeMorph
}
