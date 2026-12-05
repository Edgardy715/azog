import QtQuick
import Quickshell
import "Singletons"
import "components/files"

// Azog Files as its own process, apart from the shell: a crash or a stuck operation here never
// takes the bar down. Started by scripts/isla-files, which passes the first path in
// AZOG_FILES_OPEN and talks to a running instance through `qs -p <this file> ipc call files ...`.
// The process exits when its window closes, so an idle explorer costs nothing.
ShellRoot {
    id: app
    settings.watchFiles: false

    FilesIpc { id: ipc }

    Connections {
        target: ipc.host
        function onIsOpenChanged() { if (!ipc.host.isOpen) quitTimer.restart() }
    }
    // A short grace period lets an IPC open that races the close keep the process alive.
    Timer {
        id: quitTimer
        interval: 400
        onTriggered: if (!ipc.host.isOpen && !ipc.host._wanted.length) Qt.quit()
    }

    Component.onCompleted: {
        const wanted = Quickshell.env("AZOG_FILES_OPEN") || Quickshell.env("HOME") || "/"
        if (!ipc.host.open(wanted) && !ipc.host.open(Quickshell.env("HOME") || "/")) Qt.quit()
    }
}
