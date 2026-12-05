import QtQuick

ShaderEffect {
    id: root
    property size itemSize: Qt.size(width, height)
    property real time: 0
    property real designScale: 1
    property real aaPx: 1 / Screen.devicePixelRatio
    property real fusionRadius: 24 * designScale
    property real warm: 0
    property real glow: 0
    property real night: 0
    property real spec: 1
    property real outsideOpacity: 1
    property real water: 0
    property real reading: 0
    property real edgeExposure: 1
    property real shadowExposure: 1
    property color decorAccent: colC
    property real decorAwake: 0
    property real decorGlow: 0
    property vector4d reception: Qt.vector4d(0, 0, 0, 0)
    property real sweep: 0
    property bool decorMoving: false
    signal advanceDecor(real dt)
    property vector4d artBox: Qt.vector4d(0, 0, 0, 0)
    property string artFirstUrl: ""
    property string artSecondUrl: ""
    property real artAspectFirst: artFirst.implicitWidth / Math.max(1, artFirst.implicitHeight)
    property real artAspectSecond: artSecond.implicitWidth / Math.max(1, artSecond.implicitHeight)
    property real artBlend: 0
    property real artSlot: 0
    property real artReady: artFirst.status === Image.Ready || artSecond.status === Image.Ready ? 1 : 0
    property var artworkFirst: artFirst
    property var artworkSecond: artSecond
    Image {
        id: artFirst
        visible: false
        source: root.artFirstUrl
        sourceSize: Qt.size(256, 256)
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
    }
    Image {
        id: artSecond
        visible: false
        source: root.artSecondUrl
        sourceSize: Qt.size(256, 256)
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
    }
    // Material vivo: tint (rgb + guarded share), adjustment ripple and bass brightness.
    property vector4d tintFrom: Qt.vector4d(0, 0, 0, 0)
    property vector4d tintTo: Qt.vector4d(0, 0, 0, 0)
    property real tintCross: 1
    property real tintPresence: 0
    property real rippleT: 1
    property real rippleAmp: 0
    property vector2d rippleOrigin: Qt.vector2d(0, 0)
    property real bassGain: 1
    property bool cacheWhenStill: false
    property point cacheOrigin: Qt.point(0, 0)
    readonly property int quietFrames: 6
    property int unchangedFrames: 0
    property bool inputsDirty: true
    readonly property bool parametersChanging: unchangedFrames < quietFrames
    readonly property bool settling: settleFrames.running
    // Every render input invalidates the frozen texture, including theme and geometry.
    readonly property var renderInputs: cacheWhenStill ? [width, height, opacity, itemSize, time, designScale, aaPx,
        fusionRadius, warm, glow, night, spec, outsideOpacity, wallMix, pill, bulge,
        drop0, drop1, drop2, drop3, lightDir, wallOrigin, wallXform, colA, colB, colC,
        colBg, colBase, colTop, fillAlpha, pillRadius, water, reading, edgeExposure,
        companionBox0, companionShape0, companionBox1, companionShape1, companionBox2, companionShape2, companionBox3, companionShape3, companionBox4, companionShape4,
        decorAccent, decorAwake, decorGlow, reception, sweep, decorMoving, artBox, artFirstUrl, artSecondUrl, artBlend, artSlot, artReady, artAspectFirst, artAspectSecond, artFirst.status, artSecond.status,
        tintFrom, tintTo, tintCross, tintPresence, rippleT, rippleAmp, rippleOrigin, bassGain,
        shadowExposure, wallpaperSource, fragmentShader, status, cacheOrigin] : null
    onRenderInputsChanged: { unchangedFrames = 0; inputsDirty = true }
    FrameAnimation {
        id: settleFrames
        running: root.decorMoving || root.cacheWhenStill && root.parametersChanging
        onTriggered: {
            root.advanceDecor(frameTime)
            if (root.inputsDirty) root.inputsDirty = false
            else root.unchangedFrames++
        }
    }
    property real wallMix: wallImg.status === Image.Ready ? 1 : 0
    property vector4d pill: Qt.vector4d(pillCx, pillCy, pillHalfW, pillHalfH)
    property vector4d bulge: Qt.vector4d(bulgeX, bulgeY, bulgeR, bulgeWeight)
    property vector4d drop0: Qt.vector4d(0, 0, 0, 0)
    property vector4d drop1: Qt.vector4d(0, 0, 0, 0)
    property vector4d drop2: Qt.vector4d(0, 0, 0, 0)
    property vector4d drop3: Qt.vector4d(0, 0, 0, 0)
    property vector4d companionBox0: Qt.vector4d(0, 0, 0, 0)
    property vector2d companionShape0: Qt.vector2d(0, 0)
    property vector4d companionBox1: Qt.vector4d(0, 0, 0, 0)
    property vector2d companionShape1: Qt.vector2d(0, 0)
    property vector4d companionBox2: Qt.vector4d(0, 0, 0, 0)
    property vector2d companionShape2: Qt.vector2d(0, 0)
    property vector4d companionBox3: Qt.vector4d(0, 0, 0, 0)
    property vector2d companionShape3: Qt.vector2d(0, 0)
    property vector4d companionBox4: Qt.vector4d(0, 0, 0, 0)
    property vector2d companionShape4: Qt.vector2d(0, 0)
    property vector2d lightDir: Qt.vector2d(0, -1)
    property vector2d wallOrigin: Qt.vector2d(x, y)
    property vector4d wallXform: {
        const iw = Math.max(1, wallImg.implicitWidth)
        const ih = Math.max(1, wallImg.implicitHeight)
        const sw = Math.max(1, screenSize.width)
        const sh = Math.max(1, screenSize.height)
        const scale = Math.max(sw / iw, sh / ih)
        const rw = iw * scale, rh = ih * scale
        return Qt.vector4d(1 / rw, 1 / rh, (rw - sw) / (2 * rw), (rh - sh) / (2 * rh))
    }
    required property color colA
    required property color colB
    required property color colC
    required property color colBg
    // Tint shared with PillMaterial; water adds its three reading stops.
    property color colBase: Qt.rgba(0.026, 0.026, 0.034, 1)
    property color colTop: colBase
    property real fillAlpha: 1
    // < 0: stadium. An explicit radius follows the morph's corners.
    property real pillRadius: -1

    // The surface reserves 90*designScale per side for aura and shadow.
    property real pillCx: width / 2
    property real pillCy: height / 2
    property real pillHalfW: width / 2
    property real pillHalfH: height / 2
    property real bulgeX: 0
    property real bulgeY: 0
    property real bulgeR: 0
    // Scales the bud's fusion: 0 removes it without leaving swelling on the edge.
    property real bulgeWeight: 1
    property size screenSize: Qt.size(Screen.width, Screen.height)
    property url wallpaperSource: ""
    property var wallpaper: wallImg

    Image {
        id: wallImg
        visible: false
        asynchronous: true
        cache: true
        sourceSize: Qt.size(960, 540)
        fillMode: Image.Stretch
        source: root.wallpaperSource
    }
    Behavior on wallMix { NumberAnimation { duration: 400 } }

    fragmentShader: Qt.resolvedUrl("shaders/body.frag.qsb")
}
