pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "../../Singletons"
import "PerfFormat.js" as Fmt

// History graph. Points are rebuilt once per sample (not per frame); the newest sample slides in
// by translating the drawn path one step, so motion never resamples or invents data. null values
// are gaps. With `maxValue` <= 0 the scale follows the history (Fmt.niceMax) and eases to new
// bounds instead of snapping.
Item {
    id: root

    property var values: []
    property int capacity: 60
    property real maxValue: 100
    property real autoFloor: 64 * 1024
    property color color: Theme.accent
    property bool filled: true
    property real lineWidth: 1.6
    // Same window as the bars and numbers (Motion.standard): every animated frame redraws the whole
    // glass panel at the display rate, so a 600 ms slide cost ~12 points of a core (measured 2026-11-13).
    property int slideDuration: Motion.standard
    // Faint quarter gridlines and a baseline so a quiet or still-empty graph reads as a chart.
    property bool showGrid: true
    // Dot on the newest real sample (hidden when the newest value is missing).
    property bool showHead: true
    readonly property bool collecting: values.filter(v => !Fmt.missing(v)).length < 2
    readonly property real step: width / Math.max(1, capacity - 1)
    readonly property real targetMax: maxValue > 0 ? maxValue : Fmt.niceMax(values, autoFloor)
    property real scaleMax: targetMax
    Behavior on scaleMax { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }

    clip: true

    function _segments(fill) {
        const v = values, n = v.length, out = []
        if (n === 0 || width <= 0 || height <= 0) return out
        const top = Math.max(1e-9, scaleMax), h = height - lineWidth
        let seg = []
        for (let i = 0; i < n; i++) {
            const x = width - (n - 1 - i) * step
            if (Fmt.missing(v[i])) {
                if (seg.length) { out.push(seg); seg = [] }
                continue
            }
            const y = height - lineWidth / 2 - Math.min(1, Math.max(0, v[i] / top)) * h
            seg.push(Qt.point(x, y))
        }
        if (seg.length) out.push(seg)
        if (!fill) return out
        return out.map(s => [Qt.point(s[0].x, height)].concat(s, [Qt.point(s[s.length - 1].x, height)]))
    }

    property real _offset: 0
    NumberAnimation { id: slide; target: root; property: "_offset"; to: 0; duration: root.slideDuration; easing.type: Easing.OutCubic }
    onValuesChanged: {
        if (Flags.reduceMotion || !visible || values.length < 2) return
        _offset = step
        slide.restart()
    }

    Repeater {
        model: root.showGrid ? [0.25, 0.5, 0.75] : []
        delegate: Rectangle {
            required property real modelData
            width: root.width; height: 1
            y: Math.round(root.height - root.lineWidth / 2 - modelData * (root.height - root.lineWidth))
            color: Qt.alpha(Theme.foreground, Theme.alphaFaint)
        }
    }
    Rectangle {
        visible: root.showGrid
        width: root.width; height: 1
        y: root.height - 1
        color: Qt.alpha(Theme.foreground, Theme.alphaHair)
    }
    Text {
        anchors.centerIn: parent
        visible: root.collecting && root.height >= 28
        text: I18n.tr("Recopilando muestras…")
        font.family: Theme.font
        font.pixelSize: Theme.fontSizeCaption
        color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
    }

    Shape {
        x: root._offset
        width: root.width
        height: root.height
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                y1: 0; y2: root.height
                GradientStop { position: 0; color: Qt.alpha(root.color, root.filled ? 0.30 : 0) }
                GradientStop { position: 1; color: Qt.alpha(root.color, 0) }
            }
            PathMultiline { paths: root.filled ? root._segments(true) : [] }
        }
        ShapePath {
            strokeColor: root.color
            strokeWidth: root.lineWidth
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathMultiline { paths: root._segments(false) }
        }
    }

    Rectangle {
        readonly property var last: root.values.length ? root.values[root.values.length - 1] : null
        visible: root.showHead && !Fmt.missing(last) && root.width > 0
        width: 6; height: 6; radius: 3
        x: root.width - 6 + root._offset
        y: (Fmt.missing(last) ? root.height : root.height - root.lineWidth / 2 - Math.min(1, Math.max(0, last / Math.max(1e-9, root.scaleMax))) * (root.height - root.lineWidth)) - 3
        color: root.color
        border.width: 1.5
        border.color: Theme.tonalFill
    }
}
