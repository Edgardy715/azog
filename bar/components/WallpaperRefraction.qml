import QtQuick

// A transparent band samples only the new wallpaper; text and controls stay sharp.
ShaderEffect {
    id: ripple
    required property Image source
    required property point origin
    required property bool playing
    property real progress: 0
    readonly property vector2d extent: Qt.vector2d(width, height)
    readonly property vector2d crop: Qt.vector2d(Math.min(1, aspect / imageAspect), Math.min(1, imageAspect / aspect))
    readonly property real aspect: width / Math.max(1, height)
    readonly property real imageAspect: source.paintedWidth / Math.max(1, source.paintedHeight) || 1
    readonly property bool supported: GraphicsInfo.api !== GraphicsInfo.Software
    visible: sweep.running && source.status === Image.Ready && supported
    fragmentShader: Qt.resolvedUrl("shaders/wallpaper-refraction.frag.qsb")
    NumberAnimation on progress {
        id: sweep
        running: ripple.playing && ripple.supported
        from: 0; to: 1
        duration: 1450 // follows awww's grow, including its eased acceleration
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.65, 0, 0.35, 1, 1, 1]
    }
}
