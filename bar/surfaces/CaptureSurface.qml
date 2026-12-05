import QtQuick
import "../"
import "../components"
import "../Singletons"

// The island absorbs the capture: it widens with the thumbnail and its actions and returns
// to rest on its own; hovering over it keeps it open.
PillSurface {
    id: root

    mTop: Theme.marginMd
    mLeft: Theme.marginMd
    mRight: Theme.marginMd
    mBottom: Theme.marginMd

    function act(action) {
        action()
        root.requestClose()
    }

    CaptureView {
        id: view
        anchors.fill: parent
        s: root.s
        contentReady: root.contentReady
        path: Screenshot.lastPath
        pixelSize: Screenshot.lastSize
        onOpenRequested: root.act(Screenshot.openLast)
        onEditRequested: root.act(Screenshot.editLast)
        onDeleteRequested: root.act(Screenshot.deleteLast)
    }

    Timer {
        interval: 4500
        running: root.active && !view.hovered && Screenshot.lastPath !== ""
        onTriggered: root.requestClose()
    }
}
