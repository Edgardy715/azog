import QtQuick
import "../Singletons"

// A physical key for the welcome tour: a cap over a darker lip. `demo()` plays
// one press; `held` keeps it down and fills it with the accent.
Item {
    id: root
    property string label: ""
    property real s: 1
    property bool held: false
    property real arrival: 1       // 0 = above and transparent, 1 = in place
    readonly property bool wide: label.length > 1
    readonly property real depth: 5 * s
    property real press: held ? 1 : 0

    implicitWidth: Math.max(64 * s, caption.implicitWidth + 36 * s)
    implicitHeight: 64 * s + depth
    // Ease-out-back on the drop so the key lands with a small settle.
    readonly property real landed: {
        const t = Math.max(0, Math.min(1, arrival)) - 1
        return 1 + 2.4 * t * t * t + 1.4 * t * t
    }
    opacity: Math.min(1, arrival * 1.6)
    transform: Translate { y: (1 - root.landed) * -26 * root.s }

    Behavior on press {
        enabled: !Flags.reduceMotion
        NumberAnimation { duration: Motion.press; easing.type: Easing.OutCubic }
    }

    function demo(delay) {
        if (Flags.reduceMotion || held) return
        tap.stop()
        pause.duration = delay
        tap.start()
    }
    SequentialAnimation {
        id: tap
        PauseAnimation { id: pause }
        NumberAnimation { target: root; property: "press"; to: 1; duration: 90; easing.type: Easing.OutCubic }
        PauseAnimation { duration: 170 }
        NumberAnimation { target: root; property: "press"; to: 0; duration: 220; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
    }
    onHeldChanged: if (held) tap.stop()

    // Lip: the side of the key, visible below the cap until it is pressed.
    Rectangle {
        y: root.depth
        width: parent.width
        height: 64 * root.s
        radius: 14 * root.s
        color: root.held ? Qt.darker(Theme.accent, 1.45) : Qt.alpha(Theme.foreground, 0.10)
        Behavior on color { ColorAnimation { duration: Motion.standard } }
    }
    Rectangle {
        id: cap
        y: root.press * root.depth
        width: parent.width
        height: 64 * root.s
        radius: 14 * root.s
        color: root.held ? Theme.accent : Theme.surfaceContainerHighest
        border.width: Theme.borderHairline
        border.color: root.held ? "transparent" : Qt.alpha(Theme.foreground, Theme.alphaHairline)
        Behavior on color { ColorAnimation { duration: Motion.standard } }

        Text {
            id: caption
            anchors.centerIn: parent
            text: root.label
            color: root.held ? Theme.primaryContent : Theme.foreground
            font.family: root.wide ? Theme.font : Theme.fontDisplay
            font.pixelSize: (root.wide ? 17 : 26) * root.s
            font.weight: root.wide ? Font.Medium : Font.DemiBold
            Behavior on color { ColorAnimation { duration: Motion.standard } }
        }
    }
}
