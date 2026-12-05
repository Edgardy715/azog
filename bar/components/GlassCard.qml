import QtQuick
import "../Singletons"
import "../"

/**
 * Isla · GlassCard. Tonal group inside a surface.
 *
 * A surface is already glass (its own border, shadow and material): the card is only
 * set apart by tone, with no border, shadow or sheen of its own (glass on glass, WWDC25;
 * Material 3 tonal elevation). It used to carry an offscreen texture with
 * per-card blur. The default radius is concentric with the surface's.
 *
 * Props:
 *   radius_   — container radius
 *   s         — host scale
 *   pad       — inner padding (0 for fluid layout)
 *   clickable — whether the content is clickable (hover raises the tone)
 * signal clicked() (only if `clickable: true`).
 *
 * Children declared inside GlassCard land in `content` (layer above the background).
 */
Item {
    id: root

    property real s: 1
    property real radius_: Theme.radiusLg * s
    property real pad: 0
    property bool clickable: false

    signal clicked()

    InteractionMotion { id: response; hovered: washMa.containsMouse; pressed: washMa.pressed && washMa.containsMouse; enabled: root.clickable; extent: root.height }

    Rectangle {
        id: glass
        scale: response.visualScale
        anchors.fill: parent
        radius: root.radius_
        color: !root.clickable ? Theme.tonalFill
            : washMa.pressed ? Theme.tonalFillPressed
            : washMa.containsMouse ? Theme.tonalFillHover : Theme.tonalFill
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    }

    // content layer (default property): everything declared inside lands here
    default property alias content: contentItem.data
    Item {
        id: contentItem
        scale: response.visualScale
        anchors.fill: parent
        anchors.margins: root.pad
        z: 1
    }
    MotionArea {
        id: washMa
        anchors.fill: parent
        enabled: root.clickable
        feedbackEnabled: false
        hoverEnabled: root.clickable
        cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (root.clickable) root.clicked()
    }
}
