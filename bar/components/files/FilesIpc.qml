import QtQuick
import Quickshell
import Quickshell.Io

// Explorer window host + its IPC handler (qs -p bar/files-app.qml ipc call files open <ruta absoluta>).
// Shared by files-app.qml (the explorer's own process) and the isolated test host.
Scope {
    readonly property alias host: host
    FilesHost { id: host }
    IpcHandler {
        target: "files"
        function open(path: string): bool { return host.open(path) }
        function toggle(): bool { return host.toggle() }
        function close(): bool { return host.close() }
        function status(): string { return JSON.stringify({ open: host.isOpen, path: host.currentPath }) }
    }
}
