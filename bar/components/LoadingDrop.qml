import QtQuick
import QtQuick.Effects
import "../Singletons"

// A neon drop bounces while content builds. When it is ready the drop lands, splashes
// and reports where (landed), so the host can reveal the content from that point.
Item {
    id: root
    property real s: 1
    property color tint: Theme.accent
    property bool waiting: false
    readonly property bool showing: opacity > 0.01
    readonly property color neon: Qt.hsva(tint.hsvHue, Math.max(0.75, tint.hsvSaturation), 1, 1)
    signal landed(real x, real y)

    readonly property real dropSize: 14 * s
    readonly property real travel: 30 * s
    property real lift: 0
    property real squash: 0
    property real burst: 0

    width: 64 * s
    height: dropSize + travel + 12 * s
    opacity: 0
    visible: showing

    onWaitingChanged: {
        if (waiting) {
            settle.stop(); burst = 0; squash = 0
            opacity = 1
            if (!Flags.reduceMotion) { lift = 0; bounce.restart() }
        } else if (showing) {
            bounce.stop()
            if (Flags.reduceMotion) { opacity = 0; root.landed(ball.x + ball.width / 2, ball.y + ball.height / 2); return }
            fall.duration = Math.max(60, 240 * Math.sqrt(lift))
            settle.restart()
        }
    }

    SequentialAnimation {
        id: bounce
        loops: Animation.Infinite
        NumberAnimation { target: root; property: "lift"; to: 1; duration: 300; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "lift"; to: 0; duration: 300; easing.type: Easing.InQuad }
        NumberAnimation { target: root; property: "squash"; to: 1; duration: 60; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "squash"; to: 0; duration: 140; easing.type: Easing.OutBack }
    }
    SequentialAnimation {
        id: settle
        NumberAnimation { id: fall; target: root; property: "lift"; to: 0; easing.type: Easing.InQuad }
        NumberAnimation { target: root; property: "squash"; to: 1; duration: 70; easing.type: Easing.OutQuad }
        ScriptAction { script: root.landed(ball.x + ball.width / 2, ball.y + ball.height) }
        ParallelAnimation {
            NumberAnimation { target: root; property: "burst"; to: 1; duration: 160; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "opacity"; to: 0; duration: 130; easing.type: Easing.OutQuad }
        }
    }

    // Contact shadow: tightens and brightens as the drop nears the floor.
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4 * root.s
        width: root.dropSize * (1.5 - 0.7 * root.lift + 0.8 * root.burst)
        height: 4 * root.s
        radius: height / 2
        color: ball.color
        opacity: 0.4 * (1 - 0.7 * root.lift) * (1 - root.burst)
    }
    Rectangle {
        id: ball
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height - 6 * root.s - height - root.lift * root.travel
        width: root.dropSize * (1 + 0.45 * root.squash + 2.2 * root.burst)
        height: root.dropSize * (1 - 0.38 * root.squash) * (1 - 0.7 * root.burst)
        radius: Math.min(width, height) / 2
        // Neon: saturated body, hot core, wide halo in the same hue.
        color: root.neon
        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.45; height: parent.height * 0.45
            radius: Math.min(width, height) / 2
            color: "white"
            opacity: 0.85
        }
        layer.enabled: root.showing
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: ball.color
            shadowBlur: 1
            shadowOpacity: 1
            shadowScale: 1.7
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 0
            blurMax: 40
            autoPaddingEnabled: true
        }
    }
}
