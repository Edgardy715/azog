pragma ComponentBehavior: Bound
import QtQuick
import "../components"
import "../Singletons"
import "../components/WorkspaceFlashLayout.js" as WorkspaceFlashLayout

// Miniature of a desktop notice: the island at rest with the notice open
// next to the clock. Still, it shows its shape; with `live` it switches desktop
// every so often so the style can be seen moving, using the same pieces as the island.
Item {
    id: root
    property var previewPalette: Theme
    property string option: "reel"
    property bool live: false
    property real s: 0.82
    property int number: 2
    readonly property string time: Qt.formatTime(new Date(), Flags.time12h ? "h:mm" : "HH:mm")
    readonly property var layout: WorkspaceFlashLayout.of(option)
    readonly property real coreH: 38 * s
    readonly property real slotWidth: Math.max(24 * s, reel.implicitWidth + 2 * s) + layout[0] * s

    Timer {
        interval: 1150
        repeat: true
        running: root.live && root.visible
        triggeredOnStart: true
        // Mostly goes up and sometimes down: the roller's direction is also part of the style.
        onTriggered: root.number = root.number >= 5 ? 1 : root.number === 3 && Math.random() < 0.5 ? 2 : root.number + 1
    }

    Item {
        id: pill
        anchors.centerIn: parent
        width: row.width + 30 * root.s
        height: root.coreH
        PillMaterial { previewPalette: root.previewPalette; s: root.s; morphRadius: pill.height / 2 }
        Row {
            id: row
            anchors.centerIn: parent
            Item {
                width: root.slotWidth
                height: root.coreH
                WorkspaceFlashArt {
                    anchors.fill: parent
                    active: root.option !== "reel"
                    style: root.option
                    s: root.s
                    reveal: 1
                    travel: reel.travel
                    direction: reel.rollDirection
                    numberWidth: reel.implicitWidth
                    fromText: reel.shown
                    toText: reel.incoming
                }
                ClockReel {
                    id: reel
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: root.layout[1] * root.s
                    opacity: root.layout[3] ? 0 : 1
                    text: String(root.number)
                    widthSample: "00"
                    numericDirection: true
                    duration: Motion.standard
                    motionEnabled: root.live && !Flags.reduceMotion
                    font.family: Theme.fontDisplay
                    font.pixelSize: root.layout[2] * root.s
                    font.weight: Font.DemiBold
                    color: root.previewPalette.accent
                }
            }
            Text {
                height: root.coreH
                verticalAlignment: Text.AlignVCenter
                text: root.time
                color: root.previewPalette.foreground
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.fontSizeHeadline * root.s
                font.weight: Font.DemiBold
                font.features: Theme.fontNumeric
            }
        }
    }
}
