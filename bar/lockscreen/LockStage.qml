pragma ComponentBehavior: Bound
import "../Singletons/Spectrum.js" as Spectrum
import QtQuick
import "../components"
import "../Singletons"

// Portada: what accompanies the large cover art at rest. Centred title and
// artist, the playback bar of the style chosen in Settings (Silhouette or
// Tide) with its times and the transport. When typing the password it withdraws
// and the capsule below (LockMedia) takes over.
Item {
    id: root
    property real unit: 1
    property var player: null
    property string trackKey: ""
    property color accent: Theme.accent
    property bool active: visible
    readonly property real fontScale: Flags.fontScale
    readonly property alias session: session
    implicitHeight: column.implicitHeight

    MediaSession { id: session; player: root.player; positionOffset: Players.offsetFor(player); trackKey: root.trackKey; active: root.active }

    // A new song slides the text in from the right, like the Portada.
    property real swap: 1
    onTrackKeyChanged: if (!Flags.reduceMotion && visible) swapAnim.restart()
    NumberAnimation { id: swapAnim; target: root; property: "swap"; from: 0; to: 1; duration: Motion.emphasizedLarge * 1.2; easing.type: Motion.easeStandard }

    Column {
        id: column
        width: parent.width
        spacing: 0
        Item {
            objectName: "lockStageMetadata"
            width: parent.width
            height: title.implicitHeight + 4 * root.unit + artist.implicitHeight
            opacity: root.swap
            transform: Translate { x: 24 * root.unit * (1 - root.swap) }
            Text {
                id: title
                objectName: "lockStageTitle"
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: session.title
                elide: Text.ElideRight
                color: Theme.foreground
                font.family: Theme.fontMedia
                font.pixelSize: 22 * root.unit * root.fontScale
                font.weight: Font.DemiBold
            }
            Text {
                id: artist
                y: title.implicitHeight + 4 * root.unit
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: session.artist
                visible: text.length > 0
                elide: Text.ElideRight
                color: Theme.iconSecondary
                font.family: Theme.fontMedia
                font.pixelSize: 16 * root.unit * root.fontScale
            }
        }
        Item { width: 1; height: 14 * root.unit }
        SwiftMediaTimeline {
            id: timeline
            objectName: "lockStageTimeline"
            width: parent.width
            height: 32 * root.unit
            visible: session.canSeek
            s: root.unit
            style: Flags.mediaTimelineStyle
            musicAccent: root.accent
            restInk: Qt.alpha(Theme.foreground, 0.58)
            trackKey: root.trackKey
            energyValid: session.isPlaying && Cava.available && Cava.hasFrame
            energy: energyValid ? Math.max(0, Math.min(1, Spectrum.band(Cava.values, 0, 3))) : 0
            active: root.active
            playing: session.isPlaying
            dragging: session.dragging
            progress: session.progress
            position: session.displayPosition
            length: session.length
            displayTime: session.displayTime
            onSeekRequested: position => session.seekTo(position)
            onDragStarted: fraction => session.beginDrag(fraction)
            onDragMoved: fraction => session.dragFraction = fraction
            onDragCommitted: fraction => session.commitDrag(fraction)
            onDragCanceled: session.cancelDrag()
        }
        Item {
            width: parent.width
            height: 18 * root.unit
            visible: session.canSeek
            Text {
                x: 9 * root.unit
                text: session.displayTime
                color: Theme.iconSecondary
                font.family: Theme.fontMedia; font.pixelSize: 12 * root.unit * root.fontScale
                font.features: ({ "tnum": 1 })
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: 9 * root.unit
                text: "-" + session.remainingTime
                color: Theme.iconSecondary
                font.family: Theme.fontMedia; font.pixelSize: 12 * root.unit * root.fontScale
                font.features: ({ "tnum": 1 })
            }
        }
        Item { width: 1; height: (session.canSeek ? 20 : 26) * root.unit }
        Row {
            objectName: "lockStageControls"
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 22 * root.unit
            LockButton { anchors.verticalCenter: parent.verticalCenter; unit: root.unit; width: 52 * root.unit; height: width; iconSize: 30 * root.unit; flatStyle: true; iconName: "skip_previous"; text: I18n.tr("Anterior"); enabled: session.canPrevious; focusPolicy: Qt.TabFocus; onClicked: session.previous() }
            LockButton { objectName: "lockStagePlay"; anchors.verticalCenter: parent.verticalCenter; unit: root.unit; width: 64 * root.unit; height: width; iconSize: 34 * root.unit; solid: true; iconName: session.isPlaying ? "pause" : "play_arrow"; text: session.isPlaying ? I18n.tr("Pausar") : I18n.tr("Reproducir"); enabled: session.canToggle; focusPolicy: Qt.TabFocus; onClicked: session.togglePlaying() }
            LockButton { anchors.verticalCenter: parent.verticalCenter; unit: root.unit; width: 52 * root.unit; height: width; iconSize: 30 * root.unit; flatStyle: true; iconName: "skip_next"; text: I18n.tr("Siguiente"); enabled: session.canNext; focusPolicy: Qt.TabFocus; onClicked: session.next() }
        }
    }
}
