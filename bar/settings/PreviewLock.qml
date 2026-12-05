pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets
import "../components"
import "../lockscreen"
import "../Singletons"

// The lock screen in miniature, at rest and with music. "cover" puts the
// large cover art over the background tinted by its colors (real LockAmbient and LockCover);
// "capsule" keeps the wallpaper, the clock and the capsule below.
// Drawn on a 640 × 400 canvas with the lock's measurements and scaled;
// the texts and the capsule are slightly larger so they read in miniature.
Item {
    id: root
    property var previewPalette: Theme
    property string option: "cover"
    property bool live: false
    required property var demo
    readonly property bool cover: option === "cover"
    readonly property real unit: 0.45
    readonly property color ink: Qt.rgba(0.97, 0.98, 0.99, 0.96)
    readonly property color secondary: Qt.rgba(0.97, 0.98, 0.99, 0.66)
    property date now: new Date()
    Timer { interval: 20000; repeat: true; running: root.visible; onTriggered: root.now = new Date() }
    implicitHeight: width * 0.625

    RoundedClip {
        anchors.fill: parent
        radius: 13
        color: "#05070a"
        Item {
            id: canvas
            width: 640; height: 400
            scale: Math.max(root.width / width, root.height / height)
            x: (root.width - width * scale) / 2
            y: (root.height - height * scale) / 2
            transformOrigin: Item.TopLeft

            PreviewBackdrop { previewPalette: root.previewPalette;
                anchors.fill: parent
                visible: !root.cover
                radius: 0
                veil: 0.18
            }
            LockAmbient {
                anchors.fill: parent
                visible: root.cover
                artUrl: root.demo.artUrl
                glow: root.previewPalette.accent
                playing: root.live && root.demo.playing
                pulse: root.live ? root.demo.energy * 0.7 : 0
            }

            Column {
                id: clock
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.cover ? 34 : 118
                scale: root.cover ? 0.9 : 1
                transformOrigin: Item.Top
                spacing: 8 * root.unit
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Flags.time12h ? Qt.formatTime(root.now, "h:mm AP").replace(/\s*[AP]M$/, "") : Qt.formatTime(root.now, "HH:mm")
                    font.family: Theme.fontMedia
                    font.pixelSize: 124 * root.unit
                    font.weight: Font.Medium
                    font.features: Theme.fontNumeric
                    font.letterSpacing: -2 * root.unit
                    color: root.ink
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Regional.locale.toString(root.now, I18n.language === "en" ? "dddd, MMMM d" : "dddd, d 'de' MMMM")
                    font.family: Theme.fontMedia
                    font.pixelSize: 18 * root.unit * 1.9
                    font.weight: Font.Medium
                    color: root.ink
                }
            }

            // Cover: the cover art under the clock, the title and the chosen style's bar.
            Item {
                anchors.fill: parent
                visible: root.cover
                LockCover {
                    id: art
                    width: 150; height: 150
                    x: (canvas.width - width) / 2
                    y: 120
                    unit: root.unit
                    radius: 22 * root.unit
                    artUrl: root.demo.artUrl
                    playing: root.demo.playing
                    pulse: root.live ? root.demo.energy : 0
                    shade: root.previewPalette.accent
                }
                Column {
                    y: art.y + art.height + 14
                    width: 280
                    x: (canvas.width - width) / 2
                    spacing: 2
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: root.demo.title
                        elide: Text.ElideRight
                        color: root.ink
                        font.family: Theme.fontMedia
                        font.pixelSize: 22 * root.unit * 1.7
                        font.weight: Font.DemiBold
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: root.demo.artist
                        elide: Text.ElideRight
                        color: root.secondary
                        font.family: Theme.fontMedia
                        font.pixelSize: 15 * root.unit * 1.8
                    }
                    SwiftMediaTimeline {
                        width: parent.width
                        height: 32 * root.unit * 1.4
                        s: root.unit * 1.4
                        style: Config.appearance.mediaTimelineStyle
                        restInk: Qt.alpha(root.previewPalette.foreground, 0.58)
                        trackKey: root.demo.trackKey
                        active: root.live
                        playing: root.demo.playing
                        progress: root.demo.progress
                        position: root.demo.displayPosition
                        length: root.demo.length
                        energyValid: root.live && root.demo.playing
                        energy: root.demo.energy
                    }
                }
                Transport { y: 354; size: 1.15 }
            }

            // Capsule: the strip below with the spinning disc.
            Item {
                id: capsule
                visible: !root.cover
                width: 440 * root.unit * 1.8
                height: 64 * root.unit * 1.8
                x: (canvas.width - width) / 2
                y: canvas.height - height - 22
                LockGlass { anchors.fill: parent; radius: height / 2; unit: root.unit }
                ClippingRectangle {
                    id: disc
                    x: 8 * root.unit; anchors.verticalCenter: parent.verticalCenter
                    width: parent.height - 14 * root.unit; height: width
                    radius: width / 2
                    color: Qt.alpha(root.previewPalette.foreground, Theme.alphaSoft)
                    NumberAnimation on rotation {
                        from: 0; to: 360
                        duration: 24000
                        loops: Animation.Infinite
                        running: root.live && !root.cover && !Flags.reduceMotion
                    }
                    Image {
                        anchors.fill: parent
                        source: root.demo.artUrl
                        sourceSize: Qt.size(96, 96)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width * 0.16; height: width; radius: width / 2
                        color: Qt.rgba(0.04, 0.05, 0.06, 0.9)
                    }
                }
                Column {
                    x: disc.x + disc.width + 10 * root.unit
                    width: parent.width - x - 150 * root.unit
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    Text {
                        width: parent.width
                        text: root.demo.title
                        elide: Text.ElideRight
                        color: root.ink
                        font.family: Theme.fontMedia
                        font.pixelSize: 13 * root.unit * 2.1
                        font.weight: Font.Medium
                    }
                    Rectangle {
                        width: parent.width; height: 2
                        radius: 1
                        color: Qt.alpha(root.ink, 0.22)
                        Rectangle { width: parent.width * root.demo.progress; height: parent.height; radius: 1; color: root.ink }
                    }
                }
                Transport {
                    size: 1
                    anchors.right: parent.right
                    anchors.rightMargin: 12 * root.unit
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.horizontalCenter: undefined
                }
            }
        }
    }

    component Transport: Row {
        id: transport
        property real size: 1
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        spacing: 18 * size
        Repeater {
            model: ["skip_previous", "pause", "skip_next"]
            Item {
                id: key
                required property string modelData
                required property int index
                readonly property bool main: index === 1
                width: (main ? 30 : 20) * transport.size; height: 30 * transport.size
                Rectangle {
                    visible: key.main
                    anchors.centerIn: parent
                    width: parent.width; height: width; radius: width / 2
                    color: Qt.alpha(root.ink, 0.88)
                }
                MaterialIcon {
                    anchors.centerIn: parent
                    iconName: key.modelData
                    font.pixelSize: (key.main ? 17 : 18) * transport.size
                    color: key.main ? "#101418" : root.ink
                    Accessible.ignored: true
                }
            }
        }
    }
}
