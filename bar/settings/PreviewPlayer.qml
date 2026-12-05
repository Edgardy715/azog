pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets
import "../components"
import "../Singletons"

// A sample player with the real playback bar in the `option` style.
// It plays Personalization's demo song: it can be hovered
// and dragged as in the media panel, without touching your music.
Item {
    id: root
    property var previewPalette: Theme
    property string option: "silhouette"
    property bool live: false
    required property var demo
    implicitHeight: 124

    Row {
        id: header
        x: 16; y: 14
        width: parent.width - 32
        spacing: 12
        ClippingRectangle {
            width: 42; height: 42
            radius: 10
            color: Qt.alpha(root.previewPalette.foreground, Theme.alphaSoft)
            Image {
                anchors.fill: parent
                source: root.demo.artUrl
                sourceSize: Qt.size(96, 96)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 54
            spacing: 2
            Text {
                width: parent.width
                text: root.demo.title
                elide: Text.ElideRight
                color: root.previewPalette.foreground
                font.family: Theme.fontMedia
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                text: root.demo.artist
                elide: Text.ElideRight
                color: root.previewPalette.iconSecondary
                font.family: Theme.fontMedia
                font.pixelSize: 12
            }
        }
    }
    SwiftMediaTimeline {
        id: timeline
        x: 7
        y: header.y + 42 + 14
        width: parent.width - 14
        height: 32
        style: root.option
        trackKey: root.demo.trackKey
        active: root.live
        playing: root.demo.playing
        dragging: root.demo.dragging
        progress: root.demo.progress
        position: root.demo.displayPosition
        length: root.demo.length
        displayTime: root.demo.time(root.demo.displayPosition)
        energyValid: root.live && root.demo.playing
        energy: root.demo.energy
        onSeekRequested: position => root.demo.seek(position)
        onDragStarted: fraction => root.demo.beginDrag(fraction)
        onDragMoved: fraction => root.demo.dragFraction = fraction
        onDragCommitted: fraction => root.demo.commitDrag(fraction)
        onDragCanceled: root.demo.dragging = false
    }
    Item {
        x: 16
        width: parent.width - 32
        y: timeline.y + timeline.height + 2
        height: 14
        Text {
            text: root.demo.time(root.demo.displayPosition)
            color: root.previewPalette.iconSecondary
            font.family: Theme.fontMedia; font.pixelSize: 11; font.features: Theme.fontNumeric
        }
        Text {
            anchors.right: parent.right
            text: "-" + root.demo.time(root.demo.length - root.demo.displayPosition)
            color: root.previewPalette.iconSecondary
            font.family: Theme.fontMedia; font.pixelSize: 11; font.features: Theme.fontNumeric
        }
    }
}
