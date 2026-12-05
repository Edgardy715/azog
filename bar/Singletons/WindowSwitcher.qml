pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "WindowSwitcher.js" as MRU

Singleton {
    id: root

    property var windows: []
    property string monitorName: ""
    property bool visible: false
    property bool commitPending: false
    property int offset: 0
    property int request: 0
    readonly property int selectedIndex: MRU.index(windows.length, offset)
    readonly property var selected: windows[selectedIndex] ?? null

    signal opened(string monitor)
    signal closed()
    signal focusRequested(string address)

    function begin(monitor: string): void {
        cancel()
        if (!monitor) return
        monitorName = monitor
        offset = 1
        if (!clients.running) clients.startQuery()
    }

    function cancel(): void {
        const wasVisible = visible
        request++
        monitorName = ""
        commitPending = false
        visible = false
        if (wasVisible) closed()
        windows = []
    }

    function commit(): void {
        if (!monitorName) return
        if (!selected) {
            commitPending = true
            return
        }
        const address = selected.address
        cancel()
        focusRequested(address)
    }

    function handleEvent(name: string, data: string, monitor: string): void {
        if (name === "submap" && data !== "azog_switcher") {
            if (!commitPending && monitorName) cancel()
            return
        }
        if (name === "configreloaded" || name === "monitorremoved" && data === monitorName) {
            cancel()
            return
        }
        if (name !== "custom") return
        if (data === "azog-switcher:begin") begin(monitor)
        else if (data === "azog-switcher:cancel") cancel()
        else if (data === "azog-switcher:commit") commit()
        else if (monitorName && !commitPending) {
            if (data === "azog-switcher:next") offset++
            else if (data === "azog-switcher:previous") offset--
        }
    }

    Process {
        id: clients
        property int query: -1
        command: ["timeout", "1s", "hyprctl", "clients", "-j"]
        stdout: StdioCollector { id: output }

        function startQuery(): void {
            if (!root.monitorName || running) return
            query = root.request
            running = true
        }

        onExited: (exitCode, exitStatus) => {
            if (!root.monitorName) return
            if (query !== root.request) {
                Qt.callLater(clients.startQuery)
                return
            }
            let windows = []
            if (exitCode === 0 && exitStatus === 0) {
                try {
                    windows = MRU.ordered(JSON.parse(output.text))
                } catch (error) {
                    console.warn("[WindowSwitcher] JSON de clientes inválido:", error)
                }
            }
            if (windows.length === 0) {
                root.cancel()
                return
            }
            root.windows = windows
            if (root.commitPending) root.commit()
            else {
                root.visible = true
                root.opened(root.monitorName)
            }
        }
    }
}
