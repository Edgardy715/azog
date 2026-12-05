import QtQuick
import Quickshell
import "../components/files"
import "../Singletons"

// Floating window of the file explorer. Transparent: the glass is drawn by FilesView with Theme
// tokens. Created by FilesHost on open and destroyed on close; a compositor close (visible ->
// false) asks the host to destroy it. Size/centering come from a Hyprland windowrule.
FloatingWindow {
    id: win

    property string startPath: ""
    property string selectName: ""
    readonly property alias view: filesView
    signal closeRequested()
    signal retired()

    title: I18n.tr("Azog · Archivos")
    color: "transparent"
    implicitWidth: 1120
    implicitHeight: 700
    onVisibleChanged: if (!visible) closeRequested()

    function openTarget(folder, name) { filesView.unretire(); filesView.openTarget(folder, name) }
    function retire() { filesView.retire() }

    FilesView {
        id: filesView
        anchors.fill: parent
        startPath: win.startPath
        selectName: win.selectName
        active: win.visible
        onCloseRequested: win.closeRequested()
        onRetired: win.retired()
    }
}
