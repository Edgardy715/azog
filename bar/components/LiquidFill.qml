import QtQuick
import "../Singletons"

/**
 * Isla · LiquidFill. An active state as an accent drop: it is born with the shape
 * of the origin circle (the control's icon) and spills out until it covers the
 * container; when switched off it gathers back into the drop. It widens before
 * growing in height, like a liquid spreading over the surface.
 *
 * It only animates a Rectangle's geometry: no layers, masks or shaders.
 * With Liquid surfaces disabled the fill takes up the whole container and
 * fades in, like classic glass.
 *
 * Props:
 *   active       — state (external source of truth)
 *   originX/Y    — corner of the origin circle, in parent coordinates
 *   originSize   — diameter of the origin circle
 *   cornerRadius — radius of the filled container
 * Read-only:
 *   covered — the liquid already covers the content (text ink change)
 */
Rectangle {
    id: root

    property bool active: false
    property real originX: 0
    property real originY: 0
    property real originSize: 0
    property real cornerRadius: 0

    property real progress: active ? 1 : 0
    Behavior on progress {
        enabled: !Flags.reduceMotion
        NumberAnimation { duration: Motion.standardLarge; easing.type: Motion.easeStandard }
    }

    readonly property real fullW: parent ? parent.width : 0
    readonly property real fullH: parent ? parent.height : 0
    // Width leads height: the drop spreads out and then rises.
    readonly property real spread: Theme.liquid ? Math.min(1, progress * 1.3) : 1
    readonly property real rise: Theme.liquid ? Math.pow(progress, 1.5) : 1

    // The content changes ink once the liquid already covers it, not before.
    readonly property bool covered: progress > 0.55

    x: originX * (1 - spread)
    y: originY * (1 - rise)
    width: originSize + (fullW - originSize) * spread
    height: originSize + (fullH - originSize) * rise
    radius: originSize / 2 + (cornerRadius - originSize / 2) * rise
    color: Theme.stateFill
    // Volume: lighter at the top, like a liquid under overhead light.
    gradient: Theme.liquid ? volume : null
    property Gradient volume: Gradient {
        GradientStop { position: 0; color: Theme.stateFillLight }
        GradientStop { position: 1; color: Theme.stateFill }
    }
    opacity: Theme.liquid ? Math.min(1, progress * 4) : progress
    visible: progress > 0.001

    // Meniscus: thin sheen on the liquid's surface.
    Rectangle {
        visible: Theme.liquid
        x: parent.radius * 0.6
        y: 1
        width: Math.max(0, parent.width - 2 * x)
        height: 1
        radius: 0.5
        color: Qt.alpha("#ffffff", 0.32)
        opacity: parent.rise
    }
}
