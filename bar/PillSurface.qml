import QtQuick
import "Singletons"

/**
 * Isla · PillSurface. Surface base (port of Ricelin PillSurface.qml):
 * fills the pill body inset by its margins (scaled by `s`), enters
 * with the morph as it settles (a smooth curve tied to `morphCloseness`), and is only
 * enabled while open. The host sets `open`, `s`, `morphCloseness`;
 * the surface declares `mTop/mLeft/mRight/mBottom`. `requestClose()` asks the host
 * to dismiss it. Content is revealed according to the glass's current geometry.
 */
Item {
    // ---- Surface background (optional, for creative looks without losing the morph) ----
    // `bgColor`: paints a background BEHIND the content, filling the whole surface
    // (which already takes the pill's size thanks to anchors.fill: parent).
    // Default transparent = the body's glass shows through (the usual behavior).
    // `bgRect` (alias) allows more complex looks from the surface:
    //   bgRect.gradient: Gradient { ... }   ·  bgRect.radius / border / etc.

    id: surface

    property real s: 1
    property bool open: false
    property bool closing: false
    property real morphCloseness: 1
    property string screenName: ""
    property real morphRadius: 0
    property real mTop: Theme.marginNone
    property real mLeft: Theme.marginNone
    property real mRight: Theme.marginNone
    property real mBottom: Theme.marginNone
    readonly property bool active: open && !closing
    readonly property bool contentReady: active && morphCloseness > 0.2
    // Note: if the surface sets `clip: true` at the root level, it will also clip the
    // background to its own bounds (with margins ≠ 0 the "rectangle
    // inside" would come back). In that case, move the clip to the inner content container
    // (as WallpaperSurface does with its shelf).
    property color bgColor: "transparent"
    property alias bgRect: _surfaceBg

    signal requestClose()
    signal feedbackRequested(string kind)
    signal approved()

    // Margins belong to each surface's visual contract. Applying them
    // here keeps the content inside the glass and stops headings
    // from growing until the host's morph cuts them off.
    anchors.fill: parent
    anchors.topMargin: surface.mTop * surface.s
    anchors.leftMargin: surface.mLeft * surface.s
    anchors.rightMargin: surface.mRight * surface.s
    anchors.bottomMargin: surface.mBottom * surface.s
    enabled: open
    readonly property real morphExposure: Math.max(0, Math.min(1, morphCloseness))
    opacity: open ? morphExposure * morphExposure * (3 - 2 * morphExposure) : 0
    visible: opacity > 0.01

    Rectangle {
        id: _surfaceBg

        anchors.fill: parent
        z: -9999
        color: surface.bgColor
        visible: surface.bgColor !== Qt.rgba(0, 0, 0, 0)
    }

}
