import QtQuick
import Quickshell
import Quickshell.Wayland
import "../Singletons"
import "../components"

// First-run welcome on one monitor. It sits on the Top layer, below the
// Bead overlay: the Bead and the surfaces the tour opens stay above the scrim.
PanelWindow {
    id: root
    required property var router
    signal done()

    readonly property real s: screen ? (screen.height / 1080) * Flags.uiScale : 1
    readonly property bool compact: Config.appearance.barLayout === "compact"
    readonly property real restHeight: (compact ? SurfaceGeometry.compactRestHeight : SurfaceGeometry.restHeight) * s

    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell.welcome"
    // Let go of the keyboard while a surface the tour opened has it. The Bead
    // keeps exclusive focus through its close animation, so ask again only once
    // it has let go; Hyprland does not hand focus back on its own.
    readonly property bool surfaceFree: router.openSurface === ""
    property bool focusReady: true
    onSurfaceFreeChanged: {
        focusReady = false
        if (surfaceFree) refocus.restart()
    }
    Timer { id: refocus; interval: Motion.morph + 250; onTriggered: root.focusReady = true }
    WlrLayershell.keyboardFocus: scene.wantsKeys && surfaceFree && focusReady
        ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    WelcomeScene {
        id: scene
        anchors.fill: parent
        s: root.s
        beadHeight: root.restHeight
        beadY: 8 * Flags.topGap * root.s + root.restHeight / 2
        openSurface: root.router.openSurface
        onFinished: root.done()
        Component.onCompleted: start()
    }
}
