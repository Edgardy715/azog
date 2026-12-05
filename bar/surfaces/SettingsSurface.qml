import QtQuick
import "../"
import "../settings"
import "../Singletons"

PillSurface {
    id: root

    readonly property bool escapeClearsSearch: editor.escapeClearsSearch
    readonly property bool pathPickerOpen: editor.pathPickerOpen
    signal requestThemeWallpaper()
    property int profileRequest: 0
    /** Outlives this surface (freed while closed): {page, systemTab} restored on the next open. */
    property QtObject memory: null
    onProfileRequestChanged: { if (profileRequest > 0) editor.showProfile() }
    Component.onCompleted: {
        if (memory) { editor.page = memory.page; editor.systemTab = memory.systemTab }
        if (profileRequest > 0) editor.showProfile()
    }
    Connections {
        target: editor
        enabled: !!root.memory
        function onPageChanged() { root.memory.page = editor.page }
        function onSystemTabChanged() { root.memory.systemTab = editor.systemTab }
    }

    function activate() { editor.activate() }
    Connections {
        target: Config
        function onSaved() { if (root.active) root.feedbackRequested("received") }
    }

    EdotsWindow {
        id: editor
        anchors.fill: parent
        contentReady: root.active && root.morphCloseness > 0.9
        onRequestClose: root.requestClose()
        onRequestThemeWallpaper: root.requestThemeWallpaper()
    }
}
