pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * Isla · Brightness. Internal (laptop) backlight brightness via sysfs
 * /sys/class/backlight/<dev>/{brightness,max_brightness}. Reactive state + IPC
 * `brightness.*` (azog brightness) for keybinds (Super+F2/F3). Emits `brightnessChanged`
 * which the pill's OSD listens to for visual feedback.
 *
 * Inspired by caelestia/services/Brightness.qml, simplified: only internal
 * backlight (DDC for external monitors would come later). No brightnessctl —
 * we write sysfs directly (the user needs to be in the `video` or `backlight` group,
 * or via a udev rule; fallback: logind SetBrightness, no password).
 *
 * Usage from keybinds:
 *   bind = SUPER+F3, exec, qs -c azog ipc call brightness up ""
 *   bind = SUPER+F2, exec, qs -c azog ipc call brightness down ""
 *   bind = $mainMod+F3, exec, qs -c azog ipc call brightness step 10
 *   bind = , code:233, exec, qs -c azog ipc call brightness up "" # mon_brightness_up
 *   bind = , code:232, exec, qs -c azog ipc call brightness down "" # mon_brightness_down
 *
 * If there's no backlight available (desktop), available=false and everything is a no-op.
 */
Singleton {
    id: root

    // ---- state ----
    readonly property bool available: _backlightAvailable && panelActive
    property bool _backlightAvailable: false
    property bool panelActive: false
    property bool multipleMonitors: false
    property string device: ""            // first /sys/class/backlight/<dev> with max>0
    property int maxBrightness: 0
    property int rawBrightness: 0
    readonly property real percent: maxBrightness > 0
        ? Math.round(rawBrightness * 1000 / maxBrightness) / 10  // 0..100 with 1 decimal
        : 0
    /** Did the last mutation reach a real write? (false if the write failed) */
    property bool lastWriteOk: true
    property bool _writing: false
    property int _targetRaw: -1
    property int _writeRevision: 0

    signal brightnessChanged(real percent)
    signal writeFailed()

    Component.onCompleted: detect()

    /** synchronous-ish detection: reads /sys/class/backlight via ls + cat */
    function detect(): void {
        refreshPanel()
        detectProc.running = true
    }

    function refreshPanel(): void {
        if (monitorProc.running) { monitorRefresh.restart(); return }
        monitorProc.running = true
    }

    function refresh(): void {
        if (!available || _writing || readProc.running) return
        readProc.revision = _writeRevision
        readProc.command = ["cat", "/sys/class/backlight/" + device + "/actual_brightness"]
        readProc.running = true
    }

    function setPercent(p: real): void {
        if (!available || maxBrightness <= 0) return
        var clamped = Math.max(0, Math.min(100, p))
        var raw = Math.round(clamped * maxBrightness / 100)
        writeRaw(raw)
    }

    function stepPercent(amount: real): void {
        const base = _writing && maxBrightness > 0 ? _targetRaw * 100 / maxBrightness : percent
        setPercent(base + amount)
    }
    function increase(): void { stepPercent(10) }
    function decrease(): void { stepPercent(-10) }

    /** Writes to sysfs. Attempt 1: direct (user in the video/backlight group).
     * Fallback: logind SetBrightness via busctl. */
    function writeRaw(raw: int): void {
        if (!available || device.length === 0) return
        _targetRaw = raw
        _writeRevision++
        if (!_writing) startWrite()
    }

    function startWrite(): void {
        _writing = true
        writeProc.pendingValue = _targetRaw
        writeProc.command = ["sh", "-c", "echo " + _targetRaw + " > /sys/class/backlight/" + device + "/brightness"]
        writeProc.running = true
    }

    function finishWrite(value: int, success: bool): void {
        if (success) {
            rawBrightness = value
            lastWriteOk = true
            brightnessChanged(percent)
            if (available && _targetRaw !== value) {
                startWrite()
                return
            }
            _targetRaw = -1
            _writing = false
        } else {
            // A denied authorization ends this burst instead of prompting again.
            _targetRaw = -1
            _writing = false
            lastWriteOk = false
            writeFailed()
            refresh()
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["monitoradded", "monitoraddedv2", "monitorremoved", "monitor.added", "monitor.removed"].includes(event.name)) monitorRefresh.restart()
        }
    }
    Timer { id: monitorRefresh; interval: 100; onTriggered: root.detect() }

    // ---- process ----
    Process {
        id: monitorProc
        command: ["hyprctl", "-j", "monitors", "all"]
        stdout: StdioCollector { id: monitorOutput }
        onExited: code => {
            let panelActive = false
            let activeCount = 0
            try {
                const monitors = code === 0 ? JSON.parse(monitorOutput.text) : []
                for (const monitor of monitors) {
                    if (monitor.disabled) continue
                    activeCount++
                    if (/^(eDP|LVDS|DSI)-/.test(monitor.name)) panelActive = true
                }
            } catch (error) { panelActive = false; activeCount = 0 }
            root.panelActive = panelActive
            root.multipleMonitors = activeCount > 1
            root.refresh()
        }
    }

    Process {
        id: detectProc
        command: ["sh", "-c",
            "for d in /sys/class/backlight/*/; do dev=$(basename $d); max=$(cat ${d}max_brightness 2>/dev/null); " +
            "bl=$(cat ${d}bl_power 2>/dev/null || echo 0); " +
            "if [ -n \"$max\" ] && [ \"$max\" -gt 0 ] && [ \"$bl\" = 0 ]; then echo \"$dev $max\"; break; fi; done"]
        stdout: StdioCollector {
            id: detectColl
            onStreamFinished: {
                var out = (detectColl.text || "").trim()
                if (out.length === 0) {
                    root._backlightAvailable = false
                    return
                }
                var parts = out.split(/\s+/)
                if (parts.length >= 2 && parseInt(parts[1], 10) > 0) {
                    root.device = parts[0]
                    root.maxBrightness = parseInt(parts[1], 10)
                    root._backlightAvailable = true
                    root.refresh()
                }
            }
        }
    }

    Process {
        id: readProc
        property int revision: 0
        stdout: StdioCollector {
            id: readColl
            onStreamFinished: {
                if (root._writing || readProc.revision !== root._writeRevision) return
                var v = parseInt((readColl.text || "0").trim(), 10)
                if (!isNaN(v) && v !== root.rawBrightness) {
                    root.rawBrightness = v
                    root.brightnessChanged(root.percent)
                }
            }
        }
    }

    Process {
        id: writeProc
        property int pendingValue: -1
        stdout: StdioCollector { id: writeErrColl }

        onExited: code => {
            if (code === 0) {
                root.finishWrite(pendingValue, true)
                return
            }
            // fallback: logind SetBrightness. No password for the active session.
            fallbackProc.command = ["busctl", "call", "org.freedesktop.login1",
                "/org/freedesktop/login1/session/auto", "org.freedesktop.login1.Session",
                "SetBrightness", "ssu", "backlight", root.device, String(root._targetRaw)]
            fallbackProc.pendingValue = root._targetRaw
            fallbackProc.running = true
        }
    }

    Process {
        id: fallbackProc
        property int pendingValue: -1
        onExited: code => root.finishWrite(pendingValue, code === 0)
    }

    // ---- IPC: attached to the "brightness" target for separate keybinds ----
    IpcHandler {
        target: "brightness"
        function get(): real { return root.percent }
        function setV(p: real): void { root.setPercent(p) }
        function up(): void { root.increase() }
        function down(): void { root.decrease() }
        function step(amount: real): void { root.stepPercent(amount) }
        function isAvailable(): bool { return root.available }
    }
}
