pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root
    property bool available: false
    property bool busy: false
    property bool dirty: false
    property int remaining: 0
    property string error: ""
    property var monitors: []
    property string primary: ""
    readonly property var primaryScreen: Quickshell.screens.find(screen => screen.name === primary) || Quickshell.screens[0] || null

    function initialize() {
        if (!bridge.running) { busy = true; bridge.running = true }
    }
    function send(request) {
        if (!bridge.running || busy) return false
        busy = true
        bridge.write(JSON.stringify(request) + "\n")
        return true
    }
    function refresh() { if (!bridge.running) initialize(); else send({action: "refresh"}) }
    function update(name, patch) { return send({action: "update", name: name, patch: patch}) }
    function setPrimary(name) { return send({action: "setPrimary", name: name}) }
    function save() { return send({action: "save"}) }
    function discard() { return send({action: "discard"}) }
    function receive(line) {
        try {
            const state = JSON.parse(line)
            primary = state.primary || ""
            available = state.available
            monitors = state.monitors || []
            dirty = state.dirty || false
            remaining = state.remaining || 0
            error = state.error || ""
        } catch (exception) { error = I18n.tr("Respuesta de pantallas inválida") }
        busy = false
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["monitoradded", "monitoraddedv2", "monitorremoved", "monitor.added", "monitor.removed"].includes(event.name)) hotplug.restart()
        }
    }
    Timer { id: hotplug; interval: 100; onTriggered: { if (root.busy) restart(); else if (bridge.running) root.refresh() } }
    Process {
        id: bridge
        command: ["python3", Quickshell.shellDir + "/scripts/display-settings.py", "bridge"]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.receive(line) }
        onExited: {
            root.busy = false
            root.available = false
            root.dirty = false
            root.error = I18n.tr("El servicio de pantallas se ha detenido")
        }
    }
}
