import QtQuick
import "../Singletons"

/** Compact cover and truncated metadata used by media headers. */
Item {
    id: root
    property color musicAccent: Theme.accent

    property real s: 1
    property real coverDiameter: 34
    property real textWidth: 200
    property real spacing: 10
    property real metadataSpacing: 3
    property real titlePixelSize: 13
    property real artistPixelSize: 11
    property string artUrl: ""
    property string title: ""
    property string artist: ""
    property bool showArtist: true
    property bool trackTransitions: false
    property real progress: 0
    property bool hasProgress: false

    implicitWidth: coverDiameter + spacing + textWidth
    implicitHeight: coverDiameter
    width: implicitWidth
    height: implicitHeight

    BeadMediaCover {
        musicAccent: root.musicAccent
        id: cover
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        s: root.s
        diameter: root.coverDiameter
        trackTransitions: root.trackTransitions
        trackKey: JSON.stringify([root.title, root.artist])
        artUrl: root.artUrl
        hasProgress: root.hasProgress
        progress: root.progress
    }

    Column {
        anchors.left: cover.right
        anchors.leftMargin: root.spacing
        anchors.verticalCenter: parent.verticalCenter
        width: root.textWidth
        spacing: root.metadataSpacing

        CrossfadeLabel {
            animated: Flags.mediaTransitions
            swapTravel: root.trackTransitions && !Flags.reduceMotion ? 4 * root.s : 0
            width: parent.width
            value: root.title
            elide: Text.ElideRight
            color: Theme.foreground
            font.family: Theme.font
            font.pixelSize: root.titlePixelSize
            font.weight: Font.Medium
        }
        CrossfadeLabel {
            animated: Flags.mediaTransitions
            swapTravel: root.trackTransitions && !Flags.reduceMotion ? 4 * root.s : 0
            width: parent.width
            value: root.artist
            visible: root.showArtist
            elide: Text.ElideRight
            color: Theme.iconSecondary
            font.family: Theme.font
            font.pixelSize: root.artistPixelSize
        }
    }
}
