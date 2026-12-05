pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "NightLightSchedule.js" as Schedule

Singleton {
    id: root

    readonly property bool enabled: appliedTemperature > 0
    readonly property int temperature: Config.nightLight.temperature
    readonly property bool scheduled: Config.nightLight.mode === "schedule"
    readonly property string start: Config.nightLight.start
    readonly property string end: Config.nightLight.end
    readonly property bool busy: ipc.running || Config.saving
    readonly property bool wanted: scheduled ? Schedule.inSchedule(now, start, end) : Config.nightLight.enabled
    readonly property int targetTemperature: wanted ? temperature : 0

    property bool available: false
    property date now: new Date()
    property int appliedTemperature: 0
    property int requestedTemperature: -1

    function toggle(): void {
        if (!available || busy || !Config.loaded || Config.error.length) return
        const clean = !Config.dirty
        const result = Config.update({nightLight: {mode: "manual", enabled: !wanted}})
        if (result.ok && clean) Config.save()
    }

    function apply(): void {
        if (!available || !Config.loaded || ipc.running || requestedTemperature === targetTemperature) return
        const target = targetTemperature
        if (!target && requestedTemperature === -1 && !scheduled) return

        requestedTemperature = target
        if (!target && daemon.running) {
            daemon.running = false
            appliedTemperature = 0
            return
        }
        ipc.command = target ? ["hyprctl", "hyprsunset", "temperature", String(target)]
            : ["hyprctl", "hyprsunset", "identity"]
        ipc.running = true
    }

    onTargetTemperatureChanged: Qt.callLater(root.apply)
    onScheduledChanged: Qt.callLater(root.apply)
    onAvailableChanged: Qt.callLater(root.apply)

    Connections {
        target: Config
        function onLoadedChanged(): void { Qt.callLater(root.apply) }
    }

    Timer {
        interval: 15000
        repeat: true
        triggeredOnStart: true
        running: root.available && root.scheduled
        onTriggered: root.now = new Date()
    }

    Process {
        command: ["sh", "-c", "command -v hyprsunset >/dev/null"]
        running: true
        onExited: code => { root.available = code === 0 }
    }

    Process {
        id: ipc
        stdout: StdioCollector { id: reply }
        stderr: StdioCollector {}
        onExited: code => {
            const target = root.requestedTemperature
            if (code === 0 && reply.text.trim() === "ok") {
                root.appliedTemperature = target
            } else if (target > 0 && target === root.targetTemperature && !daemon.running) {
                daemon.command = ["hyprsunset", "-t", String(target)]
                daemon.running = true
            }
            Qt.callLater(root.apply)
        }
    }

    Process {
        id: daemon
        onStarted: root.appliedTemperature = Number(command[2])
        onExited: {
            root.appliedTemperature = 0
            Qt.callLater(root.apply)
        }
    }
}
