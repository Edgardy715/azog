pragma ComponentBehavior: Bound
import QtQuick
import "../Singletons"

// The reel owns the transition, so the artwork follows the same displayed pair during bursts.
Loader {
    id: art
    required property string style
    required property real s
    required property real reveal
    required property real travel
    required property int direction
    required property real numberWidth
    // The roll's displayed pair: styles that draw their own number swap at mid-travel.
    required property string fromText
    required property string toText

    readonly property real beat: Math.sin(Math.PI * travel)
    sourceComponent: ({ orbit: orbit, wave: wave, deck: cards, dragon: dragon, dice: dice, drop: drop,
        portal: portal, hyperspace: hyperspace, coin: coin })[style] ?? cards
    Component { id: dragon; FlashDragonBall { art: art } }
    Component { id: dice; FlashDice { art: art } }
    Component { id: drop; FlashDrop { art: art } }
    Component { id: portal; FlashPortal { art: art } }
    Component { id: hyperspace; FlashHyperspace { art: art } }
    Component { id: coin; FlashCoin { art: art } }
    Accessible.ignored: true

    Component {
        id: orbit
        Item {
            Rectangle {
                id: track
                anchors.centerIn: parent
                width: Math.max(21 * art.s, art.numberWidth + 6 * art.s)
                height: 21 * art.s
                radius: height / 2
                color: "transparent"
                border.color: Qt.alpha(Theme.accent, 0.48)
                border.width: art.s
            }
            Rectangle {
                readonly property real angle: (-60 - 130 * (1 - art.reveal)
                    + art.direction * 360 * (1 - Math.pow(1 - art.travel, 2))) * Math.PI / 180
                width: 4.5 * art.s; height: width; radius: width / 2
                x: track.x + (track.width - width) / 2 + Math.cos(angle) * (track.width - art.s) / 2
                y: track.y + (track.height - height) / 2 + Math.sin(angle) * (track.height - art.s) / 2
                color: Theme.accent
            }
        }
    }
    Component {
        id: wave
        Item {
            Row {
                x: 3 * art.s
                anchors.verticalCenter: parent.verticalCenter
                height: 17 * art.s
                spacing: 1.4 * art.s
                Repeater {
                    model: 5
                    Rectangle {
                        required property int index
                        readonly property real phase: art.direction > 0 ? art.travel : 1 - art.travel
                        readonly property real crest: Math.max(0, 1 - Math.abs(index - 4 * phase) / 2)
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2.2 * art.s
                        height: (3 + (8 - 3 * Math.abs(index - 2)) * art.reveal
                            + 6 * crest * art.beat) * art.s
                        radius: width / 2
                        color: Theme.accent
                        opacity: 0.52 + 0.16 * (2 - Math.abs(index - 2)) + 0.16 * crest * art.beat
                    }
                }
            }
        }
    }
    Component {
        id: cards
        Item {
            Repeater {
                model: 2
                Rectangle {
                    required property int index
                    readonly property bool front: index === 1
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: (front ? 1 : -3) * art.s
                    width: Math.max(16 * art.s, art.numberWidth + 3 * art.s)
                    height: 20 * art.s
                    radius: 3.5 * art.s
                    transformOrigin: Item.Bottom
                    rotation: front ? 0 : -13 * art.reveal - art.direction * 9 * art.beat
                    color: front ? Theme.cardTop : Qt.tint(Theme.cardTop, Qt.alpha(Theme.accent, 0.26))
                    border.color: Qt.alpha(Theme.accent, front ? 0.76 : 0.48)
                    border.width: art.s
                }
            }
        }
    }
}
