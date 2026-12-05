import QtQuick
import QtQuick.Controls.Basic as Basic
import "../../Singletons"
import "ListColumns.js" as Cols

// Row list over a file model (grid with one column). Same pooling rules as FileGrid.
FilesViewBase {
    id: root

    columns: 1
    cellW: width
    cellH: Math.round(iconSize + 14)
    flick: list
    // Column rects of every row; the composition's ColumnHeader reads the same object.
    readonly property var listColumns: Cols.layout(width)

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        model: root.model ? root.model.model : null
        reuseItems: true
        // The view must not keep a delegate alive for its own current item (the selection owns "current").
        currentIndex: -1
        onCurrentIndexChanged: if (currentIndex !== -1) currentIndex = -1
        cacheBuffer: Math.round(root.cellH * 6)
        Basic.ScrollBar.vertical: FileScrollBar {
            parent: root
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            z: 4
        }
        boundsBehavior: Flickable.StopAtBounds
        // Rows that appear after the folder is listed fade in; the first listing, a filter and
        // reduceMotion place them at once.
        add: Transition {
            enabled: root.popAdds && root.animate && !Flags.reduceMotion && !root.filtering
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.fast; easing.type: Easing.OutCubic }
        }
        delegate: FileDelegate {
            width: list.width
            height: root.cellH
            compact: true
            columns: root.listColumns
            iconSize: root.iconSize
            entry: root._entry(index, root._rev)
            thumbResolver: root.resolveThumb
            thumbCancel: root.cancelThumb
            thumbEpoch: root.thumbEpoch
            fadeThumbs: root.animate
            onScreen: (kind === "image" || kind === "video") && !pooled && y + height > list.contentY && y < list.contentY + list.height
            visible: !pooled
            ListView.onPooled: pooled = true
            ListView.onReused: pooled = false
            onBuilt: root.createdCount++
        }
    }
}
