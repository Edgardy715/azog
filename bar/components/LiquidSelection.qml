import QtQuick
import "../Singletons"

/**
 * Isla · LiquidSelection. Selection indicator that travels like a drop: the
 * leading edge arrives first and the trailing one follows, so it stretches
 * along the way and gathers on arrival. Each edge animates separately
 * from its current position, so a change midway retargets
 * without jumps. Without Liquid surfaces both edges travel together.
 *
 * Props:
 *   targetX/targetY/targetWidth/targetHeight — target box, in parent coords
 *   immediate — places without animating (first mount, reappearance)
 *   volume    — with Liquid surfaces, overhead-light gradient
 */
Rectangle {
    id: root

    property real targetX: 0
    property real targetY: 0
    property real targetWidth: 0
    property real targetHeight: 0
    property bool immediate: false
    // State fill with volume (lighter at the top); not for faint marks.
    property bool volume: false
    gradient: volume && Theme.liquid ? volumeGradient : null
    property Gradient volumeGradient: Gradient {
        GradientStop { position: 0; color: Qt.lighter(root.color, 1.14) }
        GradientStop { position: 1; color: root.color }
    }

    readonly property int leadDuration: Flags.reduceMotion || immediate ? 0 : Theme.liquid ? Math.round(Motion.standardSmall * 0.9) : Motion.standard
    readonly property int trailDuration: Flags.reduceMotion || immediate ? 0 : Theme.liquid ? Math.round(Motion.standardLarge * 0.95) : Motion.standard

    property real edgeLeft: targetX
    property real edgeRight: targetX + targetWidth
    property real edgeTop: targetY
    property real edgeBottom: targetY + targetHeight
    // Which edge leads on each axis; decided before the targets change.
    property bool towardRight: true
    property bool towardDown: true

    function retarget() {
        towardRight = targetX + targetWidth / 2 >= (edgeLeft + edgeRight) / 2
        towardDown = targetY + targetHeight / 2 >= (edgeTop + edgeBottom) / 2
        edgeLeft = targetX; edgeRight = targetX + targetWidth
        edgeTop = targetY; edgeBottom = targetY + targetHeight
    }
    onTargetXChanged: retarget()
    onTargetYChanged: retarget()
    onTargetWidthChanged: retarget()
    onTargetHeightChanged: retarget()

    Behavior on edgeLeft { NumberAnimation { duration: root.towardRight ? root.trailDuration : root.leadDuration; easing.type: Motion.easeStandard } }
    Behavior on edgeRight { NumberAnimation { duration: root.towardRight ? root.leadDuration : root.trailDuration; easing.type: Motion.easeStandard } }
    Behavior on edgeTop { NumberAnimation { duration: root.towardDown ? root.trailDuration : root.leadDuration; easing.type: Motion.easeStandard } }
    Behavior on edgeBottom { NumberAnimation { duration: root.towardDown ? root.leadDuration : root.trailDuration; easing.type: Motion.easeStandard } }

    x: edgeLeft
    y: edgeTop
    width: Math.max(0, edgeRight - edgeLeft)
    height: Math.max(0, edgeBottom - edgeTop)
}
