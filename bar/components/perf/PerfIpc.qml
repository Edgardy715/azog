import QtQuick
import Quickshell
import Quickshell.Io
import "../../Singletons"

// Performance Center IPC (qs -c azog ipc call perf open [overview|processes|shell] | toggle | close
// | status). The center is the Bead surface "perf"; `router` is the shell's SurfaceRouter.
Scope {
    id: ipc
    required property var router
    readonly property bool isOpen: router.openSurface === "perf"

    function open(page): bool {
        if (page && PerfCenter.pages.indexOf(page) >= 0) PerfCenter.page = page
        // Toggle only when it would open (or move it to the focused monitor), never to close it;
        // a request already pending for focus is left alone instead of being cancelled.
        const elsewhere = isOpen && router.focusedMonitorName && router.openMon !== router.focusedMonitorName
        if ((!isOpen || elsewhere) && router.pendingFocusSurface !== "perf") router.toggleSurface("", "perf")
        return true
    }
    function close(): bool {
        if (!isOpen) return false
        router.close()
        return true
    }

    IpcHandler {
        target: "perf"
        function open(page: string): bool { return ipc.open(page) }
        function toggle(): bool { return ipc.isOpen ? ipc.close() : ipc.open("") }
        function close(): bool { return ipc.close() }
        function status(): string { return JSON.stringify({ open: ipc.isOpen, page: PerfCenter.page }) }
    }
}
