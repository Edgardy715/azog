import QtQuick
import "../"
import "../Singletons"
import "../components/perf"

// Bead surface of the Performance Center (ipc call perf open [page]). It morphs out of the pill
// like Ajustes; the sampler helper lives only while the surface is loaded.
PillSurface {
    id: root
    property alias view: perfView

    PerfView {
        id: perfView
        anchors.fill: parent
        active: root.active        // stops sampling as the close morph starts
        onCurrentPageChanged: PerfCenter.page = currentPage
        onCloseRequested: root.requestClose()
    }
    // A Binding element (not a plain binding) so a tab change inside the view cannot break the
    // link: a later `perf open <page>` still switches the visible page.
    Binding { target: perfView; property: "currentPage"; value: PerfCenter.page }
}
