import QtQuick
import "../"
import "../Singletons"
import "../components/files"

// Bead surface of the Azog explorer (ipc call azog files [path]). It morphs out of the pill like
// Ajustes; the view is embedded, so the host owns the glass and the open/close motion. The
// stand-alone explorer (files-app.qml, scripts/isla-files) stays for the file-chooser portal and
// FileManager1, which must survive a shell restart.
PillSurface {
    id: root
    readonly property bool escapeClaimed: view.escapeClaimed

    FilesView {
        id: view
        anchors.fill: parent
        embedded: true
        startPath: FilesCenter.take()   // evaluated once: the view navigates to it as it loads
        active: root.active
        onPathChanged: FilesCenter.remember(path)
        onCloseRequested: root.requestClose()
    }
    // `ipc call azog files <path>` while the surface is already open: go there, do not close.
    Connections {
        target: FilesCenter
        function onRequestIssued(path) {
            if (path.length) view.openTarget(FilesCenter.take(), "")
        }
    }
}
