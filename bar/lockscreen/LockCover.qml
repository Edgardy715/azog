pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import "../components"
import "../Singletons"

// Portada: the cover art as an object. On pause it shrinks with a small bounce
// and when playing it breathes with the bass. A new song enters from the right
// while the previous one leaves to the left, like a carousel.
// `radius` and size are set by LockSurface, which folds it into the capsule.
Item {
    id: root
    property string artUrl: ""
    property bool playing: false
    property real pulse: 0
    property real unit: 1
    property real radius: 22 * unit
    // 0..1: how much of the object (shadow, bounce, breathing) it keeps. 0 in the capsule.
    property real presence: 1
    property color shade: Theme.accent
    readonly property bool motionAllowed: visible && !Flags.reduceMotion

    property real rest: playing ? 1 : 0.84
    Behavior on rest {
        enabled: root.motionAllowed
        SpringAnimation { spring: 3.2; damping: 0.28; epsilon: 0.0005 }
    }
    readonly property real pose: 1 + (rest * (1 + 0.016 * pulse) - 1) * presence

    property string shownArt: ""
    property string previousArt: ""
    property real swap: 1
    function take(url) {
        if (url === shownArt) return
        previousArt = shownArt
        shownArt = url
        if (!motionAllowed || !previousArt) { swapAnim.stop(); swap = 1; return }
        swapAnim.restart()
    }
    onArtUrlChanged: take(artUrl)
    Component.onCompleted: take(artUrl)
    NumberAnimation { id: swapAnim; target: root; property: "swap"; from: 0; to: 1; duration: Motion.emphasizedLarge * 1.5; easing.type: Easing.Linear }

    component Card: Item {
        id: card
        property string source: ""
        // -1 leaves, 0 in place, +1 enters.
        property real travel: 0
        width: root.width; height: root.height
        x: travel * root.width * 1.2 * root.presence
        y: Math.abs(travel) * 30 * root.unit * root.presence
        scale: (1 - 0.25 * Math.abs(travel)) * root.pose
        opacity: 1 - Math.abs(travel)
        visible: opacity > 0.004
        // Shadow tinted with the disc colour; fades out as it folds.
        RectangularShadow {
            anchors.fill: parent
            radius: root.radius
            offset.y: 26 * root.unit
            blur: 60 * root.unit
            spread: -6 * root.unit
            color: Qt.alpha(Qt.darker(root.shade, 2.2), 0.62)
            opacity: root.presence * (artwork.status === Image.Ready ? 1 : 0.5)
            visible: opacity > 0.01
        }
        ClippingRectangle {
            anchors.fill: parent
            radius: root.radius
            color: Qt.alpha(Theme.foreground, Theme.alphaSoft)
            Image {
                id: artwork
                anchors.fill: parent
                source: card.source
                sourceSize: Qt.size(512, 512)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                mipmap: true
            }
            MaterialIcon {
                anchors.centerIn: parent
                visible: artwork.status !== Image.Ready
                iconName: "music_note"
                font.pixelSize: parent.width * 0.38
                color: Theme.iconSecondary
                Accessible.ignored: true
            }
            // A minimal diagonal sheen so it reads as an object, not a cutout.
            Rectangle {
                anchors.fill: parent
                opacity: root.presence
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.08) }
                    GradientStop { position: 0.45; color: "transparent" }
                }
            }
        }
        Rectangle {
            anchors.fill: parent
            radius: root.radius
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.09 * root.presence)
        }
    }
    Card {
        source: root.previousArt
        travel: {
            const o = Math.min(1, root.swap * 1.35)
            return -(o < 0.5 ? 4 * o * o * o : 1 - Math.pow(2 - 2 * o, 3) / 2)
        }
    }
    Card {
        objectName: "lockCoverCurrent"
        source: root.shownArt
        // Enters with deceleration: arrives fast and settles.
        travel: 1 - (1 - Math.pow(1 - root.swap, 3))
    }
}
