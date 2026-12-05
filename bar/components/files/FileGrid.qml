import QtQuick
import QtQuick.Controls.Basic as Basic
import "../../Singletons"

// Icon grid over a file model. ~120 delegates cover a screen; delegates are pooled
// (reuseItems) with a one-screen-ish cacheBuffer, so 20 000 entries stay cheap.
FilesViewBase {
    id: root

    columns: Math.max(1, Math.floor(width / (iconSize + 32)))
    cellW: Math.floor(width / columns)
    cellH: Math.round(iconSize + 12 + Theme.fontSizeSmall * 2.8 + 8)
    flick: grid

    GridView {
        id: grid
        anchors.fill: parent
        clip: true
        model: root.model ? root.model.model : null
        cellWidth: root.cellW
        cellHeight: root.cellH
        reuseItems: true
        // The view must not keep a delegate alive for its own current item (the selection owns "current").
        currentIndex: -1
        onCurrentIndexChanged: if (currentIndex !== -1) currentIndex = -1
        cacheBuffer: Math.round(root.cellH * 2)
        Basic.ScrollBar.vertical: FileScrollBar {
            parent: root
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            z: 4
        }
        boundsBehavior: Flickable.StopAtBounds
        // Items that appear after the folder is listed (a paste, a new folder, a file created outside)
        // pop in; the first listing, a filter and reduceMotion place them at once.
        add: Transition {
            enabled: root.popAdds && root.animate && !Flags.reduceMotion && !root.filtering
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.fast; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 0.88; to: 1; duration: 280; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
            }
        }
        delegate: FileDelegate {
            width: root.cellW
            height: root.cellH
            iconSize: root.iconSize
            entry: root._entry(index, root._rev)
            thumbResolver: root.resolveThumb
            thumbCancel: root.cancelThumb
            thumbEpoch: root.thumbEpoch
            fadeThumbs: root.animate
            onScreen: (kind === "image" || kind === "video") && !pooled && y + height > grid.contentY && y < grid.contentY + grid.height
            visible: !pooled
            GridView.onPooled: pooled = true
            GridView.onReused: pooled = false
            onBuilt: root.createdCount++
        }
    }
}
