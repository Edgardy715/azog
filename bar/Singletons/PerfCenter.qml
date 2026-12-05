pragma Singleton
import QtQuick
import Quickshell

// Page the Performance Center surface shows; written by `ipc call perf open <page>` and by the
// surface's own tabs, so reopening returns to the last page.
Singleton {
    property string page: "overview"
    readonly property var pages: ["overview", "processes", "shell"]
}
