import QtQuick
import Quickshell
import Quickshell.Wayland
import "../Singletons"
import "../components"

PanelWindow {
    id: window
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "isla-wallpaper-refraction"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}
    // Map the empty layer during preparation so its compositor entrance precedes the ripple.
    visible: true

    Image {
        id: photo
        visible: false
        width: window.screen ? window.screen.width : 1
        height: window.screen ? window.screen.height : 1
        asynchronous: true
        cache: false
        source: Wallpapers.applyingPath ? Wallpapers.fileSource(Wallpapers.applyingPath, 0) : ""
        sourceSize: Qt.size(width, height)
        fillMode: Image.PreserveAspectFit
        autoTransform: true
    }
    WallpaperRefraction {
        anchors.fill: parent
        source: photo
        origin: Wallpapers.transitionOrigin
        playing: Wallpapers.applyPhase === "transition"
    }
}
