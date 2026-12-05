import QtQuick
import "../Singletons"

/**
 * Isla · StaggerItem. Staggered entrance wrapper: the content
 * appears with opacity 0→1 + scale 0.985→1 + 6px slide, with a delay proportional
 * to `staggerIndex`. For animating rows/items of a surface that enters with a morph.
 *
 * It has a content layer (`content`) that fills the item: children are
 * anchored to it, so it works both as a grid cell (Calendar/Workspaces,
 * with explicit width/height) and as a variable-height wrapper in a ColumnLayout
 * (Utils/Notifs/Mixer — implicitHeight adds up the children's height).
 *
 * Props:
 *   staggerIndex — position in the list (0-based; NOT called `index` so as not to
 *                  clash with the Repeater's contextual `index` in the delegate)
 *   entered       — master gate (surfaces: turns on when the morph settles)
 *   s             — host scale
 *   scaleFrom     — initial scale
 */
Item {
    id: root

    property int staggerIndex: 0
    property bool entered: true
    property real s: 1
    property real scaleFrom: 0.985
    // on change, re-fires the entrance animation (e.g. when navigating months)
    property var restartKey: null
    // The content has already changed: hide it at once, then reveal it. Fading the new
    // content out first would show it, hide it and show it again.
    onRestartKeyChanged: if (entered && !Flags.reduceMotion) {
        entryAnimation.stop()  // a fade still running would keep showing the new content
        root._snapping = true
        root._revealed = false
        root._snapping = false
        revealTimer.restart()
    }
    property bool _snapping: false

    // as a plain Item, adds up the size of the wrapped content so that the
    // parent layout (Column/ColumnLayout) measures correctly.
    implicitHeight: {
        var best = 0
        for (var i = 0; i < contentItem.children.length; i++) {
            var c = contentItem.children[i]
            if (c && (c.implicitHeight || 0) > best) best = c.implicitHeight
        }
        return best
    }
    implicitWidth: {
        var best = 0
        for (var i = 0; i < contentItem.children.length; i++) {
            var c = contentItem.children[i]
            if (c && (c.implicitWidth || 0) > best) best = c.implicitWidth
        }
        return best
    }

    property bool _revealed: false
    property real progress: _revealed ? 1 : 0
    function updateReveal() {
        revealTimer.stop()
        if (!entered) root._revealed = false
        else if (Flags.reduceMotion) root._revealed = true
        else revealTimer.start()
    }
    onEnteredChanged: updateReveal()
    Component.onCompleted: updateReveal()
    Connections {
        target: Flags
        function onReduceMotionChanged() {
            root.updateReveal()
            if (Flags.reduceMotion) entryAnimation.complete()
        }
    }
    Timer {
        id: revealTimer
        // A compact wave, even in the six-row calendar.
        interval: Math.min(Motion.stagger(root.staggerIndex), Motion.standardSmall)
        onTriggered: root._revealed = root.entered
    }

    opacity: root.progress
    visible: opacity > 0.01
    enabled: root.entered && root._revealed
    transformOrigin: Item.Top
    scale: Flags.reduceMotion ? 1 : root.scaleFrom + (1 - root.scaleFrom) * root.progress
    transform: Translate {
        y: Flags.reduceMotion ? 0 : 6 * root.s * (1 - root.progress)
    }
    Behavior on progress {
        enabled: !Flags.reduceMotion && !root._snapping
        SmoothedAnimation {
            id: entryAnimation
            duration: root._revealed ? Motion.standard : Motion.fast
            velocity: -1
        }
    }

    // content layer: fills the item; children go here (default property)
    default property alias content: contentItem.data
    Item {
        id: contentItem
        anchors.fill: parent
    }
}
