import QtQuick
import Quickshell
import Quickshell.Io
import "Singletons"
import "components/files"

// Azog Files as a file chooser: a separate one-shot process (own config path, so it never collides
// with the explorer instance) started by services/azog_portal.py for the FileChooser portal.
// Options arrive as JSON in AZOG_CHOOSER {mode, multiple, directory, folder, name, label, out};
// the result {"paths": [...]} (empty = cancelled) is written to `out` and the process quits.
ShellRoot {
    id: app
    settings.watchFiles: false

    readonly property var opts: { try { return JSON.parse(Quickshell.env("AZOG_CHOOSER") || "{}") } catch (e) { return {} } }
    property bool done: false

    function finish(paths) {
        if (done) return
        done = true
        writer.command = ["sh", "-c", 'printf "%s" "$1" > "$2"', "sh", JSON.stringify({ paths: paths }), opts.out || "/dev/null"]
        writer.running = true
    }
    Process { id: writer; onExited: Qt.quit() }
    Timer { interval: 1500; running: app.done; onTriggered: Qt.quit() }

    FloatingWindow {
        id: win
        title: "Azog · File chooser"   // matched by hypr/azog-dialogs.lua
        color: "transparent"
        implicitWidth: 1000
        implicitHeight: 660
        onVisibleChanged: if (!visible) app.finish([])
        FilesView {
            anchors.fill: parent
            startPath: app.opts.folder || Quickshell.env("HOME") || "/"
            chooserMode: app.opts.mode || "open"
            chooserMultiple: app.opts.multiple === true
            chooserDirectory: app.opts.directory === true
            chooserName: app.opts.name || ""
            chooserLabel: app.opts.label || ""
            onChooserAccepted: paths => app.finish(paths)
            onCloseRequested: app.finish([])
        }
    }
}
