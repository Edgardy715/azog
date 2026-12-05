pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Region: freezes the monitor with grim, the own selector (RegionPicker) is drawn
// over that image and the crop comes from it. No slurp and no hiding the shell: what
// you see when picking is exactly what gets saved. The island presents the result
// ("capture" surface) with the thumbnail and its actions.
Singleton {
    id: root
    property bool busy: false
    property string targetMonitor: ""
    // Monitor and frozen PNG while the selector is open.
    property string pickingMonitor: ""
    property string frozenPath: ""
    readonly property bool picking: pickingMonitor !== ""
    // The selector stays open while the thumbnail flies toward the island.
    property bool flying: false
    // The island opens when the thumbnail is arriving, not before.
    property bool landed: false
    property bool _offerPending: false
    // Last delivered capture: the island's "capture" surface shows it.
    property string lastPath: ""
    property size lastSize: Qt.size(0, 0)
    property string _step: ""
    signal offerRequested(string monitor, string path, string confirmation)

    function capture(mode: string, monitor: string): bool {
        if (busy || !monitor || (mode !== "region" && mode !== "screen")) return false
        busy = true
        targetMonitor = monitor
        if (mode === "screen") {
            const screen = Quickshell.screens.find(item => item.name === monitor)
            lastSize = screen ? Qt.size(Math.round(screen.width * screen.devicePixelRatio), Math.round(screen.height * screen.devicePixelRatio)) : Qt.size(0, 0)
        }
        run(mode === "region" ? "freeze" : "screen", [monitor])
        return true
    }

    // Rectangle in physical pixels of the frozen image.
    function finishSelection(x: real, y: real, w: real, h: real): void {
        if (!picking || flying || helper.running) return
        flying = true
        landed = false
        lastSize = Qt.size(Math.round(w), Math.round(h))
        run("crop", [frozenPath, Math.round(x), Math.round(y), Math.round(w), Math.round(h)])
    }

    // The selector signals when the flight ends.
    function land(): void {
        landed = true
        offerIfReady()
    }

    function releasePicker(): void {
        flying = false
        pickingMonitor = ""
        land()
    }

    function offerIfReady(): void {
        if (!_offerPending || flying && !landed) return
        _offerPending = false
        offerRequested(targetMonitor, lastPath, I18n.tr("Captura copiada"))
    }

    function cancelSelection(): void {
        if (!picking || flying) return
        pickingMonitor = ""
        run("discard", [frozenPath])
    }

    function run(step: string, args: var): void {
        _step = step
        helper.command = ["/usr/bin/env", "python3", Quickshell.shellDir + "/services/screenshot.py", step]
            .concat(args.map(String))
        helper.running = true
    }

    // Thumbnail actions.
    function openLast(): void { if (lastPath) Quickshell.execDetached(["xdg-open", lastPath]) }
    function editLast(): void {
        if (lastPath) Quickshell.execDetached(["sh", "-c", 'command -v satty >/dev/null && exec satty --filename "$1" --output-filename "$1" || exec xdg-open "$1"', "sh", lastPath])
    }
    function deleteLast(): void {
        if (!lastPath) return
        Quickshell.execDetached(["rm", "-f", "--", lastPath])
        lastPath = ""
    }

    function fail(path: string, detail: string): void {
        const title = path ? I18n.tr("Captura guardada, pero no se pudo copiar")
                           : I18n.tr("No se pudo realizar la captura")
        Notifs.postLocal(title, [path, detail].filter(Boolean).join("\n"), [], "")
    }

    Process {
        id: helper
        stdout: StdioCollector { id: output }
        stderr: StdioCollector { id: errors }
        onExited: (code, status) => {
            const path = output.text.trim()
            const ok = status === 0 && code === 0
            const detail = errors.text.trim()
            if (!ok) console.warn("[Screenshot] " + root._step + " failed:", code, detail)
            if (root._step === "freeze") {
                if (ok && path.startsWith("/")) {
                    root.frozenPath = path
                    root.pickingMonitor = root.targetMonitor
                    return
                }
                root.busy = false
                root.fail("", detail)
                return
            }
            root.busy = false
            root.frozenPath = ""
            if (root._step === "discard") return
            if (ok && path.startsWith("/")) {
                root.lastPath = path
                root._offerPending = true
                root.offerIfReady()
            } else {
                root.flying = false
                root.pickingMonitor = ""
                root.fail(path, detail)
            }
        }
    }
}
