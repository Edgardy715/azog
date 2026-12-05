import QtQuick
import "../Singletons"

// A pressure ridge born where the user acted. Host: layer.enabled: ripple.running; layer.effect: ripple.effect
Item {
    id: ripple
    property color accent: Theme.accent
    property real strength: 0.6
    property point contact
    property real progress: 0
    readonly property bool running: sweep.running
    readonly property bool supported: !Flags.reduceMotion && GraphicsInfo.api !== GraphicsInfo.Software
    function fire(x, y) {
        if (!supported) return
        contact = Qt.point(x, y)
        sweep.restart()
    }
    function stop() { sweep.stop() }
    NumberAnimation { id: sweep; target: ripple; property: "progress"; from: 0; to: 1; duration: 690; easing.type: Easing.Linear }
    readonly property Component effect: ShaderEffect {
        readonly property vector2d extent: Qt.vector2d(width, height)
        readonly property vector2d contact: Qt.vector2d(ripple.contact.x, ripple.contact.y)
        readonly property color accent: ripple.accent
        readonly property real progress: ripple.progress
        readonly property real strength: ripple.strength
        fragmentShader: Qt.resolvedUrl("shaders/wallpaper-action.frag.qsb")
    }
}
